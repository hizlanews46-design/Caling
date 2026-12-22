import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/dsaialap_theme_ext.dart';

enum AppButtonVariant { primary, secondary, danger }

enum StatusPillTone { neutral, success, warn, danger, info, mesh, voip, gsm }

enum CallQualityLevel { good, fair, poor }

/// Primary, secondary, or destructive button meeting >= 48dp touch targets and contrast rules.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.primary,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final Widget button = switch (variant) {
      AppButtonVariant.primary => FilledButton.icon(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: tokens.primaryAccent,
            foregroundColor: tokens.onPrimaryAccent,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusMd),
            ),
          ),
          icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18),
          label: Text(label, style: tokens.labelStyle.copyWith(color: tokens.onPrimaryAccent)),
        ),
      AppButtonVariant.secondary => OutlinedButton.icon(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: tokens.textPrimary,
            side: BorderSide(color: tokens.borderStrong),
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusMd),
            ),
          ),
          icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18),
          label: Text(label, style: tokens.labelStyle),
        ),
      AppButtonVariant.danger => FilledButton.icon(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: tokens.danger,
            foregroundColor: tokens.onDanger,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusMd),
            ),
          ),
          icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18),
          label: Text(label, style: tokens.labelStyle.copyWith(color: tokens.onDanger)),
        ),
    };
    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Consistent text input wrapper with strong accessible border contrast (>= 3:1).
class AppInput extends StatelessWidget {
  const AppInput({
    super.key,
    required this.controller,
    required this.hintText,
    this.labelText,
    this.prefixIcon,
    this.suffixIcon,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.maxLines = 1,
    this.obscureText = false,
    this.autofocus = false,
    this.enablePrivacyMode = false,
  });

  final TextEditingController controller;
  final String hintText;
  final String? labelText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int maxLines;
  final bool obscureText;
  final bool autofocus;
  final bool enablePrivacyMode;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final radius = BorderRadius.circular(DsaialapThemeExt.radiusMd);
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      maxLines: maxLines,
      obscureText: obscureText,
      autofocus: autofocus,
      enableSuggestions: !enablePrivacyMode,
      autocorrect: !enablePrivacyMode,
      enableIMEPersonalizedLearning: !enablePrivacyMode,
      smartDashesType: enablePrivacyMode ? SmartDashesType.disabled : SmartDashesType.enabled,
      smartQuotesType: enablePrivacyMode ? SmartQuotesType.disabled : SmartQuotesType.enabled,
      style: tokens.bodyStyle,
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        hintStyle: tokens.bodyStyle.copyWith(color: tokens.textSecondary),
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, color: tokens.textSecondary),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: tokens.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DsaialapThemeExt.space12,
          vertical: DsaialapThemeExt.space12,
        ),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: tokens.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: tokens.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: tokens.primaryAccent, width: 1.5),
        ),
      ),
    );
  }
}

/// High-contrast unread count badge capped at `99+`.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final tokens = DsaialapThemeExt.of(context);
    final label = count > 99 ? '99+' : '$count';
    return Semantics(
      label: '$label unread',
      child: Container(
        constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.primaryAccent,
          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusFull),
        ),
        child: Text(
          label,
          style: tokens.captionStyle.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: tokens.onPrimaryAccent,
          ),
        ),
      ),
    );
  }
}

