import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/theme/dsaialap_theme_ext.dart';
import '../settings/settings_cubit.dart';
import 'dialer_cubit.dart';

class DialerScreen extends StatefulWidget {
  const DialerScreen({super.key});

  @override
  State<DialerScreen> createState() => _DialerScreenState();
}

class _DialerScreenState extends State<DialerScreen> {
  @override
  void initState() {
    super.initState();
    context.read<DialerCubit>().loadContacts();
  }

  Future<void> _maybePrompt(BuildContext context, DialerState state) async {
    if (!state.promptSimFallback) return;
    final l10n = AppLocalizations.of(context);
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.dialerNoInternetTitle),
        content: Text(l10n.dialerNoInternetBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.dialerCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.dialerUseSim)),
        ],
      ),
    );
    if (!context.mounted) return;
    if (go == true) {
      await context.read<DialerCubit>().confirmSimCall();
    } else {
      context.read<DialerCubit>().dismissPrompt();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    return BlocConsumer<DialerCubit, DialerState>(
      listenWhen: (p, c) => p.promptSimFallback != c.promptSimFallback && c.promptSimFallback,
      listener: _maybePrompt,
      builder: (context, state) {
        final errorText = switch (state.error) {
          'no_sim' => l10n.simNoSim,
          'no_route' => l10n.simNoRoute,
          'contacts_denied' => l10n.simPermissionDenied,
          'invalid' => l10n.dialerInvalidNumber,
          null => null,
          _ => l10n.simNoSim,
        };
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
                Container(
                  padding: const EdgeInsets.all(DsaialapThemeExt.spaceMd),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
                    border: Border.all(color: tokens.hairline),
                  ),
                  child: Column(
                    children: [
                      Text(
                        state.digits.isEmpty ? l10n.dialerTitle : state.digits,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              color: state.digits.isEmpty ? tokens.textSecondary : tokens.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                      ),
                      const SizedBox(height: DsaialapThemeExt.spaceSm),
                      Text(
                        l10n.simDualSimHint,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: tokens.textSecondary,
                            ),
                      ),
                      if (errorText != null) ...[
                        const SizedBox(height: DsaialapThemeExt.spaceSm),
                        Text(
                          errorText,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: tokens.danger, fontWeight: FontWeight.w600),
                        ),
                      ] else if (state.notice == 'sim_logged') ...[
                        const SizedBox(height: DsaialapThemeExt.spaceSm),
                        Text(
                          l10n.simHandoffLogged,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: tokens.success, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: DsaialapThemeExt.spaceMd),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 3,
                  childAspectRatio: 1.55,
                  mainAxisSpacing: DsaialapThemeExt.spaceSm,
                  crossAxisSpacing: DsaialapThemeExt.spaceSm,
                  children: [
                    for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#'])
                      Semantics(
                        button: true,
                        label: d,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: tokens.surface,
                            foregroundColor: tokens.textPrimary,
                            minimumSize: const Size(48, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusMd),
                              side: BorderSide(color: tokens.hairline),
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            context.read<DialerCubit>().pushDigit(d);
                          },
                          child: Text(
                            d,
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: DsaialapThemeExt.spaceMd),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Semantics(
                      button: true,
                      label: l10n.commonClose,
                      child: IconButton.outlined(
                        style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          context.read<DialerCubit>().backspace();
                        },
                        icon: const Icon(Icons.backspace_outlined),
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: tokens.gsm,
                        foregroundColor: Colors.black,
                        minimumSize: const Size(148, 56),
                      ),
                      onPressed: () {
                        HapticFeedback.mediumImpact();
                        final prio = context.read<SettingsCubit>().state.priority;
                        context.read<DialerCubit>().placeCall(prio);
                      },
                      icon: const Icon(Icons.call),
                      label: Text(
                        l10n.dialerCall,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: DsaialapThemeExt.spaceMd),
                ExpansionTile(
                  title: Text(l10n.dialerContacts),
                  children: [
                    SizedBox(
                      height: 180,
                      child: ListView.builder(
                        itemCount: state.contacts.length,
                        itemBuilder: (context, i) {
                          final c = state.contacts[i];
                          return ListTile(
                            title: Text(c.name),
                            subtitle: Text(c.phone),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              context.read<DialerCubit>().setNumber(c.phone);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
