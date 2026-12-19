import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../logic/schedule_logic.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// 2.6 Analytics: adherence over 7 or 30 days, a daily chart, a
/// per-medicine breakdown and a PDF report to share with a doctor.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _days = 7;
  bool _exporting = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final a = app.adherence(_days);
    final patient = app.isGuardian ? app.partner : app.profile;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics'),
        actions: [
          IconButton(
            tooltip: 'Export PDF report',
            icon: _exporting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.picture_as_pdf_rounded),
            onPressed: _exporting
                ? null
                : () async {
                    setState(() => _exporting = true);
                    await runGuarded(context, () => _exportPdf(a, patient?.displayName ?? 'Patient'));
                    if (mounted) setState(() => _exporting = false);
                  },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 7, label: Text('7 days')),
              ButtonSegment(value: 30, label: Text('30 days')),
            ],
            selected: {_days},
            onSelectionChanged: (s) => setState(() => _days = s.first),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Row(
              children: [
                ProgressRing(
                  value: a.rate,
                  center: '${(a.rate * 100).round()}%',
                  caption: 'adherence',
                  size: 112,
                  color: AppColors.taken,
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(patient?.displayName ?? 'Patient',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      Text('Last $_days days', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      const SizedBox(height: 10),
                      _Stat(icon: Icons.check_circle_rounded, color: AppColors.taken, label: 'Taken', value: '${a.taken}'),
                      _Stat(icon: Icons.cancel_rounded, color: AppColors.missed, label: 'Missed', value: '${a.missed}'),
                      _Stat(
                        icon: Icons.local_fire_department_rounded,
                        color: AppColors.pending,
                        label: 'Streak',
                        value: '${app.streak} days',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle('Daily adherence'),
          AppCard(
            padding: const EdgeInsets.fromLTRB(8, 20, 16, 8),
            child: SizedBox(height: 200, child: _DailyChart(a.daily)),
          ),
          const SectionTitle('By medicine'),
          if (a.perMedicine.isEmpty)
            const AppCard(child: Text('No medicines yet.', style: TextStyle(color: AppColors.muted)))
          else
            AppCard(
              child: Column(
                children: [
                  for (final s in a.perMedicine) _MedicineRow(s),
                ],
              ),
            ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _exporting ? null : () => _exportPdf(a, patient?.displayName ?? 'Patient'),
            icon: const Icon(Icons.share_rounded),
            label: const Text('Share report as PDF'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportPdf(Adherence a, String patientName) async {
    final dateFmt = DateFormat('MMM d, yyyy');
    final from = a.daily.first.day;
    final to = a.daily.last.day;
    final finished = a.slots.where((s) => s.status == DoseStatus.taken || s.status == DoseStatus.missed).toList()
      ..sort((x, y) => y.scheduledAt.compareTo(x.scheduledAt));

    final doc = pw.Document(title: 'MediMate adherence report', author: 'MediMate');
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          pw.Text('MediMate Adherence Report', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Patient: $patientName'),
          pw.Text('Period: ${dateFmt.format(from)} to ${dateFmt.format(to)} ($_days days)'),
          pw.Text('Generated: ${DateFormat('MMM d, yyyy h:mm a').format(DateTime.now())}'),
          pw.SizedBox(height: 16),
          pw.Text(
            'Overall adherence: ${(a.rate * 100).round()}%   Taken: ${a.taken}   Missed: ${a.missed}',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 16),
          pw.Text('By medicine', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Medicine', 'Dose', 'Taken', 'Missed', 'Adherence'],
            data: [
              for (final s in a.perMedicine)
                [s.medicine.name, s.medicine.dose, '${s.taken}', '${s.missed}', '${(s.rate * 100).round()}%'],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text('Dose log', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Date', 'Time', 'Medicine', 'Status', 'Taken at', 'Note'],
            data: [
              for (final s in finished)
                [
                  DateFormat('MMM d').format(s.date),
                  formatTime(s.time),
                  s.medicine.name,
                  s.status.label,
                  s.log?.takenAt == null || !s.isTaken ? '' : formatTime(TimeOfDay.fromDateTime(s.log!.takenAt!)),
                  s.log?.note ?? '',
                ],
            ],
          ),
        ],
      ),
    );
    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: 'medimate-report-${dateKey(to)}.pdf',
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.color, required this.label, required this.value});
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}

/// One bar per day: the share of that day's finished doses that were taken.
class _DailyChart extends StatelessWidget {
  const _DailyChart(this.days);
  final List<DayStats> days;

  @override
  Widget build(BuildContext context) {
    final many = days.length > 10;
    return BarChart(
      BarChartData(
        maxY: 100,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: 25,
          getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              interval: 50,
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                child: Text('${v.round()}%', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= days.length) return const SizedBox.shrink();
                // With 30 bars, label every 5th day so labels don't collide.
                if (many && (days.length - 1 - i) % 5 != 0) return const SizedBox.shrink();
                final d = days[i].day;
                return SideTitleWidget(
                  meta: meta,
                  child: Text(many ? '${d.day}' : DateFormat('E').format(d),
                      style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.ink,
            getTooltipItem: (group, _, rod, _) {
              final s = days[group.x];
              final text = s.total == 0
                  ? 'No doses'
                  : '${s.taken} taken, ${s.missed} missed${s.pending > 0 ? ', ${s.pending} pending' : ''}';
              return BarTooltipItem(
                '${DateFormat('EEE, MMM d').format(s.day)}\n$text',
                const TextStyle(color: Colors.white, fontSize: 12),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < days.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: (days[i].rate ?? 0) * 100,
                  width: many ? 6 : 18,
                  color: AppColors.primary,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MedicineRow extends StatelessWidget {
  const _MedicineRow(this.s);
  final MedicineStats s;

  @override
  Widget build(BuildContext context) {
    final pct = (s.rate * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          MedIcon(s.medicine, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(s.medicine.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Text(s.taken + s.missed == 0 ? 'No data' : '$pct%',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: s.rate,
                    minHeight: 8,
                    color: AppColors.primary,
                    backgroundColor: AppColors.primarySoft,
                  ),
                ),
                const SizedBox(height: 4),
                Text('${s.taken} taken • ${s.missed} missed',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