/// Semantic status indicator pill (always icon + text, never hue-only).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.tone = StatusPillTone.neutral,
    this.icon,
  });

  final String label;
  final StatusPillTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final fg = switch (tone) {
      StatusPillTone.success => tokens.success,
      StatusPillTone.warn => tokens.warn,
      StatusPillTone.danger => tokens.danger,
      StatusPillTone.info => tokens.info,
      StatusPillTone.mesh => tokens.mesh,
      StatusPillTone.voip => tokens.voip,
      StatusPillTone.gsm => tokens.gsm,
      StatusPillTone.neutral => tokens.textSecondary,
    };
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: DsaialapThemeExt.spaceSm,
          vertical: DsaialapThemeExt.spaceXs,
        ),
        decoration: BoxDecoration(
          color: fg.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusFull),
          border: Border.all(color: fg.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: fg),
              const SizedBox(width: DsaialapThemeExt.spaceXs),
            ],
            Text(
              label,
              style: tokens.captionStyle.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Circular call control button (>= 60dp target) with semantic label.
class CallControlButton extends StatelessWidget {
  const CallControlButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final bg = destructive
        ? tokens.danger
        : (active ? tokens.primaryAccent : tokens.surfaceRaised);
    final fg = destructive
        ? tokens.onDanger
        : (active ? tokens.onPrimaryAccent : tokens.textPrimary);
    return Semantics(
      button: true,
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filled(
            onPressed: () {
              if (destructive) {
                HapticFeedback.heavyImpact();
              } else {
                HapticFeedback.selectionClick();
              }
              onTap();
            },
            style: IconButton.styleFrom(
              backgroundColor: bg,
              foregroundColor: fg,
              minimumSize: const Size(64, 64),
              side: (!destructive && !active) ? BorderSide(color: tokens.hairline) : BorderSide.none,
            ),
            icon: Icon(icon, size: 26),
          ),
          const SizedBox(height: DsaialapThemeExt.spaceXs),
          Text(label, style: tokens.captionStyle.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Calm message bubble using semantic tokens.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.text,
    required this.mine,
    required this.timestamp,
    this.header,
    this.trailingStatus,
    this.pendingCaption,
  });

  final String text;
  final bool mine;
  final String timestamp;
  final Widget? header;
  final Widget? trailingStatus;
  final String? pendingCaption;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final bg = mine ? tokens.bubbleMine : tokens.bubbleOther;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DsaialapThemeExt.spaceXs),
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (header != null) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: DsaialapThemeExt.spaceXs),
              child: header!,
            ),
          ],
          Container(
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
            padding: const EdgeInsets.symmetric(
              horizontal: DsaialapThemeExt.space12,
              vertical: DsaialapThemeExt.spaceSm,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(DsaialapThemeExt.radiusLg),
                topRight: const Radius.circular(DsaialapThemeExt.radiusLg),
                bottomLeft: Radius.circular(mine ? DsaialapThemeExt.radiusLg : DsaialapThemeExt.spaceXs),
                bottomRight: Radius.circular(mine ? DsaialapThemeExt.spaceXs : DsaialapThemeExt.radiusLg),
              ),
              border: Border.all(color: tokens.hairline),
            ),
            child: Text(text, style: tokens.bodyStyle),
          ),
          Padding(
            padding: const EdgeInsets.only(top: DsaialapThemeExt.spaceXs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(timestamp, style: tokens.captionStyle),
                if (trailingStatus != null) ...[
                  const SizedBox(width: DsaialapThemeExt.spaceXs),
                  trailingStatus!,
                ],
              ],
            ),
          ),
          if (pendingCaption != null)
            Padding(
              padding: const EdgeInsets.only(top: DsaialapThemeExt.spaceXs),
              child: Text(
                pendingCaption!,
                style: tokens.captionStyle.copyWith(
                  color: tokens.warn,
                  fontStyle: FontStyle.italic,
                ),
                textAlign: mine ? TextAlign.end : TextAlign.start,
              ),
            ),
        ],
      ),
    );
  }
}

