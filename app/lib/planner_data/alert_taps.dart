import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../platform/json_fields.dart';

/// What a notification tapped is about: an event's time on [day] (its id), a to-do (its words),
/// a day. [id] is empty when the notification named nothing (a vault behind Face ID).
@immutable
final class AlertTap {
  const AlertTap({required this.vault, required this.kind, required this.id, required this.day});

  /// The vault it was planned in.
  final String vault;
  final AlertKind kind;
  final String id;
  final DateTime day;

  /// What the notification carries of [alert]; its names left out with [hideNames].
  static String payload(String vault, PlannedAlert alert, {bool hideNames = false}) => jsonEncode({
    'vault': vault,
    'kind': alert.kind.name,
    'id': hideNames ? '' : alert.id,
    'day': isoDay(alert.day),
  });

  static AlertTap? parse(String payload) {
    final Object? json;
    try {
      json = jsonDecode(payload);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?>) return null;
    final vault = json.string('vault'), kind = AlertKind.values.asNameMap()[json.string('kind')];
    final day = json.date('day');
    if (vault == null || kind == null || day == null) return null;
    return AlertTap(vault: vault, kind: kind, id: json.string('id') ?? '', day: dayOnly(day));
  }
}

/// The notification tapped, until the screen it is about has opened it ([AlertTaps.taken]).
final alertTapProvider = NotifierProvider<AlertTaps, AlertTap?>(AlertTaps.new);

class AlertTaps extends Notifier<AlertTap?> {
  @override
  AlertTap? build() => null;

  void tapped(AlertTap tap) => state = tap;

  void taken() => state = null;
}
