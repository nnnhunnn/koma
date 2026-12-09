import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../vfs/media_node.dart';
import '../vfs/media_source.dart';

/// Localhost HTTP Range proxy (`127.0.0.1:<ephemeral_port>`).
///
/// Why this exists:
/// 1. Keeps libmpv completely unaware of WebDAV/cloud authentication quirks.
/// 2. Injects custom User-Agent / Referer / Cookie / Authorization headers.
/// 3. Transparently refreshes expired cloud direct URLs on 401/403 responses
///    and resumes from the exact requested byte range without interrupting playback.
class LocalStreamProxy {
  LocalStreamProxy({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  HttpServer? _server;
  final Map<String, ({MediaSource source, MediaNode node})> _routes = {};
  int _counter = 0;

  int get port => _server?.port ?? 0;

  Future<void> start() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleRequest);
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _routes.clear();
  }

  /// Registers a remote [node] and returns a localhost URL ready for libmpv.
  Uri registerStream(MediaSource source, MediaNode node) {
    if (_server == null) {
      throw StateError('LocalStreamProxy.start() must be called first.');
    }
    final token = 's_${++_counter}_${DateTime.now().millisecondsSinceEpoch}';
    _routes[token] = (source: source, node: node);
    return Uri.parse('http://127.0.0.1:${_server!.port}/stream/$token');
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final segments = request.uri.pathSegments;
    if (segments.length != 2 || segments.first != 'stream') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final entry = _routes[segments[1]];
    if (entry == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    try {
      var upstream = await _sendUpstream(
        entry.source,
        entry.node,
        rangeHeader: rangeHeader,
        forceRefresh: false,
      );

      // Transparent expired-link recovery for cloud drives.
      if (upstream.statusCode == 401 || upstream.statusCode == 403) {
        await upstream.stream.drain<void>();
        upstream = await _sendUpstream(
          entry.source,
          entry.node,
          rangeHeader: rangeHeader,
          forceRefresh: true,
        );
      }

      request.response.statusCode = upstream.statusCode;
      for (final key in const [
        'content-type',
        'content-length',
        'content-range',
        'accept-ranges',
        'etag',
      ]) {
        final value = upstream.headers[key];
        if (value != null) {
          request.response.headers.set(key, value);
        }
      }

      await upstream.stream.pipe(request.response);
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.badGateway;
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<http.StreamedResponse> _sendUpstream(
    MediaSource source,
    MediaNode node, {
    required String? rangeHeader,
    required bool forceRefresh,
  }) async {
    final descriptor = await source.resolveRemoteStream(
      node,
      forceRefresh: forceRefresh,
    );
    final req = http.Request('GET', descriptor.url);
    req.headers.addAll(descriptor.headers);
    if (rangeHeader != null) {
      req.headers[HttpHeaders.rangeHeader] = rangeHeader;
    }
    return _client.send(req);
  }
}
