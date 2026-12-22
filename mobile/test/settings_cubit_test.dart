import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nexus_comm/core/security/screen_guard.dart';
import 'package:nexus_comm/features/settings/connection_priority.dart';
import 'package:nexus_comm/features/settings/settings_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockLocalAuthentication extends Mock implements LocalAuthentication {}

class _FakeScreenGuard extends Fake implements ScreenGuard {
  _FakeScreenGuard({this.effectiveResult});

  bool? lastRequested;
  bool? effectiveResult;

  @override
  Future<bool> setEnabled(bool enabled) async {
    lastRequested = enabled;
    return effectiveResult ?? enabled;
  }
}

void main() {
  setUpAll(() {
    registerFallbackValue(const AuthenticationOptions());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('load restores defaults and applies screen security shield', () async {
    final auth = _MockLocalAuthentication();
    final guard = _FakeScreenGuard();
    final cubit = SettingsCubit(auth: auth, screenGuard: guard);
    addTearDown(cubit.close);

    await cubit.load();

    expect(guard.lastRequested, isTrue);
    expect(cubit.state.priority, ConnectionPriority.auto);
    expect(cubit.state.screenSecurityEnabled, isTrue);
    expect(cubit.state.appLockEnabled, isFalse);
    expect(cubit.state.themeChoice, AppThemeChoice.dark);
    expect(cubit.state.meshDiscoverySeconds, 8);
  });

  test('load clamps out-of-range persisted theme index safely', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'theme_choice': 99,
      'battery_saver': true,
      'screen_security': false,
    });
    final cubit = SettingsCubit(
      auth: _MockLocalAuthentication(),
      screenGuard: _FakeScreenGuard(),
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state.themeChoice, AppThemeChoice.dark);
    expect(cubit.state.batterySaver, isTrue);
    expect(cubit.state.meshDiscoverySeconds, 20);
    expect(cubit.state.screenSecurityEnabled, isFalse);
  });

  test('setAppLock requires biometric auth and persists only on success', () async {
    final auth = _MockLocalAuthentication();
    final cubit = SettingsCubit(auth: auth, screenGuard: _FakeScreenGuard());
    addTearDown(cubit.close);

    when(
      () => auth.authenticate(
        localizedReason: any(named: 'localizedReason'),
        options: any(named: 'options'),
      ),
    ).thenAnswer((_) async => false);

    await cubit.setAppLock(true);
    expect(cubit.state.appLockEnabled, isFalse);

    when(
      () => auth.authenticate(
        localizedReason: any(named: 'localizedReason'),
        options: any(named: 'options'),
      ),
    ).thenAnswer((_) async => true);

    await cubit.setAppLock(true);
    expect(cubit.state.appLockEnabled, isTrue);
    expect(await cubit.unlock(), isTrue);

    await cubit.setAppLock(false);
    expect(cubit.state.appLockEnabled, isFalse);
    expect(await cubit.unlock(), isTrue);
  });

  test('setScreenSecurity persists effective state returned by ScreenGuard', () async {
    final guard = _FakeScreenGuard(effectiveResult: true);
    final cubit = SettingsCubit(
      auth: _MockLocalAuthentication(),
      screenGuard: guard,
    );
    addTearDown(cubit.close);

    await cubit.setScreenSecurity(false);

    expect(guard.lastRequested, isFalse);
    expect(cubit.state.screenSecurityEnabled, isTrue);
  });

  test('persists priority, theme, saver toggles, notifications, and clears only cache_ keys', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'cache_threads': 'cached',
      'keep_me': 'yes',
    });
    final cubit = SettingsCubit(
      auth: _MockLocalAuthentication(),
      screenGuard: _FakeScreenGuard(),
    );
    addTearDown(cubit.close);

    await cubit.setPriority(ConnectionPriority.meshOnly);
    await cubit.setThemeChoice(AppThemeChoice.light);
    await cubit.setDataSaver(true);
    await cubit.setBatterySaver(true);
    await cubit.setRingtone('kingfisher');
    await cubit.setVibrate(VibratePattern.short);
    await cubit.setNotificationPriority(NotificationPriority.low);

    expect(cubit.state.priority, ConnectionPriority.meshOnly);
    expect(cubit.state.themeChoice, AppThemeChoice.light);
    expect(cubit.state.dataSaver, isTrue);
    expect(cubit.state.batterySaver, isTrue);
    expect(cubit.state.meshDiscoverySeconds, 20);
    expect(cubit.state.ringtone, 'kingfisher');
    expect(cubit.state.vibrate, VibratePattern.short);
    expect(cubit.state.notificationPriority, NotificationPriority.low);

    await cubit.clearCache();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('cache_threads'), isFalse);
    expect(prefs.getString('keep_me'), 'yes');
  });
}
