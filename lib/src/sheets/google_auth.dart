import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart' as gsi;
import 'package:shared_preferences/shared_preferences.dart';

import '../cloud/cloud_sync.dart';
import 'google_config.dart';

/// Who is signed in, remembered on the device so the app never has to ask
/// Google again just to show it.
class GoogleProfile {
  final String email;
  final String? name;
  final String? photoUrl;
  const GoogleProfile({required this.email, this.name, this.photoUrl});

  factory GoogleProfile.from(GoogleSignInAccount a) =>
      GoogleProfile(email: a.email, name: a.displayName, photoUrl: a.photoUrl);

  Map<String, dynamic> toJson() => {'email': email, 'name': name, 'photoUrl': photoUrl};
  factory GoogleProfile.fromJson(Map<String, dynamic> j) =>
      GoogleProfile(email: j['email'] as String, name: j['name'] as String?, photoUrl: j['photoUrl'] as String?);
}

class GoogleAuthState {
  final bool configured;
  final GoogleProfile? profile;
  final String? error;
  const GoogleAuthState({required this.configured, this.profile, this.error});

  bool get signedIn => profile != null;
}

final googleAuthProvider = NotifierProvider<GoogleAuth, GoogleAuthState>(GoogleAuth.new);

/// Google sign-in plus access tokens for the Sheets API.
///
/// Signing in happens once, from the button. After that the app only asks
/// Google for Sheets tokens, which is silent while access is still granted.
/// It never runs Google's background "who is signed in?" check on Android,
/// because there it falls back to showing the account picker.
class GoogleAuth extends Notifier<GoogleAuthState> {
  static const _key = 'duetrack.google.v1';

  /// Where the signed-in profile is saved; present means signed in.
  static const storageKey = _key;
  static Future<void>? _init;

  /// The live account object, when this session has one (after signing in,
  /// or after a silent restore on iOS). Tokens work without it.
  GoogleSignInAccount? _account;

  static bool get isConfigured => Platform.isIOS ? iosClientId.isNotEmpty : webClientId.isNotEmpty;

  @override
  GoogleAuthState build() {
    if (!isConfigured) return const GoogleAuthState(configured: false);
    _restore();
    return const GoogleAuthState(configured: true);
  }

  Future<void> _restore() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return; // never signed in: stay quiet, no prompts
    state = GoogleAuthState(configured: true, profile: GoogleProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>));
    // iOS restores the previous sign-in without any UI; Android would show
    // the account picker, so it skips this and relies on silent tokens.
    if (Platform.isIOS) {
      try {
        await _ensureInit();
        _account = await GoogleSignIn.instance.attemptLightweightAuthentication();
      } catch (e) {
        debugPrint('Silent Google restore failed: $e');
      }
    }
  }

  Future<void> _ensureInit() => _init ??= GoogleSignIn.instance.initialize(
    clientId: Platform.isIOS ? iosClientId : null,
    serverClientId: webClientId.isEmpty ? null : webClientId,
  );

  Future<void> _remember(GoogleProfile? p) async {
    final prefs = await SharedPreferences.getInstance();
    if (p == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, jsonEncode(p.toJson()));
    }
  }

  Future<void> signIn() async {
    if (!isConfigured) return;
    await _ensureInit();
    try {
      final a = await GoogleSignIn.instance.authenticate(scopeHint: const [sheetsScope]);
      // Ask for Sheets access right away so the first save doesn't prompt.
      final authz = await a.authorizationClient.authorizeScopes(const [sheetsScope]);
      _account = a;
      final p = GoogleProfile.from(a);
      await _remember(p);
      state = GoogleAuthState(configured: true, profile: p);
      await _signInToCloud(a.authentication.idToken, authz.accessToken);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return;
      state = GoogleAuthState(
        configured: true,
        profile: state.profile,
        error: 'Sign-in did not finish. Check your internet and try again.',
      );
      debugPrint('Google sign-in failed: ${e.code} ${e.description}');
    }
  }

  Future<void> signOut() async {
    await _ensureInit();
    try {
      await GoogleSignIn.instance.disconnect();
    } catch (_) {
      await GoogleSignIn.instance.signOut();
    }
    _account = null;
    await _remember(null);
    if (Firebase.apps.isNotEmpty) {
      await fb.FirebaseAuth.instance.signOut();
      await CloudSync.unlink();
    }
    state = const GoogleAuthState(configured: true);
  }

  /// Signs in to Firebase with the same Google account, which turns on cloud
  /// backup of loans. A failure here leaves Sheets working.
  Future<void> _signInToCloud(String? idToken, String? accessToken) async {
    if (Firebase.apps.isEmpty || idToken == null) return;
    try {
      final cred = fb.GoogleAuthProvider.credential(idToken: idToken, accessToken: accessToken);
      await fb.FirebaseAuth.instance.signInWithCredential(cred);
    } catch (e) {
      debugPrint('Cloud sign-in failed: $e');
      state = GoogleAuthState(
        configured: true,
        profile: state.profile,
        error: 'Signed in, but cloud backup could not start. It will try again next time.',
      );
    }
  }

  GoogleSignInAuthorizationClient get _client =>
      _account?.authorizationClient ?? GoogleSignIn.instance.authorizationClient;

  /// Asks for a Sheets token for the saved account. With no live account
  /// object (Android after a restart) this goes to the platform directly with
  /// the saved email, so Android never has to ask which account to use.
  Future<String?> _token({required bool prompt}) async {
    final email = state.profile?.email;
    if (_account == null && email != null && Platform.isAndroid) {
      final r = await gsi.GoogleSignInPlatform.instance.clientAuthorizationTokensForScopes(
        gsi.ClientAuthorizationTokensForScopesParameters(
          request: gsi.AuthorizationRequestDetails(
            scopes: const [sheetsScope],
            userId: null,
            email: email,
            promptIfUnauthorized: prompt,
          ),
        ),
      );
      return r?.accessToken;
    }
    if (!prompt) return (await _client.authorizationForScopes(const [sheetsScope]))?.accessToken;
    return (await _client.authorizeScopes(const [sheetsScope])).accessToken;
  }

  /// A Sheets access token. Silent when access is still granted; with
  /// [interactive], shows Google's consent screen only if it is really needed.
  Future<String?> accessToken({bool interactive = true}) async {
    if (!state.signedIn) return null;
    await _ensureInit();
    final silent = await _token(prompt: false);
    if (silent != null || !interactive) return silent;
    try {
      return await _token(prompt: true);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  Future<void> clearToken(String token) async {
    await _ensureInit();
    await _client.clearAuthorizationToken(accessToken: token);
  }
}
