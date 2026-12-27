import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/presentation/turnstile_dialog.dart';
import '../domain/cart.dart';
import '../domain/checkout.dart';
import 'cart_view_model.dart';
import '../domain/guest_billing.dart';
import 'datos_facturacion_invitado_modal.dart';
import 'guest_billing_view_model.dart';
import 'wompi_page.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key, required this.cart, required this.back});

  final Cart cart;
  final ValueChanged<bool> back;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  late final repository = context.read<CheckoutRepository>();
  late final GuestBillingViewModel billingModel;
  GuestBilling? billing;
  bool editing = false;

  @override
  void initState() {
    super.initState();
    billingModel = GuestBillingViewModel(repository.billing);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) editBilling();
    });
  }

  Future<void> editBilling() async {
    if (editing || submitted || busy) return;
    editing = true;
    try {
      final value = await DatosFacturacionInvitadoModal.show(
        context,
        billingModel,
      );
      if (mounted && value != null) {
        setState(() {
          billing = value;
          error = null;
        });
      }
    } finally {
      editing = false;
    }
  }

  @override
  void dispose() {
    billingModel.dispose();
    super.dispose();
  }

  bool busy = false;
  bool submitted = false;
  String? error, reference, result;

  Future<void> pay() async {
    final details = billing;
    if (editing || busy || submitted || details == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      error = null;
      busy = true;
    });
    try {
      final key = await repository.siteKey();
      if (!mounted) return;
      final token = key == null
          ? null
          : await TurnstileDialog.verify(
              context,
              key,
              action: 'checkout-payment',
            );
      if (!mounted || (key != null && (token == null || token.isEmpty))) return;
      submitted = true;
      final payment = await repository.start(widget.cart, details, token);
      if (!mounted) return;
      reference = payment.reference;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          settings: const RouteSettings(name: '/wompi'),
          builder: (_) => WompiPage(url: payment.url),
        ),
      );
      if (mounted) await checkStatus();
    } on CheckoutFailure catch (e) {
      error = e.message;
    } catch (e) {
      if (mounted && e == CartFailure.expired) {
        context.read<CartViewModel>().validateSession();
      }
      error = submitted
          ? 'No se pudo confirmar el pedido. Revisa el carrito antes de volver a pagar.'
          : 'No se pudo iniciar la verificación. Inténtalo de nuevo.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> checkStatus() async {
    setState(() => busy = true);
    try {
      result = await repository.status(widget.cart.id, reference!);
    } catch (e) {
      if (mounted && e == CartFailure.expired) {
        context.read<CartViewModel>().validateSession();
      }
      result = 'No pudimos consultar el estado. Verifica el pago antes de volver a pagar.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void close() {
    if (!busy) widget.back(submitted);
  }

  @override
  Widget build(BuildContext context) {
    final cart = widget.cart;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) close();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Finalizar compra'),
          leading: BackButton(onPressed: close),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Total · ${cart.total ?? "Por confirmar"} ${cart.currency}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                if (!submitted) ...[
                  if (billing case final details?)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Datos de facturación',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(details.name),
                            Text(details.email),
                            Text(details.address),
                            Text(
                              '${details.city.name}, ${details.department.name}',
                            ),
                          ],
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : editBilling,
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: Text(
                      billing == null
                          ? 'Completar facturación'
                          : 'Editar facturación',
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (result != null)
                  Text(result!, style: Theme.of(context).textTheme.titleMedium),
                if (busy)
                  const LinearProgressIndicator()
                else if (!submitted)
                  FilledButton(
                    onPressed: billing == null || cart.total == null
                        ? null
                        : pay,
                    child: const Text('Pagar con Wompi'),
                  )
                else ...[
                  if (reference != null)
                    OutlinedButton(
                      onPressed: checkStatus,
                      child: const Text('Consultar estado del pago'),
                    ),
                  TextButton(
                    onPressed: close,
                    child: const Text('Volver al carrito'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
