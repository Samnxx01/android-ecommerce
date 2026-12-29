import 'package:material_ui/material_ui.dart';

import '../domain/purchase_notes.dart';
import 'purchase_notes_view_model.dart';

class NoteDocuments extends StatefulWidget {
  const NoteDocuments({super.key, required this.model, required this.returns});
  final PurchaseNotesViewModel model;
  final bool returns;
  @override
  State<NoteDocuments> createState() => _DocumentsState();
}

class _DocumentsState extends State<NoteDocuments> {
  int page = 1;
  late Future<List<DocumentRef>> result = load();
  Future<List<DocumentRef>> load() => widget.model.repository.documents(
    widget.model.view,
    returns: widget.returns,
    page: page,
  );
  void move(int step) => setState(() {
    page += step;
    result = load();
  });
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.returns ? 'Devoluciones' : 'Órdenes de compra'),
    content: SizedBox(
      width: 440,
      height: 350,
      child: FutureBuilder<List<DocumentRef>>(
        future: result,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.hasError) {
            return TextButton(
              onPressed: () => move(0),
              child: const Text('Error de consulta. Reintentar'),
            );
          }
          final docs = s.data ?? [];
          return Column(
            children: [
              Expanded(
                child: docs.isEmpty
                    ? const Center(child: Text('Sin documentos.'))
                    : ListView(
                        children: [
                          for (final doc in docs)
                            ListTile(
                              title: Text(doc.label),
                              onTap: doc.id.isEmpty
                                  ? null
                                  : () => Navigator.pop(c, doc),
                            ),
                        ],
                      ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: page > 1 ? () => move(-1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Página $page'),
                  IconButton(
                    onPressed: docs.length == 20 ? () => move(1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
    ],
  );
}
