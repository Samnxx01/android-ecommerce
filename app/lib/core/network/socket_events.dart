import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import 'bearer_session.dart';

class SocketInvalidation {
  const SocketInvalidation(
    this.event, {
    this.scopes = const {},
    this.resource = '',
  });

  factory SocketInvalidation.fromPayload(String event, dynamic payload) {
    final raw = payload is Map ? payload['scopes'] : null;
    final path = payload is Map ? payload['resource'] : null;
    return SocketInvalidation(
      event,
      scopes: raw is List ? raw.whereType<String>().toSet() : const {},
      resource: path is String ? path : '',
    );
  }

  final String event, resource;
  final Set<String> scopes;
}

class SocketEvents {
  SocketEvents(this.origin, this.session);
  final String origin;
  final BearerSession session;
  late final Stream<SocketInvalidation> _events = _watch();

  static const _networkEvents={
    'comisiones:invalidado','niveles-referido:invalidado','membresia:invalidada','pagos-membresia:invalidado'
  };

  Stream<SocketInvalidation> networkChanges()=>_events.where((e)=>e.event.isEmpty||_networkEvents.contains(e.event)||e.event=='inventario:invalidado');
  Stream<void> menuChanges() => _events
      .where(
        (e) =>
            !_networkEvents.contains(e.event) &&
            e.event != 'auditoria-crud:invalidada' &&
            e.event != 'inventario:invalidado',
      )
      .map((_) {});
  Stream<void> auditChanges() => _events
      .where((e) => e.event.isEmpty || e.event == 'auditoria-crud:invalidada')
      .map((_) {});
  Stream<void> securityChanges() => _events
      .where((e) => e.event.isEmpty || e.event == 'parametrizacion:invalidada')
      .map((_) {});
  Stream<SocketInvalidation> inventoryChanges() => _events.where(
    (e) =>
        e.event.isEmpty ||
        e.event == 'inventario:invalidado' ||
        e.event == 'parametrizacion:invalidada',
  );

  Stream<SocketInvalidation> _watch() {
    late final StreamController<SocketInvalidation> signals;
    io.Socket? socket;
    signals = StreamController<SocketInvalidation>.broadcast(
      onListen: () {
        final connection = io.io(origin, {
          'transports': ['websocket'],
          'path': '/socket.io',
          'forceNew': true,
          'autoConnect': false,
          'auth': {'token': session.credential},
        });
        socket = connection;
        void invalidate(String event, [dynamic payload]) {
          if (signals.hasListener && identical(socket, connection)) {
            signals.add(SocketInvalidation.fromPayload(event, payload));
          }
        }

        for (final event in [
          ..._networkEvents,
          'inventario:invalidado',
          'gobernanza:invalidada',
          'herencia-global:invalidada',
          'parametrizacion:invalidada',
          'corporativo:invalidado',
          'auditoria-crud:invalidada',
        ]) {
          connection.on(event, (payload) => invalidate(event, payload));
        }
        // The initial subscription already triggers the menu request.
        var connectedBefore = false;
        connection.onConnect((_) {
          if (connectedBefore) invalidate('');
          connectedBefore = true;
        });
        connection.onDisconnect((reason) {
          if (reason == 'io server disconnect') invalidate('');
        });
        connection.connect();
      },
      onCancel: () {
        socket?.dispose();
        socket = null;
      },
    );
    return signals.stream;
  }
}
