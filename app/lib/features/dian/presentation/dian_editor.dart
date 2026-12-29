import 'package:material_ui/material_ui.dart';

import '../domain/dian_settings.dart';

class DianEditor extends StatefulWidget {
  const DianEditor({super.key, required this.settings});
  final DianSettings settings;
  @override
  State<DianEditor> createState() => _DianEditorState();
}

class _DianEditorState extends State<DianEditor> {
  DianSettings get draft => widget.settings;
  String? error;

  Widget _field(
    DianFields fields,
    String key,
    String label, {
    bool locked = false,
  }) => TextFormField(
    key: ValueKey((fields, key)),
    initialValue: fields[key],
    readOnly: locked,
    decoration: InputDecoration(labelText: label),
    onChanged: (v) => fields[key] = v.trim(),
  );

  Widget _choice(
    DianFields fields,
    String key,
    String label,
    Map<String, String> items, {
    bool locked = false,
  }) => DropdownButtonFormField<String>(
    isExpanded: true,
    initialValue: items.containsKey(fields[key]) ? fields[key] : null,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final e in items.entries)
        DropdownMenuItem(
          value: e.key,
          child: Text(e.value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: locked
        ? null
        : (v) {
            if (v != null) setState(() => fields[key] = v);
          },
  );

  Widget _section(
    String title,
    List<Widget> children, {
    bool open = false,
    Key? key,
  }) => ExpansionTile(
    key: key,
    title: Text(title),
    maintainState: true,
    initiallyExpanded: open,
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.symmetric(vertical: 12),
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: children,
      ),
    ],
  );

  Widget _resolution(DianResolution r) {
    final f = r.fields;
    return _section(
      'Resolución · ${r.label.isEmpty ? "Nueva" : r.label}',
      [
        _choice(
          f,
          'tipoDocumento',
          'Documento',
          documentTypes,
          locked: r.hasKey,
        ),
        _field(f, 'numeroResolucion', 'Número de resolución', locked: r.hasKey),
        _field(f, 'prefijo', 'Prefijo', locked: r.hasKey),
        if (r.hasKey)
          const Text(
            'El tipo, el número y el prefijo identifican la clave técnica guardada.',
          ),
        _field(f, 'fechaResolucion', 'Fecha de resolución'),
        _field(f, 'rangoDesde', 'Inicio del rango'),
        _field(f, 'rangoHasta', 'Fin del rango'),
        _field(f, 'vigenciaDesde', 'Vigencia desde'),
        _field(f, 'vigenciaHasta', 'Vigencia hasta'),
        _field(f, 'secuenciaCodigo', 'Código de secuencia'),
        _choice(f, 'modoNumeracion', 'Numeración', const {
          'CONSECUTIVO': 'Consecutivo',
          'DESDE_RANGO': 'Desde el inicio del rango',
        }),
        _field(f, 'alertaPorcentajeRango', 'Alerta de consumo (%)'),
        _field(f, 'alertaDiasVencimiento', 'Días para avisar del vencimiento'),
        SwitchListTile(
          title: const Text('Activa'),
          value: r.active,
          onChanged: (v) => setState(() => r.active = v),
        ),
        if (!r.hasKey)
          TextButton(
            onPressed: () => setState(() => draft.resolutions.remove(r)),
            child: const Text('Quitar resolución'),
          ),
      ],
      open: r.label.isEmpty,
      key: ObjectKey(r),
    );
  }

  Future<void> _confirm() async {
    try {
      draft.validate();
    } on FormatException catch (e) {
      setState(() => error = e.message);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Guardar configuración DIAN?'),
        content: Text(
          '${draft.issuer["razonSocial"]}\nNIT ${draft.issuer["nit"]}-${draft.issuer["dv"]}\n'
          '${draft.general["ambiente"]} · ${draft.resolutions.length} resoluciones\n'
          'Se actualizará la configuración del emisor. No se emitirán facturas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.pop(context, draft);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 22),
    title: const Text('Configuración del emisor'),
    content: SizedBox(
      width: 520,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Escribe las fechas en formato AAAA-MM-DD.'),
          _section('Emisor y ambiente', [
            _choice(draft.general, 'ambiente', 'Ambiente', const {
              'HABILITACION': 'Habilitación',
              'PRODUCCION': 'Producción',
            }),
            _field(draft.general, 'vigenteDesde', 'Vigente desde'),
            _field(draft.issuer, 'nit', 'NIT', locked: draft.version != null),
            _field(
              draft.issuer,
              'dv',
              'Dígito de verificación',
              locked: draft.version != null,
            ),
            _field(draft.issuer, 'razonSocial', 'Razón social'),
            _choice(draft.issuer, 'tipoPersona', 'Persona', const {
              'JURIDICA': 'Jurídica',
              'NATURAL': 'Natural',
            }),
            _field(draft.issuer, 'regimen', 'Régimen'),
            _field(
              draft.issuer,
              'responsabilidadesFiscales',
              'Responsabilidades separadas por comas',
            ),
            _field(draft.issuer, 'direccion', 'Dirección'),
            _field(draft.issuer, 'municipioCodigo', 'Código de municipio'),
            _field(draft.issuer, 'ciudad', 'Ciudad'),
            _field(draft.issuer, 'codigoPostal', 'Código postal'),
            _field(draft.issuer, 'correoRecepcion', 'Correo de recepción'),
          ], open: true),
          _section('Software y certificado', [
            _field(draft.software, 'nombre', 'Nombre del software'),
            _field(
              draft.software,
              'softwareId',
              'ID del software',
              locked: draft.hasPin,
            ),
            _field(draft.software, 'testSetId', 'ID de pruebas'),
            _field(
              draft.software,
              'proveedorTecnologico',
              'Proveedor tecnológico',
            ),
            _field(
              draft.software,
              'urlServicio',
              'URL del servicio',
              locked: true,
            ),
            _field(
              draft.certificate,
              'referencia',
              'Referencia de certificado',
              locked: true,
            ),
            Text(draft.hasPin ? 'PIN configurado' : 'PIN pendiente'),
            Text(
              draft.hasCertificate
                  ? 'Certificado configurado'
                  : 'Certificado pendiente',
            ),
            const Text(
              'Administra las credenciales, el certificado y las claves técnicas en la web.',
            ),
          ]),
          _section('Recepción', [
            for (final e in receptionChecks.entries)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.value),
                value: draft.checks[e.key]!,
                onChanged: (v) => setState(() => draft.checks[e.key] = v),
              ),
            _field(
              draft.reception,
              'toleranciaValores',
              'Tolerancia de valores',
            ),
            _field(
              draft.reception,
              'diasMaximosAntiguedadDocumento',
              'Antigüedad máxima en días',
            ),
            _field(
              draft.general,
              'versionAnexoTecnico',
              'Versión del anexo técnico',
            ),
          ]),
          for (final r in draft.resolutions) _resolution(r),
          OutlinedButton.icon(
            onPressed: () =>
                setState(() => draft.resolutions.add(DianResolution())),
            icon: const Icon(Icons.add),
            label: const Text('Agregar resolución'),
          ),
        ],
      ),
    ),
    actions: [
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _confirm, child: const Text('Revisar')),
    ],
  );
}
