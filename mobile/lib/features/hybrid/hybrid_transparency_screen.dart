// Transparency screen — "what we store and why" themed with DsaialapThemeExt.

import 'package:flutter/material.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/theme/dsaialap_theme_ext.dart';

class HybridTransparencyScreen extends StatelessWidget {
  const HybridTransparencyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.surface,
        title: Text(l10n.transparencyTitle, style: tokens.titleStyle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(DsaialapThemeExt.spaceMd),
          children: [
            Text(l10n.transparencyIntro, style: tokens.bodyStyle),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            const _TtlBadge(),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _Block(
              icon: Icons.receipt_long_outlined,
              title: l10n.transparencyCdrTitle,
              body: l10n.transparencyCdrBody,
            ),
            const SizedBox(height: DsaialapThemeExt.space12),
            _Block(
              icon: Icons.lock_outline,
              title: l10n.transparencyContentTitle,
              body: l10n.transparencyContentBody,
            ),
            const SizedBox(height: DsaialapThemeExt.space12),
            _Block(
              icon: Icons.admin_panel_settings_outlined,
              title: l10n.transparencyConsentTitle,
              body: l10n.transparencyConsentBody,
            ),
          ],
        ),
      ),
    );
  }
}

class _TtlBadge extends StatelessWidget {
  const _TtlBadge();

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DsaialapThemeExt.spaceMd,
        vertical: DsaialapThemeExt.space12,
      ),
      decoration: BoxDecoration(
        color: tokens.success.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusMd),
        border: Border.all(color: tokens.success.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(Icons.timelapse, color: tokens.success, size: 20),
          const SizedBox(width: DsaialapThemeExt.space12),
          Expanded(
            child: Text(
              AppLocalizations.of(context).transparencyTtl,
              style: tokens.labelStyle.copyWith(color: tokens.success),
            ),
          ),
        ],
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return Container(
      padding: const EdgeInsets.all(DsaialapThemeExt.spaceMd),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
        border: Border.all(color: tokens.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: tokens.primaryAccent, size: 22),
          const SizedBox(width: DsaialapThemeExt.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: tokens.titleStyle.copyWith(fontSize: 15)),
                const SizedBox(height: DsaialapThemeExt.spaceXs),
                Text(body, style: tokens.bodyStyle.copyWith(color: tokens.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
