import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../../core/services/firebase_auth_service.dart';
import '../../core/services/gemini_service.dart';
import '../../core/services/local_document_service.dart';
import '../../core/services/currency_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/premium_widgets.dart';
import '../../shared/models/invoice.dart';
import '../../shared/providers/invoice_store.dart';
import '../../shared/providers/app_preferences.dart';
import '../../shared/providers/company_profile.dart';
import '../premium/presentation/premium_upgrade_screen.dart';
import '../auth/presentation/login_screen.dart';
import '../invoice_review/presentation/review_screen.dart';

void _open(BuildContext context, Widget page) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => page));
}

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(invoiceStoreProvider);
    final currency = ref.watch(appPreferencesProvider).currency;
    final companyProfile = ref.watch(companyProfileProvider);
    final paid = invoices
        .where((e) => e.status == InvoiceStatus.paid)
        .fold<double>(0, (s, e) => s + e.total);
    final pending = invoices
        .where((e) => e.status != InvoiceStatus.paid)
        .fold<double>(0, (s, e) => s + e.total);
    final overdue = invoices
        .where((e) => e.status == InvoiceStatus.overdue)
        .length;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async =>
            Future<void>.delayed(const Duration(milliseconds: 450)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          children: [
            Row(
              children: [
                const Icon(
                  Icons.lock_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        companyProfile.isComplete
                            ? companyProfile.companyName
                            : context.tr('Dashboard'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                        ),
                      ),
                      if (companyProfile.isComplete)
                        Text(
                          '${context.tr('Dashboard')} • ${companyProfile.ownerName}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _open(context, const RemindersScreen()),
                  icon: const Icon(Icons.notifications_none),
                ),
                IconButton(
                  onPressed: () => _open(context, const SettingsScreen()),
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: PremiumActionButton(
                    onPressed: () => _open(context, const ClientsScreen()),
                    icon: Icons.people_outline,
                    label: context.tr('View Clients'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PremiumActionButton(
                    onPressed: () => _open(context, const AiChatScreen()),
                    icon: Icons.auto_awesome,
                    label: context.tr('Ask Your Invoices'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              childAspectRatio: 2.15,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: [
                StatCard(
                  label: context.tr('Total Invoices'),
                  value: '${invoices.length}',
                  color: AppColors.primary,
                  icon: Icons.description_outlined,
                  onTap: () => _open(context, const AllInvoicesScreen()),
                ),
                StatCard(
                  label: context.tr('Paid Amount'),
                  value: CurrencyService.format(paid, currency),
                  color: AppColors.success,
                  icon: Icons.check_circle_outline,
                  onTap: () => _open(
                    context,
                    InvoiceListScreen(
                      title: 'Paid Invoices',
                      invoices: invoices
                          .where((e) => e.status == InvoiceStatus.paid)
                          .toList(),
                    ),
                  ),
                ),
                StatCard(
                  label: context.tr('Pending Amount'),
                  value: CurrencyService.format(pending, currency),
                  color: AppColors.warning,
                  icon: Icons.schedule,
                  onTap: () => _open(
                    context,
                    InvoiceListScreen(
                      title: 'Pending Invoices',
                      invoices: invoices
                          .where((e) => e.status == InvoiceStatus.pending)
                          .toList(),
                    ),
                  ),
                ),
                StatCard(
                  label: context.tr('Overdue Invoices'),
                  value: '$overdue',
                  color: AppColors.danger,
                  icon: Icons.warning_amber,
                  onTap: () => _open(
                    context,
                    InvoiceListScreen(
                      title: 'Overdue Invoices',
                      invoices: invoices
                          .where((e) => e.status == InvoiceStatus.overdue)
                          .toList(),
                    ),
                  ),
                ),
              ],
            ),
            SectionTitle(
              context.tr('Monthly Revenue'),
              action: context.tr('This Year'),
            ),
            _RevenueChart(invoices: invoices),
            SectionTitle(
              context.tr('Recent Invoices'),
              action: context.tr('View All'),
              onTap: () => _open(context, const AllInvoicesScreen()),
            ),
            for (final invoice in invoices.take(4))
              InvoiceTile(
                invoice: invoice,
                onTap: () =>
                    _open(context, InvoiceDetailsScreen(invoiceId: invoice.id)),
              ),
          ],
        ),
      ),
    );
  }
}

class _RevenueChart extends ConsumerStatefulWidget {
  const _RevenueChart({required this.invoices});
  final List<Invoice> invoices;

  @override
  ConsumerState<_RevenueChart> createState() => _RevenueChartState();
}

class _RevenueChartState extends ConsumerState<_RevenueChart> {
  int? selectedMonth;

  void _selectMonth(double dx, double width) {
    if (width <= 0) return;
    final month = (dx / width * 11).round().clamp(0, 11);
    if (selectedMonth != month) setState(() => selectedMonth = month);
  }

  @override
  Widget build(BuildContext context) {
    final invoices = widget.invoices;
    final currency = ref.watch(appPreferencesProvider).currency;
    final year = invoices.isEmpty
        ? DateTime.now().year
        : invoices
              .map((e) => e.invoiceDate.year)
              .reduce((a, b) => a > b ? a : b);
    final paid = List<double>.filled(12, 0);
    final pending = List<double>.filled(12, 0);
    final overdue = List<double>.filled(12, 0);
    for (final invoice in invoices.where((e) => e.invoiceDate.year == year)) {
      final target = switch (invoice.status) {
        InvoiceStatus.paid => paid,
        InvoiceStatus.pending => pending,
        InvoiceStatus.overdue => overdue,
      };
      target[invoice.invoiceDate.month - 1] += invoice.total;
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  '$year',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                const _ChartLegend('Paid', AppColors.success),
                const SizedBox(width: 10),
                const _ChartLegend('Pending', AppColors.warning),
                const SizedBox(width: 10),
                const _ChartLegend('Overdue', AppColors.danger),
              ],
            ),
            const SizedBox(height: 10),
            if (selectedMonth != null)
              Container(
                key: const ValueKey('revenue-chart-selection'),
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: .06),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      DateFormat.MMMM(
                        Localizations.localeOf(context).languageCode,
                      ).format(DateTime(year, selectedMonth! + 1)),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${context.tr('Paid')}: ${CurrencyService.format(paid[selectedMonth!], currency)}',
                      style: const TextStyle(color: AppColors.success),
                    ),
                    Text(
                      '${context.tr('Pending')}: ${CurrencyService.format(pending[selectedMonth!], currency)}',
                      style: const TextStyle(color: AppColors.warning),
                    ),
                    Text(
                      '${context.tr('Overdue')}: ${CurrencyService.format(overdue[selectedMonth!], currency)}',
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  context.tr('Tap or drag across the chart'),
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ),
            LayoutBuilder(
              builder: (context, constraints) => GestureDetector(
                key: const ValueKey('revenue-chart-touch-area'),
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) => _selectMonth(
                  details.localPosition.dx,
                  constraints.maxWidth,
                ),
                onHorizontalDragUpdate: (details) => _selectMonth(
                  details.localPosition.dx,
                  constraints.maxWidth,
                ),
                child: SizedBox(
                  height: 165,
                  child: CustomPaint(
                    painter: _RevenueLinePainter(
                      paid: paid,
                      pending: pending,
                      overdue: overdue,
                      selectedMonth: selectedMonth,
                    ),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Row(
                        children: [
                          for (final month in months)
                            Expanded(
                              child: Text(
                                month,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 9,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(context.tr(label), style: const TextStyle(fontSize: 10)),
    ],
  );
}

class _RevenueLinePainter extends CustomPainter {
  const _RevenueLinePainter({
    required this.paid,
    required this.pending,
    required this.overdue,
    this.selectedMonth,
  });
  final List<double> paid;
  final List<double> pending;
  final List<double> overdue;
  final int? selectedMonth;

  @override
  void paint(Canvas canvas, Size size) {
    final chartHeight = size.height - 24;
    final maxValue = [
      ...paid,
      ...pending,
      ...overdue,
    ].fold<double>(1, (max, value) => value > max ? value : max);
    final grid = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = chartHeight * i / 3;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        grid
          ..color = i.isEven
              ? AppColors.border
              : AppColors.border.withValues(alpha: .55),
      );
    }
    for (var i = 0; i < 12; i++) {
      final x = size.width * i / 11;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, chartHeight),
        Paint()
          ..color = AppColors.border.withValues(alpha: .22)
          ..strokeWidth = 1,
      );
    }
    if (selectedMonth != null) {
      final x = size.width * selectedMonth! / 11;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, chartHeight),
        Paint()
          ..color = AppColors.primary
          ..strokeWidth = 1.5,
      );
    }

    void draw(List<double> values, Color color) {
      final path = Path();
      final points = <Offset>[];
      for (var i = 0; i < values.length; i++) {
        final x = size.width * i / 11;
        final y = chartHeight - (values[i] / maxValue * (chartHeight - 8));
        final point = Offset(x, y);
        points.add(point);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          final previous = points[i - 1];
          final controlX = (previous.dx + x) / 2;
          path.cubicTo(controlX, previous.dy, controlX, y, x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      for (var i = 0; i < points.length; i++) {
        if (values[i] == 0) continue;
        canvas.drawCircle(
          points[i],
          4,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.fill,
        );
        canvas.drawCircle(
          points[i],
          3,
          Paint()
            ..color = color
            ..style = PaintingStyle.fill,
        );
      }
    }

    draw(paid, AppColors.success);
    draw(pending, AppColors.warning);
    draw(overdue, AppColors.danger);
  }

  @override
  bool shouldRepaint(covariant _RevenueLinePainter oldDelegate) =>
      oldDelegate.paid != paid ||
      oldDelegate.pending != pending ||
      oldDelegate.overdue != overdue ||
      oldDelegate.selectedMonth != selectedMonth;
}

class CabinetScreen extends ConsumerStatefulWidget {
  const CabinetScreen({super.key});

  @override
  ConsumerState<CabinetScreen> createState() => _CabinetScreenState();
}

class _CabinetScreenState extends ConsumerState<CabinetScreen> {
  final expandedYears = <int>{2026};

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(invoiceStoreProvider);
    final years = <int>{
      2025,
      2026,
      ...invoices.map((e) => e.invoiceDate.year),
    }.toList()..sort((a, b) => b.compareTo(a));
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          Row(
            children: [
              Text(
                context.tr('Invoice Cabinet'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              const Icon(Icons.search),
              const SizedBox(width: 18),
              const Icon(Icons.filter_list),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: PremiumActionButton(
                  onPressed: () => _open(context, const ClientsScreen()),
                  icon: Icons.people_outline,
                  label: context.tr('By Client'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PremiumActionButton(
                  onPressed: () => _open(context, const YearBrowserScreen()),
                  icon: Icons.calendar_month_outlined,
                  label: context.tr('By Year'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final year in years) ...[
            _YearHeader(
              year: 'Invoice $year',
              count: invoices.where((e) => e.invoiceDate.year == year).length,
              expanded: expandedYears.contains(year),
              onTap: () => setState(() {
                expandedYears.contains(year)
                    ? expandedYears.remove(year)
                    : expandedYears.add(year);
              }),
            ),
            if (expandedYears.contains(year))
              for (final month in List.generate(12, (index) => 12 - index))
                if (invoices.any(
                  (e) =>
                      e.invoiceDate.year == year &&
                      e.invoiceDate.month == month,
                ))
                  _FolderRow(
                    label: DateFormat.MMMM().format(DateTime(year, month)),
                    count: invoices
                        .where(
                          (e) =>
                              e.invoiceDate.year == year &&
                              e.invoiceDate.month == month,
                        )
                        .length,
                    selected:
                        year == DateTime.now().year &&
                        month == DateTime.now().month,
                    onTap: () {
                      final filtered = invoices
                          .where(
                            (e) =>
                                e.invoiceDate.year == year &&
                                e.invoiceDate.month == month,
                          )
                          .toList();
                      _open(
                        context,
                        InvoiceListScreen(
                          title:
                              '${DateFormat.MMMM().format(DateTime(year, month))} $year',
                          invoices: filtered,
                        ),
                      );
                    },
                  ),
          ],
        ],
      ),
    );
  }
}

class YearBrowserScreen extends ConsumerWidget {
  const YearBrowserScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(invoiceStoreProvider);
    final groups = <int, List<Invoice>>{};
    for (final invoice in invoices) {
      groups.putIfAbsent(invoice.invoiceDate.year, () => []).add(invoice);
    }
    final years = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('By Year'))),
      body: years.isEmpty
          ? const Center(child: Text('No invoice years found'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final year in years)
                  Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.folder_outlined,
                        color: AppColors.primary,
                      ),
                      title: Text(
                        'Invoice $year',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        '${groups[year]!.length} ${context.tr('Invoices')}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(
                        context,
                        InvoiceListScreen(
                          title: 'Invoice $year',
                          invoices: groups[year]!,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _YearHeader extends StatelessWidget {
  const _YearHeader({
    required this.year,
    required this.count,
    this.expanded = false,
    this.onTap,
  });
  final String year;
  final int count;
  final bool expanded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        expanded ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right,
      ),
      title: Text(year, style: const TextStyle(fontWeight: FontWeight.w800)),
      trailing: Text('$count', style: const TextStyle(color: AppColors.muted)),
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: .08)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.only(left: 36, right: 12),
        leading: Icon(
          Icons.folder,
          color: selected ? AppColors.primary : const Color(0xFF94A3B8),
        ),
        title: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        trailing: Text('$count'),
      ),
    );
  }
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final query = TextEditingController();
  final minimum = TextEditingController();
  final maximum = TextEditingController();
  InvoiceStatus? status;
  double? minAmount;
  double? maxAmount;
  int? month;
  int? year;
  DateTimeRange? dateRange;
  String? selectedClient;
  bool searched = false;
  bool aiLoading = false;

  Future<void> aiSearch() async {
    if (query.text.trim().isEmpty) {
      showMessage(context, context.tr('Type a natural-language search first.'));
      return;
    }
    setState(() => aiLoading = true);
    try {
      final filters = await GeminiService().parseSearch(query.text.trim());
      if (!mounted) return;
      setState(() {
        final value = filters['status']?.toString().toLowerCase();
        status = switch (value) {
          'paid' => InvoiceStatus.paid,
          'pending' => InvoiceStatus.pending,
          'overdue' => InvoiceStatus.overdue,
          _ => null,
        };
        minAmount = (filters['min_amount'] as num?)?.toDouble();
        maxAmount = (filters['max_amount'] as num?)?.toDouble();
        final parsedMonth = (filters['month'] as num?)?.toInt();
        month = parsedMonth != null && parsedMonth >= 1 && parsedMonth <= 12
            ? parsedMonth
            : null;
        final parsedYear = (filters['year'] as num?)?.toInt();
        year = parsedYear != null && parsedYear >= 2000 && parsedYear <= 2100
            ? parsedYear
            : null;
        final safeQuery = filters['client'] ?? filters['query'];
        if (safeQuery != null && safeQuery.toString().trim().isNotEmpty) {
          query.text = safeQuery.toString();
        } else {
          query.clear();
        }
        searched = true;
      });
    } on AppException catch (error) {
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => aiLoading = false);
    }
  }

  Future<void> _chooseFriendlyDateRange() async {
    final now = DateTime.now();
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                context.tr('Choose invoice period'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final option in const [
              ('this_month', 'This month'),
              ('last_month', 'Last month'),
              ('three_months', 'Last 3 months'),
              ('this_year', 'This year'),
              ('custom', 'Custom dates'),
              ('clear', 'All dates'),
            ])
              ListTile(
                leading: Icon(
                  option.$1 == 'custom'
                      ? Icons.date_range
                      : option.$1 == 'clear'
                      ? Icons.clear
                      : Icons.calendar_month,
                ),
                title: Text(context.tr(option.$2)),
                onTap: () => Navigator.pop(context, option.$1),
              ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    DateTimeRange? range;
    if (choice == 'this_month') {
      range = DateTimeRange(
        start: DateTime(now.year, now.month),
        end: DateTime(now.year, now.month + 1, 0),
      );
    } else if (choice == 'last_month') {
      range = DateTimeRange(
        start: DateTime(now.year, now.month - 1),
        end: DateTime(now.year, now.month, 0),
      );
    } else if (choice == 'three_months') {
      range = DateTimeRange(start: DateTime(now.year, now.month - 2), end: now);
    } else if (choice == 'this_year') {
      range = DateTimeRange(
        start: DateTime(now.year),
        end: DateTime(now.year, 12, 31),
      );
    } else if (choice == 'custom' && mounted) {
      final start = await showDatePicker(
        context: context,
        initialDate: dateRange?.start ?? now,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        helpText: context.tr('Select invoice start date'),
        fieldLabelText: context.tr('Start date'),
      );
      if (start != null && mounted) {
        final end = await showDatePicker(
          context: context,
          initialDate: dateRange?.end ?? start.add(const Duration(days: 30)),
          firstDate: start,
          lastDate: DateTime(2100),
          helpText: context.tr('Select invoice end date'),
          fieldLabelText: context.tr('End date'),
        );
        if (end != null) range = DateTimeRange(start: start, end: end);
      }
    }
    if (mounted) setState(() => dateRange = range);
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(invoiceStoreProvider);
    final q = query.text.trim().toLowerCase();
    final results = all.where((invoice) {
      final matchesText =
          q.isEmpty ||
          invoice.number.toLowerCase().contains(q) ||
          invoice.client.toLowerCase().contains(q) ||
          invoice.total.toString().contains(q);
      return matchesText &&
          (selectedClient == null || invoice.client == selectedClient) &&
          (status == null || invoice.status == status) &&
          (minAmount == null || invoice.total >= minAmount!) &&
          (maxAmount == null || invoice.total <= maxAmount!) &&
          (month == null || invoice.invoiceDate.month == month) &&
          (year == null || invoice.invoiceDate.year == year) &&
          (dateRange == null ||
              (() {
                final invoiceDay = DateTime(
                  invoice.invoiceDate.year,
                  invoice.invoiceDate.month,
                  invoice.invoiceDate.day,
                );
                final startDay = DateTime(
                  dateRange!.start.year,
                  dateRange!.start.month,
                  dateRange!.start.day,
                );
                final endDay = DateTime(
                  dateRange!.end.year,
                  dateRange!.end.month,
                  dateRange!.end.day,
                );
                return !invoiceDay.isBefore(startDay) &&
                    !invoiceDay.isAfter(endDay);
              })());
    }).toList();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          TextField(
            controller: query,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: context.tr('Search invoices...'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                onPressed: () {},
                icon: const Icon(Icons.tune),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: aiLoading ? null : aiSearch,
            icon: aiLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(context.tr('Understand Search with Gemini')),
          ),
          SectionTitle(context.tr('Quick Search')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip('Pending invoices', InvoiceStatus.pending),
              _chip('Overdue invoices', InvoiceStatus.overdue),
              _chip('Paid invoices', InvoiceStatus.paid),
              ActionChip(
                label: Text('${context.tr('Above amount')} 50,000'),
                onPressed: () => setState(() {
                  query.clear();
                  status = null;
                  minAmount = 50000;
                  maxAmount = null;
                  month = null;
                  year = null;
                  searched = true;
                }),
              ),
            ],
          ),
          SectionTitle(context.tr('Filters')),
          TextField(
            readOnly: true,
            onTap: () async {
              await _chooseFriendlyDateRange();
            },
            decoration: InputDecoration(
              labelText: context.tr('Date Range'),
              hintText: dateRange == null
                  ? context.tr('All dates')
                  : '${DateFormat('dd/MM/yyyy').format(dateRange!.start)} — ${DateFormat('dd/MM/yyyy').format(dateRange!.end)}',
              suffixIcon: Icon(Icons.calendar_today_outlined),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: selectedClient,
            decoration: InputDecoration(labelText: context.tr('Client')),
            items: [
              DropdownMenuItem(
                value: null,
                child: Text(context.tr('All Clients')),
              ),
              ...all
                  .map((e) => e.client)
                  .toSet()
                  .map(
                    (client) =>
                        DropdownMenuItem(value: client, child: Text(client)),
                  ),
            ],
            onChanged: (value) => setState(() => selectedClient = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<InvoiceStatus?>(
            initialValue: status,
            decoration: InputDecoration(labelText: context.tr('Status')),
            items: [
              DropdownMenuItem(
                value: null,
                child: Text(context.tr('All Status')),
              ),
              ...InvoiceStatus.values.map(
                (value) => DropdownMenuItem(
                  value: value,
                  child: Text(
                    context.tr(
                      value.name[0].toUpperCase() + value.name.substring(1),
                    ),
                  ),
                ),
              ),
            ],
            onChanged: (value) => setState(() => status = value),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: minimum,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: context.tr('Minimum amount'),
                  ),
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: maximum,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: context.tr('Maximum amount'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => setState(() {
              final parsedMin = double.tryParse(minimum.text.trim());
              final parsedMax = double.tryParse(maximum.text.trim());
              if (parsedMin != null &&
                  parsedMax != null &&
                  parsedMin > parsedMax) {
                minAmount = parsedMax;
                maxAmount = parsedMin;
                minimum.text = parsedMax.toStringAsFixed(0);
                maximum.text = parsedMin.toStringAsFixed(0);
              } else {
                minAmount = parsedMin;
                maxAmount = parsedMax;
              }
              searched = true;
            }),
            child: Text(context.tr('Search Invoices')),
          ),
          if (searched || query.text.isNotEmpty || status != null) ...[
            SectionTitle('${results.length} ${context.tr('Results')}'),
            if (results.isEmpty)
              Padding(
                padding: const EdgeInsets.all(30),
                child: Column(
                  children: [
                    const Icon(
                      Icons.search_off,
                      size: 48,
                      color: AppColors.muted,
                    ),
                    const SizedBox(height: 10),
                    Text(context.tr('No matching invoices')),
                  ],
                ),
              ),
            for (final invoice in results)
              InvoiceTile(
                invoice: invoice,
                onTap: () =>
                    _open(context, InvoiceDetailsScreen(invoiceId: invoice.id)),
              ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String label, InvoiceStatus value) {
    return FilterChip(
      label: Text(context.tr(label)),
      selected: status == value,
      onSelected: (_) =>
          setState(() => status = status == value ? null : value),
    );
  }
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int selected = 0;

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(invoiceStoreProvider);
    final currency = ref.watch(appPreferencesProvider).currency;
    final now = DateTime.now();
    final visible = switch (selected) {
      0 =>
        invoices
            .where(
              (e) =>
                  e.invoiceDate.month == now.month &&
                  e.invoiceDate.year == now.year,
            )
            .toList(),
      3 => invoices.where((e) => e.status != InvoiceStatus.paid).toList(),
      _ => invoices,
    };
    final total = visible.fold<double>(0, (sum, item) => sum + item.total);
    final paid = visible
        .where((e) => e.status == InvoiceStatus.paid)
        .fold<double>(0, (s, e) => s + e.total);
    final groups = <String, List<Invoice>>{};
    if (selected == 1) {
      for (final invoice in invoices) {
        groups
            .putIfAbsent('${invoice.invoiceDate.year}', () => [])
            .add(invoice);
      }
    } else if (selected == 2) {
      for (final invoice in invoices) {
        groups.putIfAbsent(invoice.client, () => []).add(invoice);
      }
    }
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          Row(
            children: [
              Text(
                context.tr('Reports'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => _open(context, const RemindersScreen()),
                icon: const Icon(Icons.notifications_none),
              ),
              IconButton(
                onPressed: () => _open(context, const SettingsScreen()),
                icon: const Icon(Icons.settings_outlined),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in const [
                'Monthly',
                'Yearly',
                'Client Wise',
                'Pending',
              ].indexed)
                ChoiceChip(
                  key: ValueKey('report-tab-${entry.$1}'),
                  label: Text(context.tr(entry.$2)),
                  selected: selected == entry.$1,
                  onSelected: (_) => setState(() => selected = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            switch (selected) {
              0 => DateFormat(
                'MMMM yyyy',
                Localizations.localeOf(context).languageCode,
              ).format(now),
              1 => context.tr('Yearly performance'),
              2 => context.tr('Client performance'),
              _ => context.tr('Pending and overdue invoices'),
            },
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            childAspectRatio: 1.65,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            children: [
              StatCard(
                label: context.tr('Total Invoices'),
                value: '${visible.length}',
                color: AppColors.primary,
                icon: Icons.description_outlined,
                onTap: () => _open(
                  context,
                  InvoiceListScreen(
                    title: context.tr('Report Invoices'),
                    invoices: visible,
                  ),
                ),
              ),
              StatCard(
                label: context.tr('Total Amount'),
                value: CurrencyService.format(total, currency),
                color: AppColors.teal,
                icon: Icons.currency_rupee,
                onTap: () => _open(
                  context,
                  InvoiceListScreen(
                    title: context.tr('Report Total'),
                    invoices: visible,
                  ),
                ),
              ),
              StatCard(
                label: context.tr('Paid Amount'),
                value: CurrencyService.format(paid, currency),
                color: AppColors.success,
                icon: Icons.check,
                onTap: () => _open(
                  context,
                  InvoiceListScreen(
                    title: context.tr('Paid Report'),
                    invoices: visible
                        .where((e) => e.status == InvoiceStatus.paid)
                        .toList(),
                  ),
                ),
              ),
              StatCard(
                label: context.tr('Pending Amount'),
                value: CurrencyService.format(total - paid, currency),
                color: AppColors.warning,
                icon: Icons.schedule,
                onTap: () => _open(
                  context,
                  InvoiceListScreen(
                    title: context.tr('Pending Report'),
                    invoices: visible
                        .where((e) => e.status != InvoiceStatus.paid)
                        .toList(),
                  ),
                ),
              ),
            ],
          ),
          if (selected == 0) ...[
            SectionTitle(context.tr('Revenue Overview')),
            _RevenueChart(
              invoices: invoices
                  .where((e) => e.invoiceDate.year == now.year)
                  .toList(),
            ),
            SectionTitle(context.tr('Invoices')),
            for (final invoice in visible)
              InvoiceTile(
                invoice: invoice,
                onTap: () =>
                    _open(context, InvoiceDetailsScreen(invoiceId: invoice.id)),
              ),
          ] else if (selected == 3) ...[
            SectionTitle(context.tr('Action Required')),
            if (visible.isEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.task_alt, color: AppColors.success),
                  title: Text(context.tr('Nothing pending')),
                ),
              ),
            for (final invoice in visible)
              InvoiceTile(
                invoice: invoice,
                onTap: () =>
                    _open(context, InvoiceDetailsScreen(invoiceId: invoice.id)),
              ),
          ] else ...[
            SectionTitle(context.tr(selected == 1 ? 'By Year' : 'By Client')),
            for (final entry in groups.entries)
              Card(
                child: ListTile(
                  onTap: () => _open(
                    context,
                    InvoiceListScreen(title: entry.key, invoices: entry.value),
                  ),
                  leading: Icon(
                    selected == 1 ? Icons.folder_outlined : Icons.business,
                    color: AppColors.primary,
                  ),
                  title: Text(
                    entry.key,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${entry.value.length} ${context.tr('Invoices')}',
                  ),
                  trailing: Text(
                    CurrencyService.format(
                      entry.value.fold<double>(0, (sum, e) => sum + e.total),
                      currency,
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class InvoiceDetailsScreen extends ConsumerWidget {
  const InvoiceDetailsScreen({super.key, required this.invoiceId});
  final String invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoice = ref
        .watch(invoiceStoreProvider)
        .firstWhere((item) => item.id == invoiceId);
    final currency = ref.watch(appPreferencesProvider).currency;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Invoice Details'),
        actions: [
          IconButton(
            onPressed: () => _open(context, ReviewScreen(invoice: invoice)),
            icon: const Icon(Icons.edit_outlined),
          ),
          const SizedBox(width: 6),
        ],
      ),
      bottomNavigationBar: const PremiumBanner(),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            height: 190,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.picture_as_pdf_outlined,
                  size: 58,
                  color: AppColors.danger,
                ),
                SizedBox(height: 10),
                Text(
                  'PDF Preview',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Original document retained locally',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  invoice.number,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StatusBadge(invoice.status),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _detail('Client Name', invoice.client),
                  _detail('Vendor Name', invoice.vendor),
                  _detail(
                    'Invoice Date',
                    DateFormat('dd MMM yyyy').format(invoice.invoiceDate),
                  ),
                  _detail(
                    'Due Date',
                    DateFormat('dd MMM yyyy').format(invoice.dueDate),
                  ),
                  _detail(
                    'Amount',
                    CurrencyService.format(invoice.amount, currency),
                  ),
                  _detail(
                    'GST / Tax',
                    CurrencyService.format(invoice.tax, currency),
                  ),
                  _detail(
                    'Total Amount',
                    CurrencyService.format(invoice.total, currency),
                    bold: true,
                  ),
                  if (invoice.notes.isNotEmpty) _detail('Notes', invoice.notes),
                ],
              ),
            ),
          ),
          const SectionTitle('Line Items'),
          const Card(
            child: ListTile(
              title: Text('Professional services'),
              subtitle: Text('Qty 1 × agreed rate'),
              trailing: Text('Included'),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: invoice.localFilePath.isEmpty
                      ? null
                      : () =>
                            LocalDocumentService().open(invoice.localFilePath),
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Download'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: invoice.localFilePath.isEmpty
                      ? null
                      : () =>
                            LocalDocumentService().share(invoice.localFilePath),
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
          if (invoice.status != InvoiceStatus.paid)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: FilledButton.icon(
                onPressed: () {
                  ref.read(invoiceStoreProvider.notifier).markPaid(invoice.id);
                  showMessage(context, 'Invoice marked as paid');
                },
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Mark as Paid'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger),
              ),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Delete invoice?'),
                    content: const Text(
                      'This removes the local invoice record.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true && context.mounted) {
                  await LocalDocumentService().delete(invoice.localFilePath);
                  if (!context.mounted) return;
                  ref.read(invoiceStoreProvider.notifier).delete(invoice.id);
                  Navigator.pop(context);
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detail(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: AppColors.muted)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AllInvoicesScreen extends ConsumerWidget {
  const AllInvoicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => InvoiceListScreen(
    title: 'All Invoices',
    invoices: ref.watch(invoiceStoreProvider),
  );
}

class InvoiceListScreen extends StatelessWidget {
  const InvoiceListScreen({
    super.key,
    required this.title,
    required this.invoices,
  });
  final String title;
  final List<Invoice> invoices;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: invoices.isEmpty
          ? const Center(child: Text('No invoices in this folder'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final invoice in invoices)
                  InvoiceTile(
                    invoice: invoice,
                    onTap: () => _open(
                      context,
                      InvoiceDetailsScreen(invoiceId: invoice.id),
                    ),
                  ),
              ],
            ),
    );
  }
}

class ClientsScreen extends ConsumerStatefulWidget {
  const ClientsScreen({super.key});

  @override
  ConsumerState<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends ConsumerState<ClientsScreen> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(invoiceStoreProvider);
    final currency = ref.watch(appPreferencesProvider).currency;
    final clients = <String, List<Invoice>>{};
    for (final invoice in invoices) {
      clients.putIfAbsent(invoice.client, () => []).add(invoice);
    }
    String normalize(String value) =>
        value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final query = normalize(search.text);
    final visibleClients = clients.entries
        .where((entry) => normalize(entry.key).contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Clients')),
        actions: [
          IconButton(
            onPressed: () => showMessage(
              context,
              'Clients are created automatically from saved invoices.',
            ),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.tr('Search clients...'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        search.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          if (visibleClients.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.search_off),
                title: Text('No matching clients'),
              ),
            ),
          for (final entry in visibleClients)
            Card(
              child: ListTile(
                onTap: () => _open(
                  context,
                  InvoiceListScreen(title: entry.key, invoices: entry.value),
                ),
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary.withValues(alpha: .1),
                  child: Text(
                    entry.key[0],
                    style: const TextStyle(color: AppColors.primary),
                  ),
                ),
                title: Text(
                  entry.key,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${context.tr('Total invoices')}: ${entry.value.length}',
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      context.tr('Business'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      CurrencyService.format(
                        entry.value.fold<double>(0, (s, e) => s + e.total),
                        currency,
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  int selected = 0;

  @override
  Widget build(BuildContext context) {
    final all = ref
        .watch(invoiceStoreProvider)
        .where((e) => e.status != InvoiceStatus.paid)
        .toList();
    final now = DateTime.now();
    final invoices = switch (selected) {
      0 =>
        all
            .where(
              (e) =>
                  e.status != InvoiceStatus.overdue &&
                  !e.dueDate.isBefore(DateTime(now.year, now.month, now.day)),
            )
            .toList(),
      1 =>
        all
            .where(
              (e) =>
                  e.status == InvoiceStatus.overdue ||
                  e.dueDate.isBefore(DateTime(now.year, now.month, now.day)),
            )
            .toList(),
      _ => all,
    };
    final currency = ref.watch(appPreferencesProvider).currency;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Reminders'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final entry in const ['Upcoming', 'Overdue', 'All'].indexed)
                ChoiceChip(
                  label: Text(context.tr(entry.$2)),
                  selected: selected == entry.$1,
                  onSelected: (_) => setState(() => selected = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final invoice in invoices)
            Card(
              child: ListTile(
                onTap: () =>
                    _open(context, InvoiceDetailsScreen(invoiceId: invoice.id)),
                leading: const Icon(
                  Icons.description_outlined,
                  color: AppColors.primary,
                ),
                title: Text(
                  invoice.number,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(invoice.client),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      invoice.status == InvoiceStatus.overdue
                          ? 'Overdue'
                          : 'Due soon',
                      style: TextStyle(
                        color: invoice.status == InvoiceStatus.overdue
                            ? AppColors.danger
                            : AppColors.warning,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(CurrencyService.format(invoice.total, currency)),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: () async {
              final allowed = await NotificationService.requestPermission();
              if (!context.mounted) return;
              if (allowed) {
                await ref
                    .read(appPreferencesProvider.notifier)
                    .setNotifications(true, invoices: all);
                await NotificationService.showDueSummary(all);
              }
              if (context.mounted) {
                showMessage(
                  context,
                  allowed
                      ? 'Notifications enabled. A reminder preview was sent.'
                      : 'Notification permission was not granted.',
                );
              }
            },
            child: Text(context.tr('Notification Settings')),
          ),
        ],
      ),
    );
  }
}

class AiChatScreen extends ConsumerStatefulWidget {
  const AiChatScreen({super.key});

  @override
  ConsumerState<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends ConsumerState<AiChatScreen> {
  final controller = TextEditingController();
  String? question;

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(invoiceStoreProvider);
    final currency = ref.watch(appPreferencesProvider).currency;
    final total = invoices.fold<double>(0, (s, e) => s + e.total);
    return Scaffold(
      appBar: AppBar(title: const Text('Ask Your Invoices')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (question != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(question!),
                    ),
                  ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Invoice summary',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          CurrencyService.format(total, currency),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text('• Total invoices: ${invoices.length}'),
                        Text(
                          '• Paid: ${invoices.where((e) => e.status == InvoiceStatus.paid).length}',
                        ),
                        Text(
                          '• Pending: ${invoices.where((e) => e.status == InvoiceStatus.pending).length}',
                        ),
                        Text(
                          '• Overdue: ${invoices.where((e) => e.status == InvoiceStatus.overdue).length}',
                        ),
                        const SizedBox(height: 15),
                        FilledButton(
                          onPressed: () =>
                              _open(context, const AllInvoicesScreen()),
                          child: const Text('View All Invoices'),
                        ),
                      ],
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'This local preview answers from safe aggregate filters. Gemini natural-language parsing will be connected later.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: controller,
                decoration: InputDecoration(
                  hintText: 'Ask anything about your invoices...',
                  suffixIcon: IconButton(
                    onPressed: () => setState(() {
                      question = controller.text.trim().isEmpty
                          ? 'Show my invoice summary'
                          : controller.text.trim();
                      controller.clear();
                    }),
                    icon: const Icon(
                      Icons.send_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    final user = FirebaseAuth.instance.currentUser;
    final profile = ref.watch(companyProfileProvider);
    final invoices = ref.watch(invoiceStoreProvider);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SettingsHeading(context.tr('Account')),
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(context.tr('Profile Information')),
            subtitle: Text(
              profile.isComplete
                  ? '${profile.companyName} - ${profile.ownerName}\n${user?.email ?? ''}'
                  : user?.email ?? 'Company profile is not set',
            ),
            isThreeLine: profile.isComplete,
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _showCompanyProfileEditor(context, ref, profile),
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: Text(context.tr('Change Password')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final email = user?.email;
              if (email == null) return;
              await FirebaseAuthService().resetPassword(email);
              if (context.mounted) {
                showMessage(context, 'Password reset email sent.');
              }
            },
          ),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_outlined),
                  title: Text(context.tr('Due-date Reminders')),
                  subtitle: FutureBuilder<bool>(
                    future: NotificationService.permissionGranted(),
                    builder: (_, snapshot) => Text(
                      snapshot.data == true
                          ? 'Permission granted • upcoming and overdue alerts'
                          : 'Permission not granted',
                    ),
                  ),
                  value: preferences.notifications,
                  onChanged: (value) async {
                    if (value &&
                        !await NotificationService.requestPermission()) {
                      if (context.mounted) {
                        showMessage(
                          context,
                          'Notification permission is required.',
                        );
                      }
                      return;
                    }
                    await ref
                        .read(appPreferencesProvider.notifier)
                        .setNotifications(value, invoices: invoices);
                  },
                ),
                if (preferences.notifications)
                  ListTile(
                    leading: const Icon(Icons.schedule_outlined),
                    title: const Text('Reminder timing'),
                    subtitle: const Text(
                      'Overdue alert is also sent one day after the due date',
                    ),
                    trailing: DropdownButton<int>(
                      value: preferences.notificationLeadDays,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('Same day')),
                        DropdownMenuItem(value: 1, child: Text('1 day before')),
                        DropdownMenuItem(
                          value: 3,
                          child: Text('3 days before'),
                        ),
                        DropdownMenuItem(
                          value: 7,
                          child: Text('7 days before'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          ref
                              .read(appPreferencesProvider.notifier)
                              .setNotificationLeadDays(value, invoices);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
          _SettingsHeading(context.tr('Preferences')),
          SwitchListTile(
            secondary: const Icon(Icons.dark_mode_outlined),
            title: Text(context.tr('Dark Theme')),
            value: preferences.themeMode == ThemeMode.dark,
            onChanged: ref.read(appPreferencesProvider.notifier).setDark,
          ),
          ListTile(
            leading: const Icon(Icons.currency_rupee),
            title: Text(context.tr('Currency')),
            subtitle: const Text('Applies to the whole application'),
            trailing: DropdownButton<String>(
              value: preferences.currency,
              underline: const SizedBox.shrink(),
              items: CurrencyService.supported.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text('${entry.key} (${entry.value})'),
                    ),
                  )
                  .toList(),
              onChanged: (value) async {
                if (value == null || value == preferences.currency) return;
                showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const AlertDialog(
                    content: Row(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(width: 18),
                        Expanded(child: Text('Updating invoice currency…')),
                      ],
                    ),
                  ),
                );
                await ref
                    .read(invoiceStoreProvider.notifier)
                    .convertAllTo(value);
                await ref
                    .read(appPreferencesProvider.notifier)
                    .setCurrency(value);
                if (context.mounted) {
                  Navigator.pop(context);
                  showMessage(context, 'Currency changed to $value');
                }
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(context.tr('Language')),
            trailing: DropdownButton<String>(
              value: preferences.language,
              underline: const SizedBox.shrink(),
              items: const ['English', 'Hindi', 'Gujarati']
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(context.tr(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  ref.read(appPreferencesProvider.notifier).setLanguage(value);
                }
              },
            ),
          ),
          _SettingsHeading(context.tr('AI Settings')),
          FutureBuilder<bool>(
            future: GeminiService().hasApiKey,
            builder: (context, snapshot) => ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text('Gemini Invoice Analysis'),
              subtitle: Text(
                snapshot.data == true
                    ? 'Configured and ready'
                    : 'API key is not configured',
              ),
              trailing: Icon(
                snapshot.data == true ? Icons.verified : Icons.error_outline,
                color: snapshot.data == true
                    ? AppColors.success
                    : AppColors.danger,
              ),
            ),
          ),
          _SettingsHeading('Subscription'),
          ListTile(
            leading: const Icon(Icons.workspace_premium_outlined),
            title: const Text('InvoiceIQ Premium'),
            subtitle: const Text(
              'No ads, batch import, unlimited extraction and premium tools',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(context, const PremiumUpgradeScreen()),
          ),
          _SettingsHeading(context.tr('Privacy & Storage')),
          const ListTile(
            leading: Icon(Icons.phonelink_lock_outlined),
            title: Text('Private Local Storage'),
            subtitle: Text(
              'PDFs, images and invoice records stay on this device. Nothing is uploaded to Firebase Storage.',
            ),
            trailing: Icon(Icons.verified_user, color: AppColors.success),
          ),
          const _SettingsHeading('Other'),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: Text(context.tr('Help & Support')),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'InvoiceIQ AI Help',
              children: const [
                Text(
                  'Tap + to select a PDF/image. Gemini extracts its data. Review the fields, dates and status, then save it to your private cabinet.',
                ),
              ],
            ),
          ),
          const AboutListTile(
            icon: Icon(Icons.info_outline),
            applicationName: 'InvoiceIQ AI',
            applicationVersion: '1.0.2',
            applicationLegalese: 'Developed by Kk and co. Knk Ltd.',
            aboutBoxChildren: [
              SizedBox(height: 8),
              Text(
                'InvoiceIQ AI helps you securely scan, organize, search, and track invoices on your device.',
              ),
            ],
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.danger),
            title: Text(
              context.tr('Logout'),
              style: const TextStyle(color: AppColors.danger),
            ),
            onTap: () async {
              await FirebaseAuthService().signOut();
              if (!context.mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (_) => false,
              );
            },
          ),
        ],
      ),
    );
  }
}

Future<void> _showCompanyProfileEditor(
  BuildContext context,
  WidgetRef ref,
  CompanyProfileState profile,
) async {
  final company = TextEditingController(text: profile.companyName);
  final owner = TextEditingController(text: profile.ownerName);
  final formKey = GlobalKey<FormState>();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Company profile'),
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: company,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Company name'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: owner,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Owner name'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? 'Required' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            if (formKey.currentState?.validate() != true) return;
            await ref
                .read(companyProfileProvider.notifier)
                .save(companyName: company.text, ownerName: owner.text);
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
  company.dispose();
  owner.dispose();
}

class _SettingsHeading extends StatelessWidget {
  const _SettingsHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800)),
  );
}
