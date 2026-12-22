// Nearby tab — discovered ~200m mesh peers with honest signal truth,
// ThemeExtension tokens, and explicit permission-denied card.

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/constants.dart';
import '../../core/theme/dsaialap_theme_ext.dart';
import '../../core/widgets/ux_primitives.dart';
import '../calls/webrtc_call_screen.dart';
import '../mesh/mesh_cubit.dart';
import '../mesh/mesh_models.dart';

class HybridNearbyScreen extends StatefulWidget {
  const HybridNearbyScreen({super.key});

  @override
  State<HybridNearbyScreen> createState() => _HybridNearbyScreenState();
}

class _HybridNearbyScreenState extends State<HybridNearbyScreen>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController _broadcast = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    context.read<MeshCubit>().start();
  }

  @override
  void dispose() {
    _broadcast.dispose();
    super.dispose();
  }

  void _sendBroadcast() {
    final text = _broadcast.text.trim();
    if (text.isEmpty) return;
    _broadcast.clear();
    FocusScope.of(context).unfocus();
    showAppSnackBar(context, '$text — ${AppLocalizations.of(context).prototypeBanner}');
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tokens = DsaialapThemeExt.of(context);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: BlocBuilder<MeshCubit, MeshState>(
          builder: (context, state) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(
                DsaialapThemeExt.spaceMd,
                DsaialapThemeExt.space12,
                DsaialapThemeExt.spaceMd,
                DsaialapThemeExt.spaceLg,
              ),
              children: [
                _StatusHeader(state: state),
                const SizedBox(height: DsaialapThemeExt.spaceMd),
                _SectionLabel(l10n.nearbySectionBroadcast),
                const SizedBox(height: DsaialapThemeExt.spaceSm),
                _BroadcastCard(controller: _broadcast, onSend: _sendBroadcast),
                const SizedBox(height: DsaialapThemeExt.spaceLg),
                _SectionLabel(l10n.nearbySectionPrivate),
                const SizedBox(height: DsaialapThemeExt.spaceSm),
                if (state.peers.isEmpty)
                  _EmptyPeers(state: state)
                else
                  for (final p in state.peers) _PeerTile(peer: p),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.state});
  final MeshState state;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final l10n = AppLocalizations.of(context);
    final active = state.peers.where((p) => p.status == MeshPeerStatus.connected).length;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DsaialapThemeExt.spaceMd,
        vertical: DsaialapThemeExt.space12,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
        border: Border.all(color: tokens.mesh.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            state.scanning ? Icons.radar : Icons.radar_outlined,
            color: state.scanning ? tokens.mesh : tokens.textSecondary,
            size: 30,
          ),
          const SizedBox(width: DsaialapThemeExt.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.scanning ? l10n.nearbyScanning : l10n.nearbyNoPeers,
                  style: tokens.labelStyle.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                Text(
                  'BLE / Wi-Fi Direct • ${AppConstants.meshRangeMeters}${l10n.nearbyRangeMeters}'
                  ' • $active ${l10n.nearbyConnect}',
                  style: tokens.captionStyle,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.nearbyConnect,
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => context.read<MeshCubit>().start(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }
}

class _EmptyPeers extends StatelessWidget {
  const _EmptyPeers({required this.state});
  final MeshState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDenied = state.error != null && !state.permissionsGranted;
    if (isDenied) {
      return PermissionDeniedCard(
        icon: Icons.bluetooth_disabled_outlined,
        title: l10n.permissionDeniedTitle,
        body: l10n.permissionDeniedBody,
        actionLabel: l10n.commonRetry,
        onAction: () => context.read<MeshCubit>().start(),
      );
    }
    return EmptyStateCard(
      icon: Icons.radar_outlined,
      title: l10n.meshTitle,
      body: l10n.nearbyNoPeers,
    );
  }
}

class _BroadcastCard extends StatelessWidget {
  const _BroadcastCard({required this.controller, required this.onSend});
  final TextEditingController controller;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(DsaialapThemeExt.space12),
      decoration: BoxDecoration(
        color: tokens.mesh.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
        border: Border.all(color: tokens.mesh.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: AppInput(
              controller: controller,
              hintText: l10n.nearbySendBroadcast,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
            ),
          ),
          const SizedBox(width: DsaialapThemeExt.spaceSm),
          IconButton.filled(
            onPressed: onSend,
            style: IconButton.styleFrom(
              backgroundColor: tokens.primaryAccent,
              foregroundColor: tokens.onPrimaryAccent,
              minimumSize: const Size(48, 48),
            ),
            icon: const Icon(Icons.campaign_outlined),
            tooltip: l10n.nearbySendBroadcast,
          ),
        ],
      ),
    );
  }
}

