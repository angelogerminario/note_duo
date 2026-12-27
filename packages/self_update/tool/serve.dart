// The files of one folder on this computer's own address, for an update being tried: serve <folder> <port>.
import 'dart:io';

Future<void> main(List<String> args) async {
  final folder = Directory(args[0]);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, int.parse(args[1]));
  stdout.writeln('http://localhost:${server.port}  (Ctrl-C stops it)');
  await for (final request in server) {
    final name = request.uri.pathSegments.lastOrNull;
    // Only what is right in the folder: no path is made from the address.
    final file = folder
        .listSync()
        .whereType<File>()
        .where((f) => f.uri.pathSegments.last == name)
        .firstOrNull;
    stdout.writeln('${request.method} ${request.uri.path}${file == null ? '  not here' : ''}');
    final response = request.response;
    try {
      if (file == null) {
        response.statusCode = 404;
      } else {
        response.contentLength = file.lengthSync();
        await response.addStream(file.openRead());
      }
      await response.close();
    } on IOException {
      // Cancelled on the other side.
    }
  }
}
