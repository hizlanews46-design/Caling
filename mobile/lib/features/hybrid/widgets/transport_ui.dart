// Reusable honest-transport UI atoms backed by DsaialapThemeExt tokens.

import 'package:flutter/material.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../../core/theme/dsaialap_theme_ext.dart';
import '../../../core/transport/transport_status.dart';
import '../hybrid_models.dart';

Color transportColor(BuildContext context, CallTransport transport) {
  final tokens = DsaialapThemeExt.of(context);
  return switch (transport) {
    CallTransport.mesh => tokens.mesh,
    CallTransport.voip => tokens.voip,
    CallTransport.gsm => tokens.gsm,
  };
}

String transportLabel(BuildContext context, CallTransport transport) {
  final l10n = AppLocalizations.of(context);
  return switch (transport) {
    CallTransport.mesh => l10n.transportMesh,
    CallTransport.voip => l10n.transportVoip,
    CallTransport.gsm => l10n.transportGsm,
  };
}

/// Small transport badge paired with an explicit icon and label.
class TransportChip extends StatelessWidget {
  const TransportChip({super.key, required this.transport, this.dim = false});

  final CallTransport transport;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final color = transportColor(context, transport);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: DsaialapThemeExt.spaceSm, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dim ? 0.10 : 0.16),
        borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusFull),
        border: Border.all(color: color.withValues(alpha: dim ? 0.4 : 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.sensors, size: 11, color: color.withValues(alpha: dim ? 0.75 : 1)),
          const SizedBox(width: DsaialapThemeExt.spaceXs),
          Text(
            transportLabel(context, transport),
            style: tokens.captionStyle.copyWith(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Honest delivery ticks for an outgoing message.
class DeliveryTicks extends StatelessWidget {
  const DeliveryTicks({super.key, required this.state});

  final DeliveryState state;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return switch (state) {
      DeliveryState.pending => SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 1.6,
            valueColor: AlwaysStoppedAnimation<Color>(tokens.warn),
          ),
        ),
      DeliveryState.sent => Icon(Icons.check, size: 14, color: tokens.textSecondary),
      DeliveryState.delivered => Icon(Icons.done_all, size: 14, color: tokens.textSecondary),
      DeliveryState.read => Icon(Icons.done_all, size: 14, color: tokens.info),
    };
  }
}

String deliveredCaption(BuildContext context, HybridMessage message) {
  final l10n = AppLocalizations.of(context);
  if (message.state == DeliveryState.pending) {
    return message.pendingReason ?? l10n.deliveredPending;
  }
  return switch (message.state) {
    DeliveryState.read => l10n.readBadge,
    DeliveryState.delivered => switch (message.transport) {
        CallTransport.mesh => l10n.deliveredViaMesh,
        CallTransport.voip => l10n.deliveredViaVoip,
        CallTransport.gsm => l10n.deliveredViaGsm,
        null => l10n.deliveredSent,
      },
    _ => l10n.deliveredSent,
  };
}

/// Live strip shown while a call/message leg is active.
class LiveTransportStrip extends StatelessWidget {
  const LiveTransportStrip({super.key, required this.controller, this.trailing});

  final TransportStatusController controller;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return ValueListenableBuilder<TransportSnapshot>(
      valueListenable: controller,
      builder: (context, snapshot, _) {
        final active = snapshot.activeTransport;
        if (active == null || snapshot.activity == TransportActivity.idle) {
          return const SizedBox.shrink();
        }
        final color = transportColor(context, active);
        final falling = snapshot.activity == TransportActivity.fallbackInProgress;
        final accent = falling ? tokens.warn : color;
        return Container(
          margin: const EdgeInsets.fromLTRB(
            DsaialapThemeExt.spaceMd,
            DsaialapThemeExt.spaceXs,
            DsaialapThemeExt.spaceMd,
            DsaialapThemeExt.spaceXs,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: DsaialapThemeExt.space12,
            vertical: DsaialapThemeExt.spaceSm,
          ),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusMd),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              if (falling)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(tokens.warn),
                  ),
                )
              else
                Icon(Icons.wifi_tethering, size: 14, color: accent),
              const SizedBox(width: DsaialapThemeExt.spaceSm),
              Expanded(
                child: Text(
                  falling
                      ? AppLocalizations.of(context).inCallFallback
                      : '${transportLabel(context, active)} • ${AppLocalizations.of(context).inCallHops} ${snapshot.hops}',
                  style: tokens.captionStyle.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        );
      },
    );
  }
}
