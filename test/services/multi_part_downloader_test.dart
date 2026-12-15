import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/network/api_client.dart';
import 'package:icao_assistant/services/multi_part_downloader.dart';

void main() {
  late HttpServer server;
  late List<int> bigData;
  late Uint8List smallData;
  late int nextRangeCount;
  late int headCount;
  var flakyFirstFailed = false;
  final tempDir = Directory.systemTemp.createTempSync('multipart_test_');

  setUp(() async {
    // 清除 flutter_test 可能设置的 HttpOverrides，使用真实 HttpClient 访问本地服务
    HttpOverrides.global = null;
    bigData = List<int>.generate(5 * 1024 * 1024 + 123, (i) => i % 251);
    smallData = Uint8List.fromList(List<int>.generate(2048, (i) => i % 97));
    nextRangeCount = 0;
    headCount = 0;
    flakyFirstFailed = false;

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final path = request.uri.path;
      final response = request.response;

      if (path == '/big.bin' || path == '/flaky.bin') {
        if (request.method == 'HEAD') {
          headCount += 1;
          response
            ..statusCode = 200
            ..headers.set('accept-ranges', 'bytes')
            ..headers.set('content-length', '${bigData.length}');
          await response.close();
          return;
        }

        final range = request.headers.value('range');
        if (range != null && range.startsWith('bytes=')) {
          final parts = range.substring(6).split('-');
          final start = int.parse(parts[0]);
          final end = int.parse(parts[1]);
          nextRangeCount += 1;

          if (path == '/flaky.bin' && !flakyFirstFailed) {
            // 首次请求只发一部分数据后强制断开，检验断点重试
            flakyFirstFailed = true;
            final fullLength = end - start + 1;
            response
              ..statusCode = 206
              ..headers.set('accept-ranges', 'bytes')
              ..headers.set('content-range',
                  'bytes $start-$end/${bigData.length}')
              ..contentLength = fullLength;
            final socket = await response.detachSocket(writeHeaders: true);
            socket.add(bigData.sublist(start, start + 1024));
            await socket.flush();
            socket.destroy();
            return;
          }

          final slice = bigData.sublist(start, end + 1);
          response
            ..statusCode = 206
            ..headers.set('accept-ranges', 'bytes')
            ..headers.set('content-range',
                'bytes $start-$end/${bigData.length}')
            ..contentLength = slice.length;
          response.add(slice);
          await response.close();
          return;
        }

        response
          ..statusCode = 200
          ..headers.set('accept-ranges', 'bytes')
          ..contentLength = bigData.length;
        response.add(bigData);
        await response.close();
        return;
      }

      if (path == '/ignore-range.bin') {
        if (request.method == 'HEAD') {
          response
            ..statusCode = 200
            ..headers.set('accept-ranges', 'bytes')
            ..headers.set('content-length', '${bigData.length}');
          await response.close();
          return;
        }
        // 忽略 Range 头，始终返回 200 整包
        response
          ..statusCode = 200
          ..contentLength = bigData.length;
        response.add(bigData);
        await response.close();
        return;
      }

      if (path == '/small.bin') {
        if (request.method == 'HEAD') {
          response
            ..statusCode = 200
            ..headers.set('accept-ranges', 'bytes')
            ..headers.set('content-length', '${smallData.length}');
          await response.close();
          return;
        }
        response
          ..statusCode = 200
          ..headers.set('content-length', '${smallData.length}');
        response.add(smallData);
        await response.close();
        return;
      }

      response.statusCode = 404;
      await response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    HttpOverrides.global = null;
  });

  test('大文件走多线程 Range 分片下载且内容完整', () async {
    final url = 'http://127.0.0.1:${server.port}/big.bin';
    final savePath = '${tempDir.path}/big.bin';
    final progress = <int>[];

    final ok = await MultiPartDownloader.download(
      url,
      savePath,
      chunkSize: 512 * 1024,
      concurrency: 4,
      onProgress: (received, total) => progress.add(received),
    );

    expect(ok, isTrue);
    expect(headCount, 1);
    expect(nextRangeCount, greaterThan(1));
    expect(progress.last, bigData.length);
    final bytes = await File(savePath).readAsBytes();
    expect(bytes.length, bigData.length);
    expect(bytes, bigData);
  });

  test('小文件不启用分片，返回 false 交由单连接下载', () async {
    final url = 'http://127.0.0.1:${server.port}/small.bin';
    final savePath = '${tempDir.path}/small.bin';

    final ok = await MultiPartDownloader.download(
      url,
      savePath,
      chunkSize: 512 * 1024,
    );

    expect(ok, isFalse);
    expect(nextRangeCount, 0);
  });

  test('服务器忽略 Range 返回 200 时放弃分片并清理残留', () async {
    final url = 'http://127.0.0.1:${server.port}/ignore-range.bin';
    final savePath = '${tempDir.path}/ignore-range.bin';

    final ok = await MultiPartDownloader.download(
      url,
      savePath,
      chunkSize: 512 * 1024,
      concurrency: 2,
    );

    expect(ok, isFalse);
    expect(await File(savePath).exists(), isFalse);
  });

  test('分片中途断开时续传重试并完成', () async {
    final url = 'http://127.0.0.1:${server.port}/flaky.bin';
    final savePath = '${tempDir.path}/flaky.bin';

    final ok = await MultiPartDownloader.download(
      url,
      savePath,
      chunkSize: 1024 * 1024,
      concurrency: 2,
    );

    expect(ok, isTrue);
    expect(flakyFirstFailed, isTrue);
    final bytes = await File(savePath).readAsBytes();
    expect(bytes, bigData);
  });

  test('ApiClient.downloadApk 对小文件回退单连接下载', () async {
    final url = 'http://127.0.0.1:${server.port}/small.bin';
    final savePath = '${tempDir.path}/api_small.bin';

    final client = ApiClient();
    await client.downloadApk(url, savePath);
    client.dispose();

    final bytes = await File(savePath).readAsBytes();
    expect(bytes, smallData);
  });
}
