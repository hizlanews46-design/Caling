// Calls tab — transport-tagged call history + favorites routed to WebRtcCallScreen.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/theme/dsaialap_theme_ext.dart';
import '../../core/widgets/ux_primitives.dart';
import '../calls/calls_cubit.dart';
import '../calls/webrtc_call_screen.dart';
import '../settings/connection_priority.dart';
import '../settings/settings_cubit.dart';
import 'hybrid_models.dart';
import 'widgets/transport_ui.dart';

class HybridCallsScreen extends StatefulWidget {
  const HybridCallsScreen({super.key});

  @override
  State<HybridCallsScreen> createState() => _HybridCallsScreenState();
}

class _HybridCallsScreenState extends State<HybridCallsScreen> {
  @override
  void initState() {
    super.initState();
    context.read<CallsCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: BlocBuilder<CallsCubit, CallsState>(
          builder: (context, state) {
            if (state.loading) {
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  DsaialapThemeExt.spaceMd,
                  DsaialapThemeExt.spaceSm,
                  DsaialapThemeExt.spaceMd,
                  DsaialapThemeExt.spaceLg,
                ),
                itemCount: 5,
                itemBuilder: (_, __) => const SkeletonListTile(),
              );
            }
            if (state.error != null) {
              return ErrorStateCard(
                title: l10n.callsLoadErrorTitle,
                body: l10n.callsLoadErrorBody,
                retryLabel: l10n.commonRetry,
                onRetry: () => context.read<CallsCubit>().load(),
              );
            }
            if (state.calls.isEmpty) {
              return EmptyStateCard(
                icon: Icons.call_outlined,
                title: l10n.callsEmptyTitle,
                body: l10n.callsEmptyBody,
                actionLabel: l10n.callsStartCall,
                onAction: () => _openNewCallSheet(context),
              );
            }
            final favorites = state.calls.where((c) => c.favorite).toList();
            final recents = state.calls.where((c) => !c.favorite).toList();
            return RefreshIndicator(
              onRefresh: () => context.read<CallsCubit>().load(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  DsaialapThemeExt.spaceMd,
                  DsaialapThemeExt.spaceSm,
                  DsaialapThemeExt.spaceMd,
                  96,
                ),
                children: [
                  if (favorites.isNotEmpty) ...[
                    _SectionLabel(l10n.callsFavorites),
                    const SizedBox(height: DsaialapThemeExt.spaceSm),
                    for (final c in favorites) _CallTile(call: c),
                    const SizedBox(height: DsaialapThemeExt.spaceMd),
                  ],
                  _SectionLabel(l10n.callsRecents),
                  const SizedBox(height: DsaialapThemeExt.spaceSm),
                  for (final c in recents) _CallTile(call: c),
                ],
              ),
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: tokens.primaryAccent,
        foregroundColor: tokens.onPrimaryAccent,
        icon: const Icon(Icons.dialpad),
        label: Text(l10n.callsStartCall),
        onPressed: () {
          HapticFeedback.selectionClick();
          _openNewCallSheet(context);
        },
      ),
    );
  }

  void _openNewCallSheet(BuildContext context) {
    showAppBottomSheet<void>(
      context: context,
      builder: (_) => const _NewCallSheet(),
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

class _CallTile extends StatelessWidget {
  const _CallTile({required this.call});
  final CallRecord call;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final color = tokens.forTransport(call.transport.name);
    final directionIcon = call.missed
        ? Icons.call_missed_outlined
        : (call.incoming ? Icons.call_received : Icons.call_made);
    final directionText = call.missed
        ? l10n.callsMissed
        : (call.incoming ? l10n.callsIncomingDirection : l10n.callsOutgoingDirection);
    return Container(
      margin: const EdgeInsets.only(bottom: DsaialapThemeExt.spaceSm),
      padding: const EdgeInsets.symmetric(
        horizontal: DsaialapThemeExt.space12,
        vertical: DsaialapThemeExt.spaceSm,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
        border: Border.all(color: tokens.hairline),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: (call.missed ? tokens.danger : color).withValues(alpha: 0.14),
            child: Icon(
              directionIcon,
              color: call.missed ? tokens.danger : color,
              size: 20,
            ),
          ),
          const SizedBox(width: DsaialapThemeExt.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  call.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.labelStyle.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  call.durationSec == null
                      ? '$directionText • ${call.number}'
                      : '$directionText • ${call.number} • ${_fmt(call.durationSec!)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.captionStyle,
                ),
              ],
            ),
          ),
          TransportChip(transport: call.transport, dim: true),
          const SizedBox(width: DsaialapThemeExt.spaceXs),
          Semantics(
            button: true,
            label: '${l10n.callsRedial} ${call.name}',
            child: IconButton(
              tooltip: l10n.callsRedial,
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              color: call.missed ? tokens.danger : tokens.primaryAccent,
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WebRtcCallScreen(
                      contactName: call.name,
                      peerId: call.number,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.call_outlined),
            ),
          ),
        ],
      ),
    );
  }

  String _fmt(int sec) {
    final m = (sec ~/ 60).toString();
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class _NewCallSheet extends StatefulWidget {
  const _NewCallSheet();

  @override
  State<_NewCallSheet> createState() => _NewCallSheetState();
}

class _NewCallSheetState extends State<_NewCallSheet> {
  final TextEditingController _number = TextEditingController();
  ConnectionPriority _priority = ConnectionPriority.auto;

  @override
  void initState() {
    super.initState();
    _priority = context.read<SettingsCubit>().state.priority;
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _call(BuildContext context, {required bool video}) {
    final digits = _number.text.trim();
    if (digits.isEmpty) return;
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WebRtcCallScreen(
          contactName: digits,
          peerId: digits,
          video: video,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.callsStartCall,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _number,
                keyboardType: TextInputType.phone,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: '+8801XXXXXXXXX',
                  filled: true,
                  fillColor: tokens.canvas,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusMd),
                    borderSide: BorderSide(color: tokens.hairline),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.settingsConnection,
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l10n.statusInternet),
                    selected: _priority == ConnectionPriority.internetOnly ||
                        _priority == ConnectionPriority.auto,
                    onSelected: (_) => setState(() => _priority = ConnectionPriority.internetOnly),
                  ),
                  ChoiceChip(
                    label: Text(l10n.statusOfflineMesh),
                    selected: _priority == ConnectionPriority.meshOnly,
                    onSelected: (_) => setState(() => _priority = ConnectionPriority.meshOnly),
                  ),
                  ChoiceChip(
                    label: Text(l10n.statusSim),
                    selected: _priority == ConnectionPriority.simOnly,
                    onSelected: (_) => setState(() => _priority = ConnectionPriority.simOnly),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: tokens.primaryAccent,
                        foregroundColor: tokens.onPrimaryAccent,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => _call(context, video: false),
                      icon: const Icon(Icons.call),
                      label: Text(l10n.webrtcAudioCall),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.primaryAccent,
                        side: BorderSide(color: tokens.primaryAccent),
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => _call(context, video: true),
                      icon: const Icon(Icons.videocam_outlined),
                      label: Text(l10n.webrtcVideoCall),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
