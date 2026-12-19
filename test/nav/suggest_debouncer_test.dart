import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/nav/suggest_debouncer.dart';

void main() {
  late List<String> sent;
  late List<(String, List<String>)> shown;
  late Map<String, Completer<List<String>>> pending;

  SuggestDebouncer<String> make() {
    sent = [];
    shown = [];
    pending = {};
    return SuggestDebouncer<String>(
      fetch: (q) {
        sent.add(q);
        return (pending[q] = Completer<List<String>>()).future;
      },
      onResults: (q, r) => shown.add((q, r)),
    );
  }

  test('nothing is sent under 3 characters', () {
    fakeAsync((t) {
      final d = make();
      d.textChanged('n');
      d.textChanged('na');
      t.elapse(const Duration(seconds: 1));
      expect(sent, isEmpty);
    });
  });

  test('waits for a 300 ms pause in typing', () {
    fakeAsync((t) {
      final d = make();
      d.textChanged('nan');
      t.elapse(const Duration(milliseconds: 299));
      expect(sent, isEmpty);
      t.elapse(const Duration(milliseconds: 1));
      expect(sent, ['nan']);
    });
  });

  test('fast typing sends one request for the final text', () {
    fakeAsync((t) {
      final d = make();
      for (final s in ['nan', 'nand', 'nandi', 'nandi ', 'nandi h']) {
        d.textChanged(s);
        t.elapse(const Duration(milliseconds: 150));
      }
      t.elapse(const Duration(milliseconds: 300));
      expect(sent, ['nandi h']);
    });
  });

  test('one request in flight; the newest text goes next', () {
    fakeAsync((t) {
      final d = make();
      d.textChanged('nan');
      t.elapse(const Duration(milliseconds: 300));
      expect(sent, ['nan']);
      d.textChanged('nand');
      t.elapse(const Duration(milliseconds: 300));
      d.textChanged('nandi');
      t.elapse(const Duration(milliseconds: 300));
      expect(sent, ['nan'], reason: 'still waiting for the first answer');
      pending['nan']!.complete(['old']);
      t.flushMicrotasks();
      // The stale answer is not shown; the newest text is sent.
      expect(shown, isEmpty);
      expect(sent, ['nan', 'nandi']);
      pending['nandi']!.complete(['Nandi Hills']);
      t.flushMicrotasks();
      expect(shown.single.$1, 'nandi');
      expect(shown.single.$2, ['Nandi Hills']);
    });
  });

  test('results are cached for the session', () {
    fakeAsync((t) {
      final d = make();
      d.textChanged('nandi');
      t.elapse(const Duration(milliseconds: 300));
      pending['nandi']!.complete(['Nandi Hills']);
      t.flushMicrotasks();
      d.textChanged('nandi hills');
      t.elapse(const Duration(milliseconds: 300));
      pending['nandi hills']!.complete(['x']);
      t.flushMicrotasks();
      d.textChanged('Nandi ');
      t.elapse(const Duration(seconds: 1));
      expect(sent, ['nandi', 'nandi hills']);
      expect(shown.last.$1, 'nandi');
      expect(shown.last.$2, ['Nandi Hills']);
      expect(d.requestCount, 2);
    });
  });

  test('clearing the box clears the list at once', () {
    fakeAsync((t) {
      final d = make();
      d.textChanged('nandi');
      d.textChanged('');
      t.elapse(const Duration(seconds: 1));
      expect(sent, isEmpty);
      expect(shown.single.$1, '');
      expect(shown.single.$2, isEmpty);
    });
  });
}
