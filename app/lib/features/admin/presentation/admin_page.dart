import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/admin.dart';
import 'admin_view_model.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({
    super.key,
    required this.title,
    required this.module,
    required this.back,
    required this.expire,
    this.web,
  });
  final String title;
  final AdminModule module;
  final VoidCallback back, expire;
  final VoidCallback? web;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) =>
        AdminViewModel(c.read<AdminRepository>(), module, expire)..load(),
    child: Consumer<AdminViewModel>(
      builder: (context, vm, _) {
        final items = vm.visible;
        final profile = module == AdminModule.profile;
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: back),
            title: Text(title),
            actions: [
              if (web != null && vm.failure == null)
                IconButton(
                  tooltip: 'Ver versión web',
                  onPressed: web,
                  icon: const Icon(Icons.language),
                ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: vm.load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: SafeArea(
            child: vm.failure != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        vm.failure == AdminFailure.denied
                            ? 'Tu cuenta no tiene permiso para consultar esta información.'
                            : 'No se pudo completar la consulta. Pulsa Actualizar para reintentar.',
                      ),
                    ),
                  )
                : items == null
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      if (!profile)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: TextField(
                            onChanged: vm.search,
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              labelText: module == AdminModule.dashboard
                                  ? 'Buscar por nombre, correo o estado'
                                  : 'Buscar por nombre, SKU o categoría',
                            ),
                          ),
                        ),
                      Expanded(
                        child: items.isEmpty
                            ? const Center(child: Text('Sin resultados'))
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  0,
                                  12,
                                  20,
                                ),
                                itemCount: items.length,
                                itemBuilder: (_, index) {
                                  final entry = items[index];
                                  final details = [
                                    for (final field in entry.values.entries)
                                      ListTile(
                                        title: Text(field.key),
                                        subtitle: SelectableText(field.value),
                                      ),
                                  ];
                                  return Card(
                                    child: profile
                                        ? Column(
                                            children: [
                                              ListTile(
                                                leading: const Icon(
                                                  Icons.account_circle_outlined,
                                                ),
                                                title: Text(entry.title),
                                              ),
                                              ...details,
                                            ],
                                          )
                                        : ExpansionTile(
                                            key: ObjectKey(entry),
                                            title: Text(entry.title),
                                            subtitle: Text(
                                              [
                                                ?entry.values['Correo'],
                                                ?entry.values['SKU'],
                                                ?entry.values['Estado'],
                                              ].join(' · '),
                                            ),
                                            children: details,
                                          ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
          ),
        );
      },
    ),
  );
}
