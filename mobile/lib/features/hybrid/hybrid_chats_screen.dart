// Chats tab — WhatsApp-familiar encrypted thread list with live search, filter chips
// (All / Unread / Pinned / Labels), swipe pin/archive, pinned threads, unread badges,
// delivery ticks, typing indicator hook, skeleton loader, empty and error states.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/theme/dsaialap_theme_ext.dart';
import '../../core/widgets/ux_primitives.dart';
import '../business/business_tools_service.dart';
import '../chats/chat_models.dart';
import '../chats/chats_cubit.dart';
import 'hybrid_models.dart';
import 'hybrid_thread_screen.dart';
import 'widgets/transport_ui.dart';

enum _ChatFilter { all, unread, pinned, labels }

class HybridChatsScreen extends StatefulWidget {
  const HybridChatsScreen({
    super.key,
    this.businessStore,
    this.typingThreadIds = const {},
  });

  final BusinessToolsStore? businessStore;
  final Set<String> typingThreadIds;

  @override
  State<HybridChatsScreen> createState() => _HybridChatsScreenState();
}

class _HybridChatsScreenState extends State<HybridChatsScreen> {
  final TextEditingController _search = TextEditingController();
  late final BusinessToolsStore _store = widget.businessStore ?? BusinessToolsStore();
  String _query = '';
  _ChatFilter _filter = _ChatFilter.all;
  String? _selectedLabelId;

  @override
  void initState() {
    super.initState();
    context.read<ChatsCubit>().load();
    _store.addListener(_onStoreChange);
    if (!_store.loaded) _store.load();
  }

