import '../../cart/domain/guest_billing.dart';

enum OfficeModule { thirdParties, business, invoice }

enum InvoiceQuery {
  cufe('CUFE'),
  zip('ZipKey'),
  xml('XML'),
  history('Historial por CUFE');

  const InvoiceQuery(this.label);
  final String label;
  String validate(String raw) {
    final value = raw.trim();
    if (value.isEmpty) throw const FormatException('Completa el campo.');
    if (this == xml) {
      if (!value.startsWith('<')) {
        throw const FormatException('Pega el XML de la factura.');
      }
      return value;
    }
    if (this == zip) {
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(value)) {
        throw const FormatException('ZipKey no válido.');
      }
      return value;
    }
    final clean = value.replaceAll(
      RegExp(r'[\s\u00A0\u00AD\u200B-\u200F\u2060\uFEFF]'),
      '',
    );
    if (!RegExp(r'^[a-fA-F0-9]{96}$').hasMatch(clean)) {
      throw const FormatException(
        'El CUFE debe tener 96 caracteres hexadecimales.',
      );
    }
    return clean;
  }
}

enum OfficeAction {
  create('POST', 'Crear'),
  update('PUT', 'Editar'),
  activate('PATCH', 'Activar'),
  deactivate('PATCH', 'Desactivar'),
  delete('DELETE', 'Eliminar');

  const OfficeAction(this.method, this.label);
  final String method, label;
}

class OfficeRecord {
  const OfficeRecord(
    this.id,
    this.name, {
    this.active = false,
    this.person,
    this.content = const {},
  });
  final String id, name;
  final bool active;
  final GuestBilling? person;
  final Map<String, String> content;

  static const fields = {
    'hero.badge': 'Distintivo',
    'hero.tituloLinea1': 'Título principal',
    'hero.tituloLinea2': 'Segunda línea',
    'hero.subtitulo': 'Subtítulo principal',
    'resumen.titulo': 'Título del resumen',
    'flujo.titulo': 'Título de los pasos',
    'flujo.subtitulo': 'Introducción a los pasos',
    'cta.titulo': 'Título de cierre',
    'cta.subtitulo': 'Subtítulo de cierre',
    'cta.botonPrimario.texto': 'Botón principal',
    'cta.botonPrimario.ruta': 'Ruta principal',
    'cta.botonSecundario.texto': 'Botón secundario',
    'cta.botonSecundario.ruta': 'Ruta secundaria',
    'cta.nota': 'Nota final',
  };
}

typedef OfficeResult = ({
  List<OfficeRecord> records,
  int total,
  Set<String> methods,
});
typedef InvoiceResult = List<Map<String, String>>;

abstract interface class OfficeRepository {
  Future<OfficeResult> load(
    OfficeModule module,
    String path,
    String search,
    int page,
  );
  Future<void> save(
    OfficeModule module,
    String path,
    OfficeAction action,
    OfficeRecord record,
  );
  Future<InvoiceResult> consult(String path, InvoiceQuery query, String value);
}

class OfficeAccess {
  const OfficeAccess(this.module, this.result);
  final OfficeModule module;
  final OfficeResult result;
  bool allows(OfficeAction action, OfficeRecord? row) {
    if (module == OfficeModule.invoice ||
        !result.methods.contains(action.method)) {
      return false;
    }
    if (action == OfficeAction.create) return row == null;
    if (row == null || row.id.isEmpty || !result.records.contains(row)) {
      return false;
    }
    return switch (action) {
      OfficeAction.activate => !row.active,
      OfficeAction.deactivate =>
        module == OfficeModule.thirdParties && row.active,
      OfficeAction.delete => module == OfficeModule.business && !row.active,
      _ => true,
    };
  }
}
