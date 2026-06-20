import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../shared/models/invoice.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
  }

  static Future<bool> requestPermission() async {
    return await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission() ??
        true;
  }

  static Future<void> showDueSummary(List<Invoice> invoices) async {
    final active = invoices.where((e) => e.status != InvoiceStatus.paid).length;
    if (active == 0) return;
    await _plugin.show(
      9001,
      'Invoice reminders',
      '$active invoice${active == 1 ? '' : 's'} need attention.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'invoice_reminders',
          'Invoice reminders',
          channelDescription: 'Due and overdue invoice reminders',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}
