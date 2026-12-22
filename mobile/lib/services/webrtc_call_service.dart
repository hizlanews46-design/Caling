import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/network/api_client.dart';
import '../core/widgets/ux_primitives.dart';
import 'signaling_service.dart';

typedef MediaPermissionChecker = Future<bool> Function({required bool video});

/// Platform boundary for outbound video track toggling and bitrate capping.
abstract interface class VideoMediaControl {
  void setVideoTracksEnabled(bool enabled);
  Future<void> setVideoMaxBitrate(int maxBitrateBps);
}

/// Pure, unit-testable RTT -> call quality & adaptive bitrate / audio-first policy.
abstract final class AdaptiveMediaPolicy {
  static const double goodRttThresholdMs = 150.0;
  static const double fairRttThresholdMs = 350.0;
  static const int goodMaxBitrateBps = 1_200_000;
  static const int fairMaxBitrateBps = 350_000;

  static CallQualityLevel levelForRtt(double rttMs) {
    if (rttMs < goodRttThresholdMs) return CallQualityLevel.good;
    if (rttMs < fairRttThresholdMs) return CallQualityLevel.fair;
    return CallQualityLevel.poor;
  }

  static bool shouldDisableOutboundVideo(CallQualityLevel level) =>
      level == CallQualityLevel.poor;

  static int maxVideoBitrateBps(CallQualityLevel level) =>
      level == CallQualityLevel.good ? goodMaxBitrateBps : fairMaxBitrateBps;

  static Future<void> apply({
    required bool isVideo,
    required CallQualityLevel level,
    required VideoMediaControl control,
  }) async {
    if (!isVideo) return;
    if (shouldDisableOutboundVideo(level)) {
      control.setVideoTracksEnabled(false);
      return;
    }
    control.setVideoTracksEnabled(true);
    await control.setVideoMaxBitrate(maxVideoBitrateBps(level));
  }
}

class _RtcVideoMediaControl implements VideoMediaControl {
  const _RtcVideoMediaControl(this._pc, this._localStream);

  final RTCPeerConnection _pc;
  final MediaStream? _localStream;

  @override
  void setVideoTracksEnabled(bool enabled) {
    final videoTracks = _localStream?.getVideoTracks() ?? const [];
    for (final track in videoTracks) {
      track.enabled = enabled;
    }
  }

  @override
  Future<void> setVideoMaxBitrate(int maxBitrateBps) async {
    final senders = await _pc.getSenders();
    for (final sender in senders) {
      if (sender.track?.kind != 'video') continue;
      final params = sender.parameters;
      final encodings = params.encodings;
      if (encodings != null && encodings.isNotEmpty) {
        encodings.first.maxBitrate = maxBitrateBps;
        await sender.setParameters(params);
      }
    }
  }
}

enum WebRtcCallStatus {
  idle,
  requestingPermissions,
  connecting,
  ringing,
  connected,
  reconnecting,
  ended,
  failed,
}

class WebRtcCallSnapshot {
  const WebRtcCallSnapshot({
    this.status = WebRtcCallStatus.idle,
    this.callId,
    this.peerId,
    this.isVideo = false,
    this.muted = false,
    this.speakerOn = false,
    this.reconnectAttempt = 0,
    this.maxReconnectAttempts = 3,
    this.quality = CallQualityLevel.good,
    this.error,
  });

  final WebRtcCallStatus status;
  final String? callId;
  final String? peerId;
  final bool isVideo;
  final bool muted;
  final bool speakerOn;
  final int reconnectAttempt;
  final int maxReconnectAttempts;
  final CallQualityLevel quality;
  final String? error;

