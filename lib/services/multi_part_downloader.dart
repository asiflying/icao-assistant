import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

/// 下载进度回调：(已接收字节, 总字节)
typedef DownloadProgressCallback = void Function(int received, int total);

/// 服务器不支持 Range 分片（或忽略了 Range 头返回 200）
class RangeUnsupportedException implements Exception {
  const RangeUnsupportedException();

  @override
  String toString() => 'RangeUnsupportedException';
}

/// 多线程分片下载器（HTTP Range）
///
/// 背景：国内到 Cloudflare 的单条 TCP 连接容易被限速，但多条并发 Range
/// 连接可叠加吞吐。后端 `/apks/*` 与 `/downloads/*` 均支持 Range 206。
///
/// 策略：
/// - 先 HEAD 探测 `Content-Length` 与 `Accept-Ranges: bytes`
/// - 文件 >= [minFileSizeForMultiPart] 才启用分片；小文件直接回退单连接
/// - 按 [chunkSize] 切分，最多 [concurrency] 条连接并发拉取
/// - 单分片失败时从已写入位置继续重试（最多 [maxAttemptsPerChunk] 次）
/// - 任何环节不支持或失败则清理临时文件并返回 false，由调用方回退单连接下载
class MultiPartDownloader {
  MultiPartDownloader._();

  /// 小于该大小直接用单连接下载
  static const int minFileSizeForMultiPart = 4 * 1024 * 1024;

  /// 默认分片大小（1 MiB）
  static const int defaultChunkSize = 1024 * 1024;

  /// 默认并发连接数
  static const int defaultConcurrency = 8;

  /// 单分片最大失败重试次数（每次从断点继续）
  static const int maxAttemptsPerChunk = 4;

  /// 尝试多线程下载
  ///
  /// 返回 true 表示已完整写入 [savePath]；返回 false 表示未启用或失败，
  /// 调用方应回退到单连接下载（失败时会删除残留文件）。
  static Future<bool> download(
    String url,
    String savePath, {
    DownloadProgressCallback? onProgress,
    int chunkSize = defaultChunkSize,
    int concurrency = defaultConcurrency,
    Dio? dio,
  }) async {
    final ownDio = dio == null;
    final client = dio ?? _createDio();

    try {
      final meta = await _probe(client, url);
      if (meta == null ||
          !meta.acceptsRanges ||
          meta.total < minFileSizeForMultiPart) {
        return false;
      }

      await _downloadInParts(
        client,
        url,
        savePath,
        meta.total,
        onProgress: onProgress,
        chunkSize: chunkSize <= 0 ? defaultChunkSize : chunkSize,
        concurrency: concurrency <= 0 ? defaultConcurrency : concurrency,
      );
      return true;
    } on RangeUnsupportedException {
      await _deleteIfExists(savePath);
      return false;
    } catch (_) {
      await _deleteIfExists(savePath);
      return false;
    } finally {
      if (ownDio) client.close();
    }
  }

