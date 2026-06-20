import '../../shared/models/invoice.dart';

/// These contracts keep UI and local domain logic independent from services
/// that will be connected when credentials/configuration are supplied.
abstract interface class AuthenticationService {
  Future<void> signIn(String email, String password);
  Future<void> register(String email, String password);
  Future<void> signOut();
}

abstract interface class InvoiceExtractionService {
  Future<String> extractTextFromPdf(String filePath);
  Future<String> extractTextFromImage(String filePath);
  Future<Invoice> parseInvoice(String cleanedText);
}

abstract interface class CloudSyncService {
  Future<void> syncInvoice(Invoice invoice);
  Future<String> uploadInvoiceFile(String filePath);
}

abstract interface class ReminderService {
  Future<void> scheduleDueReminder(Invoice invoice);
  Future<void> cancelReminder(String invoiceId);
}

enum UserPlan { free, premium }

class SubscriptionService {
  const SubscriptionService({this.plan = UserPlan.free});
  final UserPlan plan;

  bool get shouldShowAds => plan == UserPlan.free;
  bool get hasCloudSync => plan == UserPlan.premium;
  bool get hasAdvancedAiSearch => plan == UserPlan.premium;
}