  WebRtcCallSnapshot copyWith({
    WebRtcCallStatus? status,
    String? callId,
    String? peerId,
    bool? isVideo,
    bool? muted,
    bool? speakerOn,
    int? reconnectAttempt,
    int? maxReconnectAttempts,
    CallQualityLevel? quality,
    String? error,
    bool clearError = false,
  }) {
    return WebRtcCallSnapshot(
      status: status ?? this.status,
      callId: callId ?? this.callId,
      peerId: peerId ?? this.peerId,
      isVideo: isVideo ?? this.isVideo,
      muted: muted ?? this.muted,
      speakerOn: speakerOn ?? this.speakerOn,
      reconnectAttempt: reconnectAttempt ?? this.reconnectAttempt,
      maxReconnectAttempts: maxReconnectAttempts ?? this.maxReconnectAttempts,
      quality: quality ?? this.quality,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Peer-to-peer WebRTC audio/video engine using existing Socket.io `call:*` events.
/// Media flows peer-to-peer (or via external TURN); credentials are fetched
/// short-lived from GET /api/calls/ice-servers and never hardcoded.
class WebRtcCallService {
  WebRtcCallService({
    SignalingService? signaling,
    ApiClient? api,
    MediaPermissionChecker? permissionChecker,
  })  : _signaling = signaling ?? SignalingService(),
        _api = api ?? ApiClient(),
        _permissionChecker = permissionChecker;

  static const int maxIceRestarts = 3;

  final SignalingService _signaling;
  final ApiClient _api;
  final MediaPermissionChecker? _permissionChecker;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();
  final _snapshots = StreamController<WebRtcCallSnapshot>.broadcast();

  Stream<WebRtcCallSnapshot> get snapshots => _snapshots.stream;

  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  StreamSubscription<Map<String, dynamic>>? _sigSub;
  Timer? _retryTimer;
  Timer? _statsTimer;
  WebRtcCallSnapshot _current = const WebRtcCallSnapshot(maxReconnectAttempts: maxIceRestarts);
  bool _renderersInitialized = false;
  bool _disposed = false;

  Future<void> _ensureRenderers() async {
    if (_renderersInitialized) return;
    await localRenderer.initialize();
    await remoteRenderer.initialize();
    _renderersInitialized = true;
  }

  void _emit(WebRtcCallSnapshot next) {
    _current = next;
    if (!_snapshots.isClosed && !_disposed) _snapshots.add(next);
  }

  Future<bool> _requestMediaPermissions({required bool video}) async {
    final checker = _permissionChecker;
    if (checker != null) {
      return checker(video: video);
    }
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) return false;
    if (video) {
      final cam = await Permission.camera.request();
      if (!cam.isGranted) return false;
    }
    return true;
  }

  Future<Map<String, dynamic>> _fetchIceConfig() async {
    try {
      final res = await _api.get('/api/calls/ice-servers');
      final data = res['data'] as Map?;
      final servers = (data?['iceServers'] as List?) ?? const [];
      if (servers.isNotEmpty) {
        return {'iceServers': servers};
      }
    } catch (_) {
      // Fall back to public STUN only if ICE endpoint is momentarily unreachable.
    }
    return {
      'iceServers': [
        {
          'urls': ['stun:stun.l.google.com:19302'],
        },
      ],
    };
  }

  Future<void> startCall({required String peerId, bool video = false}) async {
    _emit(_current.copyWith(
      status: WebRtcCallStatus.requestingPermissions,
      peerId: peerId,
      isVideo: video,
      speakerOn: video,
      reconnectAttempt: 0,
      quality: CallQualityLevel.fair,
      clearError: true,
    ));

    final granted = await _requestMediaPermissions(video: video);
    if (!granted) {
      _emit(_current.copyWith(status: WebRtcCallStatus.failed, error: 'permission_denied'));
      return;
    }

    try {
      await _ensureRenderers();
      await _signaling.connect();
      _listenSignaling();

      final config = await _fetchIceConfig();
      _pc = await createPeerConnection(config);
      _wirePeerConnection(peerId);

      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': video ? {'facingMode': 'user'} : false,
      });
      localRenderer.srcObject = _localStream;
      for (final track in _localStream!.getTracks()) {
        await _pc!.addTrack(track, _localStream!);
      }

      if (video) {
        await Helper.setSpeakerphoneOn(true);
      }

      _emit(_current.copyWith(status: WebRtcCallStatus.connecting));
      final offer = await _pc!.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': video,
      });
      await _pc!.setLocalDescription(offer);