  static Dio _createDio() {
    return Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(minutes: 2),
        followRedirects: true,
        maxRedirects: 5,
      ),
    );
  }

  /// HEAD 探测文件大小与 Range 支持
  static Future<_RemoteMeta?> _probe(Dio client, String url) async {
    try {
      final response = await client.head<dynamic>(
        url,
        options: Options(
          followRedirects: true,
          maxRedirects: 5,
          receiveTimeout: const Duration(seconds: 20),
          validateStatus: (status) => status != null && status < 400,
        ),
      );
      if (response.statusCode != 200) return null;

      final total =
          int.tryParse(response.headers.value('content-length') ?? '');
      final acceptRanges =
          (response.headers.value('accept-ranges') ?? '').toLowerCase();
      if (total == null || total <= 0) return null;
      return _RemoteMeta(
        total: total,
        acceptsRanges: acceptRanges.contains('bytes'),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> _downloadInParts(
    Dio client,
    String url,
    String savePath,
    int total, {
    DownloadProgressCallback? onProgress,
    required int chunkSize,
    required int concurrency,
  }) async {
    final file = File(savePath);
    await file.parent.create(recursive: true);
    // FileMode.write 会先截断/创建文件
    final raf = await file.open(mode: FileMode.write);
    final writer = _WriteQueue(raf);

    var received = 0;
    var lastNotifyMs = 0;

    void addBytes(int delta) {
      received += delta;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - lastNotifyMs >= 100 || received >= total) {
        lastNotifyMs = now;
        onProgress?.call(received, total);
      }
    }

    try {
      await raf.truncate(total);

      final ranges = <_ChunkRange>[];
      for (var start = 0; start < total; start += chunkSize) {
        final end = start + chunkSize - 1 < total
            ? start + chunkSize - 1
            : total - 1;
        ranges.add(_ChunkRange(start, end));
      }

      var nextIndex = 0;
      Future<void> worker() async {
        while (true) {
          final index = nextIndex;
          nextIndex += 1;
          if (index >= ranges.length) return;
          final range = ranges[index];
          await _downloadChunk(
            client,
            url,
            range,
            writer,
            addBytes,
          );
        }
      }

      final workerCount = concurrency < 1
          ? 1
          : (concurrency > ranges.length ? ranges.length : concurrency);
      await Future.wait(
        List<Future<void>>.generate(workerCount, (_) => worker()),
      );

      await writer.flush();
      if (received != total) {
        throw StateError('分片下载字节数不完整：$received/$total');
      }
      await raf.flush();
      await raf.close();
      onProgress?.call(total, total);
    } catch (_) {
      try {
        await writer.flush();
      } catch (_) {}
      try {
        await raf.close();
      } catch (_) {}
      rethrow;
    }
  }

  /// 下载单个分片，失败时从已写入位置续传重试
  static Future<void> _downloadChunk(
    Dio client,
    String url,
    _ChunkRange range,
    _WriteQueue writer,
    void Function(int delta) addBytes,
  ) async {
    var offset = range.start;
    var attempts = 0;

    while (offset <= range.end) {
      try {
        final response = await client.get<ResponseBody>(
          url,
          options: Options(
            responseType: ResponseType.stream,
            followRedirects: true,
            maxRedirects: 5,
            receiveTimeout: const Duration(minutes: 2),
            headers: {'Range': 'bytes=$offset-${range.end}'},
            validateStatus: (status) => status != null,
          ),
        );

        final status = response.statusCode ?? 0;
        final body = response.data;

        if (status == 200) {
          // 服务器忽略了 Range，返回整包：无法按偏移拼接
          try {
            await body?.stream.listen((_) {}).cancel();
          } catch (_) {}
          throw const RangeUnsupportedException();
        }
        if (status != 206) {
          throw HttpException('Range 请求失败：HTTP $status');
        }

        final contentRange = response.headers.value('content-range') ?? '';
        if (!contentRange.startsWith('bytes $offset-')) {
          throw HttpException('Content-Range 不匹配：$contentRange');
        }
        if (body == null) {
          throw const HttpException('分片响应为空');
        }

        await for (final chunk in body.stream) {
          if (chunk.isEmpty) continue;
          if (offset + chunk.length - 1 > range.end) {
            throw const HttpException('分片数据超出请求范围');
          }
          await writer.write(offset, chunk);
          offset += chunk.length;
          addBytes(chunk.length);
          if (offset > range.end) break;
        }

        if (offset <= range.end) {
          throw const HttpException('分片提前结束');
        }
      } on RangeUnsupportedException {
        rethrow;
      } catch (_) {
        attempts += 1;
        if (attempts >= maxAttemptsPerChunk) {
          rethrow;
        }
        await Future<void>.delayed(
          Duration(milliseconds: 300 * attempts),
        );
      }
    }
  }

  static Future<void> _deleteIfExists(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}

class _RemoteMeta {
  final int total;
  final bool acceptsRanges;

  const _RemoteMeta({required this.total, required this.acceptsRanges});
}

class _ChunkRange {
  final int start;
  final int end;

  const _ChunkRange(this.start, this.end);
}

/// 共享文件句柄的顺序写入队列（避免并发 setPosition / write 位置串扰）
class _WriteQueue {
  final RandomAccessFile _raf;
  Future<void> _tail = Future<void>.value();

  _WriteQueue(this._raf);

  Future<void> write(int position, List<int> bytes) {
    final completer = Completer<void>();
    _tail = _tail.then((_) async {
      try {
        await _raf.setPosition(position);
        await _raf.writeFrom(bytes);
        completer.complete();
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> flush() => _tail;
}
