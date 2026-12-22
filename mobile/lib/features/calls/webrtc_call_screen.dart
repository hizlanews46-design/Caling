import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/theme/dsaialap_theme_ext.dart';
import '../../core/widgets/ux_primitives.dart';
import '../../services/webrtc_call_service.dart';

class WebRtcCallScreen extends StatefulWidget {
  const WebRtcCallScreen({
    super.key,
    required this.contactName,
    required this.peerId,
    this.video = false,
    this.incomingCallId,
    this.incomingSdp,
    this.onSwitchToMesh,
  });

  final String contactName;
  final String peerId;
  final bool video;
  final String? incomingCallId;
  final String? incomingSdp;
  final VoidCallback? onSwitchToMesh;

  @override
  State<WebRtcCallScreen> createState() => _WebRtcCallScreenState();
}

class _WebRtcCallScreenState extends State<WebRtcCallScreen> {
  final WebRtcCallService _service = WebRtcCallService();
  WebRtcCallSnapshot _state = const WebRtcCallSnapshot();
  StreamSubscription<WebRtcCallSnapshot>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _service.snapshots.listen((snap) {
      if (!mounted) return;
      setState(() => _state = snap);
      if (snap.status == WebRtcCallStatus.ended) {
        Navigator.of(context).maybePop();
      }
    });
    if (widget.incomingCallId != null && widget.incomingSdp != null) {
      unawaited(
        _service.acceptOffer(
          callId: widget.incomingCallId!,
          fromPeerId: widget.peerId,
          sdp: widget.incomingSdp!,
          video: widget.video,
        ),
      );
    } else {
      unawaited(_service.startCall(peerId: widget.peerId, video: widget.video));
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    unawaited(_service.dispose());
    super.dispose();
  }

