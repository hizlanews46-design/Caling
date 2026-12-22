// Grouped SaaS-grade Settings screen:
// Account · Privacy & Security · Notifications · Calls · Language & Appearance · About.
// Every toggle has a one-line localized description. Preserves ScreenGuard and iOS honesty.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/constants.dart';
import '../../core/theme/dsaialap_theme_ext.dart';
import '../../core/transport/transport_status.dart';
import '../locale/locale_cubit.dart';
import '../locale/locale_state.dart';
import '../settings/connection_priority.dart';
import '../settings/settings_cubit.dart';
import '../business/business_tools_screen.dart';
import '../business/business_tools_service.dart';
import 'hybrid_onboarding_screen.dart';
import 'hybrid_transparency_screen.dart';

class HybridSettingsScreen extends StatelessWidget {
  const HybridSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            DsaialapThemeExt.spaceMd,
            DsaialapThemeExt.spaceSm,
            DsaialapThemeExt.spaceMd,
            DsaialapThemeExt.spaceLg,
          ),
          children: [
            _GroupCard(
              title: l10n.settingsGroupAccount,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: tokens.primary.withValues(alpha: 0.18),
                    child: Icon(Icons.person_outline, color: tokens.primaryAccent),
                  ),
                  title: Text(l10n.settingsAccountSignedIn),
                  subtitle: Text(
                    l10n.settingsAccountSub,
                    style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.waving_hand_outlined, color: tokens.primaryAccent),
                  title: Text(l10n.settingsReplayIntro),
                  subtitle: Text(
                    l10n.settingsReplayIntroSub,
                    style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                  ),
                  trailing: Icon(Icons.chevron_right, color: tokens.textSecondary),
                  onTap: () => _push(context, const HybridOnboardingScreen()),
                ),
                if (kBusinessToolsEnabled) ...[
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.storefront_outlined, color: tokens.primaryAccent),
                    title: Text(l10n.businessTitle),
                    subtitle: Text(
                      l10n.businessSub,
                      style: tokens.captionStyle,
                    ),
                    trailing: Icon(Icons.chevron_right, color: tokens.textSecondary),
                    onTap: () => _push(context, const BusinessToolsScreen()),
                  ),
                ],
              ],
            ),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _GroupCard(
              title: l10n.settingsGroupPrivacy,
              children: [
                BlocBuilder<SettingsCubit, SettingsSnapshot>(
                  builder: (context, state) => Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.settingsAppLock),
                        subtitle: Text(
                          l10n.settingsAppLockSub,
                          style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                        ),
                        value: state.appLockEnabled,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          context.read<SettingsCubit>().setAppLock(v);
                        },
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.settingsScreenSecurity),
                        subtitle: Text(
                          l10n.settingsScreenSecuritySub,
                          style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                        ),
                        value: state.screenSecurityEnabled,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          context.read<SettingsCubit>().setScreenSecurity(v);
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.privacy_tip_outlined, color: tokens.primaryAccent),
                        title: Text(l10n.settingsTransparency),
                        subtitle: Text(
                          l10n.settingsTransparencySub,
                          style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                        ),
                        trailing: Icon(Icons.chevron_right, color: tokens.textSecondary),
                        onTap: () => _push(context, const HybridTransparencyScreen()),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _GroupCard(
              title: l10n.settingsNotifications,
              children: [
                BlocBuilder<SettingsCubit, SettingsSnapshot>(
                  builder: (context, state) => Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.settingsVibrate),
                        subtitle: Text(
                          l10n.settingsVibrateSub,
                          style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                        ),
                        value: state.vibrate != VibratePattern.none,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          context.read<SettingsCubit>().setVibrate(
                                v ? VibratePattern.defaultPattern : VibratePattern.none,
                              );
                        },
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.settingsNotifPriority),
                        subtitle: Text(
                          l10n.settingsNotifPrioritySub,
                          style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                        ),
                        value: state.notificationPriority == NotificationPriority.high,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          context.read<SettingsCubit>().setNotificationPriority(
                                v ? NotificationPriority.high : NotificationPriority.defaultPriority,
                              );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _CallsGroup(),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _AppearanceGroup(),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _GroupCard(
              title: l10n.settingsGroupAbout,
              children: [
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.appName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    l10n.settingsAboutPrivacy,
                    style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.settingsAboutVersion),
                  trailing: Text(
                    '1.0.0',
                    style: TextStyle(color: tokens.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.settingsAboutMeshRange),
                  trailing: Text(
                    '~${AppConstants.meshRangeMeters} m',
                    style: TextStyle(color: tokens.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: tokens.primaryAccent,
                ),
          ),
          const SizedBox(height: DsaialapThemeExt.spaceSm),
          ...children,
        ],
      ),
    );
  }
}

