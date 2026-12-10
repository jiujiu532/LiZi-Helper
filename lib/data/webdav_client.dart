import 'dart:convert';
import 'dart:io';

/// WebDAV 只传一个已知文件，不做目录浏览。
class WebDavClient {
  WebDavClient({HttpClient? http}) : _http = http ?? HttpClient();

  final HttpClient _http;
  static const fileName = 'lizi_store.json';

  /// 释放底层 TLS 连接池与 Socket，避免页面销毁后泄漏原生句柄。
  void close() {
    _http.close(force: true);
  }

  Uri fileUri(String endpoint) {
    var raw = endpoint.trim();
    if (raw.isEmpty) {
      throw const FormatException('请填写 WebDAV 地址');
    }
    if (!raw.contains('://')) raw = 'https://$raw';
    var uri = Uri.parse(raw);
    if (uri.host.isEmpty) {
      throw const FormatException('地址无效');
    }
    final path = uri.path.endsWith(fileName)
        ? uri.path
        : '${uri.path.endsWith('/') ? uri.path : '${uri.path}/'}$fileName';
    return uri.replace(path: path);
  }

  Future<void> put({
    required String endpoint,
    required String user,
    required String password,
    required String body,
    bool allowHttp = false,
  }) async {
    final uri = fileUri(endpoint);
    _assertScheme(uri, allowHttp);
    final req = await _http.putUrl(uri);
    _auth(req, user, password);
    req.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    req.add(utf8.encode(body));
    final res = await req.close().timeout(const Duration(seconds: 20));
    await res.drain<void>();
    if (res.statusCode != 200 &&
        res.statusCode != 201 &&
        res.statusCode != 204) {
      throw HttpException('上传失败 HTTP ${res.statusCode}', uri: uri);
    }
  }

  Future<String> get({
    required String endpoint,
    required String user,
    required String password,
    bool allowHttp = false,
  }) async {
    final uri = fileUri(endpoint);
    _assertScheme(uri, allowHttp);
    final req = await _http.getUrl(uri);
    _auth(req, user, password);
    final res = await req.close().timeout(const Duration(seconds: 20));
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode == 401) {
      throw const HttpException('用户名或密码不对');
    }
    if (res.statusCode == 404) {
      throw const HttpException('远端还没有备份文件');
    }
    if (res.statusCode != 200) {
      throw HttpException('下载失败 HTTP ${res.statusCode}', uri: uri);
    }
    return text;
  }

  void _auth(HttpClientRequest req, String user, String password) {
    final token = base64Encode(utf8.encode('$user:$password'));
    req.headers.set(HttpHeaders.authorizationHeader, 'Basic $token');
  }

  void _assertScheme(Uri uri, bool allowHttp) {
    if (uri.scheme == 'https') return;
    if (uri.scheme == 'http' && allowHttp) return;
    throw const FormatException('默认只用 HTTPS。局域网 HTTP 请打开允许明文');
  }
}
