// Call history bound to the backend CPaaS /logs (CDR) endpoint.
//
// CDR rows are the canonical, immutable call audit trail (callSid, direction,
// numbers, gatewayType, status, durationSec, createdAt). This is the correct
// source for the Calls tab: unlike chat content there is no decryption step.
//
// GAP NOTE: favorites are local-only; the CDR has no favorite field, so every
// record comes back with favorite=false unless stored in a device-local table.

import '../../core/constants.dart';
import '../../core/network/api_client.dart';
import '../../core/transport/transport_status.dart';
import '../hybrid/hybrid_models.dart';

abstract class CallLogRepository {
  Future<List<CallRecord>> loadCalls({int limit});
}

/// User-authenticated call history backed by GET /api/calls/history (existing `calls` table).
class ApiCallLogRepository implements CallLogRepository {
  ApiCallLogRepository({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  @override
  Future<List<CallRecord>> loadCalls({int limit = 50}) async {
    final res = await _api.get('/api/calls/history', query: {'take': limit});
    final list = (res['data'] as List?)?.cast<Map>() ?? const [];
    return list.map((raw) => callRecordFromCallRow(raw)).toList();
  }
}

CallRecord callRecordFromCallRow(Map raw) {
  final callee = raw['callee'] as Map?;
  final caller = raw['caller'] as Map?;
  final counterpart = callee ?? caller;
  final name = (counterpart?['displayName'] as String?) ??
      (counterpart?['phoneNumber'] as String?) ??
      (raw['calleeId'] as String?) ??
      'Unknown';
  final number = (counterpart?['phoneNumber'] as String?) ?? (raw['calleeId'] as String?) ?? name;
  final state = (raw['state'] as String?) ?? 'ENDED';
  final startedRaw = raw['startedAt'] as String?;
  final endedRaw = raw['endedAt'] as String?;
  final createdRaw = raw['createdAt'] as String?;
  final createdAt = DateTime.tryParse(createdRaw ?? '')?.toLocal() ?? DateTime.now();
  int? durationSec;
  if (startedRaw != null && endedRaw != null) {
    final s = DateTime.tryParse(startedRaw);
    final e = DateTime.tryParse(endedRaw);
    if (s != null && e != null && e.isAfter(s)) {
      durationSec = e.difference(s).inSeconds;
    }
  }
  return CallRecord(
    id: (raw['id'] as String?) ?? number,
    name: name,
    number: number,
    transport: CallTransport.voip,
    startedAt: createdAt,
    durationSec: durationSec,
    missed: state == 'MISSED' || state == 'REJECTED',
  );
}

class CpaasCallLogRepository implements CallLogRepository {
  CpaasCallLogRepository({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  Map<String, String> get _authHeaders => {'x-dsaialap-key': AppConstants.b2bApiKey};

  @override
  Future<List<CallRecord>> loadCalls({int limit = 50}) async {
    final res = await _api.get('/api/cpaas/logs', headers: _authHeaders, query: {'limit': limit});
    final data = res['data'] as Map?;
    final logs = (data?['logs'] as List?)?.cast<Map>() ?? const [];
    return logs.map((raw) => callRecordFromCdr(raw)).toList();
  }
}

/// Maps one CDR row into the presentation record the Calls tab renders.
CallRecord callRecordFromCdr(Map raw) {
  final direction = raw['direction'] as String?;
  final number = ((direction == 'OUTBOUND' ? raw['toNumber'] : raw['fromNumber']) as String?) ?? '';
  final status = (raw['status'] as String?) ?? 'UNKNOWN';
  final duration = raw['durationSec'] as int?;
  return CallRecord(
    id: (raw['callSid'] as String?) ?? number,
    name: number,
    number: number,
    transport: _transportFromGateway(raw['gatewayType'] as String?),
    startedAt: DateTime.tryParse((raw['createdAt'] as String?) ?? '')?.toLocal() ?? DateTime.now(),
    durationSec: (duration != null && duration > 0) ? duration : null,
    missed: _missed(status),
  );
}

CallTransport _transportFromGateway(String? gateway) {
  return switch (gateway) {
    'MESH' => CallTransport.mesh,
    'GSM' => CallTransport.gsm,
    // VOIP/JASMIN/JAMBONZ are all licensed IP termination.
    _ => CallTransport.voip,
  };
}

bool _missed(String status) {
  return status == 'NO_ANSWER' || status == 'BUSY' || status == 'FAILED' || status == 'CANCELED';
}
