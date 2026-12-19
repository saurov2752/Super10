// Mirrors locally-scored deliveries to the backend over WebSocket, so the overlay
// and public scorecard update live. Best-effort: queues while offline and flushes on
// reconnect, in order. The app's own Dart engine stays authoritative for display, so
// a dropped connection never blocks scoring.
import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../engine/models.dart';
import 'backend_config.dart';
import 'engine_json.dart';

enum LiveStatus { connecting, live, offline }

class LiveSync {
  final String matchId;
  final String auth;
  WebSocketChannel? _ch;
  final List<Map<String, dynamic>> _queue = [];
  bool _disposed = false;
  Timer? _retry;
  final void Function(LiveStatus)? onStatus;

  LiveSync({required this.matchId, required this.auth, this.onStatus});

  void connect() {
    if (_disposed) return;
    _setStatus(LiveStatus.connecting);
    final url =
        '${BackendConfig.wsBase}/ws?role=scorer&matchId=$matchId&auth=$auth';
    try {
      final ch = WebSocketChannel.connect(Uri.parse(url));
      _ch = ch;
      ch.stream.listen(
        (_) {}, // server broadcasts state; app is authoritative, so ignore
        onDone: _reconnectSoon,
        onError: (_) => _reconnectSoon(),
        cancelOnError: true,
      );
      _setStatus(LiveStatus.live);
      _flush();
    } catch (_) {
      _reconnectSoon();
    }
  }

  void sendBall(Delivery d) => _send({'type': 'ball', 'delivery': deliveryToJson(d)});
  void sendUndo() => _send({'type': 'undo'});

  void _send(Map<String, dynamic> msg) {
    _queue.add(msg);
    _flush();
  }

  void _flush() {
    final ch = _ch;
    if (ch == null) return;
    while (_queue.isNotEmpty) {
      try {
        ch.sink.add(jsonEncode(_queue.first));
        _queue.removeAt(0);
      } catch (_) {
        break; // keep the rest queued; reconnect will retry
      }
    }
  }

  void _reconnectSoon() {
    if (_disposed) return;
    _ch = null;
    _setStatus(LiveStatus.offline);
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 2), connect);
  }

  void _setStatus(LiveStatus s) => onStatus?.call(s);

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    try {
      _ch?.sink.close();
    } catch (_) {}
  }
}
