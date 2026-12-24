import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/recovery.dart';
import 'recovery_view_model.dart';
import 'turnstile_dialog.dart';

class RecoveryPage extends StatefulWidget {
  const RecoveryPage({super.key, this.back});
  final VoidCallback? back;
  static void open(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/recuperar-contrasena'),
        builder: (_) => const RecoveryPage(),
      ),
    );
  }

  @override
  State<RecoveryPage> createState() => _RecoveryState();
}

class _RecoveryState extends State<RecoveryPage> {
  late final vm = RecoveryViewModel(context.read<RecoveryRepository>());
  final form = GlobalKey<FormState>();
  bool reset = false;
  final email = TextEditingController(),
      link = TextEditingController(),
      password = TextEditingController(),
      confirmation = TextEditingController();
  @override
  void dispose() {
    for (final controller in [email, link, password, confirmation]) {
      controller.dispose();
    }
    vm.dispose();
    super.dispose();
  }

  void back() => widget.back != null ? widget.back!() : Navigator.pop(context);
  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await vm.submit(
      email: email.text,
      link: reset ? link.text.trim() : '',
      password: password.text,
      verify: (key) =>
          TurnstileDialog.verify(context, key, action: 'password-recovery'),
    );
    if (mounted && vm.done) {
      link.clear();
      password.clear();
      confirmation.clear();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: BackButton(onPressed: back),
      title: const Text('Recuperar contraseña'),
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: vm,
        builder: (_, child) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    Icon(
                      Icons.lock_reset,
                      size: 56,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    if (!vm.done) ...[
                      if (!reset)
                        TextFormField(
                          controller: email,
                          keyboardType: TextInputType.emailAddress,
                          enabled: !vm.busy,
                          decoration: const InputDecoration(
                            labelText: 'Correo electrónico',
                          ),
                          validator: (v) =>
                              RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                  .hasMatch(v?.trim() ?? '')
                              ? null
                              : 'Ingresa un correo válido.',
                        )
                      else ...[
                        for (final field in [
                          (link, 'Enlace recibido por correo'),
                          (password, 'Nueva contraseña'),
                          (confirmation, 'Confirmar contraseña'),
                        ])
                          TextFormField(
                            controller: field.$1,
                            enabled: !vm.busy,
                            obscureText: true,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: InputDecoration(labelText: field.$2),
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Campo obligatorio'
                                : field.$1 == confirmation && v != password.text
                                ? 'Las contraseñas no coinciden.'
                                : null,
                          ),
                      ],
                      FilledButton(
                        onPressed: vm.busy ? null : submit,
                        child: Text(
                          reset ? 'Cambiar contraseña' : 'Enviar enlace',
                        ),
                      ),
                      TextButton(
                        onPressed: vm.busy
                            ? null
                            : () => setState(() {
                                reset = !reset;
                                vm.message = null;
                                password.clear();
                                confirmation.clear();
                                link.clear();
                              }),
                        child: Text(
                          reset
                              ? 'Solicitar otro enlace'
                              : 'Ya tengo el enlace',
                        ),
                      ),
                    ],
                    if (vm.busy) const LinearProgressIndicator(),
                    if (vm.message != null)
                      Semantics(liveRegion: true, child: Text(vm.message!)),
                    if (vm.done)
                      FilledButton(
                        onPressed: back,
                        child: const Text('Volver'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
