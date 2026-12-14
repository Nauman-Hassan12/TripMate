import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../database/trip_database.dart';
import '../models/booking.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/participant.dart';
import '../models/trip.dart';
import 'itinerary_dates.dart';
import 'settlement.dart';
import 'trip_helpers.dart';
import 'trip_summary.dart';

/// Builds the PDF trip report. Everything comes from the saved data, and
/// money uses the same functions as the app (TripSummary, computeBalances
/// and settleUp), so the report always agrees with the screens.

/// Everything the report needs, read from the database in one go.
class TripReportData {
  final Trip trip;
  final List<Expense> expenses;
  final List<Participant> people;
  final List<ItineraryItem> itinerary;
  final List<Booking> bookings;

  /// The cover photo's bytes, or null to draw the landscape instead.
  final Uint8List? coverPhoto;
  final DateTime generatedAt;

  const TripReportData({
    required this.trip,
    this.expenses = const [],
    this.people = const [],
    this.itinerary = const [],
    this.bookings = const [],
    this.coverPhoto,
    required this.generatedAt,
  });

  /// Reads a trip's data. A missing or unreadable photo is simply left out.
  static Future<TripReportData> load(TripDatabase db, Trip trip) async {
    final id = trip.id!;
    Uint8List? photo;
    if (trip.photoPath case final path?) {
      try {
        photo = await File(path).readAsBytes();
      } on FileSystemException {
        photo = null;
      }
    }
    return TripReportData(
      trip: trip,
      expenses: await db.getExpenses(id),
      people: await db.getParticipants(id),
      itinerary: await db.getItems(id),
      bookings: await db.getBookings(id),
      coverPhoto: photo,
      generatedAt: DateTime.now(),
    );
  }
}

/// The two font files embedded in the PDF.
class ReportFonts {
  final ByteData regular, bold;
  const ReportFonts(this.regular, this.bold);
}

/// "TripMate_Hunza_Valley_Trip_Report.pdf": only letters, digits and _.
String reportFileName(Trip trip) {
  final name = trip.name
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return 'TripMate_${name.isEmpty ? 'Trip' : name}_Trip_Report.pdf';
}

// Colours matching the app's green theme.
const _green = PdfColor.fromInt(0xff176b5b);
const _greenLight = PdfColor.fromInt(0xffe3f1ed);
const _grey = PdfColor.fromInt(0xff666666);
const _lineGrey = PdfColor.fromInt(0xffd0d7d5);
const _red = PdfColor.fromInt(0xffc62828);

String _money(double rupees) => 'PKR ${formatMoney(rupees)}';
String _paisa(int paisa) => _money(toRupees(paisa));

/// Builds the report in a background isolate so the app keeps responding.
///
/// This must stay a top-level function: a closure written inside a widget's
/// State would also capture that State (and through it the whole app),
/// which cannot be sent to another isolate ("object is unsendable").
/// Here the closure only holds [data] and [fonts], which are plain data.
Future<Uint8List> buildTripReportInBackground(
  TripReportData data,
  ReportFonts fonts,
) => Isolate.run(() => buildTripReport(data, fonts));

/// Builds the report. Pure work on the given data (no database or files),
/// so it can run in a background isolate and be unit tested.
/// If the cover photo cannot be decoded, the report is built again with
/// the drawn landscape instead of failing.
/// [compress] is only turned off by tests, to look inside the file.
Future<Uint8List> buildTripReport(
  TripReportData data,
  ReportFonts fonts, {
  bool compress = true,
}) async {
  try {
    return await _build(
      data,
      fonts,
      withPhoto: data.coverPhoto != null,
      compress: compress,
    );
  } catch (_) {
    if (data.coverPhoto == null) rethrow;
    return _build(data, fonts, withPhoto: false, compress: compress);
  }
}

