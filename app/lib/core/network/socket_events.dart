import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import 'bearer_session.dart';

class SocketEvents {
  SocketEvents(this.origin, this.session);
  final String origin;
  final BearerSession session;
  Stream<void> menuChanges() {
    late final StreamController<void> signals;
    io.Socket? socket;
    signals = StreamController<void>(
      onListen: () {
        final connection = io.io(origin, {
          'transports': ['websocket'],
          'path': '/socket.io',
          'forceNew': true,
          'autoConnect': false,
          'auth': {'token': session.credential},
        });
        socket = connection;
        void invalidate(dynamic _) {
          if (signals.hasListener) signals.add(null);
        }

        for (final event in [
          'gobernanza:invalidada',
          'herencia-global:invalidada',
          'parametrizacion:invalidada',
          'corporativo:invalidado',
        ]) {
          connection.on(event, invalidate);
        }
        // The initial subscription already triggers the menu request.
        var connectedBefore = false;
        connection.onConnect((_) {
          if (connectedBefore) invalidate(null);
          connectedBefore = true;
        });
        connection.onDisconnect((reason) {
          if (reason == 'io server disconnect') invalidate(null);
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
