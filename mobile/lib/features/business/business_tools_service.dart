import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Feature flag for local-first business tools (quick replies, labels, away/greeting, broadcasts).
const bool kBusinessToolsEnabled = bool.fromEnvironment(
  'ENABLE_BUSINESS_TOOLS',
  defaultValue: true,
);

@immutable
class QuickReply {
  const QuickReply({required this.shortcut, required this.text});

  final String shortcut;
  final String text;

  Map<String, dynamic> toJson() => {'shortcut': shortcut, 'text': text};

  factory QuickReply.fromJson(Map<String, dynamic> json) => QuickReply(
        shortcut: (json['shortcut'] as String? ?? '').trim(),
        text: (json['text'] as String? ?? '').trim(),
      );
}

@immutable
class ChatLabel {
  const ChatLabel({required this.id, required this.name, required this.tone});

  final String id;
  final String name;

  /// Semantic tone key mapped through DsaialapThemeExt (no raw Color hex literals).
  final String tone; // 'success' | 'info' | 'warn' | 'danger' | 'mesh' | 'voip'

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'tone': tone};

  factory ChatLabel.fromJson(Map<String, dynamic> json) => ChatLabel(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        tone: json['tone'] as String? ?? 'info',
      );
}

@immutable
class BusinessToolsSnapshot {
  const BusinessToolsSnapshot({
    this.businessName = '',
    this.businessAbout = '',
    this.quickReplies = const [],
    this.labels = const [],
    this.awayEnabled = false,
    this.awayMessage = '',
    this.greetingEnabled = false,
    this.greetingMessage = '',
    this.broadcastRecipients = const [],
    this.pinnedThreadIds = const {},
    this.mutedThreadIds = const {},
    this.archivedThreadIds = const {},
    this.threadLabels = const {},
  });

  static const int maxQuickReplies = 25;
  static const int maxBroadcastRecipients = 50;

  final String businessName;
  final String businessAbout;
  final List<QuickReply> quickReplies;
  final List<ChatLabel> labels;
  final bool awayEnabled;
  final String awayMessage;
  final bool greetingEnabled;
  final String greetingMessage;
  final List<String> broadcastRecipients;
  final Set<String> pinnedThreadIds;
  final Set<String> mutedThreadIds;
  final Set<String> archivedThreadIds;
  final Map<String, Set<String>> threadLabels;

  BusinessToolsSnapshot copyWith({
    String? businessName,
    String? businessAbout,
    List<QuickReply>? quickReplies,
    List<ChatLabel>? labels,
    bool? awayEnabled,
    String? awayMessage,
    bool? greetingEnabled,
    String? greetingMessage,
    List<String>? broadcastRecipients,
    Set<String>? pinnedThreadIds,
    Set<String>? mutedThreadIds,
    Set<String>? archivedThreadIds,
    Map<String, Set<String>>? threadLabels,
  }) {
    return BusinessToolsSnapshot(
      businessName: businessName ?? this.businessName,
      businessAbout: businessAbout ?? this.businessAbout,
      quickReplies: quickReplies ?? this.quickReplies,
      labels: labels ?? this.labels,
      awayEnabled: awayEnabled ?? this.awayEnabled,
      awayMessage: awayMessage ?? this.awayMessage,
      greetingEnabled: greetingEnabled ?? this.greetingEnabled,
      greetingMessage: greetingMessage ?? this.greetingMessage,
      broadcastRecipients: broadcastRecipients ?? this.broadcastRecipients,
      pinnedThreadIds: pinnedThreadIds ?? this.pinnedThreadIds,
      mutedThreadIds: mutedThreadIds ?? this.mutedThreadIds,
      archivedThreadIds: archivedThreadIds ?? this.archivedThreadIds,
      threadLabels: threadLabels ?? this.threadLabels,
    );
  }
}

/// Local-first storage for chat organization and optional business tools.
class BusinessToolsStore extends ChangeNotifier {
  static const String _prefsKey = 'dsaialap_business_tools_v1';

  BusinessToolsSnapshot _state = const BusinessToolsSnapshot();
  BusinessToolsSnapshot get state => _state;

