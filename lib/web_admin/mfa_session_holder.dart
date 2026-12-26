// lib/web_admin/mfa_session_holder.dart

import 'package:firebase_auth/firebase_auth.dart';

class MfaSessionHolder {
  MfaSessionHolder._();
  static final MfaSessionHolder instance = MfaSessionHolder._();

  MultiFactorResolver? pendingResolver;
  String? pendingEmail;

  void clear() {
    pendingResolver = null;
    pendingEmail = null;
  }
}