/// Calm chat conversation list tile supporting pinned state, labels, typing indicator, and unread badge.
class ChatListTile extends StatelessWidget {
  const ChatListTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.timeLabel = '',
    this.unread = 0,
    this.pinned = false,
    this.muted = false,
    this.online = false,
    this.subtitleIcon,
    this.trailingStatus,
    this.tags = const [],
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String timeLabel;
  final int unread;
  final bool pinned;
  final bool muted;
  final bool online;
  final IconData? subtitleIcon;
  final Widget? trailingStatus;
  final List<Widget> tags;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return Semantics(
      button: true,
      label: title,
      child: Material(
        color: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
          side: BorderSide(color: pinned ? tokens.primaryAccent.withValues(alpha: 0.4) : tokens.hairline),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.all(DsaialapThemeExt.space12),
            child: Row(
              children: [
                Stack(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: tokens.primaryAccent.withValues(alpha: 0.14),
                      child: Text(
                        title.isEmpty ? '?' : title[0].toUpperCase(),
                        style: tokens.titleStyle.copyWith(color: tokens.primaryAccent),
                      ),
                    ),
                    if (online)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: tokens.success,
                            shape: BoxShape.circle,
                            border: Border.all(color: tokens.surface, width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: DsaialapThemeExt.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (pinned) ...[
                            Icon(Icons.push_pin_outlined, size: 14, color: tokens.primaryAccent),
                            const SizedBox(width: DsaialapThemeExt.spaceXs),
                          ],
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.labelStyle.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (muted) ...[
                            const SizedBox(width: DsaialapThemeExt.spaceXs),
                            Icon(Icons.volume_off_outlined, size: 14, color: tokens.textSecondary),
                          ],
                        ],
                      ),
                      const SizedBox(height: DsaialapThemeExt.spaceXs),
                      Row(
                        children: [
                          if (trailingStatus != null) ...[
                            trailingStatus!,
                            const SizedBox(width: DsaialapThemeExt.spaceXs),
                          ],
                          if (subtitleIcon != null) ...[
                            Icon(subtitleIcon, size: 13, color: tokens.textSecondary),
                            const SizedBox(width: DsaialapThemeExt.spaceXs),
                          ],
                          Expanded(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.captionStyle,
                            ),
                          ),
                        ],
                      ),
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: DsaialapThemeExt.spaceXs),
                        Wrap(
                          spacing: DsaialapThemeExt.spaceXs,
                          runSpacing: DsaialapThemeExt.spaceXs,
                          children: tags,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: DsaialapThemeExt.spaceSm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (timeLabel.isNotEmpty)
                      Text(timeLabel, style: tokens.captionStyle),
                    if (unread > 0) ...[
                      const SizedBox(height: DsaialapThemeExt.spaceXs),
                      UnreadBadge(count: unread),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Consistent rounded bottom sheet container with drag handle.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final tokens = DsaialapThemeExt.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: tokens.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(DsaialapThemeExt.radiusLg),
      ),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          DsaialapThemeExt.spaceMd,
          DsaialapThemeExt.spaceSm,
          DsaialapThemeExt.spaceMd,
          DsaialapThemeExt.spaceMd + MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: DsaialapThemeExt.spaceMd),
                decoration: BoxDecoration(
                  color: tokens.borderStrong,
                  borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusFull),
                ),
              ),
              builder(ctx),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Calm floating snackbar helper.
void showAppSnackBar(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: (actionLabel != null && onAction != null)
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
    );
}

/// Subtle animated skeleton row matching list tile geometry; respects reduce-motion.
class SkeletonListTile extends StatefulWidget {
  const SkeletonListTile({super.key});

  @override
  State<SkeletonListTile> createState() => _SkeletonListTileState();
}

class _SkeletonListTileState extends State<SkeletonListTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disable) {
      _controller.stop();
      _controller.value = 0.7;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.9).animate(_controller),
      child: Container(
        margin: const EdgeInsets.only(bottom: DsaialapThemeExt.spaceSm),
        padding: const EdgeInsets.all(DsaialapThemeExt.spaceMd),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
          border: Border.all(color: tokens.hairline),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: tokens.surfaceRaised,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: DsaialapThemeExt.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 14,
                    width: 140,
                    decoration: BoxDecoration(
                      color: tokens.surfaceRaised,
                      borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusSm),
                    ),
                  ),
                  const SizedBox(height: DsaialapThemeExt.spaceSm),
                  Container(
                    height: 11,
                    width: 200,
                    decoration: BoxDecoration(
                      color: tokens.surfaceRaised,
                      borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusSm),
                    ),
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