Future<Uint8List> _build(
  TripReportData data,
  ReportFonts fonts, {
  required bool withPhoto,
  required bool compress,
}) {
  final theme = pw.ThemeData.withFont(
    base: pw.Font.ttf(fonts.regular),
    bold: pw.Font.ttf(fonts.bold),
  );
  final r = TripReportContent(data);
  final doc = pw.Document(
    title: '${data.trip.name} – Trip report',
    author: 'TripMate',
    creator: 'TripMate',
    theme: theme,
    compress: compress,
    version: compress ? PdfVersion.pdf_1_5 : PdfVersion.pdf_1_4,
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => r.cover(withPhoto ? data.coverPhoto : null),
    ),
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 36),
      header: r.pageHeader,
      footer: r.pageFooter,
      build: (_) => [
        ...r.overview(),
        ...r.budget(),
        ...r.expenseSection(),
        ...r.groupSection(),
        ...r.itinerarySection(),
        ...r.bookingSection(),
        ...r.finalSummary(),
      ],
    ),
  );
  return doc.save();
}

/// The report's sections and the sentences in them, worked out from the
/// data. Public so tests can check the words, not just that a PDF exists.
class TripReportContent {
  final TripReportData d;
  final TripSummary s;
  final List<PersonBalance> balances;
  final List<Transfer> transfers;
  final List<Expense> split;

  TripReportContent(this.d)
    : s = TripSummary.build(
        trip: d.trip,
        expenses: d.expenses,
        itinerary: d.itinerary,
        bookings: d.bookings,
        people: d.people,
      ),
      split = d.expenses.where((e) => e.isSplit).toList(),
      balances = computeBalances(
        d.people,
        d.expenses.where((e) => e.isSplit).toList(),
      ),
      transfers = settleUp(
        computeBalances(d.people, d.expenses.where((e) => e.isSplit).toList()),
      );

  Trip get t => d.trip;

  String get dates =>
      '${formatTripDate(t.startDate)} – ${formatTripDate(t.endDate)}';

  String get duration =>
      s.days == null ? 'Not set' : '${s.days} day${s.days == 1 ? '' : 's'}';

  String get generated =>
      DateFormat('d MMM yyyy, h:mm a').format(d.generatedAt);

  String personName(int? id) => d.people
      .firstWhere(
        (p) => p.id == id,
        orElse: () => Participant(tripId: t.id ?? 0, name: 'Unknown'),
      )
      .name;

  bool get settled => split.isNotEmpty && transfers.isEmpty;

  /// "Ali pays Sara PKR 2,500." for each settle-up payment.
  List<String> get settleUpLines => [
    for (final x in transfers)
      '${x.from.name} pays ${x.to.name} ${_paisa(x.amount)}.',
  ];

  String get settlementStatus => split.isEmpty
      ? 'No split expenses'
      : transfers.isEmpty
      ? 'Everyone is settled up.'
      : '${transfers.length} payment${transfers.length == 1 ? '' : 's'} '
            'needed to settle up';

  // ------------------------------------------------------------- shared