class _PeerTile extends StatelessWidget {
  const _PeerTile({required this.peer});
  final MeshPeer peer;

  Color _statusColor(DsaialapThemeExt tokens) {
    return switch (peer.status) {
      MeshPeerStatus.discovered => tokens.textSecondary,
      MeshPeerStatus.connecting => tokens.warn,
      MeshPeerStatus.connected => tokens.mesh,
      MeshPeerStatus.dropped => tokens.danger,
    };
  }

  StatusPillTone get _statusTone {
    return switch (peer.status) {
      MeshPeerStatus.discovered => StatusPillTone.neutral,
      MeshPeerStatus.connecting => StatusPillTone.warn,
      MeshPeerStatus.connected => StatusPillTone.mesh,
      MeshPeerStatus.dropped => StatusPillTone.danger,
    };
  }

  String _statusLabel(AppLocalizations l10n) {
    return switch (peer.status) {
      MeshPeerStatus.discovered => l10n.meshScanning,
      MeshPeerStatus.connecting => l10n.meshConnecting,
      MeshPeerStatus.connected => l10n.meshConnected,
      MeshPeerStatus.dropped => l10n.meshDropped,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final color = _statusColor(tokens);
    final connected = peer.status == MeshPeerStatus.connected;
    return Container(
      margin: const EdgeInsets.only(bottom: DsaialapThemeExt.spaceSm),
      padding: const EdgeInsets.all(DsaialapThemeExt.space12),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
        border: Border.all(color: tokens.hairline),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: color.withValues(alpha: 0.16),
            child: Text(
              peer.name.isEmpty ? '?' : peer.name[0].toUpperCase(),
              style: tokens.titleStyle.copyWith(color: color),
            ),
          ),
          const SizedBox(width: DsaialapThemeExt.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        peer.name,
                        style: tokens.labelStyle.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: DsaialapThemeExt.spaceSm),
                    Text(
                      '${peer.distanceMeters}${l10n.nearbyRangeMeters}',
                      style: tokens.captionStyle,
                    ),
                  ],
                ),
                const SizedBox(height: DsaialapThemeExt.spaceXs),
                Wrap(
                  spacing: DsaialapThemeExt.spaceSm,
                  runSpacing: DsaialapThemeExt.spaceXs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(label: _statusLabel(l10n), tone: _statusTone),
                    Text('RSSI ${peer.rssi} dBm', style: tokens.captionStyle),
                  ],
                ),
                const SizedBox(height: DsaialapThemeExt.spaceSm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(DsaialapThemeExt.spaceXs),
                  child: LinearProgressIndicator(
                    value: peer.signalQuality,
                    minHeight: 5,
                    backgroundColor: tokens.surfaceRaised,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: DsaialapThemeExt.spaceSm),
          if (connected)
            AppButton(
              label: l10n.callNow,
              icon: Icons.call,
              onPressed: () {
                context.read<MeshCubit>().startCall(peer, asHost: true);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WebRtcCallScreen(
                      contactName: peer.name,
                      peerId: peer.endpointId ?? peer.id,
                    ),
                  ),
                );
              },
            )
          else
            AppButton(
              label: l10n.nearbyConnect,
              variant: AppButtonVariant.secondary,
              onPressed: () => context.read<MeshCubit>().connect(peer),
            ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return Text(
      text,
      style: tokens.labelStyle.copyWith(color: tokens.textSecondary),
    );
  }
}
