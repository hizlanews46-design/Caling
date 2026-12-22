// Slice 10 — Dart Telecom Framework (§10.2, §10.3, §10.6–10.9).
// Zero carrier/vendor dependencies. Defaults safely to DisabledTelecomAdapter
// and never silently reroutes encrypted app-to-app calls over PSTN.

import 'dart:async';

enum TelecomMode {
  disabled,
  localLab,
  privatePbx,
  carrierSandbox,
  carrierProduction,
}

enum TelecomCallState {
  idle,
  authorizing,
  dialing,
  ringing,
  answered,
  held,
  rejected,
  busy,
  unavailable,
  failed,
  ended,
  canceled,
  timeout,
}

class TelecomCapabilities {
  const TelecomCapabilities({
    this.pstnOutbound = false,
    this.inboundDid = false,
    this.privateExtensions = false,
    this.sipTls = false,
    this.srtp = false,
    this.dtmf = false,
    this.holdResume = false,
    this.transfer = false,
    this.earlyMedia = false,
    this.sessionTimers = false,
    this.failoverRoute = false,
    this.emergencyRouting = false,
  });

  static const TelecomCapabilities none = TelecomCapabilities();

  final bool pstnOutbound;
  final bool inboundDid;
  final bool privateExtensions;
  final bool sipTls;
  final bool srtp;
  final bool dtmf;
  final bool holdResume;
  final bool transfer;
  final bool earlyMedia;
  final bool sessionTimers;
  final bool failoverRoute;
  final bool emergencyRouting;
}

class TelecomDeploymentProfile {
  const TelecomDeploymentProfile({
    this.deploymentId = 'default',
    this.mode = TelecomMode.disabled,
    this.enabled = false,
    this.sipServer = '',
    this.allowedDestinationPatterns = const [],
    this.allowedCallerIds = const [],
    this.rateLimitPerMinute = 10,
    this.maxConcurrentCalls = 2,
    this.maxDurationSec = 1800,
    this.emergencyRoutingEnabled = false,
    this.emergencyNumbers = const [],
    this.carrierConfigured = false,
  });

  static const TelecomDeploymentProfile disabled = TelecomDeploymentProfile();

  final String deploymentId;
  final TelecomMode mode;
  final bool enabled;
  final String sipServer;
  final List<String> allowedDestinationPatterns;
  final List<String> allowedCallerIds;
  final int rateLimitPerMinute;
  final int maxConcurrentCalls;
  final int maxDurationSec;
  final bool emergencyRoutingEnabled;
  final List<String> emergencyNumbers;
  final bool carrierConfigured;
}

class TelecomException implements Exception {
  const TelecomException(this.code, this.message, {this.i18nKey = 'telecomDisabledState'});
  final String code;
  final String message;
  final String i18nKey;

  @override
  String toString() => 'TelecomException($code): $message';
}

class TelecomPolicyEngine {
  const TelecomPolicyEngine(this.profile);
  final TelecomDeploymentProfile profile;

  void assertAllowed({
    required String destination,
    String? callerId,
    bool originatedAsE2eeAppCall = false,
  }) {
    if (originatedAsE2eeAppCall) {
      throw const TelecomException(
        'TELECOM_NO_SILENT_REROUTE',
        'Encrypted app-to-app calls cannot be silently rerouted.',
      );
    }
    if (!profile.enabled || profile.mode == TelecomMode.disabled) {
      throw const TelecomException(
        'TELECOM_NOT_CONFIGURED',
        'Telecom Not Configured',
        i18nKey: 'telecomNotConfiguredTitle',
      );
    }
    final target = destination.trim();
    if (target.isEmpty) {
      throw const TelecomException('TELECOM_INVALID_DESTINATION', 'Invalid destination.');
    }
    if (profile.emergencyNumbers.contains(target) && !profile.emergencyRoutingEnabled) {
      throw const TelecomException(
        'TELECOM_EMERGENCY_DISABLED',
        'Emergency routing is disabled on this profile.',
      );
    }
    if (profile.allowedDestinationPatterns.isEmpty) {
      throw const TelecomException(
        'TELECOM_DESTINATION_FORBIDDEN',
        'No destination allowlist configured.',
      );
    }
    final allowed = profile.allowedDestinationPatterns.any((p) => RegExp(p).hasMatch(target));
    if (!allowed) {
      throw const TelecomException(
        'TELECOM_DESTINATION_FORBIDDEN',
        'Destination is not allowed by deployment profile.',
      );
    }
    if (callerId != null &&
        profile.allowedCallerIds.isNotEmpty &&
        !profile.allowedCallerIds.contains(callerId)) {
      throw const TelecomException('TELECOM_CALLER_ID_FORBIDDEN', 'Caller ID not authorized.');
    }
  }
}

