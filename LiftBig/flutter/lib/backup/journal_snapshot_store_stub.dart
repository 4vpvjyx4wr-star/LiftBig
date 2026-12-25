import 'journal_snapshot_store.dart';

JournalSnapshotStore createPlatformJournalSnapshotStore() =>
    MemoryJournalSnapshotStore();

/// Web has no app-documents SQLite file to replace.
Future<void> wipeDefaultJournalFiles() async {}
