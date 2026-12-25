/// Same name as the Settings export and the saved-file import path.
const journalSnapshotFileName = 'liftbig-backup.json';

/// Rolling `liftbig-backup.json` in app documents. Production writes a file;
/// tests use memory.
abstract class JournalSnapshotStore {
  Future<void> write(String json);
  Future<String?> read();
}

class MemoryJournalSnapshotStore implements JournalSnapshotStore {
  String? json;

  @override
  Future<void> write(String json) async {
    this.json = json;
  }

  @override
  Future<String?> read() async => json;
}
