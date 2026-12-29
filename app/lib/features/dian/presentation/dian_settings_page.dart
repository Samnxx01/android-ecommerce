import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/dian_settings.dart';
import 'dian_settings_view_model.dart';
import 'dian_editor.dart';

class DianSettingsPage extends StatelessWidget {
  const DianSettingsPage({
    super.key,
    required this.view,
    required this.back,
    required this.validate,
  });
  final String view;
  final VoidCallback back;
  final Future<bool> Function() validate;

  Future<void> _edit(BuildContext context, DianSettingsViewModel model) async {
    final draft = await showDialog<DianSettings>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DianEditor(settings: model.current!.copy()),
    );
    if (draft != null && context.mounted) await model.save(draft);
  }

  Future<void> _number(
    BuildContext context,
    DianSettingsViewModel model,
    DianResolution row,
  ) async {
    String number = '';
    final n = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Validar numeración'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: documentTypes[row.type],
            helperText: 'Consulta sin emitir una factura',
          ),
          onChanged: (v) => number = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(c, int.tryParse(number.trim()) ?? -1),
            child: const Text('Validar'),
          ),
        ],
      ),
    );
    if (n != null && context.mounted) {
      if (n < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Escribe un número entero no negativo.'),
          ),
        );
        return;
      }
      await model.check(row.type, n);
      if (context.mounted && model.checked != null) {
        final result = model.checked!;
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(result.valid ? 'Número válido' : 'Número no válido'),
            content: Text(
              [
                '${documentTypes[row.type]} · $n',
                ...result.messages,
              ].join('\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) =>
        DianSettingsViewModel(c.read<DianSettingsRepository>(), view, validate)
          ..load(),
    child: Consumer<DianSettingsViewModel>(
      builder: (context, m, _) {
        final data = m.current;
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: back),
            title: const Text('Configuración DIAN'),
            actions: [
              IconButton(
                tooltip: 'Recargar',
                onPressed: m.busy ? null : m.load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (m.busy) const LinearProgressIndicator(),
                    if (m.error != null)
                      Text(
                        m.error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (m.notice != null) Text(m.notice!),
                    if (data != null) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 8,
                            children: [
                              Text(
                                data.issuer['razonSocial'] ??
                                    'Sin emisor configurado',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (data.version != null) ...[
                                Text(
                                  'NIT ${data.issuer["nit"]}-${data.issuer["dv"]}',
                                ),
                                Text(
                                  '${data.general["ambiente"]} · Versión ${data.version}',
                                ),
                                Text(
                                  'Vigente desde ${data.general["vigenteDesde"]}',
                                ),
                                Text(
                                  'Software · ${data.software["nombre"] ?? "Sin nombre"}',
                                ),
                                Text(
                                  data.hasCertificate
                                      ? 'Certificado configurado · vence ${data.certificate["vence"]?.split("T").first ?? "sin fecha"}'
                                      : 'Sin certificado cargado',
                                ),
                              ],
                              if (m.writable)
                                FilledButton.icon(
                                  icon: const Icon(Icons.edit),
                                  onPressed: m.busy
                                      ? null
                                      : () => _edit(context, m),
                                  label: Text(
                                    data.version == null
                                        ? 'Configurar emisor'
                                        : 'Editar configuración',
                                  ),
                                )
                              else if (!m.busy)
                                const Text('Solo lectura'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Resoluciones de numeración',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (data.resolutions.isEmpty)
                        const Text('Sin resoluciones registradas.'),
                      for (final r in data.resolutions)
                        Card(
                          child: ExpansionTile(
                            title: Text(documentTypes[r.type]!),
                            subtitle: Text(
                              '${r.label} · ${r.active ? "Activa" : "Inactiva"}',
                            ),
                            childrenPadding: const EdgeInsets.all(12),
                            children: [
                              Text(
                                'Rango ${r.fields["rangoDesde"]} – ${r.fields["rangoHasta"]}',
                              ),
                              Text(
                                '${r.fields["vigenciaDesde"]} a ${r.fields["vigenciaHasta"]}',
                              ),
                              if (m.writable && r.active)
                                TextButton(
                                  onPressed: m.busy
                                      ? null
                                      : () => _number(context, m, r),
                                  child: const Text('Probar número'),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: m.busy ? null : m.alerts,
                        child: const Text('Consultar alertas'),
                      ),
                      if (m.warnings case final warnings?) ...[
                        if (warnings.isEmpty) const Text('Sin alertas.'),
                        for (final w in warnings)
                          ListTile(
                            leading: const Icon(Icons.warning_amber),
                            title: Text(w),
                          ),
                      ],
                      OutlinedButton(
                        onPressed: m.busy ? null : m.versions,
                        child: const Text('Emisores guardados'),
                      ),
                      if (m.history case final versions?) ...[
                        if (versions.isEmpty)
                          const Text('Sin versiones anteriores.'),
                        for (final v in versions)
                          ListTile(
                            title: Text(
                              'Versión ${v.version} · ${v.environment}',
                            ),
                            subtitle: Text('NIT ${v.nit} · ${v.date}'),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
