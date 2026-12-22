import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_comm/telecom/telecom_adapter.dart';

void main() {
  test('defaults to DisabledTelecomAdapter and fails closed', () async {
    final adapter = TelecomAdapterFactory.create(profile: TelecomDeploymentProfile.disabled);
    expect(adapter.mode, TelecomMode.disabled);
    expect(adapter.isAvailable(), isFalse);
    expect(() => adapter.dial('1002'), throwsA(isA<TelecomException>()));
  });

  test('carrier mode fails closed when carrier resources are absent', () {
    final adapter = TelecomAdapterFactory.create(
      profile: const TelecomDeploymentProfile(
        mode: TelecomMode.carrierSandbox,
        enabled: true,
        sipServer: 'sips:trunk.example.com:5061',
        carrierConfigured: false,
      ),
    );
    expect(adapter.isAvailable(), isFalse);
    expect(adapter.capabilities().pstnOutbound, isFalse);
  });

  test('local lab adapter checks policy, token, concurrency, and records minimized CDR', () async {
    final creds = SipCredentialProvider()
      ..storeShortLivedToken('tok-1', DateTime.now().add(const Duration(minutes: 1)));
    final cdr = CallDetailRecordService();
    final adapter = TelecomAdapterFactory.create(
      profile: const TelecomDeploymentProfile(
        mode: TelecomMode.localLab,
        enabled: true,
        sipServer: 'sip:kamailio.lab.internal:5060',
        allowedDestinationPatterns: ['^10\\d{2}\$'],
        maxConcurrentCalls: 1,
      ),
      credentials: creds,
      cdr: cdr,
    );
    expect(adapter.isAvailable(), isTrue);
    final callId = await adapter.dial('1002');
    await adapter.answer(callId);
    await adapter.hangup(callId);
    expect(cdr.records.length, 1);
    expect(cdr.records.first['state'], 'ended');
  });

  test('blocks silent reroute of encrypted app-to-app call', () {
    const policy = TelecomPolicyEngine(
      TelecomDeploymentProfile(
        mode: TelecomMode.localLab,
        enabled: true,
        sipServer: 'sip:kamailio.lab.internal:5060',
        allowedDestinationPatterns: ['^10\\d{2}\$'],
      ),
    );
    expect(
      () => policy.assertAllowed(destination: '1002', originatedAsE2eeAppCall: true),
      throwsA(isA<TelecomException>()),
    );
  });
}
