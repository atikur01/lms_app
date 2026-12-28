import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/app_config.dart';
import '../storage/secure_token_storage.dart';
import 'token_refresh_manager.dart';

enum WsConnectionState { disconnected, connecting, authenticated }

class WsEvent {
  const WsEvent({
    required this.type,
    this.data,
    this.requestId,
  });

  final String type;
  final Map<String, dynamic>? data;
  final String? requestId;

  factory WsEvent.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    return WsEvent(
      type: (json['type'] ?? '').toString(),
      data: rawData is Map ? Map<String, dynamic>.from(rawData) : null,
      requestId: json['requestId']?.toString(),
    );
  }
}

class WsClient {
  WsClient({
    required this._tokenStorage,
    required this._refreshManager,
  });

  final SecureTokenStorage _tokenStorage;
  final TokenRefreshManager _refreshManager;
  final _uuid = const Uuid();

  final _eventController = StreamController<WsEvent>.broadcast();
  final _stateController = StreamController<WsConnectionState>.broadcast();
  final Set<String> _subscribedCourses = {};

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  WsConnectionState _state = WsConnectionState.disconnected;
  bool _manualDisconnect = false;
  int _reconnectAttempts = 0;

  WsConnectionState get state => _state;
  Stream<WsEvent> get events => _eventController.stream;
  Stream<WsConnectionState> get stateStream => _stateController.stream;

  Future<void> connect() async {
    _manualDisconnect = false;
    _reconnectTimer?.cancel();
    if (_state == WsConnectionState.connecting ||
        _state == WsConnectionState.authenticated) {
      return;
    }

    var tokens = await _tokenStorage.read();
    if (tokens == null) return;
    if (tokens.isExpiringSoon) {
      tokens = await _refreshManager.refreshOnce() ?? tokens;
    }

    _setState(WsConnectionState.connecting);

    try {
      final channel = IOWebSocketChannel.connect(
        Uri.parse(AppConfig.wsUrl),
        headers: {'Authorization': 'Bearer ${tokens.accessToken}'},
        pingInterval: const Duration(seconds: 30),
      );
      _channel = channel;

      _subscription?.cancel();
      _subscription = channel.stream.listen(
        _onMessage,
        onError: (_) => _scheduleReconnect(),
        onDone: _onDone,
        cancelOnError: false,
      );

      _sendRaw({
        'type': 'auth',
        'data': {'token': tokens.accessToken},
        'requestId': _uuid.v4(),
      });
    } catch (_) {
      _setState(WsConnectionState.disconnected);
      _scheduleReconnect();
    }
  }

  void disconnect() {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _subscription?.cancel();
    _subscription = null;
    _channel?.sink.close();
    _channel = null;
    _subscribedCourses.clear();
    _setState(WsConnectionState.disconnected);
  }

  void reauthenticate(String accessToken) {
    if (_channel == null) return;
    _sendRaw({
      'type': 'auth',
      'data': {'token': accessToken},
      'requestId': _uuid.v4(),
    });
  }

  void subscribeCourse(String courseId) {
    _subscribedCourses.add(courseId);
    if (_state == WsConnectionState.authenticated) {
      _sendRaw({
        'type': 'course.subscribe',
        'data': {'courseId': courseId},
      });
    }
  }

  void unsubscribeCourse(String courseId) {
    _subscribedCourses.remove(courseId);
    if (_state == WsConnectionState.authenticated) {
      _sendRaw({
        'type': 'course.unsubscribe',
        'data': {'courseId': courseId},
      });
    }
  }

  String sendMessage({
    required String courseId,
    required String body,
    required String clientId,
  }) {
    final requestId = _uuid.v4();
    _sendRaw({
      'type': 'message.send',
      'data': {
        'courseId': courseId,
        'body': body,
        'clientId': clientId,
      },
      'requestId': requestId,
    });
    return requestId;
  }

  void sendTyping(String courseId) {
    if (_state != WsConnectionState.authenticated) return;
    _sendRaw({
      'type': 'typing',
      'data': {'courseId': courseId},
    });
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final event = WsEvent.fromJson(decoded);
      if (event.type == 'auth.ok') {
        _reconnectAttempts = 0;
        _setState(WsConnectionState.authenticated);
        _startHeartbeat();
        for (final courseId in _subscribedCourses) {
          _sendRaw({
            'type': 'course.subscribe',
            'data': {'courseId': courseId},
          });
        }
      }
      _eventController.add(event);
    } catch (_) {}
  }

  Future<void> _onDone() async {
    final closeCode = _channel?.closeCode;
    _pingTimer?.cancel();
    _channel = null;
    _setState(WsConnectionState.disconnected);

    if (_manualDisconnect) return;

    if (closeCode == 4403) {
      await _tokenStorage.clear();
      _refreshManager.notifyForceLogout();
      return;
    }

    if (closeCode == 4401) {
      final refreshed = await _refreshManager.refreshOnce();
      if (refreshed != null) {
        await connect();
      }
      return;
    }

    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_manualDisconnect) return;
    _pingTimer?.cancel();
    _channel = null;
    _setState(WsConnectionState.disconnected);
    _reconnectTimer?.cancel();
    final exponent = min(_reconnectAttempts, 5);
    final delaySec = min(30, 1 << exponent);
    _reconnectAttempts++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (!_manualDisconnect) {
        connect();
      }
    });
  }

  void _startHeartbeat() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (_state == WsConnectionState.authenticated) {
        _sendRaw({'type': 'ping'});
      }
    });
  }

  void _sendRaw(Map<String, dynamic> frame) {
    final channel = _channel;
    if (channel == null) return;
    try {
      channel.sink.add(jsonEncode(frame));
    } catch (_) {}
  }

  void _setState(WsConnectionState next) {
    if (_state == next) return;
    _state = next;
    _stateController.add(next);
  }

  void dispose() {
    disconnect();
    _eventController.close();
    _stateController.close();
  }
}