  Future<void> _fallbackSim() async {
    HapticFeedback.mediumImpact();
    final opened = await _service.fallbackToSim(widget.peerId);
    if (!mounted) return;
    if (!opened) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.simNoSim)),
      );
      return;
    }
    await _service.hangup(notifyPeer: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final qualityLabel = switch (_state.quality) {
      CallQualityLevel.good => l10n.callsQualityGood,
      CallQualityLevel.fair => l10n.callsQualityFair,
      CallQualityLevel.poor => l10n.callsQualityPoor,
    };
    final statusLabel = switch (_state.status) {
      WebRtcCallStatus.reconnecting => l10n.callsReconnectAttempt(
          _state.reconnectAttempt,
          _state.maxReconnectAttempts,
        ),
      WebRtcCallStatus.failed =>
        _state.error == 'permission_denied' ? l10n.webrtcPermissionDenied : l10n.callsFallbackHint,
      WebRtcCallStatus.connected => l10n.statusInternet,
      _ => widget.video ? l10n.webrtcVideoCall : l10n.webrtcAudioCall,
    };

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            if (widget.video)
              Positioned.fill(
                child: RTCVideoView(
                  _service.remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            if (widget.video)
              Positioned(
                top: DsaialapThemeExt.spaceMd,
                right: DsaialapThemeExt.spaceMd,
                width: 112,
                height: 156,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
                  child: RTCVideoView(
                    _service.localRenderer,
                    mirror: true,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                ),
              ),
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: IntrinsicHeight(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              DsaialapThemeExt.spaceLg,
                              DsaialapThemeExt.spaceXl,
                              DsaialapThemeExt.spaceLg,
                              DsaialapThemeExt.spaceMd,
                            ),
                            child: Column(
                              children: [
                                if (_state.status == WebRtcCallStatus.reconnecting)
                                  OfflineBanner(
                                    icon: Icons.sync,
                                    message: l10n.callsReconnectAttempt(
                                      _state.reconnectAttempt,
                                      _state.maxReconnectAttempts,
                                    ),
                                  ),
                                if (_state.status == WebRtcCallStatus.failed &&
                                    _state.error == 'permission_denied')
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: DsaialapThemeExt.spaceMd),
                                    child: PermissionDeniedCard(
                                      icon: widget.video ? Icons.videocam_off_outlined : Icons.mic_off_outlined,
                                      title: l10n.permissionDeniedTitle,
                                      body: l10n.webrtcPermissionDenied,
                                    ),
                                  ),
                                if (!widget.video)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: DsaialapThemeExt.spaceMd),
                                    child: CircleAvatar(
                                      radius: 44,
                                      backgroundColor: tokens.primaryAccent.withValues(alpha: 0.16),
                                      child: Text(
                                        widget.contactName.isEmpty
                                            ? '?'
                                            : widget.contactName[0].toUpperCase(),
                                        style: tokens.displayStyle.copyWith(color: tokens.primaryAccent),
                                      ),
                                    ),
                                  ),
                                Text(
                                  widget.contactName,
                                  textAlign: TextAlign.center,
                                  style: tokens.displayStyle,
                                ),
                                const SizedBox(height: DsaialapThemeExt.spaceSm),
                                Text(
                                  statusLabel,
                                  textAlign: TextAlign.center,
                                  style: tokens.bodyStyle.copyWith(color: tokens.textSecondary),
                                ),
                                if (_state.status == WebRtcCallStatus.connected ||
                                    _state.status == WebRtcCallStatus.reconnecting) ...[
                                  const SizedBox(height: DsaialapThemeExt.spaceSm),
                                  CallQualityIndicator(
                                    level: _state.quality,
                                    label: qualityLabel,
                                  ),
                                ],
                                if (_state.status == WebRtcCallStatus.failed &&
                                    _state.error != 'permission_denied') ...[
                                  const SizedBox(height: DsaialapThemeExt.spaceMd),
                                  Wrap(
                                    spacing: DsaialapThemeExt.spaceSm,
                                    runSpacing: DsaialapThemeExt.spaceSm,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: tokens.gsm,
                                          foregroundColor: tokens.onGsm,
                                          minimumSize: const Size(48, 48),
                                        ),
                                        onPressed: () => unawaited(_fallbackSim()),
                                        icon: const Icon(Icons.sim_card_outlined),
                                        label: Text(l10n.callsFallbackSim),
                                      ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: tokens.mesh,
                                          side: BorderSide(color: tokens.mesh),
                                          minimumSize: const Size(48, 48),
                                        ),
                                        onPressed: () {
                                          HapticFeedback.selectionClick();
                                          Navigator.of(context).maybePop();
                                          widget.onSwitchToMesh?.call();
                                        },
                                        icon: const Icon(Icons.radar),
                                        label: Text(l10n.callsFallbackMesh),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              DsaialapThemeExt.spaceMd,
                              DsaialapThemeExt.spaceMd,
                              DsaialapThemeExt.spaceMd,
                              DsaialapThemeExt.spaceXl,
                            ),
                            child: Wrap(
                              spacing: DsaialapThemeExt.spaceLg,
                              runSpacing: DsaialapThemeExt.spaceMd,
                              alignment: WrapAlignment.center,
                              children: [
                                CallControlButton(
                                  icon: _state.muted ? Icons.mic_off : Icons.mic,
                                  label: l10n.webrtcMute,
                                  active: _state.muted,
                                  onTap: () => unawaited(_service.toggleMute()),
                                ),
                                CallControlButton(
                                  icon: _state.speakerOn ? Icons.volume_up : Icons.volume_down,
                                  label: l10n.webrtcSpeaker,
                                  active: _state.speakerOn,
                                  onTap: () => unawaited(_service.toggleSpeaker()),
                                ),
                                if (widget.video)
                                  CallControlButton(
                                    icon: Icons.cameraswitch_outlined,
                                    label: l10n.webrtcFlipCamera,
                                    onTap: () => unawaited(_service.flipCamera()),
                                  ),
                                CallControlButton(
                                  icon: Icons.call_end,
                                  label: l10n.webrtcEndCall,
                                  destructive: true,
                                  onTap: () => unawaited(_service.hangup()),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