  bool _loaded = false;
  bool get loaded => _loaded;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final rawReplies = (data['quickReplies'] as List<dynamic>? ?? const []);
        final rawLabels = (data['labels'] as List<dynamic>? ?? const []);
        final rawThreadLabels = (data['threadLabels'] as Map<String, dynamic>? ?? const {});
        _state = BusinessToolsSnapshot(
          businessName: data['businessName'] as String? ?? '',
          businessAbout: data['businessAbout'] as String? ?? '',
          quickReplies: rawReplies
              .whereType<Map<String, dynamic>>()
              .map(QuickReply.fromJson)
              .where((r) => r.shortcut.isNotEmpty && r.text.isNotEmpty)
              .take(BusinessToolsSnapshot.maxQuickReplies)
              .toList(),
          labels: rawLabels
              .whereType<Map<String, dynamic>>()
              .map(ChatLabel.fromJson)
              .where((l) => l.id.isNotEmpty && l.name.isNotEmpty)
              .toList(),
          awayEnabled: data['awayEnabled'] as bool? ?? false,
          awayMessage: data['awayMessage'] as String? ?? '',
          greetingEnabled: data['greetingEnabled'] as bool? ?? false,
          greetingMessage: data['greetingMessage'] as String? ?? '',
          broadcastRecipients: (data['broadcastRecipients'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .take(BusinessToolsSnapshot.maxBroadcastRecipients)
              .toList(),
          pinnedThreadIds: (data['pinnedThreadIds'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toSet(),
          mutedThreadIds: (data['mutedThreadIds'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toSet(),
          archivedThreadIds: (data['archivedThreadIds'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toSet(),
          threadLabels: {
            for (final entry in rawThreadLabels.entries)
              entry.key: (entry.value as List<dynamic>? ?? const [])
                  .whereType<String>()
                  .toSet(),
          },
        );
      }
    } catch (_) {
      // Keep default empty state when storage is unavailable.
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        'businessName': _state.businessName,
        'businessAbout': _state.businessAbout,
        'quickReplies': _state.quickReplies.map((r) => r.toJson()).toList(),
        'labels': _state.labels.map((l) => l.toJson()).toList(),
        'awayEnabled': _state.awayEnabled,
        'awayMessage': _state.awayMessage,
        'greetingEnabled': _state.greetingEnabled,
        'greetingMessage': _state.greetingMessage,
        'broadcastRecipients': _state.broadcastRecipients,
        'pinnedThreadIds': _state.pinnedThreadIds.toList(),
        'mutedThreadIds': _state.mutedThreadIds.toList(),
        'archivedThreadIds': _state.archivedThreadIds.toList(),
        'threadLabels': {
          for (final entry in _state.threadLabels.entries) entry.key: entry.value.toList(),
        },
      };
      await prefs.setString(_prefsKey, jsonEncode(payload));
    } catch (_) {
      // Best-effort persistence on local device.
    }
  }

  Future<void> updateProfile({required String name, required String about}) async {
    _state = _state.copyWith(businessName: name.trim(), businessAbout: about.trim());
    await _persist();
  }

  Future<bool> addQuickReply(String shortcut, String text) async {
    final cleanShortcut = shortcut.trim().replaceAll(RegExp(r'^/+'), '').toLowerCase();
    final cleanText = text.trim();
    if (cleanShortcut.isEmpty || cleanText.isEmpty) return false;
    final next = List<QuickReply>.from(_state.quickReplies)
      ..removeWhere((r) => r.shortcut == cleanShortcut);
    if (next.length >= BusinessToolsSnapshot.maxQuickReplies) return false;
    next.add(QuickReply(shortcut: cleanShortcut, text: cleanText));
    _state = _state.copyWith(quickReplies: next);
    await _persist();
    return true;
  }

  Future<void> removeQuickReply(String shortcut) async {
    final next = _state.quickReplies.where((r) => r.shortcut != shortcut).toList();
    _state = _state.copyWith(quickReplies: next);
    await _persist();
  }

  Future<void> addLabel(String name, {String tone = 'info'}) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final id = 'lbl-${DateTime.now().microsecondsSinceEpoch}';
    _state = _state.copyWith(labels: [..._state.labels, ChatLabel(id: id, name: clean, tone: tone)]);
    await _persist();
  }

  Future<void> removeLabel(String id) async {
    final nextLabels = _state.labels.where((l) => l.id != id).toList();
    final nextMap = <String, Set<String>>{};
    for (final entry in _state.threadLabels.entries) {
      final filtered = Set<String>.from(entry.value)..remove(id);
      if (filtered.isNotEmpty) nextMap[entry.key] = filtered;
    }
    _state = _state.copyWith(labels: nextLabels, threadLabels: nextMap);
    await _persist();
  }

  Future<void> toggleThreadLabel(String threadId, String labelId) async {
    final nextMap = Map<String, Set<String>>.from(_state.threadLabels);
    final current = Set<String>.from(nextMap[threadId] ?? const {});
    if (!current.add(labelId)) current.remove(labelId);
    if (current.isEmpty) {
      nextMap.remove(threadId);
    } else {
      nextMap[threadId] = current;
    }
    _state = _state.copyWith(threadLabels: nextMap);
    await _persist();
  }

  Future<void> togglePin(String threadId) async {
    final next = Set<String>.from(_state.pinnedThreadIds);
    if (!next.add(threadId)) next.remove(threadId);
    _state = _state.copyWith(pinnedThreadIds: next);
    await _persist();
  }

  Future<void> toggleMute(String threadId) async {
    final next = Set<String>.from(_state.mutedThreadIds);
    if (!next.add(threadId)) next.remove(threadId);
    _state = _state.copyWith(mutedThreadIds: next);
    await _persist();
  }

  Future<void> toggleArchive(String threadId) async {
    final next = Set<String>.from(_state.archivedThreadIds);
    if (!next.add(threadId)) next.remove(threadId);
    _state = _state.copyWith(archivedThreadIds: next);
    await _persist();
  }

  Future<void> updateAwayMessage({required bool enabled, required String message}) async {
    _state = _state.copyWith(awayEnabled: enabled, awayMessage: message.trim());
    await _persist();
  }

  Future<void> updateGreetingMessage({required bool enabled, required String message}) async {
    _state = _state.copyWith(greetingEnabled: enabled, greetingMessage: message.trim());
    await _persist();
  }

  Future<bool> addBroadcastRecipient(String value) async {
    final clean = value.trim();
    if (clean.isEmpty) return false;
    if (_state.broadcastRecipients.contains(clean)) return true;
    if (_state.broadcastRecipients.length >= BusinessToolsSnapshot.maxBroadcastRecipients) {
      return false;
    }
    _state = _state.copyWith(broadcastRecipients: [..._state.broadcastRecipients, clean]);
    await _persist();
    return true;
  }

  Future<void> removeBroadcastRecipient(String value) async {
    _state = _state.copyWith(
      broadcastRecipients: _state.broadcastRecipients.where((r) => r != value).toList(),
    );
    await _persist();
  }
}
