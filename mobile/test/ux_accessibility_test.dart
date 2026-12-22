import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:nexus_comm/features/settings/settings_cubit.dart';
import 'package:nexus_comm/features/shell/main_navigation_screen.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';
import 'package:nexus_comm/services/signaling_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyChatsRepo implements ChatRepository {
  @override
  Future<List<ChatThread>> loadThreads() async => const [
        ChatThread(id: 'u1', title: 'Rahim', preview: '', unread: 3, online: true),
      ];

  @override
  Future<CpaasSendReceipt> sendMessage({
    required String to,
    required String body,
    bool consent = false,
  }) async =>
      const CpaasSendReceipt(refId: 'r1', status: 'QUEUED');
}

class _EmptyCallsRepo implements CallLogRepository {
  @override
  Future<List<CallRecord>> loadCalls({int limit = 50}) async => const [];
}

class _IdleSignaling extends SignalingService {
  @override
  Future<void> connect() async {}
}

Widget _app({required Locale locale, required ThemeData theme, required double textScale}) {
  return MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => LocaleCubit()..emit(LocaleState(locale))),
      BlocProvider(create: (_) => SettingsCubit()),
      BlocProvider(create: (_) => ChatsCubit(repository: _EmptyChatsRepo())),
      BlocProvider(create: (_) => CallsCubit(repository: _EmptyCallsRepo())),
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
          size: const Size(390, 844),
          textScaler: TextScaler.linear(textScale),
        ),
        child: MainNavigationScreen(signaling: _IdleSignaling()),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('renders 5 localized tabs with unread badge without overflow at 1.5x (en, dark)', (tester) async {
    await tester.pumpWidget(_app(locale: const Locale('en'), theme: NexusTheme.dark(), textScale: 1.5));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.text('Chats'), findsOneWidget);
    expect(find.text('Calls'), findsOneWidget);
    expect(find.text('SIM Call'), findsOneWidget);
    expect(find.text('Mesh Voice'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('3'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders 5 localized tabs without overflow at 1.5x (bn, light)', (tester) async {
    await tester.pumpWidget(_app(locale: const Locale('bn'), theme: NexusTheme.light(), textScale: 1.5));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.text('চ্যাট'), findsOneWidget);
    expect(find.text('কল'), findsOneWidget);
    expect(find.text('সিম কল'), findsOneWidget);
    expect(find.text('মেশ ভয়েস'), findsOneWidget);
    expect(find.text('সেটিংস'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders shell cleanly at text scale 2.0 (en, dark)', (tester) async {
    await tester.pumpWidget(_app(locale: const Locale('en'), theme: NexusTheme.dark(), textScale: 2.0));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders shell cleanly at text scale 2.0 (bn, light)', (tester) async {
    await tester.pumpWidget(_app(locale: const Locale('bn'), theme: NexusTheme.light(), textScale: 2.0));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('meets Android tap target, labeled tap target, and contrast guidelines (dark, en)', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_app(locale: const Locale('en'), theme: NexusTheme.dark(), textScale: 1.0));
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    } finally {
      handle.dispose();
    }
  });

  testWidgets('meets Android tap target, labeled tap target, and contrast guidelines (light, bn)', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_app(locale: const Locale('bn'), theme: NexusTheme.light(), textScale: 1.0));
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    } finally {
      handle.dispose();
    }
  });
}
