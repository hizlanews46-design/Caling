// Thread screen — per-message transport + delivery badges, ThemeExtension tokens,
// optional local `/` quick-reply picker, and typing indicator slot.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/storage/secure_database.dart';
import '../../core/theme/dsaialap_theme_ext.dart';
import '../../core/transport/transport_status.dart';
import '../../core/widgets/ux_primitives.dart';
import '../business/business_tools_service.dart';
import '../calls/webrtc_call_screen.dart';
import 'hybrid_models.dart';
import 'widgets/transport_ui.dart';

class HybridThreadScreen extends StatefulWidget {
  const HybridThreadScreen({
    super.key,
    required this.thread,
    this.outbox,
    this.businessStore,
    this.peerTyping = false,
  });

  final HybridThread thread;

  /// Injected for tests; production uses the shared encrypted outbox.
  final OutboxStore? outbox;
  final BusinessToolsStore? businessStore;
  final bool peerTyping;

  @override
  State<HybridThreadScreen> createState() => _HybridThreadScreenState();
}

class _HybridThreadScreenState extends State<HybridThreadScreen> {
  final TextEditingController _composer = TextEditingController();
  late final OutboxStore _outbox = widget.outbox ?? OutboxStore();
  late final BusinessToolsStore _business = widget.businessStore ?? BusinessToolsStore();
  late final TransportStatusController _leg = TransportStatusController(
    TransportSnapshot(
      activeTransport: CallTransport.mesh,
      activity: TransportActivity.active,
      available: const {CallTransport.mesh, CallTransport.voip},
      hops: 1,
    ),
  );

  late final List<HybridMessage> _messages = List.of(widget.thread.messages);
  CallTransport _nextTransport = CallTransport.mesh;
  bool _showQuickReplies = false;
  String _quickFilter = '';

  @override
  void initState() {
    super.initState();
    _restoreOutbox();
    if (!_business.loaded) _business.load();
    _composer.addListener(_onComposerChange);
  }

  void _onComposerChange() {
    final text = _composer.text;
    if (kBusinessToolsEnabled && text.startsWith('/')) {
      setState(() {
        _showQuickReplies = true;
        _quickFilter = text.substring(1).trim().toLowerCase();
      });
    } else if (_showQuickReplies) {
      setState(() {
        _showQuickReplies = false;
        _quickFilter = '';
      });
    }
  }

  @override
  void dispose() {
    _composer.removeListener(_onComposerChange);
    _composer.dispose();
    if (widget.businessStore == null) _business.dispose();
    _leg.dispose();
    super.dispose();
  }

  Future<void> _restoreOutbox() async {
    try {
      final entries = await _outbox.forThread(widget.thread.id);
      if (!mounted || entries.isEmpty) return;
      setState(() {
        for (final entry in entries) {
          final transport = _transportFromName(entry.transport);
          _messages.add(
            HybridMessage(
              id: entry.id,
              mine: true,
              text: entry.body,
              state: DeliveryState.pending,
              transport: transport,
              pendingReason: _pendingReason(transport),
              sentAt: entry.createdAt,
            ),
          );
        }
      });
    } catch (_) {
      // Encrypted outbox unavailable (unsupported platform): keep the UI.
    }
  }

  CallTransport _transportFromName(String name) => CallTransport.values
      .firstWhere((t) => t.name == name, orElse: () => CallTransport.voip);

