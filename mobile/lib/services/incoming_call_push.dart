/// Feature-flagged handler contract for closed-app incoming calls via:
/// - FCM high-priority data-only message (`ENABLE_INCOMING_CALL_PUSH=true` on backend)
/// - Android ConnectionService / full-screen intent notification channel
/// - iOS PushKit + CallKit
///
/// Enable at build time with `--dart-define=ENABLE_INCOMING_CALL_PUSH=true`
/// after completing the Firebase, Android, and Apple console setup documented in DEPLOY.md.
class IncomingCallPushPayload {
  const IncomingCallPushPayload({
    required this.callId,
    required this.callerId,
    required this.callerName,
    required this.isVideo,
  });

  static const bool enabled = bool.fromEnvironment(
    'ENABLE_INCOMING_CALL_PUSH',
    defaultValue: false,
  );

  final String callId;
  final String callerId;
  final String callerName;
  final bool isVideo;

  static IncomingCallPushPayload? tryParse(Map<String, dynamic> data) {
    if (!enabled) return null;
    if (data['type'] != 'incoming_call') return null;
    final callId = data['callId'] as String?;
    final callerId = data['callerId'] as String?;
    if (callId == null || callId.isEmpty || callerId == null || callerId.isEmpty) {
      return null;
    }
    return IncomingCallPushPayload(
      callId: callId,
      callerId: callerId,
      callerName: (data['callerName'] as String?)?.trim().isNotEmpty == true
          ? data['callerName'] as String
          : callerId,
      isVideo: (data['callType'] as String?)?.toUpperCase() == 'VIDEO',
    );
  }
}
