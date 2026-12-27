import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import 'bearer_session.dart';

class SocketEvents {
  SocketEvents(this.origin, this.session);
  final String origin;
  final BearerSession session;
  late final Stream<String> _events = _watch();

  Stream<void> menuChanges() =>
      _events.where((e) => e != 'auditoria-crud:invalidada').map((_) {});
  Stream<void> auditChanges() => _events
      .where((e) => e.isEmpty || e == 'auditoria-crud:invalidada')
      .map((_) {});
  Stream<void> securityChanges() => _events
      .where((e) => e.isEmpty || e == 'parametrizacion:invalidada')
      .map((_) {});

  Stream<String> _watch() {
    late final StreamController<String> signals;
    io.Socket? socket;
    signals = StreamController<String>.broadcast(
      onListen: () {
        final connection = io.io(origin, {
          'transports': ['websocket'],
          'path': '/socket.io',
          'forceNew': true,
          'autoConnect': false,
          'auth': {'token': session.credential},
        });
        socket = connection;
        void invalidate(String event) {
          if (signals.hasListener) signals.add(event);
        }

        for (final event in [
          'gobernanza:invalidada',
          'herencia-global:invalidada',
          'parametrizacion:invalidada',
          'corporativo:invalidado',
          'auditoria-crud:invalidada',
        ]) {
          connection.on(event, (_) => invalidate(event));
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
