// The daily note's path, by the vault's own folder and format.
import 'package:test/test.dart';
import 'package:vault/vault.dart';

void main() {
  test('the folder, the format, and a format that makes folders', () {
    final day = DateTime(2026, 12, 3, 23, 59);
    String path(Map<String, Object?> json) => VaultConfig.fromJson(json).dailyNoteOf(day).value;
    expect(path({'dailyNoteFolder': 'Daily', 'dailyNoteFormat': 'YYYY-MM-DD'}), 'Daily/2026-12-03.md');
    expect(path({'dailyNoteFolder': '', 'dailyNoteFormat': 'dddd DD, ddd'}), 'Thursday 03, Thu.md');
    expect(path({'dailyNoteFolder': 'Log', 'dailyNoteFormat': 'YYYY/MM/DD'}), 'Log/2026/12/03.md');
    expect(path({'dailyNoteFolder': '', 'dailyNoteFormat': '../x'}), '2026-12-03.md');
  });
}
