/// What was last read. Reads can overlap, for example after pulling down: only the newest one says
/// what is shown. A failed one keeps the value read before.
class LatestRead<T extends Object> {
  int _reads = 0;
  T? value;
  Exception? error;

  Future<void> run(Future<T> Function() read) async {
    final number = ++_reads;
    try {
      final result = await read();
      if (number != _reads) return;
      value = result;
      error = null;
    } on Exception catch (failure) {
      if (number == _reads) error = failure;
    }
  }
}
