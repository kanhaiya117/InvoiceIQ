import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CompanyProfileState {
  const CompanyProfileState({
    this.initialized = false,
    this.companyName = '',
    this.ownerName = '',
    this.saving = false,
  });

  final bool initialized;
  final String companyName;
  final String ownerName;
  final bool saving;

  bool get isComplete =>
      companyName.trim().isNotEmpty && ownerName.trim().isNotEmpty;

  CompanyProfileState copyWith({
    bool? initialized,
    String? companyName,
    String? ownerName,
    bool? saving,
  }) => CompanyProfileState(
    initialized: initialized ?? this.initialized,
    companyName: companyName ?? this.companyName,
    ownerName: ownerName ?? this.ownerName,
    saving: saving ?? this.saving,
  );
}

final companyProfileProvider =
    NotifierProvider<CompanyProfileStore, CompanyProfileState>(
      CompanyProfileStore.new,
    );

class CompanyProfileStore extends Notifier<CompanyProfileState> {
  static const _companyKey = 'company_profile_company_name';
  static const _ownerKey = 'company_profile_owner_name';

  @override
  CompanyProfileState build() {
    Future<void>.microtask(load);
    return const CompanyProfileState();
  }

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    var companyName = preferences.getString(_companyKey) ?? '';
    var ownerName = preferences.getString(_ownerKey) ?? '';
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final snapshot = await FirebaseFirestore.instance
            .collection('companyProfiles')
            .doc(user.uid)
            .get();
        final data = snapshot.data();
        if (data != null) {
          companyName = (data['companyName'] as String? ?? companyName).trim();
          ownerName = (data['ownerName'] as String? ?? ownerName).trim();
          await Future.wait([
            preferences.setString(_companyKey, companyName),
            preferences.setString(_ownerKey, ownerName),
          ]);
        }
      }
    } catch (_) {
      // Keep the locally cached profile while Firestore is unavailable.
    }
    state = CompanyProfileState(
      initialized: true,
      companyName: companyName,
      ownerName: ownerName,
    );
  }

  Future<void> save({
    required String companyName,
    required String ownerName,
  }) async {
    final normalizedCompany = companyName.trim();
    final normalizedOwner = ownerName.trim();
    if (normalizedCompany.isEmpty || normalizedOwner.isEmpty) {
      throw ArgumentError('Company name and owner name are required.');
    }
    state = state.copyWith(saving: true);
    final preferences = await SharedPreferences.getInstance();
    await Future.wait([
      preferences.setString(_companyKey, normalizedCompany),
      preferences.setString(_ownerKey, normalizedOwner),
    ]);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance
            .collection('companyProfiles')
            .doc(user.uid)
            .set({
              'companyName': normalizedCompany,
              'ownerName': normalizedOwner,
              'email': user.email,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
      }
    } finally {
      state = CompanyProfileState(
        initialized: true,
        companyName: normalizedCompany,
        ownerName: normalizedOwner,
      );
    }
  }
}
