import 'package:material_ui/material_ui.dart';

import '../domain/routes.dart';

class RouteEditor extends StatefulWidget {
  const RouteEditor({
    super.key,
    required this.catalog,
    required this.row,
    required this.form,
  });
  final RouteCatalog catalog;
  final RouteEntry? row;
  final RouteForm form;
  @override
  State<RouteEditor> createState() => _EditorState();
}

class _EditorState extends State<RouteEditor> {
  RouteEntry get source => widget.form.entry;
  late final fields = {...source.values};
  late final grants = {
    for (final k in ['accessType', 'acciones', 'allowedRoles'])
      k: <String>{...?source.grants[k]},
  };
  String? error;
  bool get create => widget.row == null;
  Widget input(String key, String title) => TextFormField(
    initialValue: fields[key] ?? '',
    decoration: InputDecoration(labelText: title),
    keyboardType: key == 'order' ? TextInputType.number : TextInputType.text,
    onChanged: (s) => fields[key] = s.trim(),
  );

  Widget choose(String key, String title, Map<String, String> entries) {
    final current = fields[key] ?? '';
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: current,
      decoration: InputDecoration(labelText: title),
      items: [
        for (final e in {
          '': key == 'padreId' ? 'Sin padre' : 'Selecciona el tipo',
          if (current.isNotEmpty) current: current,
          ...entries,
        }.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => fields[key] = v ?? '',
    );
  }

  Widget toggle(String key, String label) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: fields[key] == 'true',
    onChanged: (v) => setState(() {
      fields[key] = v.toString();
      if (v && key == 'mostrarEnSidebar') {
        fields['mostrarEnNavbarPublico'] = 'false';
      }
      if (v && key == 'mostrarEnNavbarPublico') {
        fields['mostrarEnSidebar'] = 'false';
      }
    }),
  );
  Widget permissions(String key, String title) {
    final choices = widget.form.options[key];
    final values = grants[key]!;
    if (choices == null || choices.isEmpty) {
      return Text(
        '$title · Sin catálogo disponible. Se conservan las asignaciones.',
      );
    }
    return ExpansionTile(
      title: Text('$title (${values.length})'),
      tilePadding: EdgeInsets.zero,
      children: [
        for (final e in {for (final id in values) id: id, ...choices}.entries)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: values.contains(e.key),
            title: Text(e.value),
            onChanged: !choices.containsKey(e.key)
                ? null
                : (checked) => setState(() {
                    if (checked == true) {
                      values.add(e.key);
                    } else {
                      values.remove(e.key);
                    }
                  }),
          ),
      ],
    );
  }

  void save() {
    final change = RouteChange(
      create ? RouteCommand.create : RouteCommand.edit,
      widget.row,
      fields: {
        for (final e in fields.entries)
          if (e.key != 'tipoNodo' && (create || e.value != source.field(e.key)))
            e.key: e.value,
      },
      grants: {
        for (final e in grants.entries)
          if (create || !same(e.value, source.grants[e.key] ?? {}))
            e.key: e.value,
      },
    );
    try {
      change.validate(widget.catalog);
      Navigator.pop(context, change);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  bool same(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);
  @override
  Widget build(BuildContext context) {
    final catalog = widget.catalog;
    final parents = {
      for (final r in catalog.rows)
        if (catalog.parentAllowed(widget.row, r))
          r.id: '${r.field("name")} · ${r.field("path")}',
    };
    final parent = catalog.resolve(source.field('padreId'));
    if (parent != null && parents.containsKey(parent.id)) {
      parents[source.field('padreId')] = parents[parent.id]!;
    }
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              create ? 'Nueva ruta' : 'Editar ruta',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            input('name', 'Nombre'),
            input('path', 'Ruta interna'),
            input('component', 'Componente'),
            input('layout', 'Diseño (layout)'),
            input('order', 'Orden'),
            input('icon', 'Icono'),
            choose(
              'tipoNodoId',
              'Tipo de nodo',
              widget.form.options['tipoNodoId'] ?? {},
            ),
            choose('padreId', 'Nodo padre', parents),
            if (create) toggle('isActive', 'Activa al crear'),
            toggle('mostrarEnSidebar', 'Menú lateral'),
            toggle('mostrarEnNavbarPublico', 'Barra pública'),
            toggle('mostrarEnMenuUsuario', 'Menú de usuario'),
            permissions('accessType', 'Tipos de acceso'),
            permissions('acciones', 'Acciones'),
            permissions('allowedRoles', 'Roles permitidos'),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(onPressed: save, child: const Text('Revisar cambios')),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }
}
