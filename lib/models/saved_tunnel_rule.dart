import 'dart:convert';

import 'port_forwarding_rule.dart';

/// A standalone port forwarding rule stored outside any individual SSH profile.
class SavedTunnelRule {
  const SavedTunnelRule({
    required this.rule,
    this.profileId,
    required this.updatedAt,
  });

  final PortForwardingRule rule;
  final String? profileId;
  final DateTime updatedAt;

  String get id => rule.id;

  SavedTunnelRule copyWith({
    PortForwardingRule? rule,
    String? profileId,
    bool clearProfileId = false,
    DateTime? updatedAt,
  }) {
    return SavedTunnelRule(
      rule: rule ?? this.rule,
      profileId: clearProfileId ? null : (profileId ?? this.profileId),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'rule': rule.toJson(),
      'profileId': profileId,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory SavedTunnelRule.fromJson(Map<String, dynamic> json) {
    return SavedTunnelRule(
      rule: PortForwardingRule.fromJson(json['rule'] as Map<String, dynamic>),
      profileId: json['profileId'] as String?,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  static SavedTunnelRule decode(String raw) =>
      SavedTunnelRule.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  static List<String> encodeList(List<SavedTunnelRule> items) =>
      items.map((e) => jsonEncode(e.toJson())).toList();
}
