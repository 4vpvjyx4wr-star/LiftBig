/// Last-start crash text. Production writes a file; tests use memory.
abstract class StartupErrorStore {
  Future<void> write(String text);
  Future<String?> read();
  Future<void> clear();
}

class MemoryStartupErrorStore implements StartupErrorStore {
  String? _text;

  @override
  Future<void> write(String text) async {
    _text = text;
  }

  @override
  Future<String?> read() async => _text;

  @override
  Future<void> clear() async {
    _text = null;
  }
}
