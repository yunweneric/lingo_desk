import 'scanned_project_data.dart';

/// No-op scanner for platforms without `dart:io` (web), where there is
/// no folder to walk.
Future<List<RawScannedFile>> scanProjectDirectory(String root) async =>
    const [];

/// Always false on web: there is no local filesystem to look in, so a
/// project can never be re-read and sync is offered nowhere.
Future<bool> folderExists(String root) async => false;
