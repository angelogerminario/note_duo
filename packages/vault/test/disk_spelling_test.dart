import 'package:test/test.dart';
import 'package:vault/src/disk_spelling.dart';

void main() {
  const composed = 'Caf\u00e9', apart = 'Cafe\u0301';
  Future<String> find(Map<String, List<String>> disk, String path) => spelledOnDisk(
        '/v',
        path,
        exists: (p) async => disk[p.substring(0, p.lastIndexOf('/'))]?.contains(p.split('/').last) ?? false,
        names: (folder) async => disk[folder] ?? const [],
      );

  test('a name is found in its other spelling, folders too', () async {
    final disk = {
      '/v': [apart],
      '/v/$apart': ['$apart.md'],
    };
    expect(await find(disk, '$composed/$composed.md'), '/v/$apart/$apart.md');
    expect(await find(disk, '$composed/new.md'), '/v/$apart/new.md');
  });

  test('the spelling asked for wins when both are there', () async {
    final disk = {
      '/v': [apart, composed],
    };
    expect(await find(disk, composed), '/v/$composed');
    expect(await find(disk, apart), '/v/$apart');
  });

  test('what is nowhere stays as asked', () async {
    expect(await find({'/v': []}, '$composed/a.md'), '/v/$composed/a.md');
  });
}
