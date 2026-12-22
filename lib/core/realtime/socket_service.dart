import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import '../config/api_config.dart';
import '../network/api_client.dart';
import '../utils/runtime_env_stub.dart'
    if (dart.library.io) '../utils/runtime_env_io.dart';

typedef SocketEmitHook = Future<Map<String, dynamic>?> Function(
  String event,
  Map<String, dynamic> payload,
);

/// Core Socket.IO singleton connecting to `https://api.tolii.in` with JWT auth,
/// automatic token refresh reconnection, and typed streams for Chat & Notifications.
class SocketService {
  static final SocketService _instance = SocketService._internal();
  factory SocketService() => _instance;
  static SocketService get instance => _instance;

  SocketService._internal();

  sio.Socket? _socket;
  String? _activeToken;
  bool _isConnected = false;
  bool _refreshAttemptedForError = false;
  final Set<String> _joinedRooms = <String>{};
  SocketEmitHook? _testEmitHook;
  bool _allowLiveSocketInTest = false;

  final StreamController<bool> _connectionCtrl =
      StreamController<bool>.broadcast();
  final StreamController<Map<String, dynamic>> _messageNewCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _receiptUpdatedCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _pollUpdatedCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _roomUpdatedCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _notificationNewCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _notificationUpdatedCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _notificationDeletedCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _activityUpdatedCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _typingStartCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _typingStopCtrl =
      StreamController<Map<String, dynamic>>.broadcast();

  bool get isConnected => _isConnected;
  Set<String> get joinedRooms => Set.unmodifiable(_joinedRooms);

  Stream<bool> get onConnectionChanged => _connectionCtrl.stream;
  Stream<Map<String, dynamic>> get onMessageNew => _messageNewCtrl.stream;
  Stream<Map<String, dynamic>> get onReceiptUpdated =>
      _receiptUpdatedCtrl.stream;
  Stream<Map<String, dynamic>> get onPollUpdated => _pollUpdatedCtrl.stream;
  Stream<Map<String, dynamic>> get onRoomUpdated => _roomUpdatedCtrl.stream;
  Stream<Map<String, dynamic>> get onNotificationNew =>
      _notificationNewCtrl.stream;
  Stream<Map<String, dynamic>> get onNotificationUpdated =>
      _notificationUpdatedCtrl.stream;
  Stream<Map<String, dynamic>> get onNotificationDeleted =>
      _notificationDeletedCtrl.stream;
  Stream<Map<String, dynamic>> get onActivityUpdated =>
      _activityUpdatedCtrl.stream;
  Stream<Map<String, dynamic>> get onTypingStart => _typingStartCtrl.stream;
  Stream<Map<String, dynamic>> get onTypingStop => _typingStopCtrl.stream;

  @visibleForTesting
  void configureForTest({
    SocketEmitHook? emitHook,
    bool allowLiveSocketInTest = false,
  }) {
    _testEmitHook = emitHook;
    _allowLiveSocketInTest = allowLiveSocketInTest;
  }

  @visibleForTesting
  void simulateIncomingEvent(String event, dynamic rawPayload) {
    final map = _asMap(rawPayload);
    if (map == null) return;
    _dispatchIncoming(event, map);
  }

  /// Connects using the stored JWT access token. Safe to call repeatedly.
  Future<void> connect({bool forceReconnect = false}) async {
    if (isFlutterTestEnvironment && !_allowLiveSocketInTest) {
      return;
    }

    final token = await ApiClient.instance.tokenStorage.getAccessToken();
    if (token == null || token.isEmpty) {
      disconnect(clearRooms: true);
      return;
    }

    if (!forceReconnect && _socket != null && _activeToken == token) {
      if (!_socket!.connected) {
        _socket!.connect();
      }
      return;
    }

    _teardownSocketOnly();
    _activeToken = token;
    _refreshAttemptedForError = false;

    final socket = sio.io(
      ApiConfig.normalizedBaseUrl,
      sio.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setAuth({'token': token})
          .enableReconnection()
          .setReconnectionAttempts(999)
          .setReconnectionDelay(1500)
          .disableAutoConnect()
          .enableForceNew()
          .build(),
    );

    socket.on('connect', (_) {
      _isConnected = true;
      _refreshAttemptedForError = false;
      _connectionCtrl.add(true);
      for (final roomId in _joinedRooms.toList()) {
        socket.emit('room:join', {'roomId': roomId});
      }
    });

    socket.on('disconnect', (_) {
      _isConnected = false;
      _connectionCtrl.add(false);
    });

    socket.on('connect_error', (err) async {
      _isConnected = false;
      _connectionCtrl.add(false);
      final msg = err?.toString() ?? '';
      if (msg.contains('UNAUTHORIZED') && !_refreshAttemptedForError) {
        _refreshAttemptedForError = true;
        final refreshed = await ApiClient.instance.refreshSession();
        if (refreshed) {
          unawaited(connect(forceReconnect: true));
        }
      }
    });

    const events = <String>[
      'message:new',
      'receipt:updated',
      'poll:updated',
      'room:updated',
      'notification:new',
      'notification:updated',
      'notification:deleted',
      'activity:updated',
      'typing:start',
      'typing:stop',
    ];
    for (final evt in events) {
      socket.on(evt, (raw) {
        final map = _asMap(raw);
        if (map != null) {
          _dispatchIncoming(evt, map);
        }
      });
    }

    _socket = socket;
    socket.connect();
  }