/// Abstract token provider — client holds only short-lived call authorization tokens.
class SipCredentialProvider {
  String? _activeToken;
  DateTime? _expiresAt;

  void storeShortLivedToken(String token, DateTime expiresAt) {
    _activeToken = token;
    _expiresAt = expiresAt;
  }

  String? get validToken {
    if (_activeToken == null || _expiresAt == null) return null;
    if (!DateTime.now().isBefore(_expiresAt!)) {
      clear();
      return null;
    }
    return _activeToken;
  }

  void clear() {
    _activeToken = null;
    _expiresAt = null;
  }
}

class NumberMappingService {
  String? _sipAddress;
  String? _extension;
  String? _publicNumber;

  void update({required String sipAddress, required String extension, String? publicNumber}) {
    _sipAddress = sipAddress;
    _extension = extension;
    _publicNumber = publicNumber;
  }

  String? get sipAddress => _sipAddress;
  String? get extension => _extension;
  String? get publicNumber => _publicNumber;
}

class CallDetailRecordService {
  final List<Map<String, Object?>> _localMinimized = [];

  void recordMinimized({
    required String callId,
    required TelecomMode mode,
    required TelecomCallState state,
    required int durationSec,
  }) {
    if (_localMinimized.any((r) => r['callId'] == callId)) return;
    _localMinimized.add({
      'callId': callId,
      'mode': mode.name,
      'state': state.name,
      'durationSec': durationSec,
    });
  }

  List<Map<String, Object?>> get records => List.unmodifiable(_localMinimized);
}

class FraudControlService {
  int _activeCalls = 0;

  bool canStartCall(TelecomDeploymentProfile profile) =>
      _activeCalls < profile.maxConcurrentCalls;

  void reserve() => _activeCalls += 1;
  void release() {
    if (_activeCalls > 0) _activeCalls -= 1;
  }
}

abstract class TelecomAdapter {
  TelecomMode get mode;
  bool isAvailable();
  TelecomCapabilities capabilities();
  Future<String> dial(String dest, {String? callerId, bool originatedAsE2eeAppCall = false});
  Future<void> answer(String callId);
  Future<void> reject(String callId);
  Future<void> hangup(String callId);
  Stream<TelecomCallState> observeCallState();
}

class DisabledTelecomAdapter implements TelecomAdapter {
  @override
  TelecomMode get mode => TelecomMode.disabled;

  @override
  bool isAvailable() => false;

  @override
  TelecomCapabilities capabilities() => TelecomCapabilities.none;

  @override
  Future<String> dial(String dest, {String? callerId, bool originatedAsE2eeAppCall = false}) async {
    throw const TelecomException(
      'TELECOM_NOT_CONFIGURED',
      'Telecom Not Configured',
      i18nKey: 'telecomNotConfiguredTitle',
    );
  }

  @override
  Future<void> answer(String callId) async => throw const TelecomException('TELECOM_NOT_CONFIGURED', 'Telecom Not Configured');

  @override
  Future<void> reject(String callId) async => throw const TelecomException('TELECOM_NOT_CONFIGURED', 'Telecom Not Configured');

  @override
  Future<void> hangup(String callId) async => throw const TelecomException('TELECOM_NOT_CONFIGURED', 'Telecom Not Configured');

  @override
  Stream<TelecomCallState> observeCallState() => const Stream<TelecomCallState>.empty();
}

class _ManagedDartTelecomAdapter implements TelecomAdapter {
  _ManagedDartTelecomAdapter({
    required this.mode,
    required this.profile,
    required this.policy,
    required this.credentials,
    required this.fraud,
    required this.cdr,
  });

  @override
  final TelecomMode mode;
  final TelecomDeploymentProfile profile;
  final TelecomPolicyEngine policy;
  final SipCredentialProvider credentials;
  final FraudControlService fraud;
  final CallDetailRecordService cdr;

  final _state = StreamController<TelecomCallState>.broadcast();
  final Map<String, TelecomCallState> _calls = {};
  int _seq = 0;

  @override
  bool isAvailable() => profile.enabled && profile.sipServer.isNotEmpty;

  @override
  TelecomCapabilities capabilities() => TelecomCapabilities(
        privateExtensions: isAvailable(),
        dtmf: isAvailable(),
        holdResume: isAvailable(),
        transfer: isAvailable(),
        sessionTimers: isAvailable(),
      );

