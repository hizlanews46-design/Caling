// 3-screen skippable first-run onboarding localized in en/bn and themed with DsaialapThemeExt.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/dsaialap_theme_ext.dart';
import '../../core/transport/transport_status.dart';
import '../../core/widgets/ux_primitives.dart';

class HybridOnboardingScreen extends StatefulWidget {
  const HybridOnboardingScreen({super.key});

  static const String seenKey = 'onboarding_seen_v1';

  @override
  State<HybridOnboardingScreen> createState() => _HybridOnboardingScreenState();
}

class _HybridOnboardingScreenState extends State<HybridOnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    HapticFeedback.selectionClick();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(HybridOnboardingScreen.seenKey, true);
    if (mounted) Navigator.of(context).pop();
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_page >= 2) {
      _finish();
      return;
    }
    _controller.animateToPage(
      _page + 1,
      duration: DsaialapThemeExt.motionDuration(context, DsaialapThemeExt.motionNormal),
      curve: DsaialapThemeExt.motionCurve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final gsmOk = TransportCapabilities.forPlatform().supports(CallTransport.gsm);

    final steps = <_StepData>[
      _StepData(
        icon: Icons.radar,
        color: tokens.mesh,
        title: l10n.onboardingStep1Title,
        body: l10n.onboardingStep1Body,
      ),
      _StepData(
        icon: Icons.lock_outline,
        color: tokens.voip,
        title: l10n.onboardingStep2Title,
        body: l10n.onboardingStep2Body,
      ),
      _StepData(
        icon: Icons.sim_card_outlined,
        color: tokens.gsm,
        title: l10n.onboardingStep3Title,
        body: gsmOk ? l10n.onboardingStep3Body : '${l10n.onboardingStep3Body}\n\n${l10n.settingsIosNoGsm}',
      ),
    ];

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(l10n.appName, style: tokens.titleStyle),
        actions: [
          TextButton(
            onPressed: _finish,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: Text(
              l10n.onboardingSkip,
              style: tokens.labelStyle.copyWith(color: tokens.textSecondary),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: steps.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => _OnboardingSlide(data: steps[i]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DsaialapThemeExt.spaceLg,
                DsaialapThemeExt.spaceSm,
                DsaialapThemeExt.spaceLg,
                DsaialapThemeExt.spaceLg,
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(steps.length, (i) {
                      final active = i == _page;
                      return AnimatedContainer(
                        duration: DsaialapThemeExt.motionDuration(context, DsaialapThemeExt.motionFast),
                        curve: DsaialapThemeExt.motionCurve,
                        margin: const EdgeInsets.symmetric(horizontal: DsaialapThemeExt.spaceXs),
                        width: active ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active ? tokens.primaryAccent : tokens.borderStrong,
                          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusFull),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: DsaialapThemeExt.spaceMd),
                  AppButton(
                    label: _page == steps.length - 1 ? l10n.onboardingStart : l10n.onboardingNext,
                    icon: _page == steps.length - 1 ? Icons.check : Icons.arrow_forward,
                    expanded: true,
                    onPressed: _next,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepData {
  const _StepData({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String body;
}

class _OnboardingSlide extends StatelessWidget {
  const _OnboardingSlide({required this.data});
  final _StepData data;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(DsaialapThemeExt.spaceLg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: data.color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(color: data.color.withValues(alpha: 0.45)),
                ),
                child: Icon(data.icon, size: 42, color: data.color),
              ),
              const SizedBox(height: DsaialapThemeExt.spaceLg),
              Text(data.title, textAlign: TextAlign.center, style: tokens.displayStyle),
              const SizedBox(height: DsaialapThemeExt.space12),
              Text(
                data.body,
                textAlign: TextAlign.center,
                style: tokens.bodyStyle.copyWith(color: tokens.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
