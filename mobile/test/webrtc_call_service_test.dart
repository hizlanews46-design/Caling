import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_comm/core/widgets/ux_primitives.dart';
import 'package:nexus_comm/services/signaling_service.dart';
import 'package:nexus_comm/services/webrtc_call_service.dart';

class _FakeVideoMediaControl implements VideoMediaControl {
  bool? lastTracksEnabled;
  int? lastMaxBitrateBps;
  int setBitrateCalls = 0;

  @override
  void setVideoTracksEnabled(bool enabled) {
    lastTracksEnabled = enabled;
  }

  @override
  Future<void> setVideoMaxBitrate(int maxBitrateBps) async {
    setBitrateCalls += 1;
    lastMaxBitrateBps = maxBitrateBps;
  }
}

class _IdleSignaling extends SignalingService {
  @override
  Future<void> connect() async {}
}

void main() {
  group('AdaptiveMediaPolicy', () {
    test('classifies RTT into good, fair, and poor bands', () {
      expect(AdaptiveMediaPolicy.levelForRtt(0), CallQualityLevel.good);
      expect(AdaptiveMediaPolicy.levelForRtt(149.9), CallQualityLevel.good);
      expect(AdaptiveMediaPolicy.levelForRtt(150.0), CallQualityLevel.fair);
      expect(AdaptiveMediaPolicy.levelForRtt(349.9), CallQualityLevel.fair);
      expect(AdaptiveMediaPolicy.levelForRtt(350.0), CallQualityLevel.poor);
      expect(AdaptiveMediaPolicy.levelForRtt(900.0), CallQualityLevel.poor);
    });

    test('enables video and targets 1.2 Mbps when quality is good', () async {
      final control = _FakeVideoMediaControl();

      await AdaptiveMediaPolicy.apply(
        isVideo: true,
        level: CallQualityLevel.good,
        control: control,
      );

      expect(control.lastTracksEnabled, isTrue);
      expect(control.lastMaxBitrateBps, 1200000);
      expect(control.setBitrateCalls, 1);
    });

    test('throttles video to 350 kbps when quality is fair', () async {
      final control = _FakeVideoMediaControl();

      await AdaptiveMediaPolicy.apply(
        isVideo: true,
        level: CallQualityLevel.fair,
        control: control,
      );

      expect(control.lastTracksEnabled, isTrue);
      expect(control.lastMaxBitrateBps, 350000);
      expect(control.setBitrateCalls, 1);
    });

    test('falls back to audio-first by disabling outbound video when poor', () async {
      final control = _FakeVideoMediaControl();

      await AdaptiveMediaPolicy.apply(
        isVideo: true,
        level: CallQualityLevel.poor,
        control: control,
      );

      expect(control.lastTracksEnabled, isFalse);
      expect(control.setBitrateCalls, 0);
    });

    test('leaves audio-only calls untouched', () async {
      final control = _FakeVideoMediaControl();

      await AdaptiveMediaPolicy.apply(
        isVideo: false,
        level: CallQualityLevel.poor,
        control: control,
      );

      expect(control.lastTracksEnabled, isNull);
      expect(control.setBitrateCalls, 0);
    });
  });

  group('WebRtcCallService (with fake permission checker)', () {
    test('startCall emits failed(permission_denied) when media permission is denied', () async {
      final service = WebRtcCallService(
        signaling: _IdleSignaling(),
        permissionChecker: ({required bool video}) async => false,
      );
      addTearDown(service.dispose);

      final states = <WebRtcCallSnapshot>[];
      final sub = service.snapshots.listen(states.add);
      addTearDown(sub.cancel);

      await service.startCall(peerId: 'peer-1', video: true);
      await Future<void>.delayed(Duration.zero);

      expect(states.length, 2);
      expect(states.first.status, WebRtcCallStatus.requestingPermissions);
      expect(states.last.status, WebRtcCallStatus.failed);
      expect(states.last.error, 'permission_denied');
      expect(states.last.isVideo, isTrue);
    });

    test('acceptOffer emits failed(permission_denied) when media permission is denied', () async {
      final service = WebRtcCallService(
        signaling: _IdleSignaling(),
        permissionChecker: ({required bool video}) async => false,
      );
      addTearDown(service.dispose);

      final states = <WebRtcCallSnapshot>[];
      final sub = service.snapshots.listen(states.add);
      addTearDown(sub.cancel);

      await service.acceptOffer(
        callId: 'call-1',
        fromPeerId: 'peer-2',
        sdp: 'v=0',
        video: false,
      );
      await Future<void>.delayed(Duration.zero);

      expect(states.last.status, WebRtcCallStatus.failed);
      expect(states.last.error, 'permission_denied');
      expect(states.last.callId, 'call-1');
    });

    test('toggleMute flips muted state', () async {
      final service = WebRtcCallService(
        signaling: _IdleSignaling(),
        permissionChecker: ({required bool video}) async => false,
      );
      addTearDown(service.dispose);

      final states = <WebRtcCallSnapshot>[];
      final sub = service.snapshots.listen(states.add);
      addTearDown(sub.cancel);

      await service.toggleMute();
      await service.toggleMute();
      await Future<void>.delayed(Duration.zero);

      expect(states.map((s) => s.muted).toList(), [true, false]);
    });

    test('fallbackToSim rejects destination shorter than 3 dialable chars', () async {
      final service = WebRtcCallService(
        signaling: _IdleSignaling(),
        permissionChecker: ({required bool video}) async => false,
      );
      addTearDown(service.dispose);

      expect(await service.fallbackToSim('ab'), isFalse);
      expect(await service.fallbackToSim('12'), isFalse);
    });
  });
}