  @override
  Future<String> dial(String dest, {String? callerId, bool originatedAsE2eeAppCall = false}) async {
    if (!isAvailable()) {
      throw const TelecomException('TELECOM_NOT_CONFIGURED', 'Telecom Not Configured', i18nKey: 'telecomNotConfiguredTitle');
    }
    policy.assertAllowed(
      destination: dest,
      callerId: callerId,
      originatedAsE2eeAppCall: originatedAsE2eeAppCall,
    );
    if (credentials.validToken == null) {
      throw const TelecomException('TELECOM_TOKEN_MISSING', 'Short-lived telecom authorization required.');
    }
    if (!fraud.canStartCall(profile)) {
      throw const TelecomException('TELECOM_CONCURRENCY_LIMIT', 'Concurrent call limit reached.');
    }
    fraud.reserve();
    final callId = 'tel_${++_seq}';
    _calls[callId] = TelecomCallState.ringing;
    _state.add(TelecomCallState.ringing);
    return callId;
  }

  @override
  Future<void> answer(String callId) async {
    _calls[callId] = TelecomCallState.answered;
    _state.add(TelecomCallState.answered);
  }

  @override
  Future<void> reject(String callId) async {
    _calls[callId] = TelecomCallState.rejected;
    fraud.release();
    cdr.recordMinimized(callId: callId, mode: mode, state: TelecomCallState.rejected, durationSec: 0);
    _state.add(TelecomCallState.rejected);
  }

  @override
  Future<void> hangup(String callId) async {
    _calls[callId] = TelecomCallState.ended;
    fraud.release();
    cdr.recordMinimized(callId: callId, mode: mode, state: TelecomCallState.ended, durationSec: 0);
    _state.add(TelecomCallState.ended);
  }

  @override
  Stream<TelecomCallState> observeCallState() => _state.stream;
}

class LocalLabTelecomAdapter extends _ManagedDartTelecomAdapter {
  LocalLabTelecomAdapter({
    required super.profile,
    required super.policy,
    required super.credentials,
    required super.fraud,
    required super.cdr,
  }) : super(mode: TelecomMode.localLab);
}

class PrivateSipTelecomAdapter extends _ManagedDartTelecomAdapter {
  PrivateSipTelecomAdapter({
    required super.profile,
    required super.policy,
    required super.credentials,
    required super.fraud,
    required super.cdr,
  }) : super(mode: TelecomMode.privatePbx);
}

class CarrierTelecomAdapter extends _ManagedDartTelecomAdapter {
  CarrierTelecomAdapter({
    required super.profile,
    required super.policy,
    required super.credentials,
    required super.fraud,
    required super.cdr,
    super.mode = TelecomMode.carrierSandbox,
  });

  @override
  bool isAvailable() => super.isAvailable() && profile.carrierConfigured;

  @override
  TelecomCapabilities capabilities() => TelecomCapabilities(
        pstnOutbound: isAvailable(),
        inboundDid: isAvailable(),
        privateExtensions: isAvailable(),
        sipTls: isAvailable(),
        srtp: isAvailable(),
        dtmf: isAvailable(),
        holdResume: isAvailable(),
        transfer: isAvailable(),
        earlyMedia: isAvailable(),
        sessionTimers: isAvailable(),
        failoverRoute: isAvailable(),
        emergencyRouting: isAvailable() && profile.emergencyRoutingEnabled,
      );
}

class TelecomAdapterFactory {
  static TelecomAdapter create({
    required TelecomDeploymentProfile profile,
    SipCredentialProvider? credentials,
    FraudControlService? fraud,
    CallDetailRecordService? cdr,
  }) {
    if (!profile.enabled || profile.mode == TelecomMode.disabled) {
      return DisabledTelecomAdapter();
    }
    final policy = TelecomPolicyEngine(profile);
    final creds = credentials ?? SipCredentialProvider();
    final f = fraud ?? FraudControlService();
    final c = cdr ?? CallDetailRecordService();
    return switch (profile.mode) {
      TelecomMode.localLab => LocalLabTelecomAdapter(profile: profile, policy: policy, credentials: creds, fraud: f, cdr: c),
      TelecomMode.privatePbx => PrivateSipTelecomAdapter(profile: profile, policy: policy, credentials: creds, fraud: f, cdr: c),
      TelecomMode.carrierSandbox => CarrierTelecomAdapter(profile: profile, policy: policy, credentials: creds, fraud: f, cdr: c, mode: TelecomMode.carrierSandbox),
      TelecomMode.carrierProduction => CarrierTelecomAdapter(profile: profile, policy: policy, credentials: creds, fraud: f, cdr: c, mode: TelecomMode.carrierProduction),
      TelecomMode.disabled => DisabledTelecomAdapter(),
    };
  }
}