  String _pendingReason(CallTransport transport) {
    final l10n = AppLocalizations.of(context);
    return switch (transport) {
      CallTransport.mesh => l10n.waitingForMeshPeer,
      CallTransport.voip => l10n.retryingOverVoip,
      CallTransport.gsm => l10n.queuedOverGsm,
    };
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.selectionClick();
    final message = HybridMessage(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      mine: true,
      text: text,
      state: DeliveryState.pending,
      transport: _nextTransport,
      pendingReason: _pendingReason(_nextTransport),
      sentAt: DateTime.now(),
    );
    setState(() {
      _messages.add(message);
      _showQuickReplies = false;
    });
    _composer.clear();
    try {
      await _outbox.enqueue(
        OutboxEntry(
          id: message.id,
          threadId: widget.thread.id,
          body: message.text,
          transport: _nextTransport.name,
          createdAt: message.sentAt,
        ),
      );
    } catch (_) {
      // Best-effort persistence; the in-memory bubble still renders.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    final matchedReplies = _business.state.quickReplies
        .where((r) => _quickFilter.isEmpty || r.shortcut.contains(_quickFilter))
        .toList();

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.surface,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.thread.title, style: tokens.titleStyle.copyWith(fontSize: 16)),
            if (widget.peerTyping)
              Text(l10n.chatsTyping, style: tokens.captionStyle.copyWith(color: tokens.primaryAccent))
            else if (widget.thread.subtitle != null)
              Text(widget.thread.subtitle!, style: tokens.captionStyle),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.webrtcAudioCall,
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => WebRtcCallScreen(
                    contactName: widget.thread.title,
                    peerId: widget.thread.id,
                    video: false,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.call_outlined),
          ),
          IconButton(
            tooltip: l10n.webrtcVideoCall,
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => WebRtcCallScreen(
                    contactName: widget.thread.title,
                    peerId: widget.thread.id,
                    video: true,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.videocam_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            LiveTransportStrip(controller: _leg),
            Expanded(
              child: _messages.isEmpty
                  ? EmptyStateCard(
                      icon: Icons.lock_outline,
                      title: widget.thread.title,
                      body: l10n.chatsEmptyBody,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: DsaialapThemeExt.spaceMd,
                        vertical: DsaialapThemeExt.spaceSm,
                      ),
                      itemCount: _messages.length,
                      itemBuilder: (context, i) => _MessageBubble(message: _messages[i]),
                    ),
            ),
            if (_showQuickReplies && matchedReplies.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 180),
                decoration: BoxDecoration(
                  color: tokens.surfaceRaised,
                  border: Border(top: BorderSide(color: tokens.hairline)),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: matchedReplies.length,
                  itemBuilder: (context, i) {
                    final reply = matchedReplies[i];
                    return ListTile(
                      dense: true,
                      leading: Icon(Icons.bolt_outlined, color: tokens.primaryAccent, size: 18),
                      title: Text('/${reply.shortcut}', style: tokens.labelStyle),
                      subtitle: Text(
                        reply.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.captionStyle,
                      ),
                      onTap: () {
                        _composer.text = reply.text;
                        _composer.selection = TextSelection.collapsed(offset: reply.text.length);
                        setState(() => _showQuickReplies = false);
                      },
                    );
                  },
                ),
              ),
            _ComposerBar(
              controller: _composer,
              transport: _nextTransport,
              onTransport: (t) => setState(() => _nextTransport = t),
              onSend: _send,
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerBar extends StatelessWidget {
  const _ComposerBar({
    required this.controller,
    required this.transport,
    required this.onTransport,
    required this.onSend,
  });

  final TextEditingController controller;
  final CallTransport transport;
  final ValueChanged<CallTransport> onTransport;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final tokens = DsaialapThemeExt.of(context);
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        DsaialapThemeExt.space12,
        DsaialapThemeExt.spaceSm,
        DsaialapThemeExt.space12,
        DsaialapThemeExt.space12,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border(top: BorderSide(color: tokens.hairline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(l10n.inCallSwitchTransport, style: tokens.captionStyle),
                const SizedBox(width: DsaialapThemeExt.spaceSm),
                for (final t in CallTransport.values)
                  Padding(
                    padding: const EdgeInsets.only(right: DsaialapThemeExt.spaceSm),
                    child: ChoiceChip(
                      label: Text(transportLabel(context, t)),
                      selected: transport == t,
                      showCheckmark: false,
                      labelStyle: tokens.captionStyle.copyWith(
                        fontWeight: FontWeight.w700,
                        color: transport == t
                            ? tokens.onPrimaryAccent
                            : transportColor(context, t),
                      ),
                      selectedColor: transportColor(context, t),
                      backgroundColor: tokens.canvas,
                      side: BorderSide(color: transportColor(context, t).withValues(alpha: 0.6)),
                      onSelected: (_) => onTransport(t),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: DsaialapThemeExt.spaceSm),
          Row(
            children: [
              Expanded(
                child: AppInput(
                  controller: controller,
                  hintText: l10n.threadComposerHint,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  enablePrivacyMode: true,
                ),
              ),
              const SizedBox(width: DsaialapThemeExt.spaceSm),
              IconButton.filled(
                onPressed: onSend,
                style: IconButton.styleFrom(
                  backgroundColor: tokens.primaryAccent,
                  foregroundColor: tokens.onPrimaryAccent,
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.send),
                tooltip: l10n.threadSend,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});
  final HybridMessage message;

  String _time(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final pending = message.state == DeliveryState.pending;
    return ChatBubble(
      text: message.text,
      mine: message.mine,
      timestamp: _time(message.sentAt),
      header: message.transport != null
          ? TransportChip(transport: message.transport!, dim: true)
          : null,
      trailingStatus: message.mine ? DeliveryTicks(state: message.state) : null,
      pendingCaption: pending ? (message.pendingReason ?? deliveredCaption(context, message)) : null,
    );
  }
}
