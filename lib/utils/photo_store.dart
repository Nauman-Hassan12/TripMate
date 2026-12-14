import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// Keeps trip cover photos in the app's private folder, next to the
/// database. Photos are copied in, so a trip keeps its picture even if
/// the original is deleted from the phone's gallery.
class PhotoStore {
  PhotoStore._();

  /// Lets tests use a temporary folder.
  @visibleForTesting
  static String? folderForTesting;

  static Future<Directory> _folder() async {
    final dir = Directory(
      folderForTesting ?? join(await getDatabasesPath(), 'trip_photos'),
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// The folder's full path (created if needed).
  static Future<String> folderPath() async => (await _folder()).path;

  /// True if [path] is a photo this store already keeps.
  static Future<bool> owns(String path) async =>
      isWithin((await _folder()).path, path);

  /// Copies the picked photo at [sourcePath] into the app folder and
  /// returns the new path. A photo already in the folder is kept as it is.
  static Future<String> keep(String sourcePath) async {
    if (await owns(sourcePath)) return sourcePath;
    final folder = await _folder();
    final ext = extension(sourcePath).isEmpty ? '.jpg' : extension(sourcePath);
    final name = 'trip_${DateTime.now().microsecondsSinceEpoch}$ext';
    final copy = await File(sourcePath).copy(join(folder.path, name));
    return copy.path;
  }

  /// Deletes a kept photo. Paths outside the app folder are never touched,
  /// and a missing file is not an error.
  static Future<void> remove(String? path) async {
    if (path == null || !await owns(path)) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Not important: at worst an unused file stays behind.
    }
  }
}
