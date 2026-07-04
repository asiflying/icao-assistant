import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:icao_assistant/core/network/api_client.dart';

/// 创建绕过 HttpOverrides 的真实 HttpClient，避免无限递归
///
/// 在 _RedirectingHttpClient 构造时，HttpOverrides.global 已被设置为 _TestHttpOverrides，
/// 若直接调用 HttpClient() 会再次触发 HttpOverrides 从而无限递归。
/// 此函数临时清除全局 overrides，创建真实 HttpClient 后恢复。
HttpClient _createRealHttpClient() {
  final saved = HttpOverrides.current;
  HttpOverrides.global = null;
  try {
    return HttpClient();
  } finally {
    HttpOverrides.global = saved;
  }
}

/// 将所有 HTTP 请求重定向到本地测试服务器的 HttpClient
///
/// 使用 implements + noSuchMethod 模式，仅覆盖 openUrl 实现重定向，
/// 其余方法/属性转发给内部真实的 HttpClient 实例。
///
/// 关键：内部 `_real` 必须绕过 HttpOverrides 创建，
/// 否则会无限递归（HttpClient() → HttpOverrides → _RedirectingHttpClient → HttpClient() → ...）。
class _RedirectingHttpClient implements HttpClient {
  final int port;
  final HttpClient _real;

  _RedirectingHttpClient(this.port)
      : _real = _createRealHttpClient();

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    final redirected =
        Uri.http('localhost:$port', url.path, url.queryParameters);
    return _real.openUrl(method, redirected);
  }

  // ---- 转发常用 HTTP 方法到 _real ----
  @override
  Future<HttpClientRequest> open(
          String method, String host, int port, String path) =>
      _real.open(method, host, port, path);

  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      _real.get(host, port, path);

  @override
  Future<HttpClientRequest> getUrl(Uri url) => _real.getUrl(url);

  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      _real.post(host, port, path);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => _real.postUrl(url);

  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      _real.put(host, port, path);

  @override
  Future<HttpClientRequest> putUrl(Uri url) => _real.putUrl(url);

  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      _real.delete(host, port, path);

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => _real.deleteUrl(url);

  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      _real.head(host, port, path);

  @override
  Future<HttpClientRequest> headUrl(Uri url) => _real.headUrl(url);

  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      _real.patch(host, port, path);

  @override
  Future<HttpClientRequest> patchUrl(Uri url) => _real.patchUrl(url);

  @override
  void close({bool force = false}) => _real.close(force: force);

  // ---- 转发常用属性 ----
  @override
  Duration get idleTimeout => _real.idleTimeout;
  @override
  set idleTimeout(Duration value) => _real.idleTimeout = value;

  @override
  Duration? get connectionTimeout => _real.connectionTimeout;
  @override
  set connectionTimeout(Duration? value) => _real.connectionTimeout = value;

  @override
  int? get maxConnectionsPerHost => _real.maxConnectionsPerHost;
  @override
  set maxConnectionsPerHost(int? value) =>
      _real.maxConnectionsPerHost = value;

  @override
  bool get autoUncompress => _real.autoUncompress;
  @override
  set autoUncompress(bool value) => _real.autoUncompress = value;

  @override
  String? get userAgent => _real.userAgent;
  @override
  set userAgent(String? value) => _real.userAgent = value;

  // ---- 其余方法静默忽略 ----
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// 测试用 HttpOverrides，将所有 HttpClient 请求重定向到本地服务器
class _TestHttpOverrides extends HttpOverrides {
  final int port;

  _TestHttpOverrides(this.port);

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _RedirectingHttpClient(port);
  }
}

/// 模拟响应数据
class _MockResponse {
  final int statusCode;
  final Map<String, dynamic> body;

  _MockResponse(this.statusCode, this.body);
}

/// 路由处理器类型
typedef _RouteHandler = _MockResponse Function(HttpRequest request);

