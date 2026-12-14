import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../database/trip_database.dart';
import '../models/trip.dart';
import '../utils/trip_report.dart';
import '../widgets/feedback.dart';

/// Shares and saves files using the phone's own screens. Replaceable in
/// tests, where there is no phone.
class ReportActions {
  const ReportActions();

  Future<void> share(Uint8List bytes, String fileName) =>
      Printing.sharePdf(bytes: bytes, filename: fileName);

  /// Opens the system "save as" screen (no storage permission needed).
  /// Returns false if the user cancelled.
  Future<bool> save(Uint8List bytes, String fileName) async =>
      await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: 'application/pdf',
        dialogTitle: 'Save trip report',
      ) !=
      null;
}

/// Generates a PDF report of a trip from the saved data, then lets the
/// user preview, share or save it, or generate a fresh copy.
class TripReportScreen extends StatefulWidget {
  final Trip trip;
  final ReportActions actions;

  const TripReportScreen({
    super.key,
    required this.trip,
    this.actions = const ReportActions(),
  });

  /// Tests build the PDF on the test isolate instead of a background one.
  @visibleForTesting
  static bool buildInBackground = true;

  @override
  State<TripReportScreen> createState() => _TripReportScreenState();
}

class _TripReportScreenState extends State<TripReportScreen> {
  Uint8List? pdf;
  TripReportData? data;
  String? error;
  bool working = false;

  String get fileName => reportFileName(widget.trip);

  @override
  void initState() {
    super.initState();
    generate();
  }

  /// Reads the latest data and builds the PDF. The heavy work runs in a
  /// background isolate so the screen keeps responding.
  Future<void> generate() async {
    setState(() {
      working = true;
      error = null;
    });
    try {
      final latest = await TripReportData.load(
        TripDatabase.instance,
        widget.trip,
      );
      final fonts = ReportFonts(
        await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
        await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
      );
      final bytes = TripReportScreen.buildInBackground
          ? await buildTripReportInBackground(latest, fonts)
          : await buildTripReport(latest, fonts);
      if (!mounted) return;
      setState(() {
        pdf = bytes;
        data = latest;
        working = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        working = false;
        // Only the first line: some errors are very long.
        error = 'Could not create the report.\n${'$e'.split('\n').first}';
      });
    }
  }

  void preview() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Report preview')),
        body: PdfPreview(
          build: (_) async => pdf!,
          pdfFileName: fileName,
          canChangePageFormat: false,
          canChangeOrientation: false,
          canDebug: false,
        ),
      ),
    ),
  );

  Future<void> share() async {
    try {
      await widget.actions.share(pdf!, fileName);
    } catch (e) {
      if (mounted) showMessage(context, 'Could not share the report: $e');
    }
  }

  Future<void> save() async {
    try {
      final saved = await widget.actions.save(pdf!, fileName);
      if (mounted && saved) showMessage(context, 'Report saved');
    } catch (e) {
      if (mounted) showMessage(context, 'Could not save the report: $e');
    }
  }

  String sizeText(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

  Widget readyCard() {
    final bytes = pdf!;
    final pages = countPdfPages(bytes);
    final d = data!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.picture_as_pdf,
                  size: 40,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fileName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '$pages page${pages == 1 ? '' : 's'} · '
                        '${sizeText(bytes.length)} · made at '
                        '${DateFormat('h:mm a').format(d.generatedAt)}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: preview,
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Preview'),
                ),
                FilledButton.tonalIcon(
                  onPressed: share,
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share'),
                ),
                FilledButton.tonalIcon(
                  onPressed: save,
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// What the report contains, with the real counts.
  Widget contentsCard() {
    final d = data!;
    final lines = [
      ('Cover', d.coverPhoto == null ? 'Landscape picture' : 'Your photo'),
      ('Trip overview', 'Dates, status and counts'),
      ('Budget summary', 'Spent, remaining and budget used'),
      ('Expenses', '${d.expenses.length} with category totals'),
      ('Group finances', '${d.people.length} people and who pays whom'),
      ('Itinerary', '${d.itinerary.length} activities by date'),
      ('Bookings', '${d.bookings.length} bookings'),
      ('Final summary', 'Totals and settlement status'),
    ];
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              'In this report',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          for (final (i, (title, detail)) in lines.indexed)
            ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 12,
                child: Text(
                  String.fromCharCode(65 + i),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              title: Text(title),
              subtitle: Text(detail),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Trip report'),
      actions: [
        IconButton(
          tooltip: 'Generate again',
          onPressed: working ? null : generate,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: working
        ? const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 12),
                Text('Creating your PDF…'),
              ],
            ),
          )
        : error != null
        ? Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 12),
                  Text(error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: generate,
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(12),
            children: [
              readyCard(),
              contentsCard(),
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 8, 8, 24),
                child: Text(
                  'The report uses the data saved right now. After changing '
                  'the trip, tap "Generate again" for an updated copy.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            ],
          ),
  );
}