      _signaling.sendOffer(
        to: peerId,
        sdp: offer.sdp ?? '',
        type: video ? 'VIDEO' : 'AUDIO',
      );
      _emit(_current.copyWith(status: WebRtcCallStatus.ringing));
    } catch (err) {
      _emit(_current.copyWith(status: WebRtcCallStatus.failed, error: err.toString()));
    }
  }

  Future<void> acceptOffer({
    required String callId,
    required String fromPeerId,
    required String sdp,
    required bool video,
  }) async {
    _emit(_current.copyWith(
      status: WebRtcCallStatus.requestingPermissions,
      callId: callId,
      peerId: fromPeerId,
      isVideo: video,
      speakerOn: video,
      reconnectAttempt: 0,
      quality: CallQualityLevel.fair,
      clearError: true,
    ));

    final granted = await _requestMediaPermissions(video: video);
    if (!granted) {
      _emit(_current.copyWith(status: WebRtcCallStatus.failed, error: 'permission_denied'));
      return;
    }

    try {
      await _ensureRenderers();
      await _signaling.connect();
      _listenSignaling();

      final config = await _fetchIceConfig();
      _pc = await createPeerConnection(config);
      _wirePeerConnection(fromPeerId);

      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': video ? {'facingMode': 'user'} : false,
      });
      localRenderer.srcObject = _localStream;
      for (final track in _localStream!.getTracks()) {
        await _pc!.addTrack(track, _localStream!);
      }

      await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
      final answer = await _pc!.createAnswer();
      await _pc!.setLocalDescription(answer);

      _signaling.sendAnswer(
        callId: callId,
        to: fromPeerId,
        sdp: answer.sdp ?? '',
      );
      _emit(_current.copyWith(status: WebRtcCallStatus.connecting));
    } catch (err) {
      _emit(_current.copyWith(status: WebRtcCallStatus.failed, error: err.toString()));
    }
  }

  void _wirePeerConnection(String peerId) {
    final pc = _pc;
    if (pc == null) return;

    pc.onIceCandidate = (candidate) {
      final callId = _current.callId;
      if (callId == null || candidate.candidate == null) return;
      _signaling.sendIce(
        callId: callId,
        to: peerId,
        candidate: {
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        },
      );
    };

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams.first;
      }
    };

    pc.onIceConnectionState = (state) {
      switch (state) {
        case RTCIceConnectionState.RTCIceConnectionStateConnected:
        case RTCIceConnectionState.RTCIceConnectionStateCompleted:
          _retryTimer?.cancel();
          _emit(_current.copyWith(
            status: WebRtcCallStatus.connected,
            reconnectAttempt: 0,
            quality: CallQualityLevel.good,
            clearError: true,
          ));
          _startQualityPolling();
        case RTCIceConnectionState.RTCIceConnectionStateDisconnected:
        case RTCIceConnectionState.RTCIceConnectionStateFailed:
          _stopQualityPolling();
          _scheduleIceRestart();
        case RTCIceConnectionState.RTCIceConnectionStateClosed:
          _stopQualityPolling();
          _emit(_current.copyWith(status: WebRtcCallStatus.ended));
        default:
          break;
      }
    };
  }

  void _startQualityPolling() {
    _statsTimer?.cancel();
    _statsTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      final pc = _pc;
      if (pc == null || _current.status != WebRtcCallStatus.connected) return;
      try {
        final stats = await pc.getStats();
        double? rttMs;
        for (final report in stats) {
          if (report.type == 'candidate-pair' && report.values['state'] == 'succeeded') {
            final rtt = report.values['currentRoundTripTime'];
            if (rtt is num) {
              rttMs = rtt.toDouble() * 1000.0;
              break;
            }
          }
        }
        if (rttMs != null) {
          final level = AdaptiveMediaPolicy.levelForRtt(rttMs);
          await _applyAdaptiveMediaPolicy(pc, level);
          if (level != _current.quality) {
            _emit(_current.copyWith(quality: level));
          }
        }
      } catch (_) {
        // Keep last quality estimate if stats API is unavailable.
      }
    });
  }

  /// Scales video bitrate down on constrained links and disables outbound video
  /// tracks automatically on poor RTT (audio-first fallback) to avoid buffering.
  Future<void> _applyAdaptiveMediaPolicy(RTCPeerConnection pc, CallQualityLevel level) async {
    try {
      await AdaptiveMediaPolicy.apply(
        isVideo: _current.isVideo,
        level: level,
        control: _RtcVideoMediaControl(pc, _localStream),
      );
    } catch (_) {
      // Platform sender parameter tuning is best-effort.
    }
  }

  void _stopQualityPolling() {
    _statsTimer?.cancel();
    _statsTimer = null;
  }

  void _scheduleIceRestart() {
    if (_disposed || _pc == null) return;
    if (_retryTimer?.isActive ?? false) return;
    final nextAttempt = _current.reconnectAttempt + 1;
    if (nextAttempt > maxIceRestarts) {
      _emit(_current.copyWith(
        status: WebRtcCallStatus.failed,
        quality: CallQualityLevel.poor,
        error: 'ice_restart_exhausted',
      ));
      return;
    }
    final delaySec = 1 << (nextAttempt - 1); // 1s, 2s, 4s exponential backoff
    _emit(_current.copyWith(
      status: WebRtcCallStatus.reconnecting,
      reconnectAttempt: nextAttempt,
      quality: CallQualityLevel.poor,
    ));
    _retryTimer = Timer(Duration(seconds: delaySec), () {
      unawaited(restartIce());
    });
  }

  void _listenSignaling() {
    _sigSub?.cancel();
    _sigSub = _signaling.callEvents.listen((msg) async {
      final event = msg['event'] as String?;
      final pc = _pc;
      if (pc == null) return;

      switch (event) {
        case 'call:answer':
          final callId = msg['callId'] as String?;
          final sdp = msg['sdp'] as String?;
          if (callId != null) {
            _emit(_current.copyWith(callId: callId));
          }
          if (sdp != null) {
            await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
          }
        case 'call:ice':
          final raw = msg['candidate'];
          if (raw is Map && raw['candidate'] is String) {
            await pc.addCandidate(
              RTCIceCandidate(
                raw['candidate'] as String,
                raw['sdpMid'] as String?,
                raw['sdpMLineIndex'] as int?,
              ),
            );
          }
        case 'call:hangup':
          await hangup(notifyPeer: false);
      }
    });
  }

  Future<void> restartIce() async {
    final pc = _pc;
    final peerId = _current.peerId;
    if (pc == null || peerId == null || _disposed) return;
    try {
      await pc.restartIce();
      final offer = await pc.createOffer({'iceRestart': true});
      await pc.setLocalDescription(offer);
      _signaling.sendOffer(
        to: peerId,
        sdp: offer.sdp ?? '',
        type: _current.isVideo ? 'VIDEO' : 'AUDIO',
      );
    } catch (_) {
      _scheduleIceRestart();
    }
  }

  /// Logs a VoIP->SIM fallback event via POST /api/calls/sim-fallback and opens `tel:`.
  Future<bool> fallbackToSim(String destination, {String reason = 'webrtc_reconnect_failed'}) async {
    final sanitized = destination.replaceAll(RegExp(r'[^\d+*#-]'), '');
    if (sanitized.length < 3) return false;
    try {
      await _api.post(
        '/api/calls/sim-fallback',
        data: {
          'destination': sanitized,
          'reason': reason,
          'transportFrom': 'VOIP',
        },
      );
    } catch (_) {
      // Best-effort log; still launch system dialer.
    }
    final uri = Uri(scheme: 'tel', path: sanitized);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return true;
    }
    return false;
  }

  Future<void> toggleMute() async {
    final next = !_current.muted;
    final tracks = _localStream?.getAudioTracks() ?? const [];
    for (final track in tracks) {
      track.enabled = !next;
    }
    _emit(_current.copyWith(muted: next));
  }

  Future<void> toggleSpeaker() async {
    final next = !_current.speakerOn;
    await Helper.setSpeakerphoneOn(next);
    _emit(_current.copyWith(speakerOn: next));
  }

  Future<void> flipCamera() async {
    if (!_current.isVideo) return;
    final tracks = _localStream?.getVideoTracks() ?? const [];
    if (tracks.isEmpty) return;
    await Helper.switchCamera(tracks.first);
  }

  Future<void> hangup({bool notifyPeer = true}) async {
    _retryTimer?.cancel();
    _retryTimer = null;
    _stopQualityPolling();
    final callId = _current.callId;
    final peerId = _current.peerId;
    if (notifyPeer && callId != null && peerId != null) {
      _signaling.hangup(callId: callId, to: peerId, reason: 'hangup');
    }
    await _sigSub?.cancel();
    _sigSub = null;
    await _localStream?.dispose();
    _localStream = null;
    await _pc?.close();
    _pc = null;
    _emit(_current.copyWith(status: WebRtcCallStatus.ended));
  }

  Future<void> dispose() async {
    _disposed = true;
    await hangup(notifyPeer: false);
    if (_renderersInitialized) {
      await localRenderer.dispose();
      await remoteRenderer.dispose();
      _renderersInitialized = false;
    }
    await _snapshots.close();
  }
}
