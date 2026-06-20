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
import '../../core/widgets/app_widgets.dart';
import '../../shared/models/invoice.dart';
import '../../shared/providers/invoice_store.dart';
import '../../shared/providers/app_preferences.dart';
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
                const Text(
                  'Dashboard',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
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
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              childAspectRatio: 1.55,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: [
                StatCard(
                  label: 'Total Invoices',
                  value: '${invoices.length}',
                  color: AppColors.primary,
                  icon: Icons.description_outlined,
                  onTap: () => _open(context, const AllInvoicesScreen()),
                ),
                StatCard(
                  label: 'Paid Amount',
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
                  label: 'Pending Amount',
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
                  label: 'Overdue Invoices',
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
            const SectionTitle('Monthly Revenue', action: 'This Year'),
            const _RevenueChart(),
            SectionTitle(
              'Recent Invoices',
              action: 'View All',
              onTap: () => _open(context, const AllInvoicesScreen()),
            ),
            for (final invoice in invoices.take(4))
              InvoiceTile(
                invoice: invoice,
                onTap: () =>
                    _open(context, InvoiceDetailsScreen(invoiceId: invoice.id)),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _open(context, const ClientsScreen()),
              icon: const Icon(Icons.people_outline),
              label: const Text('View Clients'),
            ),
            OutlinedButton.icon(
              onPressed: () => _open(context, const AiChatScreen()),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Ask Your Invoices'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RevenueChart extends StatelessWidget {
  const _RevenueChart();

  @override
  Widget build(BuildContext context) {
    const heights = [38.0, 64.0, 50.0, 78.0, 68.0, 100.0];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun'];
    return Card(
      child: SizedBox(
        height: 180,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < heights.length; i++)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 500),
                        height: heights[i],
                        width: 20,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: .78),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        months[i],
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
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
          const Row(
            children: [
              Text(
                'Invoice Cabinet',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              Spacer(),
              Icon(Icons.search),
              SizedBox(width: 18),
              Icon(Icons.filter_list),
            ],
          ),
          const SizedBox(height: 20),
          for (final year in years) ...[
            _YearHeader(
              year: '$year',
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
          const SizedBox(height: 22),
          const SectionTitle('Browse another way'),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _open(context, const ClientsScreen()),
                  icon: const Icon(Icons.people_outline),
                  label: const Text('By Client'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: const Text('By Year'),
                ),
              ),
            ],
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
      showMessage(context, 'Type a natural-language search first.');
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
        month = (filters['month'] as num?)?.toInt();
        year = (filters['year'] as num?)?.toInt();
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
            const ListTile(
              title: Text(
                'Choose invoice period',
                style: TextStyle(fontWeight: FontWeight.w800),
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
                title: Text(option.$2),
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
      range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        initialDateRange: dateRange,
        helpText: 'Select start and end date',
        saveText: 'Use these dates',
      );
    }
    if (mounted) setState(() => dateRange = range);
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(invoiceStoreProvider);
    final q = query.text.toLowerCase();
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
              (!invoice.invoiceDate.isBefore(dateRange!.start) &&
                  !invoice.invoiceDate.isAfter(
                    dateRange!.end.add(const Duration(days: 1)),
                  )));
    }).toList();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          TextField(
            controller: query,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search invoices...',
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
            label: const Text('Understand Search with Gemini'),
          ),
          const SectionTitle('Quick Search'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip('Pending invoices', InvoiceStatus.pending),
              _chip('Overdue invoices', InvoiceStatus.overdue),
              _chip('Paid invoices', InvoiceStatus.paid),
              ActionChip(
                label: const Text('Above ₹50,000'),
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
          const SectionTitle('Filters'),
          TextField(
            readOnly: true,
            onTap: () async {
              await _chooseFriendlyDateRange();
            },
            decoration: InputDecoration(
              labelText: 'Date Range',
              hintText: dateRange == null
                  ? 'All dates'
                  : '${DateFormat('dd/MM/yyyy').format(dateRange!.start)} — ${DateFormat('dd/MM/yyyy').format(dateRange!.end)}',
              suffixIcon: Icon(Icons.calendar_today_outlined),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: selectedClient,
            decoration: const InputDecoration(labelText: 'Client'),
            items: [
              const DropdownMenuItem(value: null, child: Text('All Clients')),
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
            decoration: const InputDecoration(labelText: 'Status'),
            items: [
              const DropdownMenuItem(value: null, child: Text('All Status')),
              ...InvoiceStatus.values.map(
                (value) =>
                    DropdownMenuItem(value: value, child: Text(value.name)),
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
                  decoration: const InputDecoration(
                    labelText: 'Minimum amount',
                  ),
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: maximum,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Maximum amount',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => setState(() {
              minAmount = double.tryParse(minimum.text);
              maxAmount = double.tryParse(maximum.text);
              searched = true;
            }),
            child: const Text('Search Invoices'),
          ),
          if (searched || query.text.isNotEmpty || status != null) ...[
            SectionTitle('${results.length} Results'),
            if (results.isEmpty)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Column(
                  children: [
                    Icon(Icons.search_off, size: 48, color: AppColors.muted),
                    SizedBox(height: 10),
                    Text('No matching invoices'),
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
      label: Text(label),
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
              const Text(
                'Reports',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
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
                  label: Text(entry.$2),
                  selected: selected == entry.$1,
                  onSelected: (_) => setState(() => selected = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            switch (selected) {
              0 => DateFormat('MMMM yyyy').format(now),
              1 => 'Yearly performance',
              2 => 'Client performance',
              _ => 'Pending and overdue invoices',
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
                label: 'Total Invoices',
                value: '${visible.length}',
                color: AppColors.primary,
                icon: Icons.description_outlined,
                onTap: () => _open(
                  context,
                  InvoiceListScreen(
                    title: 'Report Invoices',
                    invoices: visible,
                  ),
                ),
              ),
              StatCard(
                label: 'Total Amount',
                value: CurrencyService.format(total, currency),
                color: AppColors.teal,
                icon: Icons.currency_rupee,
                onTap: () => _open(
                  context,
                  InvoiceListScreen(title: 'Report Total', invoices: visible),
                ),
              ),
              StatCard(
                label: 'Paid Amount',
                value: CurrencyService.format(paid, currency),
                color: AppColors.success,
                icon: Icons.check,
                onTap: () => _open(
                  context,
                  InvoiceListScreen(
                    title: 'Paid Report',
                    invoices: visible
                        .where((e) => e.status == InvoiceStatus.paid)
                        .toList(),
                  ),
                ),
              ),
              StatCard(
                label: 'Pending Amount',
                value: CurrencyService.format(total - paid, currency),
                color: AppColors.warning,
                icon: Icons.schedule,
                onTap: () => _open(
                  context,
                  InvoiceListScreen(
                    title: 'Pending Report',
                    invoices: visible
                        .where((e) => e.status != InvoiceStatus.paid)
                        .toList(),
                  ),
                ),
              ),
            ],
          ),
          if (selected == 0) ...[
            const SectionTitle('Revenue Overview'),
            const _RevenueChart(),
            const SectionTitle('Invoices'),
            for (final invoice in visible)
              InvoiceTile(
                invoice: invoice,
                onTap: () =>
                    _open(context, InvoiceDetailsScreen(invoiceId: invoice.id)),
              ),
          ] else if (selected == 3) ...[
            const SectionTitle('Action Required'),
            if (visible.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.task_alt, color: AppColors.success),
                  title: Text('Nothing pending'),
                ),
              ),
            for (final invoice in visible)
              InvoiceTile(
                invoice: invoice,
                onTap: () =>
                    _open(context, InvoiceDetailsScreen(invoiceId: invoice.id)),
              ),
          ] else ...[
            SectionTitle(selected == 1 ? 'By Year' : 'By Client'),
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
                  subtitle: Text('${entry.value.length} invoices'),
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

class ClientsScreen extends ConsumerWidget {
  const ClientsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(invoiceStoreProvider);
    final currency = ref.watch(appPreferencesProvider).currency;
    final clients = <String, List<Invoice>>{};
    for (final invoice in invoices) {
      clients.putIfAbsent(invoice.client, () => []).add(invoice);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clients'),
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
          const TextField(
            decoration: InputDecoration(
              hintText: 'Search clients...',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 16),
          for (final entry in clients.entries)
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
                subtitle: Text('Total invoices: ${entry.value.length}'),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Business',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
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
      appBar: AppBar(title: const Text('Reminders')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final entry in const ['Upcoming', 'Overdue', 'All'].indexed)
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: selected == entry.$1,
                  onSelected: (_) => setState(() => selected = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final invoice in invoices)
            Card(
              child: ListTile(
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
                    .setNotifications(true);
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
            child: const Text('Notification Settings'),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _SettingsHeading('Account'),
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Profile Information'),
            subtitle: Text(user?.email ?? 'Signed-in user'),
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Change Password'),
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
          SwitchListTile(
            secondary: const Icon(Icons.notifications_outlined),
            title: const Text('Due-date Reminders'),
            value: preferences.notifications,
            onChanged: (value) async {
              if (value && !await NotificationService.requestPermission()) {
                if (context.mounted) {
                  showMessage(context, 'Notification permission is required.');
                }
                return;
              }
              await ref
                  .read(appPreferencesProvider.notifier)
                  .setNotifications(value);
              if (value) {
                await NotificationService.showDueSummary(
                  ref.read(invoiceStoreProvider),
                );
              }
            },
          ),
          const _SettingsHeading('Preferences'),
          SwitchListTile(
            secondary: const Icon(Icons.dark_mode_outlined),
            title: const Text('Dark Theme'),
            value: preferences.themeMode == ThemeMode.dark,
            onChanged: ref.read(appPreferencesProvider.notifier).setDark,
          ),
          ListTile(
            leading: const Icon(Icons.currency_rupee),
            title: const Text('Currency'),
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
            title: const Text('Language'),
            trailing: DropdownButton<String>(
              value: preferences.language,
              underline: const SizedBox.shrink(),
              items: const ['English', 'Hindi']
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  ref.read(appPreferencesProvider.notifier).setLanguage(value);
                }
              },
            ),
          ),
          const _SettingsHeading('AI Settings'),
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
          const _SettingsHeading('Privacy & Storage'),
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
            title: const Text('Help & Support'),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'InvoiceVault AI Help',
              children: const [
                Text(
                  'Tap + to select a PDF/image. Gemini extracts its data. Review the fields, dates and status, then save it to your private cabinet.',
                ),
              ],
            ),
          ),
          const AboutListTile(
            icon: Icon(Icons.info_outline),
            applicationName: 'InvoiceVault AI',
            applicationVersion: '1.0.0',
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.danger),
            title: const Text(
              'Logout',
              style: TextStyle(color: AppColors.danger),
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

class _SettingsHeading extends StatelessWidget {
  const _SettingsHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800)),
  );
}