class _CallsGroup extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final gsmOk = TransportCapabilities.forPlatform().supports(CallTransport.gsm);
    return _GroupCard(
      title: l10n.settingsGroupCalls,
      children: [
        BlocBuilder<SettingsCubit, SettingsSnapshot>(
          builder: (context, state) {
            final rows = <(ConnectionPriority, String, String, bool)>[
              (ConnectionPriority.auto, l10n.settingsPriorityAuto, l10n.settingsPriorityAutoSub, true),
              (ConnectionPriority.meshOnly, l10n.settingsPriorityMesh, l10n.settingsPriorityMeshSub, true),
              (ConnectionPriority.internetOnly, l10n.settingsPriorityInternet, l10n.settingsPriorityInternetSub, true),
              (ConnectionPriority.simOnly, l10n.settingsPrioritySim, l10n.settingsPrioritySimSub, gsmOk),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (p, label, sub, enabled) in rows)
                  ListTile(
                    enabled: enabled,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      state.priority == p ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: enabled ? tokens.primaryAccent : tokens.textSecondary,
                    ),
                    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      sub,
                      style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                    ),
                    onTap: enabled
                        ? () {
                            HapticFeedback.selectionClick();
                            context.read<SettingsCubit>().setPriority(p);
                          }
                        : null,
                  ),
                if (!gsmOk)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l10n.settingsIosNoGsm,
                      style: TextStyle(fontSize: 12, color: tokens.warn),
                    ),
                  ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.settingsDataSaver),
                  subtitle: Text(
                    l10n.settingsDataSaverSub,
                    style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                  ),
                  value: state.dataSaver,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    context.read<SettingsCubit>().setDataSaver(v);
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.settingsBatterySaver),
                  subtitle: Text(
                    '${l10n.settingsBatterySaverSub} (${state.meshDiscoverySeconds}s)',
                    style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                  ),
                  value: state.batterySaver,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    context.read<SettingsCubit>().setBatterySaver(v);
                  },
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AppearanceGroup extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    return _GroupCard(
      title: l10n.settingsGroupAppearance,
      children: [
        Text(
          l10n.settingsLanguage,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tokens.textSecondary),
        ),
        const SizedBox(height: DsaialapThemeExt.spaceSm),
        BlocBuilder<LocaleCubit, LocaleState>(
          builder: (context, state) {
            return SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'en', label: Text(l10n.settingsEnglish)),
                  ButtonSegment(value: 'bn', label: Text(l10n.settingsBengali)),
                ],
                selected: {state.locale.languageCode},
                onSelectionChanged: (s) {
                  HapticFeedback.selectionClick();
                  context.read<LocaleCubit>().setLocale(Locale(s.first));
                },
              ),
            );
          },
        ),
        const SizedBox(height: DsaialapThemeExt.spaceMd),
        Text(
          l10n.settingsTheme,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tokens.textSecondary),
        ),
        const SizedBox(height: DsaialapThemeExt.spaceSm),
        BlocBuilder<SettingsCubit, SettingsSnapshot>(
          builder: (context, state) {
            return SizedBox(
              width: double.infinity,
              child: SegmentedButton<AppThemeChoice>(
                segments: [
                  ButtonSegment(value: AppThemeChoice.system, label: Text(l10n.settingsThemeSystem)),
                  ButtonSegment(value: AppThemeChoice.light, label: Text(l10n.settingsThemeLight)),
                  ButtonSegment(value: AppThemeChoice.dark, label: Text(l10n.settingsThemeDark)),
                ],
                selected: {state.themeChoice},
                onSelectionChanged: (s) {
                  HapticFeedback.selectionClick();
                  context.read<SettingsCubit>().setThemeChoice(s.first);
                },
              ),
            );
          },
        ),
      ],
    );
  }
}