/// Calm, actionable empty state card with proper contrast and touch targets.
class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DsaialapThemeExt.spaceLg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: tokens.surfaceRaised,
                  shape: BoxShape.circle,
                  border: Border.all(color: tokens.hairline),
                ),
                child: Icon(icon, size: 30, color: tokens.primaryAccent),
              ),
              const SizedBox(height: DsaialapThemeExt.spaceMd),
              Text(title, textAlign: TextAlign.center, style: tokens.titleStyle),
              const SizedBox(height: DsaialapThemeExt.spaceSm),
              Text(
                body,
                textAlign: TextAlign.center,
                style: tokens.bodyStyle.copyWith(color: tokens.textSecondary),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: DsaialapThemeExt.spaceMd),
                AppButton(
                  label: actionLabel!,
                  icon: Icons.add,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Calm error state card with explicit retry button.
class ErrorStateCard extends StatelessWidget {
  const ErrorStateCard({
    super.key,
    required this.title,
    required this.body,
    required this.retryLabel,
    required this.onRetry,
  });

  final String title;
  final String body;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DsaialapThemeExt.spaceLg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: tokens.danger.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(color: tokens.danger.withValues(alpha: 0.4)),
                ),
                child: Icon(Icons.error_outline, size: 30, color: tokens.danger),
              ),
              const SizedBox(height: DsaialapThemeExt.spaceMd),
              Text(title, textAlign: TextAlign.center, style: tokens.titleStyle),
              const SizedBox(height: DsaialapThemeExt.spaceSm),
              Text(
                body,
                textAlign: TextAlign.center,
                style: tokens.bodyStyle.copyWith(color: tokens.textSecondary),
              ),
              const SizedBox(height: DsaialapThemeExt.spaceMd),
              AppButton(
                label: retryLabel,
                icon: Icons.refresh,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Permission denied card with honest explanation and optional fallback action.
class PermissionDeniedCard extends StatelessWidget {
  const PermissionDeniedCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(DsaialapThemeExt.spaceMd),
      decoration: BoxDecoration(
        color: tokens.warn.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
        border: Border.all(color: tokens.warn.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: tokens.warn),
          const SizedBox(height: DsaialapThemeExt.spaceSm),
          Text(title, textAlign: TextAlign.center, style: tokens.titleStyle),
          const SizedBox(height: DsaialapThemeExt.spaceXs),
          Text(
            body,
            textAlign: TextAlign.center,
            style: tokens.bodyStyle.copyWith(color: tokens.textSecondary),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: DsaialapThemeExt.space12),
            AppButton(
              label: actionLabel!,
              icon: Icons.settings_outlined,
              variant: AppButtonVariant.secondary,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

/// Subtle offline / reconnecting banner explaining queued local-first behavior.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({
    super.key,
    required this.message,
    this.icon = Icons.wifi_off_outlined,
    this.isWarning = true,
  });

  final String message;
  final IconData icon;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final accent = isWarning ? tokens.warn : tokens.info;
    return Semantics(
      liveRegion: true,
      label: message,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(
          DsaialapThemeExt.spaceMd,
          DsaialapThemeExt.spaceXs,
          DsaialapThemeExt.spaceMd,
          DsaialapThemeExt.spaceSm,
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
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: DsaialapThemeExt.spaceSm),
            Expanded(
              child: Text(
                message,
                style: tokens.captionStyle.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 3-bar call quality indicator paired with an explicit text label (never hue-only).
class CallQualityIndicator extends StatelessWidget {
  const CallQualityIndicator({
    super.key,
    required this.level,
    required this.label,
  });

  final CallQualityLevel level;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final activeBars = switch (level) {
      CallQualityLevel.good => 3,
      CallQualityLevel.fair => 2,
      CallQualityLevel.poor => 1,
    };
    final color = switch (level) {
      CallQualityLevel.good => tokens.success,
      CallQualityLevel.fair => tokens.warn,
      CallQualityLevel.poor => tokens.danger,
    };
    return Semantics(
      label: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(3, (i) {
              final active = i < activeBars;
              return Container(
                width: 4,
                height: 6.0 + (i * 4.0),
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(
                  color: active ? color : tokens.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              );
            }),
          ),
          const SizedBox(width: DsaialapThemeExt.spaceXs),
          Text(
            label,
            style: tokens.captionStyle.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
