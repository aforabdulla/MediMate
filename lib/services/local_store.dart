import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

/// Device storage (4.4 Offline Support).
///  * `cache` keeps the last data loaded from Supabase so the app opens offline.
///  * `queue` keeps dose ticks made offline until they can be synced.
class LocalStore {
  static const _cacheBox = 'medimate_cache';
  static const _queueBox = 'medimate_queue';

  late Box<String> _cache;
  late Box<String> _queue;

  Future<void> init() async {
    await Hive.initFlutter();
    _cache = await Hive.openBox<String>(_cacheBox);
    _queue = await Hive.openBox<String>(_queueBox);
  }

  // ------------------------------------------------------------------ cache

  void put(String key, Object? value) => _cache.put(key, jsonEncode(value));

  T? get<T>(String key) {
    final raw = _cache.get(key);
    return raw == null ? null : jsonDecode(raw) as T;
  }

  Future<void> clearCache() => _cache.clear();

  // ------------------------------------------------------------------ queue

  /// Pending operations in the order they were made.
  List<QueuedOp> get pending => _queue.keys
      .map((k) => QueuedOp(k as int, jsonDecode(_queue.get(k)!) as Map<String, dynamic>))
      .toList()
    ..sort((a, b) => a.key.compareTo(b.key));

  int get pendingCount => _queue.length;

  Future<void> enqueue(Map<String, dynamic> op) => _queue.add(jsonEncode(op));

  Future<void> remove(int key) => _queue.delete(key);

  Future<void> clearQueue() => _queue.clear();
}

class QueuedOp {
  final int key;
  final Map<String, dynamic> data;
  const QueuedOp(this.key, this.data);
}
