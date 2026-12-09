import 'media_node.dart';
import 'media_source.dart';

/// Drop-in base template for native cloud drives (Aliyun Drive, 115, Quark,
/// Google Drive, OneDrive).
///
/// Implement the 4 core API calls below and register the provider in
/// [SourceRegistry] — LocalStreamProxy and TmdbScraper will automatically handle
/// HTTP Range streaming, 401/403 link auto-refresh, and anti-rate-limit scanning.
abstract class NativeCloudProviderBase extends CloudDriveProvider {
  NativeCloudProviderBase(this.config);

  @override
  final SourceConfig config;

  final Map<String, StreamDescriptor> _cachedDirectLinks = {};

  @override
  bool get supportsDirectLocalPath => false;

  /// Override with the cloud drive's native direct-download URL API.
  Future<StreamDescriptor> fetchFreshDirectUrl(MediaNode node);

  @override
  Future<StreamDescriptor> resolveRemoteStream(
    MediaNode node, {
    bool forceRefresh = false,
  }) async {
    final existing = _cachedDirectLinks[node.nodeId];
    if (!forceRefresh && existing != null && !existing.isExpired) {
      return existing;
    }
    if (forceRefresh) {
      await refreshAccessToken();
    }
    final fresh = await fetchFreshDirectUrl(node);
    _cachedDirectLinks[node.nodeId] = fresh;
    return fresh;
  }
}
