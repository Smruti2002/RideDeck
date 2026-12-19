import 'dart:async';

/// Search-as-you-type rules from the SDD: suggestions start at
/// [minChars] characters after a [pause] in typing, at most one request is
/// in flight, and results are cached for the session.
///
/// [T] is the result type. Results for text that is no longer in the box are
/// dropped.
class SuggestDebouncer<T> {
  SuggestDebouncer({
    required this.fetch,
    required this.onResults,
    this.onError,
    this.minChars = 3,
    this.pause = const Duration(milliseconds: 300),
  });

  final Future<List<T>> Function(String query) fetch;
  final void Function(String query, List<T> results) onResults;
  final void Function(String query, Object error)? onError;
  final int minChars;
  final Duration pause;

  final Map<String, List<T>> _cache = {};
  Timer? _timer;
  String _text = '';
  bool _inFlight = false;
  String? _queued;

  /// Number of requests actually sent (for tests and diagnostics).
  int requestCount = 0;

  bool get inFlight => _inFlight;

  static String normalize(String s) =>
      s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Call on every change of the search box.
  void textChanged(String text) {
    _text = normalize(text);
    _timer?.cancel();
    if (_text.length < minChars) {
      _queued = null;
      onResults(_text, const []);
      return;
    }
    final cached = _cache[_text];
    if (cached != null) {
      _queued = null;
      onResults(_text, cached);
      return;
    }
    _timer = Timer(pause, () => _send(_text));
  }

  void _send(String q) {
    if (_inFlight) {
      _queued = q; // the newest text wins; older queued text is dropped
      return;
    }
    _inFlight = true;
    requestCount++;
    fetch(q)
        .then(
          (r) {
            _cache[q] = r;
            if (q == _text) onResults(q, r);
          },
          onError: (Object e) {
            if (q == _text) onError?.call(q, e);
          },
        )
        .whenComplete(() {
          _inFlight = false;
          final next = _queued;
          _queued = null;
          if (next != null && next == _text && !_cache.containsKey(next)) {
            _send(next);
          }
        });
  }

  void clearCache() => _cache.clear();

  void dispose() => _timer?.cancel();
}
