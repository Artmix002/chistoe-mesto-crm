import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Revision notifications are hints. Periodic HTTPS refresh remains authoritative.
class CrmSyncEvents {
  CrmSyncEvents({required this.onChanged});
  final void Function() onChanged;
  WebSocket? _socket;
  Timer? _retry;
  Timer? _watchdog;
  Uri? _endpoint;
  String? _token;
  int _generation = 0;
  int _failures = 0;

  void start(Uri endpoint, String token) {
    if (_endpoint == endpoint && _token == token) return;
    stop();
    if (endpoint.scheme != 'https' || token.isEmpty) return;
    _endpoint = endpoint;
    _token = token;
    unawaited(_connect(_generation));
  }

  Future<void> _connect(int generation) async {
    final endpoint = _endpoint;
    if (endpoint == null || generation != _generation) return;
    final uri = endpoint.replace(
      scheme: 'wss',
      path: '/sync-events',
      query: null,
    );
    try {
      final socket = await WebSocket.connect(
        uri.toString(),
      ).timeout(const Duration(seconds: 10));
      if (generation != _generation) {
        await socket.close();
        return;
      }
      _socket = socket;
      socket.add(jsonEncode({'sessionToken': _token}));
      void armWatchdog() {
        _watchdog?.cancel();
        _watchdog = Timer(const Duration(seconds: 8), () {
          if (generation == _generation) {
            _socket?.close();
            _scheduleRetry(generation);
          }
        });
      }

      armWatchdog();
      socket.listen(
        (message) {
          if (generation != _generation) return;
          armWatchdog();
          try {
            final data = jsonDecode(message as String);
            if (data is Map && data['type'] == 'ready') {
              _failures = 0;
              onChanged();
            } else if (data is Map && data['type'] == 'changed') {
              onChanged();
            }
          } catch (_) {
            // Ignore malformed notifications and retain periodic refresh.
          }
        },
        onError: (Object _) => _scheduleRetry(generation),
        onDone: () => _scheduleRetry(generation),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleRetry(generation);
    }
  }

  void _scheduleRetry(int generation) {
    if (generation != _generation || _retry != null) return;
    _watchdog?.cancel();
    _socket?.close();
    _socket = null;
    final seconds = min(30, 1 << min(_failures++, 5));
    _retry = Timer(Duration(seconds: seconds), () {
      _retry = null;
      unawaited(_connect(generation));
    });
  }

  void stop() {
    _generation++;
    _retry?.cancel();
    _retry = null;
    _watchdog?.cancel();
    _socket?.close();
    _socket = null;
    _endpoint = null;
    _token = null;
    _failures = 0;
  }
}
