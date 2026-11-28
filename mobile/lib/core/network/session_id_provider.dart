import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../storage/local_cache_store.dart';

/// Generates once and persists an RFC 4122 v4 UUID used as `X-Client-Session-Id`.
/// Enables zero-friction startup without login screens.
final clientSessionIdProvider = Provider<String>((ref) {
  final store = ref.watch(localCacheStoreProvider);
  final existing = store.getSessionId();
  if (existing != null && existing.trim().isNotEmpty) {
    return existing.trim();
  }
  final generated = const Uuid().v4();
  // Persist asynchronously without blocking startup.
  store.saveSessionId(generated);
  return generated;
});