void main() {
  late HttpServer server;
  final Map<String, _RouteHandler> routes = {};

  setUp(() async {
    routes.clear();
    server = await HttpServer.bind('localhost', 0);
    server.listen((request) async {
      // 消费请求体（避免连接挂起）
      await request.drain<void>();

      final key = '${request.method}:${request.uri.path}';
      final handler = routes[key];
      if (handler != null) {
        final response = handler(request);
        final bodyBytes = utf8.encode(jsonEncode(response.body));
        request.response
          ..statusCode = response.statusCode
          ..headers.contentType = ContentType.json
          ..contentLength = bodyBytes.length
          ..add(bodyBytes);
      } else {
        final bodyBytes = utf8.encode(jsonEncode({'code': 1, 'message': 'No mock route for $key'}));
        request.response
          ..statusCode = 404
          ..headers.contentType = ContentType.json
          ..contentLength = bodyBytes.length
          ..add(bodyBytes);
      }
      await request.response.close();
    });
    HttpOverrides.global = _TestHttpOverrides(server.port);
  });

  tearDown(() async {
    HttpOverrides.global = null;
    await server.close();
  });

  /// 注册 GET 路由
  void mockGet(String path, int statusCode, Map<String, dynamic> body) {
    routes['GET:$path'] = (_) => _MockResponse(statusCode, body);
  }

  /// 注册 GET 路由（返回 500 以模拟服务器错误）
  void mockGetError(String path) {
    routes['GET:$path'] = (_) =>
        _MockResponse(500, {'code': 1, 'message': 'Internal Server Error'});
  }

  /// 注册 POST 路由
  void mockPost(String path, int statusCode, Map<String, dynamic> body) {
    routes['POST:$path'] = (_) => _MockResponse(statusCode, body);
  }

  /// 注册 POST 路由（返回 500 以模拟服务器错误）
  void mockPostError(String path) {
    routes['POST:$path'] = (_) =>
        _MockResponse(500, {'code': 1, 'message': 'Internal Server Error'});
  }

  // ===== lastRequestSucceeded 测试 =====

  group('ApiClient.lastRequestSucceeded', () {
    test('初始值为 true', () {
      final client = ApiClient();
      expect(client.lastRequestSucceeded, isTrue);
      client.dispose();
    });

    test('getVersion 成功后为 true', () async {
      mockGet('/api/version', 200, {
        'code': 0,
        'data': {
          'version': '1.1.0',
          'update_notes': 'test',
          'download_url': '/apks/test.apk',
          'pan_link': '',
          'file_size': 1024,
        },
        'message': 'success',
      });

      final client = ApiClient();
      await client.getVersion();
      expect(client.lastRequestSucceeded, isTrue);
      client.dispose();
    });

    test('getVersion 失败后为 false', () async {
      mockGetError('/api/version');

      final client = ApiClient();
      await client.getVersion();
      expect(client.lastRequestSucceeded, isFalse);
      client.dispose();
    });

    test('getAnnouncements 成功后为 true', () async {
      mockGet('/api/announcements', 200, {
        'code': 0,
        'data': [],
        'message': 'success',
      });

      final client = ApiClient();
      await client.getAnnouncements();
      expect(client.lastRequestSucceeded, isTrue);
      client.dispose();
    });

    test('getAnnouncements 失败后为 false', () async {
      mockGetError('/api/announcements');

      final client = ApiClient();
      await client.getAnnouncements();
      expect(client.lastRequestSucceeded, isFalse);
      client.dispose();
    });
  });

  // ===== getAnnouncementHistory 测试 =====

  group('ApiClient.getAnnouncementHistory', () {
    test('正常返回 List<Announcement>', () async {
      mockGet('/api/announcements/history', 200, {
        'code': 0,
        'data': [
          {
            'id': 1,
            'title': '公告1',
            'content': '内容1',
            'published_at': '2025-07-01T10:00:00',
            'is_active': 1,
            'created_at': '2025-07-01T10:00:00',
          },
          {
            'id': 2,
            'title': '公告2',
            'content': '内容2',
            'published_at': '2025-07-02T10:00:00',
            'is_active': 0,
            'created_at': '2025-07-02T10:00:00',
          },
        ],
        'message': 'success',
      });

      final client = ApiClient();
      final result = await client.getAnnouncementHistory();

      expect(result, hasLength(2));
      expect(result[0].id, 1);
      expect(result[0].title, '公告1');
      expect(result[0].isActive, 1);
      expect(result[1].id, 2);
      expect(result[1].title, '公告2');
      expect(result[1].isActive, 0);
      client.dispose();
    });

    test('空列表返回空 List', () async {
      mockGet('/api/announcements/history', 200, {
        'code': 0,
        'data': [],
        'message': 'success',
      });

      final client = ApiClient();
      final result = await client.getAnnouncementHistory();

      expect(result, isEmpty);
      client.dispose();
    });

    test('服务器错误返回空 List', () async {
      mockGetError('/api/announcements/history');

      final client = ApiClient();
      final result = await client.getAnnouncementHistory();

      expect(result, isEmpty);
      client.dispose();
    });

    test('code=1 返回空 List', () async {
      mockGet('/api/announcements/history', 200, {
        'code': 1,
        'data': null,
        'message': 'error',
      });

      final client = ApiClient();
      final result = await client.getAnnouncementHistory();

      expect(result, isEmpty);
      client.dispose();
    });
  });

  // ===== submitFeedback 测试 =====

  group('ApiClient.submitFeedback', () {
    test('成功返回 true', () async {
      mockPost('/api/feedback', 200, {
        'code': 0,
        'data': {
          'id': 1,
          'email': 'user@example.com',
          'content': '反馈内容',
          'status': 0,
          'created_at': '2025-07-04T10:00:00',
        },
        'message': 'success',
      });

      final client = ApiClient();
      final result = await client.submitFeedback('user@example.com', '反馈内容');

      expect(result, isTrue);
      client.dispose();
    });

    test('服务器错误返回 false', () async {
      mockPostError('/api/feedback');

      final client = ApiClient();
      final result = await client.submitFeedback('user@example.com', '反馈内容');

      expect(result, isFalse);
      client.dispose();
    });

    test('code=1 返回 false', () async {
      mockPost('/api/feedback', 200, {
        'code': 1,
        'data': null,
        'message': 'error',
      });

      final client = ApiClient();
      final result = await client.submitFeedback('user@example.com', '反馈内容');

      expect(result, isFalse);
      client.dispose();
    });
  });
}
