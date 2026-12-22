import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/theme/dsaialap_theme_ext.dart';
import '../../core/widgets/ux_primitives.dart';
import 'business_tools_service.dart';

class BusinessToolsScreen extends StatefulWidget {
  const BusinessToolsScreen({super.key, this.store});

  final BusinessToolsStore? store;

  @override
  State<BusinessToolsScreen> createState() => _BusinessToolsScreenState();
}

class _BusinessToolsScreenState extends State<BusinessToolsScreen> {
  late final BusinessToolsStore _store = widget.store ?? BusinessToolsStore();
  late final TextEditingController _name = TextEditingController();
  late final TextEditingController _about = TextEditingController();
  late final TextEditingController _shortcut = TextEditingController();
  late final TextEditingController _replyText = TextEditingController();
  late final TextEditingController _labelName = TextEditingController();
  late final TextEditingController _awayText = TextEditingController();
  late final TextEditingController _greetingText = TextEditingController();
  late final TextEditingController _broadcast = TextEditingController();
  String _selectedTone = 'info';

  static const _tones = ['info', 'success', 'warn', 'mesh', 'voip', 'danger'];

  @override
  void initState() {
    super.initState();
    _store.addListener(_syncControllers);
    if (!_store.loaded) {
      _store.load();
    } else {
      _syncControllers();
    }
  }

