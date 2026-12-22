import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_comm/features/mesh/mesh_cubit.dart';
import 'package:nexus_comm/features/mesh/mesh_models.dart';
import 'package:nexus_comm/services/offline_mesh_service.dart';
import 'package:permission_handler/permission_handler.dart';

class _FakeMeshService implements MeshService {
  _FakeMeshService({this.permissionResult});

  MeshPermissionResult? permissionResult;
  bool discoveryStarted = false;
  bool discoveryStopped = false;
  bool voiceStarted = false;
  bool voiceEnded = false;
  bool disconnected = false;
  bool disposed = false;
  String? connectedEndpointId;

  final _discovery = StreamController<MeshDiscoveryEvent>.broadcast();
  final _connections = StreamController<MeshConnectionEvent>.broadcast();

  @override
  Stream<MeshDiscoveryEvent> get discovery => _discovery.stream;

  @override
  Stream<MeshConnectionEvent> get connections => _connections.stream;

  void emitDiscovery(MeshDiscoveryEvent event) => _discovery.add(event);

  void emitConnection(MeshConnectionEvent event) => _connections.add(event);

  @override
  Future<MeshPermissionResult> ensurePermissions() async =>
      permissionResult ??
      const MeshPermissionResult(granted: true, denied: [], permanentlyDenied: []);

  @override
  Future<void> startDiscovery({String? displayName}) async {
    discoveryStarted = true;
  }

  @override
  Future<void> stopDiscovery() async {
    discoveryStopped = true;
  }

  @override
  Future<void> connect(String endpointId) async {
    connectedEndpointId = endpointId;
  }

  @override
  Future<void> disconnect([String? endpointId]) async {
    disconnected = true;
  }

  @override
  Future<void> startVoiceCall({required bool asHost, String? peerHost}) async {
    voiceStarted = true;
  }

  @override
  Future<void> endVoiceCall() async {
    voiceEnded = true;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _discovery.close();
    await _connections.close();
  }
}

void main() {
  test('emits error and stops scanning when permissions are denied', () async {
    final service = _FakeMeshService(
      permissionResult: const MeshPermissionResult(
        granted: false,
        denied: [Permission.microphone],
        permanentlyDenied: [],
      ),
    );
    final cubit = MeshCubit(service: service);
    addTearDown(cubit.close);

    await cubit.start();

    expect(cubit.state.scanning, isFalse);
    expect(cubit.state.permissionsGranted, isFalse);
    expect(cubit.state.error, isNotNull);
    expect(service.discoveryStarted, isFalse);
  });

  test('tracks discovered, updated, lost, and cleared peers', () async {
    final service = _FakeMeshService();
    final cubit = MeshCubit(service: service);
    addTearDown(cubit.close);

    await cubit.start();
    expect(cubit.state.scanning, isTrue);
    expect(cubit.state.permissionsGranted, isTrue);

    service.emitDiscovery(
      const MeshDiscoveryEvent.found(
        DiscoveredEndpoint(id: 'ep-1', name: 'Rahim', serviceId: 'svc', rssi: -62),
        12,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.peers.length, 1);
    expect(cubit.state.peers.first.name, 'Rahim');
    expect(cubit.state.peers.first.distanceMeters, 12);

    service.emitDiscovery(const MeshDiscoveryEvent.lost('ep-1'));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.peers, isEmpty);

    service.emitDiscovery(
      const MeshDiscoveryEvent.found(
        DiscoveredEndpoint(id: 'ep-2', name: 'Nusrat', serviceId: 'svc', rssi: -70),
        35,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.peers.length, 1);

    service.emitDiscovery(const MeshDiscoveryEvent.cleared());
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.peers, isEmpty);
  });

  test('connects, enters voice call, drops call on disconnect, and hangs up cleanly', () async {
    final service = _FakeMeshService();
    final cubit = MeshCubit(service: service);
    addTearDown(cubit.close);

    await cubit.start();
    const ep = DiscoveredEndpoint(id: 'ep-1', name: 'Rahim', serviceId: 'svc', rssi: -55);
    service.emitDiscovery(const MeshDiscoveryEvent.found(ep, 8));
    await Future<void>.delayed(Duration.zero);

    final peer = cubit.state.peers.single;
    await cubit.connect(peer);
    expect(service.connectedEndpointId, 'ep-1');
    expect(cubit.state.peers.single.status, MeshPeerStatus.connecting);

    service.emitConnection(const MeshConnectionEvent.connected('ep-1'));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.peers.single.status, MeshPeerStatus.connected);

    await cubit.startCall(peer, asHost: true);
    expect(service.voiceStarted, isTrue);
    expect(cubit.state.inCall, isTrue);

    service.emitConnection(const MeshConnectionEvent.dropped('ep-1'));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.inCall, isFalse);
    expect(cubit.state.peers.single.status, MeshPeerStatus.dropped);

    await cubit.hangup();
    expect(service.voiceEnded, isTrue);
    expect(service.disconnected, isTrue);
    expect(cubit.state.activePeerId, isNull);
  });

  test('stop clears peers and close disposes service', () async {
    final service = _FakeMeshService();
    final cubit = MeshCubit(service: service);

    await cubit.start();
    await cubit.stop();
    expect(service.discoveryStopped, isTrue);
    expect(cubit.state.scanning, isFalse);
    expect(cubit.state.peers, isEmpty);

    await cubit.close();
    expect(service.disposed, isTrue);
  });
}
