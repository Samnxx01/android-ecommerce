import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/guest_billing.dart';
import 'guest_billing_view_model.dart';

class DatosFacturacionInvitadoModal extends StatefulWidget {
  const DatosFacturacionInvitadoModal({super.key, required this.model});
  final GuestBillingViewModel model;

  static Future<GuestBilling?> show(
    BuildContext context,
    GuestBillingViewModel model,
  ) {
    model.load();
    return showModalBottomSheet<GuestBilling>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 600),
      routeSettings: RouteSettings(
        name: model.administrative
            ? '/terceros/formulario'
            : '/checkout/facturacion',
      ),
      builder: (_) => DatosFacturacionInvitadoModal(model: model),
    );
  }

  @override
  State<DatosFacturacionInvitadoModal> createState() => _BillingFormState();
}

class _BillingFormState extends State<DatosFacturacionInvitadoModal> {
  final form = GlobalKey<FormState>();
  final code = TextEditingController();
  GuestBillingViewModel get vm => widget.model;
  bool closing = false;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  void close([GuestBilling? data]) {
    if (closing) return;
    closing = true;
    Navigator.of(context).pop(data);
  }

  void submit() {
    if (closing || !vm.ready || !form.currentState!.validate()) return;
    final data = vm.confirm();
    if (data != null) close(data);
  }

  Widget field(
    String key,
    String label,
    String value,
    ValueChanged<String> change, {
    TextInputType? keyboard,
    bool readOnly = false,
    String? Function(String)? validate,
    List<TextInputFormatter>? formatters,
  }) => TextFormField(
    key: ValueKey(key),
    initialValue: value,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    decoration: InputDecoration(labelText: label),
    keyboardType: keyboard,
    textInputAction: TextInputAction.next,
    readOnly: readOnly,
    inputFormatters: formatters,
    onChanged: change,
    validator: (value) {
      final text = value?.trim() ?? '';
      if (text.isEmpty) return 'Campo obligatorio';
      return validate?.call(text);
    },
  );

