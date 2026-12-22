import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/constants.dart';
import '../core/storage/secure_store.dart';

enum SignalingConnectionState {
  disconnected,
  wakingUp,
  connected,
}

class SignalingService {
  SignalingService({SecureStore? store}) : _store = store ?? SecureStore();

  final SecureStore _store;
  io.Socket? _socket;
  SignalingConnectionState _state = SignalingConnectionState.disconnected;

  final List<Map<String, dynamic>> _pendingMessages = [];
  Map<String, dynamic>? _pendingOffer;
  static const int _maxQueuedMessages = 100;

  final _incomingMessages = StreamController<Map<String, dynamic>>.broadcast();
  final _receipts = StreamController<Map<String, dynamic>>.broadcast();
  final _callEvents = StreamController<Map<String, dynamic>>.broadcast();
  final _connectionState = StreamController<SignalingConnectionState>.broadcast();

  Stream<Map<String, dynamic>> get incomingMessages => _incomingMessages.stream;
  Stream<Map<String, dynamic>> get receipts => _receipts.stream;
  Stream<Map<String, dynamic>> get callEvents => _callEvents.stream;
  Stream<SignalingConnectionState> get connectionState => _connectionState.stream;
  SignalingConnectionState get currentState => _state;
  int get queuedMessageCount => _pendingMessages.length;

  void _setState(SignalingConnectionState next) {
    if (_state == next) return;
    _state = next;
    if (!_connectionState.isClosed) {
      _connectionState.add(next);
    }
  }

  void _flushQueues() {
    final socket = _socket;
    if (socket == null || !socket.connected) return;
    while (_pendingMessages.isNotEmpty) {
      final msg = _pendingMessages.removeAt(0);
      socket.emit('message:send', msg);
    }
    final offer = _pendingOffer;
    if (offer != null) {
      _pendingOffer = null;
      socket.emit('call:offer', offer);
    }
  }

  Future<void> connect() async {
    final token = await _store.read(SecureStore.accessToken);
    if (token == null) return;
    await disconnect();
    _setState(SignalingConnectionState.wakingUp);
    final socket = io.io(
      AppConstants.apiBaseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(12)
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(15000)
          .setRandomizationFactor(0.5)
          .setAuth({'token': token})
          .build(),
    );
    socket.onConnect((_) {
      _setState(SignalingConnectionState.connected);
      _flushQueues();
    });
    socket.onConnectError((_) {
      _setState(SignalingConnectionState.wakingUp);
    });
    socket.onDisconnect((_) {
      _setState(SignalingConnectionState.wakingUp);
    });
    socket.onReconnectAttempt((_) {
      _setState(SignalingConnectionState.wakingUp);
    });
    socket.onReconnectFailed((_) {
      _setState(SignalingConnectionState.disconnected);
    });
    socket.on('message:incoming', (data) {
      if (data is Map) _incomingMessages.add(Map<String, dynamic>.from(data));
    });
    socket.on('message:receipt', (data) {
      if (data is Map) _receipts.add(Map<String, dynamic>.from(data));
    });
    for (final event in ['call:offer', 'call:answer', 'call:ice', 'call:hangup']) {
      socket.on(event, (data) {
        if (event == 'call:answer' || event == 'call:hangup') {
          _pendingOffer = null;
        }
        if (data is Map) {
          _callEvents.add({'event': event, ...Map<String, dynamic>.from(data)});
        }
      });
    }
    _socket = socket;
  }

  void sendMessage({
    required String to,
    required String ciphertext,
    String? nonce,
    String? header,
    String? clientId,
  }) {
    final payload = <String, dynamic>{
      'to': to,
      'ciphertext': ciphertext,
      'nonce': nonce,
      'header': header,
      'clientId': clientId,
    };
    final socket = _socket;
    if (socket != null && socket.connected) {
      socket.emit('message:send', payload);
      return;
    }
    if (_pendingMessages.length >= _maxQueuedMessages) {
      _pendingMessages.removeAt(0);
    }
    _pendingMessages.add(payload);
    _setState(SignalingConnectionState.wakingUp);
  }

  void ackDelivered({required String id, required String to}) {
    _socket?.emit('message:delivered', {'id': id, 'to': to});
  }

  void ackRead({required List<String> ids, required String to}) {
    _socket?.emit('message:read', {'ids': ids, 'to': to});
  }

  void sendOffer({required String to, required String sdp, required String type}) {
    final payload = <String, dynamic>{'to': to, 'sdp': sdp, 'type': type};
    final socket = _socket;
    if (socket != null && socket.connected) {
      _pendingOffer = null;
      socket.emit('call:offer', payload);
      return;
    }
    _pendingOffer = payload;
    _setState(SignalingConnectionState.wakingUp);
  }

  void sendAnswer({required String callId, required String to, required String sdp}) {
    _socket?.emit('call:answer', {'callId': callId, 'to': to, 'sdp': sdp});
  }

  void sendIce({required String callId, required String to, required Object candidate}) {
    _socket?.emit('call:ice', {'callId': callId, 'to': to, 'candidate': candidate});
  }

  void hangup({required String callId, required String to, String? reason}) {
    _pendingOffer = null;
    _socket?.emit('call:hangup', {'callId': callId, 'to': to, 'reason': reason});
  }

  Future<void> disconnect() async {
    _socket?.dispose();
    _socket = null;
    _setState(SignalingConnectionState.disconnected);
  }

  Future<void> dispose() async {
    await disconnect();
    await _incomingMessages.close();
    await _receipts.close();
    await _callEvents.close();
    await _connectionState.close();
  }
}
