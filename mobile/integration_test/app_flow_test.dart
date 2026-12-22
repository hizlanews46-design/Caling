// Integration test suite covering shell navigation, mesh discovery, and settings flows.
// Run on device/emulator via:
//   cd mobile && flutter test integration_test/app_flow_test.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nexus_comm/core/theme/nexus_theme.dart';
import 'package:nexus_comm/features/calls/calls_cubit.dart';
import 'package:nexus_comm/features/calls/calls_repository.dart';
import 'package:nexus_comm/features/chats/chat_models.dart';
import 'package:nexus_comm/features/chats/chats_cubit.dart';
import 'package:nexus_comm/features/chats/cpaas_chat_repository.dart';
import 'package:nexus_comm/features/dialer/dialer_cubit.dart';
import 'package:nexus_comm/features/hybrid/hybrid_models.dart';
import 'package:nexus_comm/features/locale/locale_cubit.dart';
import 'package:nexus_comm/features/locale/locale_state.dart';
import 'package:nexus_comm/features/mesh/mesh_cubit.dart';
import 'package:nexus_comm/features/settings/connection_priority.dart';
import 'package:nexus_comm/features/settings/settings_cubit.dart';
import 'package:nexus_comm/features/shell/main_navigation_screen.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';
import 'package:nexus_comm/services/offline_mesh_service.dart';
import 'package:nexus_comm/services/signaling_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeChatsRepo implements ChatRepository {
  @override
  Future<List<ChatThread>> loadThreads() async => const [
        ChatThread(id: 'u1', title: 'Rahim', preview: 'E2EE ready', unread: 1, online: true),
      ];

  @override
  Future<CpaasSendReceipt> sendMessage({
    required String to,
    required String body,
    bool consent = false,
  }) async =>
      const CpaasSendReceipt(refId: 'r1', status: 'QUEUED');
}

class _FakeCallsRepo implements CallLogRepository {
  @override
  Future<List<CallRecord>> loadCalls({int limit = 50}) async => sampleCalls;
}

class _FakeSignaling extends SignalingService {
  @override
  Future<void> connect() async {}
}

class _FakeMeshService implements MeshService {
  final _discovery = StreamController<MeshDiscoveryEvent>.broadcast();
  final _connections = StreamController<MeshConnectionEvent>.broadcast();

  void emitFound(String id, String name) {
    _discovery.add(
      MeshDiscoveryEvent.found(
        DiscoveredEndpoint(id: id, name: name, serviceId: 'svc', rssi: -60),
        10,
      ),
    );
  }

  @override
  Stream<MeshDiscoveryEvent> get discovery => _discovery.stream;

  @override
  Stream<MeshConnectionEvent> get connections => _connections.stream;

  @override
  Future<MeshPermissionResult> ensurePermissions() async =>
      const MeshPermissionResult(granted: true, denied: [], permanentlyDenied: []);

  @override
  Future<void> startDiscovery({String? displayName}) async {}

  @override
  Future<void> stopDiscovery() async {}

  @override
  Future<void> connect(String endpointId) async {
    _connections.add(MeshConnectionEvent.connected(endpointId));
  }

  @override
  Future<void> disconnect([String? endpointId]) async {}

  @override
  Future<void> startVoiceCall({required bool asHost, String? peerHost}) async {}

  @override
  Future<void> endVoiceCall() async {}

  @override
  Future<void> dispose() async {
    await _discovery.close();
    await _connections.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('navigates call, mesh, and settings tabs using fake platform services', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final meshService = _FakeMeshService();
    final settingsCubit = SettingsCubit();

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => LocaleCubit()..emit(const LocaleState(Locale('en')))),
          BlocProvider.value(value: settingsCubit),
          BlocProvider(create: (_) => ChatsCubit(repository: _FakeChatsRepo())),
          BlocProvider(create: (_) => CallsCubit(repository: _FakeCallsRepo())),
          BlocProvider(create: (_) => MeshCubit(service: meshService)),
          BlocProvider(create: (_) => DialerCubit()),
        ],
        child: MaterialApp(
          theme: NexusTheme.dark(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MainNavigationScreen(signaling: _FakeSignaling()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Calls tab flow
    await tester.tap(find.text('Calls'));
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);

    // Mesh tab flow
    await tester.tap(find.text('Mesh Voice'));
    await tester.pumpAndSettle();
    meshService.emitFound('ep-1', 'Nearby Peer');
    await tester.pumpAndSettle();
    expect(find.text('Nearby Peer'), findsWidgets);

    // Settings tab flow
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await settingsCubit.setPriority(ConnectionPriority.meshOnly);
    await tester.pumpAndSettle();
    expect(settingsCubit.state.priority, ConnectionPriority.meshOnly);
  });
}
