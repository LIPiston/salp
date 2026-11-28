import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// In-process DAV fixture for service tests. Actual streaming/lease failures are
/// covered separately against WsgiDAV by tool/verify_webdav.py.
Future<HttpServer> startWebDavFixture({bool ignoreConditions = false, bool quota = false}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final objects = <String, Uint8List>{};
  final revisions = <String, int>{};
  final collections = <String>{};
  final locks = <String, String>{};
  var serial = 0;
  server.listen((request) async {
    final body = await request.fold<List<int>>([], (a, b) => a..addAll(b));
    final path = request.uri.path;
    final bytes = objects[path];
    final tag = '"${revisions[path] ?? 0}"';
    final match = request.headers.value('if-match');
    final none = request.headers.value('if-none-match');
    final lockPath = locks.keys.where((p) => path.startsWith(p)).firstOrNull;
    final submitted = request.headers.value('if') ?? '';
    final write = ['PUT', 'DELETE', 'MKCOL'].contains(request.method);
    if (!ignoreConditions &&
        ((match != null && (bytes == null || match != tag)) ||
            (none == '*' && bytes != null))) {
      request.response.statusCode = 412;
    } else if (write &&
        lockPath != null &&
        !submitted.contains(locks[lockPath]!)) {
      request.response.statusCode = 423;
    } else {
      switch (request.method) {
        case 'GET':
          request.response.statusCode = bytes == null ? 404 : 200;
          if (bytes != null) {
            request.response.headers.set('etag', tag);
            request.response.add(bytes);
          }
        case 'PUT':
          objects[path] = Uint8List.fromList(body);
          revisions[path] = (revisions[path] ?? 0) + 1;
          request.response.statusCode = 201;
          request.response.headers.set('etag', '"${revisions[path]}"');
        case 'DELETE':
          objects.remove(path);
          request.response.statusCode = 204;
        case 'MKCOL':
          request.response.statusCode = collections.add(path) ? 201 : 405;
        case 'PROPFIND':
          request.response.statusCode = collections.contains(path) ? 207 : 404;
          if (collections.contains(path)) {
            request.response.headers.contentType = ContentType(
              'application',
              'xml',
            );
            request.response.write(
              '<multistatus xmlns="DAV:">${[path, ...objects.keys.where((p) => p.startsWith(path)), if (quota && !path.contains('.next-')) ...List.filled(1025, '${path}r-${List.filled(64, '0').join()}')].map((p) => '<response><href>${const HtmlEscape().convert(p)}</href><propstat><prop><resourcetype/></prop><status>HTTP/1.1 200 OK</status></propstat></response>').join()}</multistatus>',
            );
          }
        case 'LOCK':
          if (locks.containsKey(path)) {
            request.response.statusCode = 423;
          } else {
            final token = '<opaquelocktoken:${++serial}>';
            locks[path] = token;
            request.response.headers.set('Lock-Token', token);
            request.response.statusCode = 200;
          }
        case 'UNLOCK':
          if (locks[path] == request.headers.value('Lock-Token')) {
            locks.remove(path);
            request.response.statusCode = 204;
          } else {
            request.response.statusCode = 409;
          }
        default:
          request.response.statusCode = 405;
      }
    }
    await request.response.close();
  });
  return server;
}
