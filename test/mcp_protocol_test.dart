import 'dart:convert';
import 'dart:io';

import 'package:async/async.dart';
import 'package:flutter_test/flutter_test.dart';

/// MCP clients call ping, resources/list and prompts/list during startup.
/// Those methods used to get no reply, which left the client waiting forever.
void main() {
  late Process server;
  late StreamQueue<String> responses;

  String dartExecutable() {
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot != null && flutterRoot.isNotEmpty) {
      final sdkDart = File(
          '$flutterRoot/bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}');
      if (sdkDart.existsSync()) return sdkDart.path;
    }
    return 'dart';
  }

  Future<void> sendJson(Object frame) async {
    server.stdin.add(utf8.encode('${jsonEncode(frame)}\n'));
    await server.stdin.flush();
  }

  Future<Map<String, dynamic>> nextResponse() async {
    final line = await responses.next.timeout(const Duration(seconds: 30));
    return jsonDecode(line) as Map<String, dynamic>;
  }

  setUp(() async {
    server = await Process.start(
        dartExecutable(), ['run', 'bin/server.dart', 'server']);
    server.stderr.drain<void>();
    responses = StreamQueue(server.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.startsWith('{')));
  });

  tearDown(() async {
    await responses.cancel(immediate: true);
    server.kill();
    await server.exitCode;
  });

  test('initialize does not advertise resources and startup methods reply',
      () async {
    await sendJson({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'initialize',
      'params': <String, dynamic>{},
    });
    final hello = await nextResponse();
    final capabilities =
        (hello['result'] as Map<String, dynamic>)['capabilities'] as Map;
    expect(capabilities.containsKey('resources'), isFalse);

    await sendJson({'jsonrpc': '2.0', 'id': 2, 'method': 'ping'});
    final ping = await nextResponse();
    expect(ping['id'], 2);
    expect(ping['result'], isA<Map>());

    await sendJson({'jsonrpc': '2.0', 'id': 3, 'method': 'resources/list'});
    final resources = await nextResponse();
    expect(resources['result']['resources'], isEmpty);

    await sendJson({'jsonrpc': '2.0', 'id': 4, 'method': 'prompts/list'});
    final prompts = await nextResponse();
    expect(prompts['result']['prompts'], isEmpty);

    await sendJson({'jsonrpc': '2.0', 'id': 5, 'method': 'no/such'});
    final missing = await nextResponse();
    expect(missing['error']['code'], -32601);
  });

  test('a leftover lock file does not block a second server', () async {
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        '/tmp';
    final lock = File('$home/.flutter_skill.lock');
    await lock.writeAsString('1\n${DateTime.now().toIso8601String()}');

    final second = await Process.start(
        dartExecutable(), ['run', 'bin/server.dart', 'server']);
    addTearDown(() async {
      second.kill();
      await second.exitCode;
      if (await lock.exists()) await lock.delete();
    });
    final secondResponses = StreamQueue(second.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.startsWith('{')));
    second.stdin.add(utf8.encode('${jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': <String, dynamic>{},
        })}\n'));
    await second.stdin.flush();
    final hello = jsonDecode(
        await secondResponses.next.timeout(const Duration(seconds: 30)));
    expect(hello['id'], 1);
    expect(hello['result'], isNotNull);
    await secondResponses.cancel(immediate: true);
  });
}
