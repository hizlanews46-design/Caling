// 5-service shell: Chats · Calls · SIM Call · Mesh Voice · Settings.
// Keeps offline ~200m mesh voice intact on the Mesh Voice tab while exposing
// SIM dialing as a first-class service, live unread badges, localized en/bn
// labels, and incoming Socket.io `call:offer` routing to WebRtcCallScreen.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nexus_comm/l10n/app_localizations.dart';

import '../../core/theme/dsaialap_theme_ext.dart';
import '../../services/signaling_service.dart';
import '../calls/calls_cubit.dart';
import '../calls/webrtc_call_screen.dart';
import '../chats/chats_cubit.dart';
import '../dialer/dialer_screen.dart';
import '../hybrid/hybrid_calls_screen.dart';
import '../hybrid/hybrid_chats_screen.dart';
import '../hybrid/hybrid_nearby_screen.dart';
import '../hybrid/hybrid_settings_screen.dart';
import 'connection_status_badge.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key, this.signaling});

  final SignalingService? signaling;

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _index = 0;
  SignalingService? _signaling;
  StreamSubscription<Map<String, dynamic>>? _callSub;
  StreamSubscription<SignalingConnectionState>? _connSub;
  SignalingConnectionState _signalingState = SignalingConnectionState.connected;
  bool _incomingSheetOpen = false;

  static const _pages = [
    HybridChatsScreen(),
    HybridCallsScreen(),
    DialerScreen(),
    HybridNearbyScreen(),
    HybridSettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _initIncomingCalls();
  }

  void _initIncomingCalls() {
    final service = widget.signaling ?? SignalingService();
    _signaling = service;
    _signalingState = service.currentState;
    _connSub = service.connectionState.listen((next) {
      if (!mounted) return;
      setState(() => _signalingState = next);
    });
    _callSub = service.callEvents.listen((event) {
      if (!mounted || _incomingSheetOpen) return;
      if (event['event'] != 'call:offer') return;
      final callId = event['callId'] as String?;
      final from = event['from'] as String?;
      final sdp = event['sdp'] as String?;
      if (callId == null || from == null || sdp == null) return;
      final isVideo = (event['type'] as String?)?.toUpperCase() == 'VIDEO';
      unawaited(_showIncomingCall(callId: callId, from: from, sdp: sdp, isVideo: isVideo));
    });
    if (widget.signaling == null) {
      unawaited(service.connect().catchError((_) {}));
    }
  }

  Future<void> _showIncomingCall({
    required String callId,
    required String from,
    required String sdp,
    required bool isVideo,
  }) async {
    _incomingSheetOpen = true;
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    HapticFeedback.mediumImpact();
    final accept = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
      backgroundColor: tokens.surface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(DsaialapThemeExt.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isVideo ? Icons.videocam_outlined : Icons.call_outlined,
                size: 40,
                color: tokens.primaryAccent,
              ),
              const SizedBox(height: DsaialapThemeExt.spaceSm),
              Text(
                isVideo ? l10n.callsIncomingVideo : l10n.callsIncomingAudio,
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: DsaialapThemeExt.spaceXs),
              Text(from, style: TextStyle(color: tokens.textSecondary)),
              const SizedBox(height: DsaialapThemeExt.spaceLg),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.danger,
                      foregroundColor: tokens.onDanger,
                      minimumSize: const Size(120, 48),
                    ),
                    onPressed: () => Navigator.pop(ctx, false),
                    icon: const Icon(Icons.call_end),
                    label: Text(l10n.callsDecline),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.success,
                      foregroundColor: tokens.onSuccess,
                      minimumSize: const Size(120, 48),
                    ),
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.call),
                    label: Text(l10n.callsAccept),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    _incomingSheetOpen = false;
    if (!mounted) return;
    if (accept == true) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WebRtcCallScreen(
            contactName: from,
            peerId: from,
            video: isVideo,
            incomingCallId: callId,
            incomingSdp: sdp,
            onSwitchToMesh: () => setState(() => _index = 3),
          ),
        ),
      );
    } else {
      _signaling?.hangup(callId: callId, to: from, reason: 'reject');
    }
  }

  @override
  void dispose() {
    _connSub?.cancel();
    _callSub?.cancel();
    if (widget.signaling == null) {
      unawaited(_signaling?.dispose());
    }
    super.dispose();
  }

  Widget _badgedIcon(IconData icon, int count) {
    if (count <= 0) return Icon(icon);
    return Badge(
      label: Text(count > 99 ? '99+' : '$count'),
      child: Icon(icon),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = DsaialapThemeExt.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(
          l10n.appName,
          style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: DsaialapThemeExt.spaceMd),
            child: Center(child: ConnectionStatusBadge()),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_signalingState == SignalingConnectionState.wakingUp)
            Material(
              color: tokens.warn.withValues(alpha: 0.14),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DsaialapThemeExt.spaceMd,
                  vertical: DsaialapThemeExt.spaceXs,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(tokens.warn),
                      ),
                    ),
                    const SizedBox(width: DsaialapThemeExt.spaceSm),
                    Expanded(
                      child: Text(
                        l10n.serverWakingUp,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: tokens.textPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(child: IndexedStack(index: _index, children: _pages)),
        ],
      ),
      bottomNavigationBar: BlocBuilder<ChatsCubit, ChatsState>(
        builder: (context, chatsState) {
          final unreadChats = chatsState.threads.fold<int>(0, (sum, t) => sum + t.unread);
          return BlocBuilder<CallsCubit, CallsState>(
            builder: (context, callsState) {
              final missedCalls = callsState.calls.where((c) => c.missed).length;
              return NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _index = i);
                },
                destinations: [
                  NavigationDestination(
                    icon: _badgedIcon(Icons.chat_bubble_outline, unreadChats),
                    selectedIcon: _badgedIcon(Icons.chat_bubble, unreadChats),
                    label: l10n.tabChats,
                  ),
                  NavigationDestination(
                    icon: _badgedIcon(Icons.call_outlined, missedCalls),
                    selectedIcon: _badgedIcon(Icons.call, missedCalls),
                    label: l10n.tabCalls,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.dialpad),
                    selectedIcon: const Icon(Icons.sim_card_outlined),
                    label: l10n.tabSimCall,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.radar),
                    selectedIcon: const Icon(Icons.radar),
                    label: l10n.tabMeshVoice,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.settings_outlined),
                    selectedIcon: const Icon(Icons.settings),
                    label: l10n.tabSettings,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