  void _onStoreChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _store.removeListener(_onStoreChange);
    if (widget.businessStore == null) _store.dispose();
    _search.dispose();
    super.dispose();
  }

  StatusPillTone _toneEnum(String tone) => switch (tone) {
        'success' => StatusPillTone.success,
        'warn' => StatusPillTone.warn,
        'danger' => StatusPillTone.danger,
        'mesh' => StatusPillTone.mesh,
        'voip' => StatusPillTone.voip,
        _ => StatusPillTone.info,
      };

  List<ChatThread> _applyFilters(List<ChatThread> threads) {
    final s = _store.state;
    final list = threads.where((t) {
      if (s.archivedThreadIds.contains(t.id)) return false;
      if (_query.isNotEmpty && !t.title.toLowerCase().contains(_query)) return false;
      switch (_filter) {
        case _ChatFilter.unread:
          return t.unread > 0;
        case _ChatFilter.pinned:
          return s.pinnedThreadIds.contains(t.id);
        case _ChatFilter.labels:
          final assigned = s.threadLabels[t.id] ?? const <String>{};
          if (_selectedLabelId == null) return assigned.isNotEmpty;
          return assigned.contains(_selectedLabelId);
        case _ChatFilter.all:
          return true;
      }
    }).toList();

    list.sort((a, b) {
      final ap = s.pinnedThreadIds.contains(a.id) ? 0 : 1;
      final bp = s.pinnedThreadIds.contains(b.id) ? 0 : 1;
      if (ap != bp) return ap.compareTo(bp);
      final at = a.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = b.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bt.compareTo(at);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final storeState = _store.state;
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DsaialapThemeExt.spaceMd,
                DsaialapThemeExt.spaceSm,
                DsaialapThemeExt.spaceMd,
                DsaialapThemeExt.spaceSm,
              ),
              child: AppInput(
                controller: _search,
                hintText: l10n.chatsSearchHint,
                prefixIcon: Icons.search,
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: l10n.commonClose,
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close, size: 18),
                      )
                    : null,
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: DsaialapThemeExt.spaceMd,
                vertical: DsaialapThemeExt.spaceXs,
              ),
              child: Row(
                children: [
                  _filterChip(l10n.chatsFilterAll, _ChatFilter.all),
                  const SizedBox(width: DsaialapThemeExt.spaceSm),
                  _filterChip(l10n.chatsFilterUnread, _ChatFilter.unread),
                  const SizedBox(width: DsaialapThemeExt.spaceSm),
                  _filterChip(l10n.chatsFilterPinned, _ChatFilter.pinned),
                  if (kBusinessToolsEnabled) ...[
                    const SizedBox(width: DsaialapThemeExt.spaceSm),
                    _filterChip(l10n.chatsFilterLabels, _ChatFilter.labels),
                  ],
                ],
              ),
            ),
            if (_filter == _ChatFilter.labels && storeState.labels.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: DsaialapThemeExt.spaceMd,
                  vertical: DsaialapThemeExt.spaceXs,
                ),
                child: Row(
                  children: [
                    for (final label in storeState.labels)
                      Padding(
                        padding: const EdgeInsets.only(right: DsaialapThemeExt.spaceSm),
                        child: ChoiceChip(
                          label: Text(label.name),
                          selected: _selectedLabelId == label.id,
                          onSelected: (_) => setState(() {
                            _selectedLabelId = _selectedLabelId == label.id ? null : label.id;
                          }),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: BlocBuilder<ChatsCubit, ChatsState>(
                builder: (context, state) {
                  if (state.loading) {
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        DsaialapThemeExt.spaceMd,
                        DsaialapThemeExt.spaceXs,
                        DsaialapThemeExt.spaceMd,
                        DsaialapThemeExt.spaceLg,
                      ),
                      itemCount: 6,
                      itemBuilder: (_, __) => const SkeletonListTile(),
                    );
                  }
                  if (state.error != null) {
                    return ErrorStateCard(
                      title: l10n.chatsLoadErrorTitle,
                      body: l10n.chatsLoadErrorBody,
                      retryLabel: l10n.commonRetry,
                      onRetry: () => context.read<ChatsCubit>().load(),
                    );
                  }
                  final filtered = _applyFilters(state.threads);
                  if (filtered.isEmpty) {
                    return EmptyStateCard(
                      icon: Icons.chat_bubble_outline,
                      title: l10n.chatsEmpty,
                      body: l10n.chatsEmptyBody,
                      actionLabel: _filter != _ChatFilter.all || _query.isNotEmpty
                          ? l10n.chatsFilterAll
                          : null,
                      onAction: _filter != _ChatFilter.all || _query.isNotEmpty
                          ? () {
                              _search.clear();
                              setState(() {
                                _query = '';
                                _filter = _ChatFilter.all;
                                _selectedLabelId = null;
                              });
                            }
                          : null,
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () => context.read<ChatsCubit>().load(),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        DsaialapThemeExt.spaceMd,
                        DsaialapThemeExt.spaceXs,
                        DsaialapThemeExt.spaceMd,
                        96,
                      ),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: DsaialapThemeExt.spaceSm),
                      itemBuilder: (context, i) => _buildRow(context, filtered[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, _ChatFilter value) {
    final tokens = DsaialapThemeExt.of(context);
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: tokens.primaryAccent.withValues(alpha: 0.16),
      labelStyle: tokens.captionStyle.copyWith(
        fontWeight: FontWeight.w700,
        color: selected ? tokens.primaryAccent : tokens.textSecondary,
      ),
      side: BorderSide(color: selected ? tokens.primaryAccent : tokens.hairline),
      onSelected: (_) {
        HapticFeedback.selectionClick();
        setState(() {
          _filter = value;
          if (value != _ChatFilter.labels) _selectedLabelId = null;
        });
      },
    );
  }

  Widget _buildRow(BuildContext context, ChatThread thread) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final s = _store.state;
    final pinned = s.pinnedThreadIds.contains(thread.id);
    final muted = s.mutedThreadIds.contains(thread.id);
    final isTyping = widget.typingThreadIds.contains(thread.id);
    final at = thread.lastMessageAt;
    final timeStr = at == null
        ? ''
        : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

    final assignedIds = s.threadLabels[thread.id] ?? const <String>{};
    final tags = [
      for (final label in s.labels)
        if (assignedIds.contains(label.id))
          StatusPill(label: label.name, tone: _toneEnum(label.tone)),
    ];

    return Dismissible(
      key: ValueKey('thread-${thread.id}'),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: DsaialapThemeExt.spaceMd),
        decoration: BoxDecoration(
          color: tokens.primaryAccent.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
        ),
        child: Row(
          children: [
            Icon(Icons.push_pin_outlined, color: tokens.primaryAccent),
            const SizedBox(width: DsaialapThemeExt.spaceSm),
            Text(
              pinned ? l10n.chatsUnpin : l10n.chatsPin,
              style: tokens.labelStyle.copyWith(color: tokens.primaryAccent),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: DsaialapThemeExt.spaceMd),
        decoration: BoxDecoration(
          color: tokens.warn.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusLg),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              l10n.chatsArchive,
              style: tokens.labelStyle.copyWith(color: tokens.warn),
            ),
            const SizedBox(width: DsaialapThemeExt.spaceSm),
            Icon(Icons.archive_outlined, color: tokens.warn),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        HapticFeedback.selectionClick();
        if (direction == DismissDirection.startToEnd) {
          await _store.togglePin(thread.id);
          return false;
        }
        await _store.toggleArchive(thread.id);
        if (context.mounted) {
          showAppSnackBar(
            context,
            l10n.chatsArchived,
            actionLabel: l10n.commonDismiss,
            onAction: () => _store.toggleArchive(thread.id),
          );
        }
        return false;
      },
      child: GestureDetector(
        onLongPress: () => _openThreadActions(context, thread),
        child: ChatListTile(
          title: thread.title,
          subtitle: isTyping ? l10n.chatsTyping : (thread.preview.isNotEmpty ? thread.preview : 'E2EE'),
          subtitleIcon: isTyping ? null : Icons.lock_outline,
          trailingStatus: (!isTyping && thread.lastMessageMine)
              ? const DeliveryTicks(state: DeliveryState.delivered)
              : null,
          timeLabel: timeStr,
          unread: thread.unread,
          pinned: pinned,
          muted: muted,
          online: thread.online,
          tags: tags,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => HybridThreadScreen(
                  thread: HybridThread(id: thread.id, title: thread.title, messages: const []),
                  businessStore: _store,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openThreadActions(BuildContext context, ChatThread thread) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final s = _store.state;
    final pinned = s.pinnedThreadIds.contains(thread.id);
    final muted = s.mutedThreadIds.contains(thread.id);
    showAppBottomSheet<void>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(thread.title, style: tokens.titleStyle),
          const SizedBox(height: DsaialapThemeExt.spaceSm),
          ListTile(
            leading: Icon(Icons.push_pin_outlined, color: tokens.primaryAccent),
            title: Text(pinned ? l10n.chatsUnpin : l10n.chatsPin),
            onTap: () {
              Navigator.pop(ctx);
              _store.togglePin(thread.id);
            },
          ),
          ListTile(
            leading: Icon(muted ? Icons.volume_up_outlined : Icons.volume_off_outlined, color: tokens.primaryAccent),
            title: Text(muted ? l10n.chatsUnmute : l10n.chatsMute),
            onTap: () {
              Navigator.pop(ctx);
              _store.toggleMute(thread.id);
            },
          ),
          ListTile(
            leading: Icon(Icons.archive_outlined, color: tokens.warn),
            title: Text(l10n.chatsArchive),
            onTap: () {
              Navigator.pop(ctx);
              _store.toggleArchive(thread.id);
            },
          ),
          if (kBusinessToolsEnabled && s.labels.isNotEmpty) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.only(top: DsaialapThemeExt.spaceSm),
              child: Text(l10n.businessLabels, style: tokens.labelStyle),
            ),
            const SizedBox(height: DsaialapThemeExt.spaceSm),
            Wrap(
              spacing: DsaialapThemeExt.spaceSm,
              runSpacing: DsaialapThemeExt.spaceSm,
              children: [
                for (final label in s.labels)
                  FilterChip(
                    label: Text(label.name),
                    selected: (s.threadLabels[thread.id] ?? const {}).contains(label.id),
                    onSelected: (_) {
                      _store.toggleThreadLabel(thread.id, label.id);
                      Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
