/// Abstraction over wall-clock time so domain and sync logic can be tested
/// deterministically without depending on [DateTime.now].
abstract class Clock {
  DateTime now();
}

/// Production [Clock] backed by the system wall clock.
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// Mutable deterministic [Clock] for unit and integration tests.
class FixedClock implements Clock {
  FixedClock(DateTime current) : _current = current;

  DateTime _current;

  @override
  DateTime now() => _current;

  void set(DateTime value) {
    _current = value;
  }

  void advance(Duration delta) {
    _current = _current.add(delta);
  }
}
