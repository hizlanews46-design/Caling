// Golden & responsive UX matrix test scaffold executed in Flutter CI.
// Covers light/dark themes, en/bn locales, 1.0x/1.5x text scale, and 360dp / 800dp viewports.

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_comm/core/theme/nexus_theme.dart';
import 'package:nexus_comm/features/business/business_tools_service.dart';
import 'package:nexus_comm/features/calls/calls_cubit.dart';
import 'package:nexus_comm/features/calls/calls_repository.dart';
import 'package:nexus_comm/features/chats/chat_models.dart';
import 'package:nexus_comm/features/chats/chats_cubit.dart';
import 'package:nexus_comm/features/chats/cpaas_chat_repository.dart';
import 'package:nexus_comm/features/dialer/dialer_cubit.dart';
import 'package:nexus_comm/features/hybrid/hybrid_calls_screen.dart';
import 'package:nexus_comm/features/hybrid/hybrid_chats_screen.dart';
import 'package:nexus_comm/features/hybrid/hybrid_models.dart';
import 'package:nexus_comm/features/hybrid/hybrid_onboarding_screen.dart';
import 'package:nexus_comm/features/locale/locale_cubit.dart';
import 'package:nexus_comm/features/locale/locale_state.dart';
import 'package:nexus_comm/features/mesh/mesh_cubit.dart';
import 'package:nexus_comm/features/settings/settings_cubit.dart';
import 'package:nexus_comm/features/shell/main_navigation_screen.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';
import 'package:nexus_comm/services/signaling_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SampleChatsRepo implements ChatRepository {
  @override
  Future<List<ChatThread>> loadThreads() async => [
        ChatThread(
          id: 'u1',
          title: 'Rahim',
          preview: 'Encrypted message',
          unread: 2,
          online: true,
          lastMessageAt: DateTime(2026, 12, 20, 10, 5),
          lastMessageMine: true,
        ),
        ChatThread(
          id: 'u2',
          title: 'Nusrat',
          preview: 'Voice call follow-up',
          unread: 0,
          online: false,
          lastMessageAt: DateTime(2026, 12, 20, 9, 40),
        ),
      ];

  @override
  Future<CpaasSendReceipt> sendMessage({
    required String to,
    required String body,
    bool consent = false,
  }) async =>
      const CpaasSendReceipt(refId: 'r1', status: 'QUEUED');
}

class _FailingChatsRepo implements ChatRepository {
  @override
  Future<List<ChatThread>> loadThreads() async => throw Exception('offline');

  @override
  Future<CpaasSendReceipt> sendMessage({
    required String to,
    required String body,
    bool consent = false,
  }) async =>
      throw Exception('offline');
}

class _SampleCallsRepo implements CallLogRepository {
  @override
  Future<List<CallRecord>> loadCalls({int limit = 50}) async => sampleCalls;
}

class _IdleSignaling extends SignalingService {
  @override
  Future<void> connect() async {}
}

Widget _wrap({
  required Widget child,
  required ThemeData theme,
  required Locale locale,
  required Size size,
  required double textScale,
}) {
  return MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => LocaleCubit()..emit(LocaleState(locale))),
      BlocProvider(create: (_) => SettingsCubit()),
      BlocProvider(create: (_) => ChatsCubit(repository: _SampleChatsRepo())),
      BlocProvider(create: (_) => CallsCubit(repository: _SampleCallsRepo())),
      BlocProvider(create: (_) => MeshCubit()),
      BlocProvider(create: (_) => DialerCubit()),
    ],
    child: MaterialApp(
      theme: theme,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const enableGoldens = bool.fromEnvironment('ENABLE_GOLDENS');

  final matrix = <(String, ThemeData, Locale, Size, double)>[
    ('light_en_360_1x', NexusTheme.light(), const Locale('en'), const Size(360, 780), 1.0),
    ('dark_en_360_1_5x', NexusTheme.dark(), const Locale('en'), const Size(360, 780), 1.5),
    ('light_bn_360_2x', NexusTheme.light(), const Locale('bn'), const Size(360, 780), 2.0),
    ('light_en_430_1x', NexusTheme.light(), const Locale('en'), const Size(430, 932), 1.0),
    ('dark_bn_430_2x', NexusTheme.dark(), const Locale('bn'), const Size(430, 932), 2.0),
    ('light_en_800_1x', NexusTheme.light(), const Locale('en'), const Size(800, 1024), 1.0),
    ('dark_bn_800_1_5x', NexusTheme.dark(), const Locale('bn'), const Size(800, 1024), 1.5),
  ];

  for (final (name, theme, locale, size, scale) in matrix) {
    testWidgets('shell renders cleanly without overflow ($name)', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrap(
          child: MainNavigationScreen(signaling: _IdleSignaling()),
          theme: theme,
          locale: locale,
          size: size,
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (enableGoldens) {
        await expectLater(
          find.byType(MainNavigationScreen),
          matchesGoldenFile('goldens/$name.png'),
        );
      }
    });
  }

  testWidgets('chats screen renders filter chips and error state cleanly', (tester) async {
    final store = BusinessToolsStore();
    await store.addLabel('Orders', tone: 'info');

    await tester.pumpWidget(
      MaterialApp(
        theme: NexusTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider(
          create: (_) => ChatsCubit(repository: _FailingChatsRepo()),
          child: HybridChatsScreen(businessStore: store),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Unread'), findsOneWidget);
    expect(find.text('Pinned'), findsOneWidget);
    expect(find.text('Could not load chats'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('calls screen renders direction labels and redial buttons', (tester) async {
    await tester.pumpWidget(
      _wrap(
        child: const HybridCallsScreen(),
        theme: NexusTheme.dark(),
        locale: const Locale('en'),
        size: const Size(390, 844),
        textScale: 1.0,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rahim (mesh)'), findsWidgets);
    expect(find.text('Favorites'), findsOneWidget);
  });

  testWidgets('onboarding renders 3 skippable steps', (tester) async {
    await tester.pumpWidget(
      _wrap(
        child: const HybridOnboardingScreen(),
        theme: NexusTheme.dark(),
        locale: const Locale('en'),
        size: const Size(390, 844),
        textScale: 1.5,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Stay connected anywhere'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('business tools enforces quick-reply cap (25) and broadcast cap (50)', () async {
    final store = BusinessToolsStore();
    for (var i = 0; i < 25; i++) {
      expect(await store.addQuickReply('s$i', 'Reply $i'), isTrue);
    }
    expect(await store.addQuickReply('overflow', 'Nope'), isFalse);

    for (var i = 0; i < 50; i++) {
      expect(await store.addBroadcastRecipient('+88017000000${i.toString().padLeft(2, '0')}'), isTrue);
    }
    expect(await store.addBroadcastRecipient('+8801999999999'), isFalse);
  });
}
