import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../database/trip_database.dart';
import '../utils/backup_service.dart';
import '../utils/trip_helpers.dart';
import '../widgets/feedback.dart';

/// The phone's own share, save and open screens. Replaceable in tests.
class BackupActions {
  const BackupActions();

  /// Opens the share sheet (Drive, WhatsApp, email...). False if dismissed.
  Future<bool> share(CreatedBackup b) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            b.bytes,
            name: b.fileName,
            mimeType: 'application/zip',
          ),
        ],
        fileNameOverrides: [b.fileName],
        subject: 'TripMate backup',
      ),
    );
    return result.status != ShareResultStatus.dismissed;
  }

  /// The system "save as" screen; no storage permission needed.
  Future<bool> save(CreatedBackup b) async =>
      await FilePicker.saveFile(
        fileName: b.fileName,
        bytes: b.bytes,
        mimeType: 'application/zip',
        dialogTitle: 'Save TripMate backup',
      ) !=
      null;

  /// The system file picker; null if nothing was chosen.
  Future<Uint8List?> pickBackup() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Choose a TripMate backup',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    return files.isEmpty ? null : files.first.readAsBytes();
  }
}

/// Settings → Data management: create, restore and inspect backups.
/// Pops with true when data was restored, so the home screen reloads.
class SettingsScreen extends StatefulWidget {
  final BackupActions actions;

  const SettingsScreen({super.key, this.actions = const BackupActions()});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  LastBackupInfo? last;
  bool loadingInfo = true;
  bool busy = false;
  bool restored = false;

  @override
  void initState() {
    super.initState();
    loadInfo();
  }

  Future<void> loadInfo() async {
    final info = await LastBackupInfo.read();
    if (!mounted) return;
    setState(() {
      last = info;
      loadingInfo = false;
    });
  }

  String sizeText(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

  String when(DateTime d) => DateFormat('d MMM yyyy, h:mm a').format(d);

  /// Shows the progress bar only while real work runs (not while a
  /// dialog waits for the user).
  Future<T> withBusy<T>(Future<T> Function() work) async {
    setState(() => busy = true);
    try {
      return await work();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // --------------------------------------------------------- create

  Future<void> createBackupFlow() async {
    if (busy) return;
    final CreatedBackup backup;
    try {
      backup = await withBusy(() => createBackup(TripDatabase.instance));
    } catch (e) {
      if (mounted) showMessage(context, 'Could not create the backup: $e');
      return;
    }
    if (!mounted) return;
    final s = backup.summary;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Backup ready'),
        content: Text(
          '${backup.fileName}\n${sizeText(backup.bytes.length)} · '
          '${plural(s.trips, 'trip')} · ${plural(s.expenses, 'expense')} · '
          '${plural(s.photos, 'photo')}'
          '${backup.missingPhotos > 0 ? '\n\n${backup.missingPhotos} photo file(s) were missing on the phone; those trips will show the landscape.' : ''}'
          '\n\nSave it somewhere safe, such as Google Drive or another device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'save'),
            child: const Text('Save to phone'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'share'),
            child: const Text('Share'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    try {
      final done = choice == 'share'
          ? await widget.actions.share(backup)
          : await withBusy(() => widget.actions.save(backup));
      if (!done) return; // cancelled in the system screen
      await LastBackupInfo(
        date: s.createdAt,
        fileName: backup.fileName,
        sizeBytes: backup.bytes.length,
        trips: s.trips,
        expenses: s.expenses,
      ).save();
      await loadInfo();
      if (mounted) {
        showMessage(
          context,
          choice == 'share' ? 'Backup shared' : 'Backup saved',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, 'Could not save the backup: $e');
    }
  }

  // -------------------------------------------------------- restore

  Future<void> restoreFlow() async {
    if (busy) return;
    final Uint8List? bytes;
    try {
      bytes = await widget.actions.pickBackup();
    } catch (e) {
      if (mounted) showMessage(context, 'Could not open the file: $e');
      return;
    }
    if (bytes == null || !mounted) return;
    final CheckedBackup backup;
    try {
      backup = checkBackup(bytes);
    } on BackupException catch (e) {
      if (mounted) await showProblem(e.message);
      return;
    }
    if (!mounted || !await confirmRestore(backup.summary)) return;
    try {
      await withBusy(() => restoreBackup(TripDatabase.instance, backup));
      restored = true;
      if (mounted) showMessage(context, 'Backup restored');
    } catch (e) {
      if (mounted) await showProblem('$e');
    }
  }

  Future<void> showProblem(String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.error_outline),
      title: const Text('Cannot restore this backup'),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  Future<bool> confirmRestore(BackupSummary s) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore this backup?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Made on ${when(s.createdAt)}'),
                const SizedBox(height: 8),
                Text(
                  '${plural(s.trips, 'trip')} · '
                  '${plural(s.expenses, 'expense')} · '
                  '${plural(s.people, 'person', 'people')}\n'
                  '${plural(s.activities, 'activity', 'activities')} · '
                  '${plural(s.bookings, 'booking')} · '
                  '${plural(s.packingItems, 'packing item')} · '
                  '${plural(s.photos, 'photo')}',
                ),
                const SizedBox(height: 16),
                Text(
                  'Restoring this backup may replace your existing TripMate '
                  'data. Make sure you have a recent backup before continuing.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      ) ??
      false;

  // ------------------------------------------------------------ info

  void showBackupInfo() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('About backups'),
      content: const SingleChildScrollView(
        child: Text(
          'A backup is one ZIP file with everything in TripMate: trips, '
          'itinerary, expenses and how they are split, people, packing '
          'lists (with what is ticked), bookings and trip cover photos.\n\n'
          'It works offline. Nothing is uploaded unless you choose to share '
          'the file, for example to Google Drive.\n\n'
          'Before restoring, the file is fully checked. Restoring replaces '
          'all current data in one step: if anything goes wrong, nothing is '
          'changed.',
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  Widget lastBackupCard() {
    final info = last;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.history),
        title: const Text('Last backup'),
        subtitle: Text(
          loadingInfo
              ? 'Checking…'
              : info == null
              ? 'No backup created yet.'
              : '${when(info.date)}\n${info.fileName} · '
                    '${sizeText(info.sizeBytes)}\n'
                    '${plural(info.trips, 'trip')} · '
                    '${plural(info.expenses, 'expense')}',
        ),
        isThreeLine: info != null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) Navigator.pop(context, restored);
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AbsorbPointer(
        absorbing: busy,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
              child: Text(
                'Data management',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            if (busy) const LinearProgressIndicator(),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: const Text('Create backup'),
                    subtitle: const Text(
                      'Save all trips and photos to one file',
                    ),
                    onTap: createBackupFlow,
                  ),
                  ListTile(
                    leading: const Icon(Icons.restore),
                    title: const Text('Restore backup'),
                    subtitle: const Text(
                      'Replace data with a TripMate backup file',
                    ),
                    onTap: restoreFlow,
                  ),
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Backup information'),
                    subtitle: const Text('What a backup contains'),
                    onTap: showBackupInfo,
                  ),
                ],
              ),
            ),
            lastBackupCard(),
          ],
        ),
      ),
    ),
  );
}
