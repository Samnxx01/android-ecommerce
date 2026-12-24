import 'package:material_ui/material_ui.dart';

import '../domain/office.dart';

class BusinessEditor extends StatefulWidget {
  const BusinessEditor({super.key, this.record});
  final OfficeRecord? record;
  @override
  State<BusinessEditor> createState() => _BusinessEditorState();
}

class _BusinessEditorState extends State<BusinessEditor> {
  final form = GlobalKey<FormState>();
  late final fields = <String, String>{
    ...?widget.record?.content,
    'nombre': widget.record?.name ?? '',
  };
  int revision = 0;

  Widget field(String key, String label, {bool required = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      key: ValueKey((key, revision)),
      initialValue: fields[key],
      decoration: InputDecoration(labelText: label),
      minLines: 1,
      maxLines: 5,
      onChanged: (value) => fields[key] = value,
      validator: (value) =>
          required && (value ?? '').trim().isEmpty ? 'Campo obligatorio' : null,
    ),
  );

  Widget repeated(String prefix, String label, Map<String, String> labels) {
    final count = fields.keys
        .where(
          (k) =>
              k.startsWith('$prefix.') && k.endsWith('.${labels.keys.first}'),
        )
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int index = 0; index < count; index++) ...[
          Row(
            children: [
              Expanded(child: Text('$label ${index + 1}')),
              IconButton(
                tooltip: 'Quitar $label',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => setState(() {
                  for (final key in labels.keys) {
                    for (int i = index; i < count - 1; i++) {
                      fields['$prefix.$i.$key'] =
                          fields['$prefix.${i + 1}.$key'] ?? '';
                    }
                    fields.remove('$prefix.${count - 1}.$key');
                  }
                  revision++;
                }),
              ),
            ],
          ),
          for (final entry in labels.entries)
            field('$prefix.$index.${entry.key}', entry.value, required: true),
        ],
        OutlinedButton.icon(
          onPressed: () => setState(() {
            for (final key in labels.keys) {
              fields['$prefix.$count.$key'] = '';
            }
          }),
          icon: const Icon(Icons.add),
          label: Text('Agregar $label'),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Modelo de negocio',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 18),
            field('nombre', 'Nombre de la versión', required: true),
            for (final entry in OfficeRecord.fields.entries) ...[
              field(
                entry.key,
                entry.value,
                required: entry.key == 'hero.tituloLinea1',
              ),
              if (entry.key == 'resumen.titulo')
                repeated('resumen.parrafos', 'párrafo', {'texto': 'Texto'}),
              if (entry.key == 'flujo.subtitulo')
                repeated('flujo.pasos', 'paso', {
                  'titulo': 'Título',
                  'descripcion': 'Descripción',
                }),
            ],
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                Navigator.pop(
                  context,
                  OfficeRecord(
                    widget.record?.id ?? '',
                    fields['nombre']!.trim(),
                    content: Map.of(fields)..remove('nombre'),
                  ),
                );
              },
              child: const Text('Revisar cambios'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    ),
  );
}