  Widget dropdown<T extends Object>(
    String label,
    T? value,
    List<T> items,
    String Function(T) name,
    ValueChanged<T>? change,
  ) => DropdownButtonFormField<T>(
    key: ValueKey((label, value)),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final item in items)
        DropdownMenuItem(
          value: item,
          child: Text(name(item), overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: change == null || items.isEmpty
        ? null
        : (item) {
            if (item != null) change(item);
          },
    validator: (item) => item == null ? 'Selecciona una opción' : null,
  );

  List<Widget> identity() {
    final type = vm.document!;
    final types = vm.catalog!.documents;
    return [
      if (vm.allowAlternate)
        Wrap(
          spacing: 8,
          children: [
            for (final other in [false, true])
              ChoiceChip(
                label: Text(
                  other ? 'Facturar a otra persona' : 'Usar mis datos',
                ),
                selected: other == vm.alternate,
                onSelected: (_) {
                  code.clear();
                  vm.switchRecipient(other);
                },
              ),
          ],
        ),
      Wrap(
        spacing: 8,
        children: [
          for (final company in [false, true])
            if (types.any((d) => d.company == company))
              ChoiceChip(
                label: Text(company ? 'Empresa' : 'Persona natural'),
                selected: company == vm.company,
                onSelected: vm.locked
                    ? null
                    : (_) {
                        if (company == vm.company) return;
                        code.clear();
                        vm.selectDocument(
                          types.firstWhere((d) => d.company == company),
                        );
                      },
              ),
        ],
      ),
      dropdown<BillingDocument>(
        'Tipo de documento',
        type,
        vm.types,
        (d) => d.name,
        vm.locked
            ? null
            : (next) {
                code.clear();
                vm.selectDocument(next);
              },
      ),
      KeyedSubtree(
        key: ValueKey((type.code, vm.alternate, vm.locked)),
        child: field(
          'numeroDocumento',
          'Número de documento',
          vm.number,
          (value) {
            code.clear();
            vm.changeNumber(value);
          },
          readOnly: vm.locked,
          keyboard: type.numeric ? TextInputType.number : TextInputType.text,
          validate: type.validate,
          formatters: [
            type.numeric
                ? FilteringTextInputFormatter.digitsOnly
                : FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
            LengthLimitingTextInputFormatter(type.max),
          ],
        ),
      ),
      if (type.description.isNotEmpty && !vm.locked) Text(type.description),
      if (vm.status == DocumentStatus.checking || vm.sending)
        const LinearProgressIndicator(),
      if (vm.status == DocumentStatus.failed)
        OutlinedButton(
          onPressed: vm.lookup,
          child: const Text('Reintentar consulta'),
        ),
      if (vm.status == DocumentStatus.challenge ||
          vm.status == DocumentStatus.sent)
        verification(),
      if (vm.status == DocumentStatus.verified)
        Text(
          vm.locked
              ? 'Los datos de identidad vienen de tu perfil. Puedes actualizar la dirección y la ciudad.'
              : 'Identidad verificada. Revisa tus datos de facturación.',
        ),
    ];
  }

  Widget verification() {
    final sent = vm.status == DocumentStatus.sent;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${sent ? "Enviamos un código a" : "Verifica este documento con un código que enviaremos a"} ${vm.maskedEmail.isEmpty ? "tu correo registrado" : vm.maskedEmail}.',
            ),
            if (sent) ...[
              const SizedBox(height: 12),
              TextField(
                controller: code,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: const InputDecoration(
                  labelText: 'Código de verificación',
                ),
              ),
              ValueListenableBuilder(
                valueListenable: code,
                builder: (_, value, _) => FilledButton(
                  onPressed: vm.sending || value.text.length != 6
                      ? null
                      : () async {
                          await vm.challenge(code: value.text);
                          if (mounted && vm.ready) code.clear();
                        },
                  child: const Text('Validar'),
                ),
              ),
            ],
            TextButton(
              onPressed: vm.sending
                  ? null
                  : () {
                      code.clear();
                      vm.challenge();
                    },
              child: Text(sent ? 'Reenviar' : 'Enviar código'),
            ),
          ],
        ),
      ),
    );
  }

  Widget details() => Column(
    key: ValueKey(vm.formVersion),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: [
      if (vm.company)
        field(
          'dv',
          'Dígito de verificación',
          vm.checkDigit,
          (v) => vm.checkDigit = v,
          readOnly: vm.locked,
          keyboard: TextInputType.number,
          formatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(1),
          ],
          validate: (v) =>
              RegExp(r'^\d$').hasMatch(v) ? null : 'Escribe un dígito',
        ),
      field(
        vm.company ? 'razonSocial' : 'nombreCompleto',
        vm.company ? 'Razón social' : 'Nombre completo',
        vm.name,
        (v) => vm.name = v,
        readOnly: vm.locked,
      ),
      field(
        'email',
        'Correo electrónico',
        vm.email,
        (v) => vm.email = v,
        readOnly: vm.locked,
        keyboard: TextInputType.emailAddress,
        validate: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)
            ? null
            : 'Revisa el correo',
      ),
      field(
        'telefono',
        'Teléfono',
        vm.phone,
        (v) => vm.phone = v,
        readOnly: vm.locked,
        keyboard: TextInputType.phone,
        validate: (v) =>
            RegExp(r'^\d{10}$').hasMatch(v) ? null : 'Escribe los 10 dígitos',
      ),
      field(
        'direccion',
        'Dirección de facturación',
        vm.address,
        (v) => vm.address = v,
      ),
      dropdown<BillingDepartment>(
        'Departamento',
        vm.department,
        vm.catalog!.departments,
        (d) => d.location.name,
        vm.selectDepartment,
      ),
      KeyedSubtree(
        key: ValueKey(vm.department?.location.id),
        child: dropdown<Location>(
          'Ciudad',
          vm.city,
          vm.department?.cities ?? [],
          (c) => c.name,
          (c) => vm.city = c,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: vm,
        builder: (context, _) {
          final theme = Theme.of(context);
          return Form(
            key: form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          vm.administrative
                              ? 'Datos del tercero'
                              : 'Datos para facturación',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        onPressed: () => close(),
                        tooltip: 'Cerrar',
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  if (!vm.administrative)
                    const Text(
                      'Completa los datos que se incluirán en la factura de tu compra.',
                    ),
                  if (vm.loading) const LinearProgressIndicator(),
                  if (vm.catalog != null) ...identity(),
                  if (vm.error != null)
                    Text(
                      vm.error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  if (vm.catalog == null && !vm.loading)
                    OutlinedButton(
                      onPressed: vm.load,
                      child: const Text('Reintentar'),
                    ),
                  if (vm.ready) details(),
                  FilledButton(
                    onPressed: vm.ready ? submit : null,
                    child: Text(
                      vm.administrative ? 'Revisar datos' : 'Continuar al pago',
                    ),
                  ),
                  TextButton(
                    onPressed: () => close(),
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
