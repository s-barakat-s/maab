import 'dart:async';

/// Owns one application-scoped Quran runtime.
///
/// Route and screen objects may request the shared runtime, but only the
/// application owner may shut it down. Failed initialization is not cached,
/// and shutdown waits for an in-flight initialization before disposing the
/// resource exactly once.
final class QuranRuntimeOwner<T> {
  QuranRuntimeOwner({
    required Future<T> Function() create,
    required FutureOr<void> Function(T resource) dispose,
  }) : _create = create,
       _dispose = dispose;

  final Future<T> Function() _create;
  final FutureOr<void> Function(T resource) _dispose;

  Future<T>? _initialization;
  T? _resource;
  Future<void>? _shutdown;

  bool get isInitialized => _resource != null;

  /// True while one initialization attempt is in flight. A completed
  /// initialization keeps this true until shutdown, so callers interested in
  /// readiness must check [isInitialized] first.
  bool get isInitializing => _initialization != null;

  Future<T> open() async {
    final shutdown = _shutdown;
    if (shutdown != null) await shutdown;

    final resource = _resource;
    if (resource != null) return resource;
    final pending = _initialization;
    if (pending != null) return pending;

    late final Future<T> initialization;
    initialization = _create().then(
      (created) {
        if (identical(_initialization, initialization)) {
          _resource = created;
        }
        return created;
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_initialization, initialization)) {
          _initialization = null;
        }
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    _initialization = initialization;
    return initialization;
  }

  Future<void> shutdown() {
    final active = _shutdown;
    if (active != null) return active;

    late final Future<void> shutdown;
    shutdown = _shutdownCurrent().whenComplete(() {
      if (identical(_shutdown, shutdown)) _shutdown = null;
    });
    _shutdown = shutdown;
    return shutdown;
  }

  Future<void> _shutdownCurrent() async {
    final pending = _initialization;
    T? resource = _resource;
    if (resource == null && pending != null) {
      try {
        resource = await pending;
      } on Object {
        // The original initializer retains its meaningful error. There is no
        // resource to dispose after a failed initialization.
      }
    }
    if (identical(_initialization, pending)) _initialization = null;
    if (identical(_resource, resource)) _resource = null;
    if (resource != null) await _dispose(resource);
  }
}
