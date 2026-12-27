import 'package:material_ui/material_ui.dart';

import '../domain/oversight.dart';

class SecurityEditor extends StatefulWidget {
  const SecurityEditor({super.key, required this.status, this.rule});
  final SecurityStatus status;
  final RequestLimit? rule;

  @override
  State<SecurityEditor> createState() => _SecurityEditorState();
}

class _SecurityEditorState extends State<SecurityEditor> {
  bool get alerts => widget.rule == null;
  late final original = widget.status;
  late final initialMinutes = alerts ? original.minutes : widget.rule!.minutes;
  late final initialValue = alerts ? original.threshold : widget.rule!.limit;
  late final initialEnabled = widget.rule?.enabled ?? original.alerts;
  late bool enabled = initialEnabled;
  late int? minutes = initialMinutes;
  late int? cooldown = original.cooldown;
  late String raw = initialValue?.toString() ?? '';
  String? error;
  bool review = false;

  SecurityChange get change => SecurityChange(
    rule: widget.rule?.key,
    enabled: enabled,
    value: int.tryParse(raw),
    minutes: minutes,
    cooldown: alerts ? cooldown : null,
  );

  void check() {
    final message = raw.isNotEmpty && int.tryParse(raw) == null
        ? 'Ingresa un número entero.'
        : change.problem(original);
    setState(() {
      error = message;
      review = message == null;
    });
  }

  Widget time(
    String label,
    int? current,
    int? previous,
    int max,
    ValueChanged<int?> select,
  ) {
    final options = {
      ?previous,
      ...original.times.where((n) => n > 0 && n <= max),
    }.toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<int>(
        decoration: InputDecoration(labelText: label),
        isExpanded: true,
        initialValue: current,
        hint: Text(options.isEmpty ? 'Sin tiempos disponibles' : 'Seleccionar'),
        items: [
          for (final n in options)
            DropdownMenuItem(value: n, child: Text('$n min')),
        ],
        onChanged: options.isEmpty
            ? null
            : (value) => setState(() => select(value)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final changed =
        enabled != initialEnabled ||
        change.value != initialValue ||
        minutes != initialMinutes ||
        cooldown != original.cooldown;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.rule?.label ?? 'Alertas de seguridad'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (review) ...[
              const Text('Este cambio afecta a toda la aplicación.'),
              const SizedBox(height: 12),
              Text(enabled ? 'Estado activo' : 'Estado inactivo'),
              Text(
                '${alerts ? "Umbral" : "Tope"} · ${change.value ?? "Sin definir"}',
              ),
              if (minutes != null) Text('Ventana de $minutes min'),
              if (alerts) Text('Pausa de $cooldown min'),
            ] else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(alerts ? 'Activar alertas' : 'Activar límite'),
                value: enabled,
                onChanged: (v) => setState(() => enabled = v),
              ),
              TextFormField(
                initialValue: raw,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: alerts
                      ? 'Rechazos para alertar'
                      : 'Tope de solicitudes',
                ),
                onChanged: (v) => setState(() => raw = v.trim()),
              ),
              time(
                'Ventana de tiempo',
                minutes,
                initialMinutes,
                1440,
                (v) => minutes = v,
              ),
              if (alerts)
                time(
                  'Pausa entre alertas',
                  cooldown,
                  original.cooldown,
                  10080,
                  (v) => cooldown = v,
                ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        if (review)
          TextButton(
            onPressed: () => setState(() => review = false),
            child: const Text('Editar'),
          ),
        FilledButton(
          onPressed: review
              ? () => Navigator.pop(context, change)
              : changed
              ? check
              : null,
          child: Text(review ? 'Confirmar cambio' : 'Revisar'),
        ),
      ],
    );
  }
}
