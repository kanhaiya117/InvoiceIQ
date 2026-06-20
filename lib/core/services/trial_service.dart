import 'package:shared_preferences/shared_preferences.dart';

class TrialPeriod {
  const TrialPeriod({required this.start, required this.end});
  final DateTime start;
  final DateTime end;

  bool get isActive => DateTime.now().isBefore(end);
}

class TrialService {
  static const trialDuration = Duration(days: 7);

  Future<TrialPeriod> getOrCreate(String userKey) async {
    final preferences = await SharedPreferences.getInstance();
    final startKey = 'trial_start_$userKey';
    final endKey = 'trial_end_$userKey';
    final savedStart = DateTime.tryParse(preferences.getString(startKey) ?? '');
    final savedEnd = DateTime.tryParse(preferences.getString(endKey) ?? '');
    if (savedStart != null && savedEnd != null) {
      return TrialPeriod(start: savedStart, end: savedEnd);
    }
    final start = DateTime.now().toUtc();
    final end = start.add(trialDuration);
    await preferences.setString(startKey, start.toIso8601String());
    await preferences.setString(endKey, end.toIso8601String());
    return TrialPeriod(start: start, end: end);
  }
}
