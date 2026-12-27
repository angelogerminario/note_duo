// A key for trying an update on one computer (scripts/update-test-desktop.sh), never in a real one's place:
//   make <file>          a new key into a file, its public half printed
//   sign <file> <text>   the signature of a file, printed
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/dart.dart';

Future<void> main(List<String> args) async {
  final ed25519 = DartEd25519();
  switch (args) {
    case ['make', final file]:
      final pair = await ed25519.newKeyPair();
      File(file).writeAsStringSync(base64.encode(await pair.extractPrivateKeyBytes()));
      stdout.writeln(base64.encode((await pair.extractPublicKey()).bytes));
    case ['sign', final file, final text]:
      final pair = await ed25519.newKeyPairFromSeed(base64.decode(File(file).readAsStringSync()));
      final signature = await ed25519.sign(File(text).readAsBytesSync(), keyPair: pair);
      stdout.writeln(base64.encode(signature.bytes));
    default:
      stderr.writeln('make <file> | sign <file> <text>');
      exitCode = 2;
  }
}
