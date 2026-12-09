import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import 'media_node.dart';
import 'media_source.dart';

/// Standard WebDAV source compatible with Alist, OpenList, Synology/QNAP NAS,
/// and cloud WebDAV gateways.
class WebDavMediaSource extends MediaSource {
  WebDavMediaSource(this.config, {http.Client? client})
      : _client = client ?? http.Client();

  @override
  final SourceConfig config;
  final http.Client _client;

  @override
  bool get supportsDirectLocalPath => false;

  Map<String, String> _authHeaders() {
    final headers = <String, String>{
      'User-Agent': 'KomaPlayer/0.1',
    };
    final user = config.username ?? '';
    final pass = config.password ?? '';
    if (user.isNotEmpty || pass.isNotEmpty) {
      final token = base64Encode(utf8.encode('$user:$pass'));
      headers['Authorization'] = 'Basic $token';
    }
    return headers;
  }

  Uri _buildUri(String relativePath) {
    final base = config.rootPathOrUrl.endsWith('/')
        ? config.rootPathOrUrl
        : '${config.rootPathOrUrl}/';
    final cleanRel =
        relativePath.startsWith('/') ? relativePath.substring(1) : relativePath;
    final encodedSegments =
        cleanRel.split('/').where((s) => s.isNotEmpty).map(Uri.encodeComponent);
    return Uri.parse('$base${encodedSegments.join('/')}');
  }

  @override
  Future<bool> testConnection() async {
    try {
      final req = http.Request('PROPFIND', _buildUri(''))
        ..headers.addAll(_authHeaders())
        ..headers['Depth'] = '0';
      final res = await _client.send(req).timeout(const Duration(seconds: 10));
      return res.statusCode == 207 || res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<MediaNode>> listChildren(String folderNodeId) async {
    final uri = _buildUri(folderNodeId);
    final req = http.Request('PROPFIND', uri)
      ..headers.addAll(_authHeaders())
      ..headers['Depth'] = '1'
      ..headers['Content-Type'] = 'application/xml; charset=utf-8'
      ..body =
          '<?xml version="1.0" encoding="utf-8"?><D:propfind xmlns:D="DAV:"><D:allprop/></D:propfind>';

    final streamed = await _client.send(req).timeout(const Duration(seconds: 15));
    final body = await streamed.stream.bytesToString();
    if (streamed.statusCode != 207 && streamed.statusCode != 200) {
      throw HttpException(
        'WebDAV PROPFIND failed (${streamed.statusCode})',
        uri: uri,
      );
    }

    final doc = XmlDocument.parse(body);
    final baseUriPath = Uri.parse(config.rootPathOrUrl).path;
    final requestPathNorm = _normalizeSlash(uri.path);
    final nodes = <MediaNode>[];

    for (final response in doc.findAllElements('response', namespace: '*')) {
      final hrefEl = response.findAllElements('href', namespace: '*').firstOrNull;
      if (hrefEl == null) continue;

      final decodedHref = Uri.decodeFull(hrefEl.innerText.trim());
      final hrefPath = _normalizeSlash(Uri.tryParse(decodedHref)?.path ?? decodedHref);
      if (hrefPath == requestPathNorm) continue; // Skip self entry.

      final isCollection = response
          .findAllElements('collection', namespace: '*')
          .isNotEmpty;
      final sizeStr = response
          .findAllElements('getcontentlength', namespace: '*')
          .firstOrNull
          ?.innerText
          .trim();
      final etag = response
          .findAllElements('getetag', namespace: '*')
          .firstOrNull
          ?.innerText
          .trim();

      String rel = hrefPath;
      final normBase = _normalizeSlash(baseUriPath);
      if (rel.startsWith(normBase)) {
        rel = rel.substring(normBase.length);
      }
      if (rel.startsWith('/')) rel = rel.substring(1);
      if (rel.endsWith('/')) rel = rel.substring(0, rel.length - 1);
      if (rel.isEmpty) continue;

      final name = rel.split('/').last;
      final node = MediaNode(
        sourceId: config.id,
        sourceType: SourceType.webdav,
        nodeId: rel,
        parentId: folderNodeId,
        name: name,
        path: rel,
        isDirectory: isCollection,
        sizeBytes: int.tryParse(sizeStr ?? '') ?? 0,
        etag: etag,
      );
      if (isCollection || node.isVideo || node.isSubtitle) {
        nodes.add(node);
      }
    }

    nodes.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return nodes;
  }

  @override
  Future<StreamDescriptor> resolveRemoteStream(
    MediaNode node, {
    bool forceRefresh = false,
  }) async {
    return StreamDescriptor(
      url: _buildUri(node.nodeId),
      headers: _authHeaders(),
    );
  }

  String _normalizeSlash(String path) {
    final trimmed = path.endsWith('/') && path.length > 1
        ? path.substring(0, path.length - 1)
        : path;
    return trimmed.isEmpty ? '/' : trimmed;
  }
}

class HttpException implements Exception {
  HttpException(this.message, {this.uri});
  final String message;
  final Uri? uri;
  @override
  String toString() => 'HttpException: $message ($uri)';
}