  /// Reconnects cleanly after JWT access token rotation.
  Future<void> reconnectWithFreshToken() => connect(forceReconnect: true);

  void disconnect({bool clearRooms = true}) {
    _teardownSocketOnly();
    _activeToken = null;
    if (clearRooms) {
      _joinedRooms.clear();
    }
  }

  void _teardownSocketOnly() {
    final prev = _socket;
    _socket = null;
    _isConnected = false;
    if (prev != null) {
      try {
        prev.clearListeners();
        prev.disconnect();
        prev.dispose();
      } catch (_) {}
    }
    if (!_connectionCtrl.isClosed) {
      _connectionCtrl.add(false);
    }
  }

  Future<Map<String, dynamic>?> joinRoom(String roomId) {
    final clean = roomId.trim();
    if (clean.isEmpty) return Future.value(null);
    _joinedRooms.add(clean);
    return _emitWithAck('room:join', {'roomId': clean});
  }

  Future<Map<String, dynamic>?> leaveRoom(String roomId) {
    final clean = roomId.trim();
    if (clean.isEmpty) return Future.value(null);
    _joinedRooms.remove(clean);
    return _emitWithAck('room:leave', {'roomId': clean});
  }

  Future<Map<String, dynamic>?> sendMessage({
    required String roomId,
    required Map<String, dynamic> payload,
  }) {
    return _emitWithAck('message:send', {
      'roomId': roomId,
      ...payload,
    });
  }

  Future<Map<String, dynamic>?> emitDelivered(
    String roomId, {
    List<String> messageIds = const [],
  }) {
    return _emitWithAck('message:delivered', {
      'roomId': roomId,
      if (messageIds.isNotEmpty) 'messageIds': messageIds,
    });
  }

  Future<Map<String, dynamic>?> emitRead(
    String roomId, {
    List<String> messageIds = const [],
  }) {
    return _emitWithAck('message:read', {
      'roomId': roomId,
      if (messageIds.isNotEmpty) 'messageIds': messageIds,
    });
  }

  Future<Map<String, dynamic>?> emitPollVote({
    required String messageId,
    required String optionId,
  }) {
    return _emitWithAck('poll:vote', {
      'messageId': messageId,
      'optionId': optionId,
    });
  }

  Future<void> emitTypingStart(String roomId) async {
    if (roomId.trim().isEmpty) return;
    await _emitFireAndForget('typing:start', {'roomId': roomId.trim()});
  }

  Future<void> emitTypingStop(String roomId) async {
    if (roomId.trim().isEmpty) return;
    await _emitFireAndForget('typing:stop', {'roomId': roomId.trim()});
  }

  Future<void> _emitFireAndForget(
    String event,
    Map<String, dynamic> payload,
  ) async {
    if (_testEmitHook != null) {
      await _testEmitHook!(event, payload);
      return;
    }
    final socket = _socket;
    if (socket != null && socket.connected) {
      socket.emit(event, payload);
    }
  }

  Future<Map<String, dynamic>?> _emitWithAck(
    String event,
    Map<String, dynamic> payload,
  ) async {
    if (_testEmitHook != null) {
      return _testEmitHook!(event, payload);
    }
    final socket = _socket;
    if (socket == null || !socket.connected) {
      return null;
    }
    try {
      final raw = await socket
          .emitWithAckAsync(event, payload)
          .timeout(const Duration(seconds: 6));
      return _asMap(raw);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return null;
  }

  void _dispatchIncoming(String event, Map<String, dynamic> map) {
    switch (event) {
      case 'message:new':
        _messageNewCtrl.add(map);
        break;
      case 'receipt:updated':
        _receiptUpdatedCtrl.add(map);
        break;
      case 'poll:updated':
        _pollUpdatedCtrl.add(map);
        break;
      case 'room:updated':
        _roomUpdatedCtrl.add(map);
        break;
      case 'notification:new':
        _notificationNewCtrl.add(map);
        break;
      case 'notification:updated':
        _notificationUpdatedCtrl.add(map);
        break;
      case 'notification:deleted':
        _notificationDeletedCtrl.add(map);
        break;
      case 'activity:updated':
        _activityUpdatedCtrl.add(map);
        break;
      case 'typing:start':
        _typingStartCtrl.add(map);
        break;
      case 'typing:stop':
        _typingStopCtrl.add(map);
        break;
    }
  }
}
