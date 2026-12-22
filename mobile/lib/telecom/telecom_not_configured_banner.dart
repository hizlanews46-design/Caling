// Calm localized fallback widget shown when no telecom profile is active (§10.7, G5).
// Never crashes and never silently reroutes an encrypted app-to-app call.

import 'package:flutter/material.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../core/theme/dsaialap_theme_ext.dart';

class TelecomNotConfiguredBanner extends StatelessWidget {
  const TelecomNotConfiguredBanner({super.key, this.onTryAppCall});

  final VoidCallback? onTryAppCall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    return Card(
      color: tokens.surfaceRaised,
      margin: const EdgeInsets.all(DsaialapThemeExt.spaceMd),
      child: Padding(
        padding: const EdgeInsets.all(DsaialapThemeExt.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.settings_phone_outlined, color: tokens.textSecondary),
                const SizedBox(width: DsaialapThemeExt.spaceSm),
                Expanded(
                  child: Text(
                    l10n.telecomNotConfiguredTitle,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: DsaialapThemeExt.spaceXs),
            Text(
              l10n.telecomNotConfiguredBody,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
            ),
            if (onTryAppCall != null) ...[
              const SizedBox(height: DsaialapThemeExt.spaceSm),
              TextButton.icon(
                onPressed: onTryAppCall,
                icon: const Icon(Icons.call_outlined),
                label: Text(l10n.telecomTryAppCall),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