  void _syncControllers() {
    final s = _store.state;
    if (_name.text.isEmpty && s.businessName.isNotEmpty) _name.text = s.businessName;
    if (_about.text.isEmpty && s.businessAbout.isNotEmpty) _about.text = s.businessAbout;
    if (_awayText.text.isEmpty && s.awayMessage.isNotEmpty) _awayText.text = s.awayMessage;
    if (_greetingText.text.isEmpty && s.greetingMessage.isNotEmpty) {
      _greetingText.text = s.greetingMessage;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _store.removeListener(_syncControllers);
    if (widget.store == null) _store.dispose();
    _name.dispose();
    _about.dispose();
    _shortcut.dispose();
    _replyText.dispose();
    _labelName.dispose();
    _awayText.dispose();
    _greetingText.dispose();
    _broadcast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final s = _store.state;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(l10n.businessTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(DsaialapThemeExt.spaceMd),
          children: [
            _SectionCard(
              title: l10n.businessProfileTitle,
              children: [
                AppInput(controller: _name, hintText: l10n.businessProfileName),
                const SizedBox(height: DsaialapThemeExt.spaceSm),
                AppInput(controller: _about, hintText: l10n.businessProfileAbout, maxLines: 2),
                const SizedBox(height: DsaialapThemeExt.space12),
                AppButton(
                  label: l10n.commonSave,
                  icon: Icons.check,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _store.updateProfile(name: _name.text, about: _about.text);
                    showAppSnackBar(context, l10n.commonSave);
                  },
                ),
              ],
            ),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _SectionCard(
              title: '${l10n.businessQuickReplies} (${s.quickReplies.length}/${BusinessToolsSnapshot.maxQuickReplies})',
              subtitle: l10n.businessQuickRepliesHint,
              children: [
                AppInput(controller: _shortcut, hintText: l10n.businessQuickReplyShortcut),
                const SizedBox(height: DsaialapThemeExt.spaceSm),
                AppInput(controller: _replyText, hintText: l10n.businessQuickReplyMessage, maxLines: 2),
                const SizedBox(height: DsaialapThemeExt.space12),
                AppButton(
                  label: l10n.commonSave,
                  icon: Icons.add,
                  onPressed: () async {
                    final ok = await _store.addQuickReply(_shortcut.text, _replyText.text);
                    if (!context.mounted) return;
                    if (!ok) {
                      showAppSnackBar(context, l10n.businessQuickReplyLimit);
                      return;
                    }
                    _shortcut.clear();
                    _replyText.clear();
                  },
                ),
                if (s.quickReplies.isNotEmpty) ...[
                  const SizedBox(height: DsaialapThemeExt.space12),
                  for (final r in s.quickReplies)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('/${r.shortcut}', style: tokens.labelStyle.copyWith(color: tokens.primaryAccent)),
                      subtitle: Text(r.text, style: tokens.captionStyle),
                      trailing: IconButton(
                        tooltip: l10n.commonDismiss,
                        onPressed: () => _store.removeQuickReply(r.shortcut),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                ],
              ],
            ),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _SectionCard(
              title: l10n.businessLabels,
              subtitle: l10n.businessLabelsHint,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppInput(controller: _labelName, hintText: l10n.businessLabelAdd),
                    ),
                    const SizedBox(width: DsaialapThemeExt.spaceSm),
                    AppButton(
                      label: l10n.businessLabelAdd,
                      icon: Icons.label_outline,
                      onPressed: () {
                        if (_labelName.text.trim().isEmpty) return;
                        _store.addLabel(_labelName.text, tone: _selectedTone);
                        _labelName.clear();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: DsaialapThemeExt.spaceSm),
                Wrap(
                  spacing: DsaialapThemeExt.spaceSm,
                  runSpacing: DsaialapThemeExt.spaceSm,
                  children: [
                    for (final tone in _tones)
                      ChoiceChip(
                        label: Text(tone),
                        selected: _selectedTone == tone,
                        onSelected: (_) => setState(() => _selectedTone = tone),
                      ),
                  ],
                ),
                if (s.labels.isNotEmpty) ...[
                  const SizedBox(height: DsaialapThemeExt.space12),
                  Wrap(
                    spacing: DsaialapThemeExt.spaceSm,
                    runSpacing: DsaialapThemeExt.spaceSm,
                    children: [
                      for (final label in s.labels)
                        InputChip(
                          label: Text(label.name),
                          avatar: Icon(Icons.circle, size: 12, color: _toneColor(tokens, label.tone)),
                          onDeleted: () => _store.removeLabel(label.id),
                        ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _SectionCard(
              title: '${l10n.businessAwayMessage} & ${l10n.businessGreetingMessage}',
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.businessAwayEnabled, style: tokens.labelStyle),
                  value: s.awayEnabled,
                  onChanged: (v) => _store.updateAwayMessage(enabled: v, message: _awayText.text),
                ),
                AppInput(controller: _awayText, hintText: l10n.businessAwayMessage, maxLines: 2),
                const SizedBox(height: DsaialapThemeExt.space12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.businessGreetingEnabled, style: tokens.labelStyle),
                  value: s.greetingEnabled,
                  onChanged: (v) => _store.updateGreetingMessage(enabled: v, message: _greetingText.text),
                ),
                AppInput(controller: _greetingText, hintText: l10n.businessGreetingMessage, maxLines: 2),
                const SizedBox(height: DsaialapThemeExt.space12),
                AppButton(
                  label: l10n.commonSave,
                  icon: Icons.check,
                  variant: AppButtonVariant.secondary,
                  onPressed: () {
                    _store.updateAwayMessage(enabled: s.awayEnabled, message: _awayText.text);
                    _store.updateGreetingMessage(enabled: s.greetingEnabled, message: _greetingText.text);
                    showAppSnackBar(context, l10n.commonSave);
                  },
                ),
              ],
            ),
            const SizedBox(height: DsaialapThemeExt.spaceMd),
            _SectionCard(
              title: '${l10n.businessBroadcastTitle} (${s.broadcastRecipients.length}/${BusinessToolsSnapshot.maxBroadcastRecipients})',
              subtitle: l10n.businessBroadcastConsent,
              children: [
                OfflineBanner(
                  message: l10n.businessBroadcastConsent,
                  icon: Icons.verified_user_outlined,
                  isWarning: false,
                ),
                Row(
                  children: [
                    Expanded(
                      child: AppInput(
                        controller: _broadcast,
                        hintText: '+8801XXXXXXXXX',
                        keyboardType: TextInputType.phone,
                      ),
                    ),
                    const SizedBox(width: DsaialapThemeExt.spaceSm),
                    AppButton(
                      label: l10n.businessBroadcastAdd,
                      icon: Icons.person_add_outlined,
                      onPressed: () async {
                        final ok = await _store.addBroadcastRecipient(_broadcast.text);
                        if (!context.mounted) return;
                        if (!ok) {
                          showAppSnackBar(context, l10n.businessBroadcastCapError);
                          return;
                        }
                        _broadcast.clear();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: DsaialapThemeExt.spaceSm),
                if (s.broadcastRecipients.isEmpty)
                  Text(l10n.businessBroadcastEmpty, style: tokens.captionStyle)
                else
                  Wrap(
                    spacing: DsaialapThemeExt.spaceSm,
                    runSpacing: DsaialapThemeExt.spaceSm,
                    children: [
                      for (final r in s.broadcastRecipients)
                        InputChip(
                          label: Text(r),
                          onDeleted: () => _store.removeBroadcastRecipient(r),
                        ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _toneColor(DsaialapThemeExt tokens, String tone) => switch (tone) {
        'success' => tokens.success,
        'warn' => tokens.warn,
        'danger' => tokens.danger,
        'mesh' => tokens.mesh,
        'voip' => tokens.voip,
        _ => tokens.info,
      };
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    this.subtitle,
    required this.children,
  });

  final String title;
  final String? subtitle;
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
          Text(title, style: tokens.titleStyle.copyWith(fontSize: 16)),
          if (subtitle != null) ...[
            const SizedBox(height: DsaialapThemeExt.spaceXs),
            Text(subtitle!, style: tokens.captionStyle),
          ],
          const SizedBox(height: DsaialapThemeExt.space12),
          ...children,
        ],
      ),
    );
  }
}
