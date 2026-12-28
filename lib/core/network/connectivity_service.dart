import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

class ConnectivityService {
  ConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity() {
    _init();
  }

  final Connectivity _connectivity;
  final _controller = StreamController<bool>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _isOnline = true;
  bool _isWifi = false;

  bool get isOnline => _isOnline;
  bool get isWifi => _isWifi;
  Stream<bool> get onlineStream => _controller.stream;

  Future<void> _init() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _apply(results, emitIfUnchanged: true);
    } catch (_) {}
    _subscription = _connectivity.onConnectivityChanged.listen(
      (results) => _apply(results),
    );
  }

  Future<bool> checkNow() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _apply(results);
      return _isOnline;
    } catch (_) {
      return _isOnline;
    }
  }

  void _apply(List<ConnectivityResult> results, {bool emitIfUnchanged = false}) {
    final online = results.any((r) => r != ConnectivityResult.none);
    final wifi = results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet);
    _isWifi = wifi;
    if (online != _isOnline || emitIfUnchanged) {
      _isOnline = online;
      _controller.add(online);
    }
  }

  void dispose() {
    _subscription?.cancel();
    _controller.close();
  }
}