  pw.Widget heading(String letter, String text) => pw.Container(
    margin: const pw.EdgeInsets.only(top: 18, bottom: 8),
    padding: const pw.EdgeInsets.only(bottom: 4),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _green, width: 1.5)),
    ),
    child: pw.Row(
      children: [
        pw.Container(
          width: 20,
          height: 20,
          alignment: pw.Alignment.center,
          decoration: const pw.BoxDecoration(
            color: _green,
            shape: pw.BoxShape.circle,
          ),
          child: pw.Text(
            letter,
            style: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
            ),
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Text(
          text,
          style: pw.TextStyle(
            fontSize: 15,
            fontWeight: pw.FontWeight.bold,
            color: _green,
          ),
        ),
      ],
    ),
  );

  pw.Widget empty(String text) => pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      color: _greenLight,
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Text(text, style: const pw.TextStyle(color: _grey)),
  );

  /// Two-column label/value list, values right-aligned.
  pw.Widget facts(
    List<(String, String)> rows, {
    Map<int, PdfColor>? colors,
  }) => pw.Table(
    columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(4)},
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: _lineGrey, width: 0.5),
    ),
    children: [
      for (final (i, (label, value)) in rows.indexed)
        pw.TableRow(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 4),
              child: pw.Text(label, style: const pw.TextStyle(color: _grey)),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 4),
              child: pw.Text(
                value,
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  color: colors?[i],
                ),
              ),
            ),
          ],
        ),
    ],
  );

  pw.Widget table({
    required List<String> headers,
    required List<List<String>> rows,
    required Map<int, pw.TableColumnWidth> widths,
    Set<int> rightAligned = const {},
  }) => pw.TableHelper.fromTextArray(
    headers: headers,
    data: rows,
    columnWidths: widths,
    headerStyle: pw.TextStyle(
      color: PdfColors.white,
      fontWeight: pw.FontWeight.bold,
      fontSize: 9,
    ),
    headerDecoration: const pw.BoxDecoration(color: _green),
    cellStyle: const pw.TextStyle(fontSize: 9),
    oddRowDecoration: const pw.BoxDecoration(color: _greenLight),
    border: const pw.TableBorder(
      bottom: pw.BorderSide(color: _lineGrey, width: 0.5),
    ),
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    headerAlignment: pw.Alignment.centerLeft,
    cellAlignment: pw.Alignment.topLeft,
    headerAlignments: {
      for (final i in rightAligned) i: pw.Alignment.centerRight,
    },
    cellAlignments: {for (final i in rightAligned) i: pw.Alignment.topRight},
  );

  /// A horizontal bar filled to [fraction] (0–1).
  pw.Widget bar(
    double fraction, {
    PdfColor color = _green,
    double height = 8,
  }) => pw.LayoutBuilder(
    builder: (context, box) => pw.Stack(
      children: [
        pw.Container(
          height: height,
          decoration: pw.BoxDecoration(
            color: _lineGrey,
            borderRadius: pw.BorderRadius.circular(height / 2),
          ),
        ),
        pw.Container(
          height: height,
          width: box!.maxWidth * fraction.clamp(0.0, 1.0),
          decoration: pw.BoxDecoration(
            color: color,
            borderRadius: pw.BorderRadius.circular(height / 2),
          ),
        ),
      ],
    ),
  );

  pw.Widget pageHeader(pw.Context context) => pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Row(
      children: [
        pw.Text(
          'TripMate',
          style: pw.TextStyle(color: _green, fontWeight: pw.FontWeight.bold),
        ),
        pw.Expanded(
          child: pw.Text(
            t.name,
            textAlign: pw.TextAlign.right,
            maxLines: 1,
            style: const pw.TextStyle(color: _grey, fontSize: 9),
          ),
        ),
      ],
    ),
  );

  pw.Widget pageFooter(pw.Context context) => pw.Container(
    margin: const pw.EdgeInsets.only(top: 8),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            'Generated $generated',
            style: const pw.TextStyle(color: _grey, fontSize: 8),
          ),
        ),
        // Numbers count the whole document, so the cover is page 1.
        pw.Text(
          'Page ${context.pageNumber} of ${context.pagesCount}',
          style: const pw.TextStyle(color: _grey, fontSize: 8),
        ),
      ],
    ),
  );

  // -------------------------------------------------------------- cover

  pw.Widget cover(Uint8List? photo) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.SizedBox(
        height: 330,
        child: pw.Stack(
          fit: pw.StackFit.expand,
          children: [
            if (photo != null)
              pw.Image(pw.MemoryImage(photo), fit: pw.BoxFit.cover)
            else
              pw.CustomPaint(painter: _landscape),
            pw.Positioned(
              left: 40,
              top: 32,
              child: pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: pw.BoxDecoration(
                  color: _green,
                  borderRadius: pw.BorderRadius.circular(14),
                ),
                child: pw.Text(
                  'TripMate · Trip report',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(40, 28, 40, 0),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              t.name,
              maxLines: 3,
              style: pw.TextStyle(
                fontSize: 30,
                fontWeight: pw.FontWeight.bold,
                color: _green,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(t.destination, style: const pw.TextStyle(fontSize: 16)),
            pw.SizedBox(height: 22),
            facts([
              ('Dates', dates),
              ('Duration', duration),
              ('Planned budget', _money(t.budget)),
              ('Report generated', generated),
            ]),
          ],
        ),
      ),
      pw.Spacer(),
      pw.Container(
        color: _green,
        padding: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 12),
        child: pw.Text(
          'TripMate – Plan Better, Travel Smarter.',
          style: const pw.TextStyle(color: PdfColors.white),
        ),
      ),
    ],
  );

  /// A simple mountain scene for trips without a photo.
  static void _landscape(PdfGraphics canvas, PdfPoint size) {
    final w = size.x, h = size.y;
    canvas
      ..setFillColor(const PdfColor.fromInt(0xff9fd3e6))
      ..drawRect(0, 0, w, h)
      ..fillPath();
    canvas
      ..setFillColor(const PdfColor.fromInt(0xfff6d36b))
      ..drawEllipse(w * 0.78, h * 0.72, 30, 30)
      ..fillPath();
    void range(PdfColor color, double base, List<double> peaks) {
      canvas
        ..setFillColor(color)
        ..moveTo(0, 0)
        ..lineTo(0, h * base);
      for (var i = 0; i < peaks.length; i++) {
        canvas.lineTo(w * (i + 0.5) / peaks.length, h * peaks[i]);
        canvas.lineTo(w * (i + 1) / peaks.length, h * base);
      }
      canvas
        ..lineTo(w, 0)
        ..closePath()
        ..fillPath();
    }

    range(const PdfColor.fromInt(0xff7a9cae), 0.35, [0.78, 0.6, 0.85, 0.65]);
    range(const PdfColor.fromInt(0xff3f7f6e), 0.25, [0.55, 0.42, 0.6]);
    range(_green, 0.12, [0.35, 0.28, 0.4, 0.3, 0.33]);
  }

  // ---------------------------------------------------- B: trip overview

  List<pw.Widget> overview() => [
    heading('B', 'Trip overview'),
    facts([
      ('Trip name', t.name),
      ('Destination', t.destination),
      ('Start date', formatTripDate(t.startDate)),
      ('End date', formatTripDate(t.endDate)),
      ('Number of days', duration),
      ('Status', tripStatus(t, d.generatedAt)?.label ?? 'Dates not set'),
      ('Participants', '${d.people.length}'),
      ('Itinerary activities', '${d.itinerary.length}'),
      ('Bookings', '${d.bookings.length}'),
      ('Recorded expenses', '${d.expenses.length}'),
    ]),
  ];

  // ------------------------------------------------------- C: budget

  List<pw.Widget> budget() {
    // A zero budget has no percentage; never divide by it.
    final used = s.budget > 0 ? s.spent / s.budget : null;
    final over = s.overBudget;
    return [
      heading('C', 'Budget summary'),
      facts([
        ('Planned budget', _money(s.budget)),
        ('Total spent', _money(s.spent)),
        over
            ? ('Over budget by', _money(-s.remaining))
            : ('Remaining budget', _money(s.remaining)),
        (
          'Budget used',
          used == null
              ? (s.spent > 0 ? 'No budget set' : '0%')
              : '${(used * 100).toStringAsFixed(1)}%',
        ),
        (
          'Planned budget per day',
          s.budgetPerDay == null
              ? '–'
              : _money(s.budgetPerDay!.roundToDouble()),
        ),
        (
          'Average spent per day',
          s.perDay == null ? '–' : _money(s.perDay!.roundToDouble()),
        ),
      ], colors: over ? {2: _red} : {2: _green}),
      pw.SizedBox(height: 10),
      bar(
        used ?? (s.spent > 0 ? 1 : 0),
        color: over ? _red : _green,
        height: 10,
      ),
      pw.SizedBox(height: 4),
      pw.Text(
        over
            ? 'Spending is over the planned budget.'
            : used == null
            ? 'No budget was set for this trip.'
            : '${(used * 100).round()}% of the budget used.',
        style: pw.TextStyle(fontSize: 9, color: over ? _red : _grey),
      ),
    ];
  }

  // --------------------------------------------------- D: expenses

  String splitLabel(Expense e) {
    if (!e.isSplit) return 'Not split';
    final n = e.sharedWith.length;
    return switch (e.splitMethod) {
      SplitMethod.equal => 'Equal ($n)',
      SplitMethod.amount => 'Custom amount ($n)',
      SplitMethod.percent => 'Percentage ($n)',
    };
  }

  List<pw.Widget> expenseSection() {
    if (d.expenses.isEmpty) {
      return [heading('D', 'Expenses'), empty('No expenses were recorded.')];
    }
    // Oldest first reads like a diary of the trip.
    final list = [...d.expenses]
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : (a.id ?? 0).compareTo(b.id ?? 0);
      });
    final totals = {for (final c in s.byCategory) c.category: c};
    final categories = [
      ...expenseCategories,
      ...totals.keys.where((c) => !expenseCategories.contains(c)),
    ];
    final largest = s.byCategory.isEmpty ? 0.0 : s.byCategory.first.amount;
    return [
      heading('D', 'Expenses'),
      table(
        headers: ['Expense', 'Category', 'Date', 'Amount', 'Paid by', 'Split'],
        rows: [
          for (final e in list)
            [
              e.title,
              e.category,
              formatTripDate(e.date),
              _money(e.amount),
              e.paidBy == null ? '–' : personName(e.paidBy),
              splitLabel(e),
            ],
          ['Total', '', '', _money(s.spent), '', ''],
        ],
        widths: const {
          0: pw.FlexColumnWidth(3.2),
          1: pw.FlexColumnWidth(2),
          2: pw.FlexColumnWidth(1.9),
          3: pw.FlexColumnWidth(2),
          4: pw.FlexColumnWidth(1.6),
          5: pw.FlexColumnWidth(2),
        },
        rightAligned: {3},
      ),
      pw.SizedBox(height: 14),
      pw.Text(
        'Spending by category',
        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
      ),
      pw.SizedBox(height: 6),
      for (final c in categories)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            children: [
              pw.SizedBox(width: 90, child: pw.Text(c)),
              pw.Expanded(
                child: bar(
                  largest == 0 ? 0 : (totals[c]?.amount ?? 0) / largest,
                ),
              ),
              pw.SizedBox(
                width: 130,
                child: pw.Text(
                  '${_money(totals[c]?.amount ?? 0)} · '
                  '${((totals[c]?.share ?? 0) * 100).round()}%',
                  textAlign: pw.TextAlign.right,
                ),
              ),
            ],
          ),
        ),
      pw.Divider(color: _lineGrey),
      pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(
              'Total expenditure',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Text(
            _money(s.spent),
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    ];
  }

  // ---------------------------------------------- E: group finances

  List<pw.Widget> groupSection() {
    final title = heading('E', 'Group financial summary');
    if (d.people.isEmpty) {
      return [title, empty('No participants were added to this trip.')];
    }
    final groupTotal = split.fold<int>(0, (a, e) => a + toPaisa(e.amount));
    return [
      title,
      pw.Text(
        'Group spending: ${_paisa(groupTotal)} in ${split.length} split '
        'expense${split.length == 1 ? '' : 's'}'
        '${d.expenses.length > split.length ? ' (${d.expenses.length - split.length} not split, not included)' : ''}.',
      ),
      pw.SizedBox(height: 8),
      table(
        headers: ['Person', 'Paid', 'Fair share', 'Net', 'Owes', 'Receives'],
        rows: [
          for (final b in balances)
            [
              b.person.name,
              _paisa(b.paid),
              _paisa(b.share),
              '${b.net > 0
                  ? '+'
                  : b.net < 0
                  ? '−'
                  : ''}${_paisa(b.net.abs())}',
              b.net < 0 ? _paisa(-b.net) : '–',
              b.net > 0 ? _paisa(b.net) : '–',
            ],
        ],
        widths: const {
          0: pw.FlexColumnWidth(2.4),
          1: pw.FlexColumnWidth(2),
          2: pw.FlexColumnWidth(2),
          3: pw.FlexColumnWidth(2),
          4: pw.FlexColumnWidth(2),
          5: pw.FlexColumnWidth(2),
        },
        rightAligned: {1, 2, 3, 4, 5},
      ),
      pw.SizedBox(height: 12),
      pw.Text('Settle up', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4),
      if (split.isEmpty)
        empty('No expenses were split, so nobody owes anything.')
      else if (transfers.isEmpty)
        empty('Everyone is settled up.')
      else
        for (final line in settleUpLines)
          pw.Bullet(text: line, bulletColor: _green),
    ];
  }

  // ------------------------------------------------- F: itinerary

  List<pw.Widget> itinerarySection() {
    final title = heading('F', 'Itinerary');
    if (d.itinerary.isEmpty) {
      return [title, empty('No activities were planned.')];
    }
    final items = [...d.itinerary]..sort(compareActivities);
    final keys = <String>[];
    for (final i in items) {
      if (!keys.contains(i.date)) keys.add(i.date);
    }
    return [
      title,
      for (final key in keys) ...[
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
          child: pw.Text(
            switch (parseStorageDate(key)) {
              null => 'Not scheduled',
              final date =>
                '${DateFormat('EEEE, d MMMM yyyy').format(date)}'
                    '${switch (dayNumber(key, t.startDate, t.endDate)) {
                      final n? => ' – Day $n',
                      null => '',
                    }}',
            },
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _green),
          ),
        ),
        table(
          headers: ['Time', 'Activity', 'Location / notes'],
          rows: [
            for (final i in items.where((i) => i.date == key))
              [
                activityTimeRange(i).isEmpty ? '–' : activityTimeRange(i),
                i.title,
                [i.location, i.notes].where((x) => x.isNotEmpty).join(' – '),
              ],
          ],
          widths: const {
            0: pw.FlexColumnWidth(2.2),
            1: pw.FlexColumnWidth(3.5),
            2: pw.FlexColumnWidth(4.3),
          },
        ),
      ],
    ];
  }

  // -------------------------------------------------- G: bookings

  List<pw.Widget> bookingSection() {
    final title = heading('G', 'Bookings');
    if (d.bookings.isEmpty) return [title, empty('No bookings were saved.')];
    final list = [...d.bookings]..sort(compareBookings);
    return [
      title,
      table(
        headers: ['Type', 'Booking', 'Reference', 'Date', 'Time', 'Notes'],
        rows: [
          for (final b in list)
            [
              b.type,
              b.title,
              b.reference.isEmpty ? '–' : b.reference,
              b.date.isEmpty ? '–' : formatTripDate(b.date),
              b.time.isEmpty ? '–' : formatActivityTime(b.time),
              b.notes,
            ],
        ],
        widths: const {
          0: pw.FlexColumnWidth(1.4),
          1: pw.FlexColumnWidth(2.8),
          2: pw.FlexColumnWidth(1.8),
          3: pw.FlexColumnWidth(1.9),
          4: pw.FlexColumnWidth(1.5),
          5: pw.FlexColumnWidth(3),
        },
      ),
    ];
  }

  // ---------------------------------------------- H: final summary

  List<pw.Widget> finalSummary() => [
    heading('H', 'Final summary'),
    facts(
      [
        ('Total budget', _money(s.budget)),
        ('Total spent', _money(s.spent)),
        s.overBudget
            ? ('Over budget by', _money(-s.remaining))
            : ('Remaining budget', _money(s.remaining)),
        ('Number of expenses', '${d.expenses.length}'),
        ('Participants', '${d.people.length}'),
        ('Settlement', settlementStatus),
      ],
      colors: {2: s.overBudget ? _red : _green, if (settled) 5: _green},
    ),
    pw.SizedBox(height: 28),
    pw.Center(
      child: pw.Text(
        'Generated using TripMate – Plan Better, Travel Smarter.',
        style: pw.TextStyle(color: _green, fontWeight: pw.FontWeight.bold),
      ),
    ),
  ];
}

/// Number of pages in a generated PDF (counts its page objects). Used to
/// show "3 pages" after generating, and by the tests.
int countPdfPages(Uint8List pdf) => math.max(
  0,
  RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length,
);
