import '../../../core/network/socket_events.dart';
import '../../governance/data/governance_repository.dart';
import '../../governance/domain/governance.dart';
import '../domain/accounting.dart';
import 'accounting_dto.dart';

const _config = '/api/inventario/config';
const _rules = '$_config/reglas-contables';
const _methods = '$_config/metodos-pago';
const _vouchers = '$_config/comprobantes-contables';
const _paths = {
  AccountingArea.rules: _rules,
  AccountingArea.vouchers: _vouchers,
  AccountingArea.payments: _methods,
  AccountingArea.gateways: '$_methods/padres',
};
const _verbs = {
  AccountingAction.create: 'POST',
  AccountingAction.edit: 'PUT',
  AccountingAction.delete: 'DELETE',
};

class AccountingRemote implements AccountingRepository {
  const AccountingRemote(this.api, {this.events = const Stream.empty()});
  final GovernanceRemote api;
  final Stream<SocketInvalidation> events;

  @override
  Stream<void> changes(AccountingArea area) => events
      .where((signal) {
        // A reconnect can cover any events missed during the disconnect.
        if (signal.event.isEmpty) return true;
        final relevant = switch (area) {
          AccountingArea.rules => const {'reglas-contables'},
          AccountingArea.payments ||
          AccountingArea.gateways => const {'metodos-pago'},
          AccountingArea.vouchers => const {
            'comprobantes-contables',
            'comprobantes',
            'movimientos',
            'secuencias',
          },
        };
        final scopes = signal.scopes;
        if (signal.event == 'parametrizacion:invalidada') {
          return scopes.isEmpty || scopes.any(relevant.contains);
        }
        if (signal.event != 'inventario:invalidado') return false;
        // Inventory writes can share the broad configuracion/catalogos scopes.
        final parts = signal.resource.split('/');
        for (final key in const [
          'reglas-contables',
          'metodos-pago',
          'comprobantes-contables',
        ]) {
          if (parts.contains(key)) return relevant.contains(key);
        }
        return scopes.isEmpty ||
            scopes.any(relevant.contains) ||
            scopes.contains('configuracion') ||
            scopes.contains('catalogos');
      })
      .map((_) {});

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on GovernanceFailure catch (e) {
      throw switch (e) {
        GovernanceFailure.unauthorized => AccountingFailure.expired,
        GovernanceFailure.denied => AccountingFailure.denied,
        GovernanceFailure.invalid => AccountingFailure.invalid,
        GovernanceFailure.conflict => AccountingFailure.conflict,
        _ => AccountingFailure.unavailable,
      };
    }
  }

  @override
  Future<AccountingList> list(
    String view,
    AccountingArea area, {
    required int page,
    required String search,
    required DateTime period,
  }) => _guard(() async {
    final vouchers = area == AccountingArea.vouchers;
    final admin =
        area == AccountingArea.rules || area == AccountingArea.payments;
    final path = _paths[area]!;
    final results = await Future.wait<dynamic>([
      api.requestPath(
        view,
        admin ? '$path/admin' : path,
        query: vouchers
            ? {
                'anio': period.year,
                'mes': period.month,
                'page': page,
                'limit': 20,
                if (search.isNotEmpty) 'q': search,
              }
            : null,
      ),
      api.methodsFor(view),
    ]);
    final raw = results.first;
    final methods = results.last as Set<String>;
    final entries = rows(raw)
        .map((row) => entryFrom(area, row))
        .where((entry) => vouchers || entry.matches(search))
        .toList();
    final total = vouchers && raw is Map
        ? int.tryParse(fieldText(raw['total']))
        : null;
    return AccountingList(entries, total ?? entries.length, {
      for (final action in AccountingAction.values)
        if ((!vouchers || action == AccountingAction.create) &&
            methods.contains(_verbs[action]))
          action,
    });
  });

  @override
  Future<AccountingOptions> options(String view, AccountingArea area) =>
      _guard(() async {
        Future<List<Row>> get(
          String path, {
          String? domain,
          String field = 'data',
        }) async {
          final result = await api.requestPath(
            view,
            path,
            query: domain == null ? null : {'dominio': domain},
          );
          return rows(
            result,
            field: field,
          ).where((r) => r['estado'] != false && r['activo'] != false).toList();
        }

        ChoiceMap choices(List<Row> source, [String key = 'codigo']) => {
          for (final r in source)
            if (fieldText(r[key]).isNotEmpty)
              fieldText(r[key]): fieldText(
                r['nombre'] ?? r['name'] ?? r['descripcion'],
              ),
        };
        switch (area) {
          case AccountingArea.rules:
            final data = await Future.wait([
              get('$_rules/tipos'),
              get('$_rules/ambitos'),
              get('$_rules/tarifas'),
              get('$_config/catalogo-codigos', domain: 'DIAN_TRIBUTOS'),
            ]);
            return AccountingOptions(
              choices: {
                'type': choices(data[0]),
                'scope': choices(data[1]),
                'dian': choices(data[3]),
              },
              scopes: {
                for (final row in data[1])
                  fieldText(row['codigo']): fieldText(row['tipoReglaCodigo']),
              },
              rates: [
                for (final r in data[2])
                  (
                    code: fieldText(r['codigo']),
                    name: fieldText(r['nombre']),
                    type: fieldText(r['tipoReglaCodigo']),
                    scope: fieldText(r['ambitoCodigo']),
                    value: fieldText(r['valor']),
                  ),
              ],
            );
          case AccountingArea.payments:
            final data = await Future.wait([
              get('$_config/catalogo-codigos', domain: 'DIAN_MEDIOS_PAGO'),
              get(
                '/api/perfil/seguridad/listar/bancos-colombia',
                field: 'bancos',
              ),
            ]);
            return AccountingOptions(
              choices: {'dian': choices(data.first)},
              banks: choices(data.last, 'sfcId'),
            );
          case AccountingArea.gateways:
            return AccountingOptions(
              choices: {'method': choices(await get('$_methods/admin'))},
            );
          case AccountingArea.vouchers:
            final data = await Future.wait([
              get('$_config/documentos-soporte'),
              get('/api/inventario/bodegas'),
              api
                  .requestPath(
                    view,
                    '/api/productos/listar',
                    query: {'estadoCatalogo': 'ACTIVO'},
                  )
                  .then((raw) => rows(raw)),
            ]);
            return AccountingOptions(
              choices: {
                'document': choices(data[0]),
                'warehouse': choices(data[1], 'nombre'),
                'sku': choices(
                  data[2]
                      .where(
                        (r) =>
                            r['estadoCatalogo'] == null ||
                            r['estadoCatalogo'] == 'ACTIVO',
                      )
                      .toList(),
                  'sku',
                ),
              },
            );
        }
      });

  @override
  Future<String> preview(String view, String document) => _guard(() async {
    final raw = await api.requestPath(
      view,
      '$_vouchers/siguiente-numero',
      query: {'codigo': document},
    );
    final data = raw is Map ? raw['data'] : null;
    final number = data is Map ? fieldText(data['siguienteFormateado']) : '';
    if (number.isEmpty) throw AccountingFailure.invalid;
    return number;
  });

  @override
  Future<void> save(String view, AccountingChange change) => _guard(() async {
    change.validate();
    final method = _verbs[change.action]!;
    if (!(await api.methodsFor(view)).contains(method)) {
      throw AccountingFailure.denied;
    }
    final suffix = change.action == AccountingAction.create
        ? ''
        : '/${Uri.encodeComponent(change.entry!.id)}';
    await api.requestPath(
      view,
      '${_paths[change.area]}$suffix',
      method: method,
      body: change.action == AccountingAction.delete
          ? null
          : payloadFor(change),
    );
  });
}
