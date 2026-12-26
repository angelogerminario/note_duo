// JsonFields: typed reads that give null for a missing field or one of another type.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/json_fields.dart';

void main() {
  test('each read takes its own type and nothing else', () {
    final Map<String, Object?> json = {
      'name': 'Plan',
      'count': 3,
      'on': true,
      'at': '2026-12-15T10:00:00Z',
      'odd': 4.5,
    };
    expect(json.string('name'), 'Plan');
    expect(json.string('count'), isNull);
    expect(json.integer('count'), 3);
    expect(json.integer('odd'), isNull);
    expect(json.flag('on'), isTrue);
    expect(json.flag('name'), isNull);
    expect(json.date('at'), DateTime.utc(2026, 12, 15, 10));
    expect(json.date('name'), isNull, reason: 'not a date');
    expect(json.string('missing'), isNull);
    final Map<Object?, Object?> channel = {'id': 'x'};
    expect(channel.string('id'), 'x');
  });
}
