import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../shared/models/invoice.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static final _invoiceTapController = StreamController<String>.broadcast();
  static String? _initialInvoiceId;
  static bool _initialized = false;

  static Stream<String> get invoiceTapStream => _invoiceTapController.stream;

  static Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    try {
      final timezone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezone.identifier));
    } catch (_) {
      // timezone.local falls back safely if the OS zone is unavailable.
    }
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (response) {
        final invoiceId = _invoiceIdFromPayload(response.payload);
        if (invoiceId != null) _invoiceTapController.add(invoiceId);
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      _initialInvoiceId = _invoiceIdFromPayload(
        launch?.notificationResponse?.payload,
      );
    }
    _initialized = true;
  }

  static String? consumeInitialInvoiceId() {
    final value = _initialInvoiceId;
    _initialInvoiceId = null;
    return value;
  }

  static String? _invoiceIdFromPayload(String? payload) {
    if (payload == null || !payload.startsWith('invoice:')) return null;
    final id = payload.substring('invoice:'.length).trim();
    return id.isEmpty ? null : id;
  }

  static Future<bool> requestPermission() async {
    await initialize();
    return await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission() ??
        true;
  }

  static Future<bool> permissionGranted() async {
    await initialize();
    return await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.areNotificationsEnabled() ??
        true;
  }

  static Future<void> syncAll(List<Invoice> invoices) async {
    final preferences = await SharedPreferences.getInstance();
    final enabled = preferences.getBool('notifications') ?? true;
    final leadDays = preferences.getInt('notification_lead_days') ?? 3;
    if (!enabled || !await permissionGranted()) {
      await cancelAllInvoiceReminders(invoices);
      return;
    }
    for (final invoice in invoices) {
      await scheduleInvoice(invoice, leadDays: leadDays);
    }
  }

  static Future<void> scheduleFromPreferences(Invoice invoice) async {
    final preferences = await SharedPreferences.getInstance();
    if (!(preferences.getBool('notifications') ?? true)) {
      await cancelInvoice(invoice.id);
      return;
    }
    await scheduleInvoice(
      invoice,
      leadDays: preferences.getInt('notification_lead_days') ?? 3,
    );
  }

  static Future<void> scheduleInvoice(
    Invoice invoice, {
    required int leadDays,
  }) async {
    await initialize();
    await cancelInvoice(invoice.id);
    if (invoice.status == InvoiceStatus.paid) return;
    final now = tz.TZDateTime.now(tz.local);
    final due = tz.TZDateTime(
      tz.local,
      invoice.dueDate.year,
      invoice.dueDate.month,
      invoice.dueDate.day,
      9,
    );
    final upcoming = due.subtract(Duration(days: leadDays));
    if (upcoming.isAfter(now)) {
      await _plugin.zonedSchedule(
        _notificationId(invoice.id, 0),
        leadDays == 0
            ? 'Invoice due today'
            : 'Invoice due in $leadDays day${leadDays == 1 ? '' : 's'}',
        '${invoice.number} • ${invoice.client} is due on ${invoice.dueDate.day}/${invoice.dueDate.month}/${invoice.dueDate.year}.',
        upcoming,
        _details,
        payload: 'invoice:${invoice.id}',
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    final overdue = due.add(const Duration(days: 1));
    if (overdue.isAfter(now)) {
      await _plugin.zonedSchedule(
        _notificationId(invoice.id, 1),
        'Invoice overdue',
        '${invoice.number} • ${invoice.client} is now overdue.',
        overdue,
        _details,
        payload: 'invoice:${invoice.id}',
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'invoice_due_reminders',
      'Invoice due reminders',
      channelDescription: 'Upcoming and overdue invoice due-date reminders',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  static Future<void> cancelInvoice(String invoiceId) async {
    await initialize();
    await Future.wait([
      _plugin.cancel(_notificationId(invoiceId, 0)),
      _plugin.cancel(_notificationId(invoiceId, 1)),
    ]);
  }

  static Future<void> cancelAllInvoiceReminders(List<Invoice> invoices) async {
    for (final invoice in invoices) {
      await cancelInvoice(invoice.id);
    }
  }

  static int _notificationId(String value, int slot) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return ((hash % 1000000000) * 2 + slot) & 0x7fffffff;
  }

  static Future<void> showDueSummary(List<Invoice> invoices) async {
    await initialize();
    final active = invoices.where((e) => e.status != InvoiceStatus.paid).length;
    if (active == 0) return;
    await _plugin.show(
      9001,
      'Invoice reminders',
      '$active invoice${active == 1 ? '' : 's'} need attention.',
      _details,
    );
  }
}
