import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Scope for sending mail as the user (not reading it).
const gmailSendScope = 'https://www.googleapis.com/auth/gmail.send';

class GmailException implements Exception {
  const GmailException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Sends mail from the signed-in user's Gmail.
abstract interface class GmailSender {
  /// Gets permission to send (may show Google's consent popup). On web,
  /// call this straight from the user's click, before other awaits, or the
  /// browser blocks the popup.
  Future<void> authorize();

  /// Sends a message given as base64url MIME (`raw`); returns its Gmail id.
  Future<String> send(String raw);
}

/// Gets a `gmail.send` access token by re-authenticating the signed-in
/// Google account with that extra scope (Firebase returns Google's access
/// token). The token lives about an hour; it's kept in memory only, never
/// stored.
class FirebaseGmailSender implements GmailSender {
  FirebaseGmailSender({
    required FirebaseAuth auth,
    http.Client? client,
    @visibleForTesting String? accessToken,
  }) : _auth = auth,
       _client = client ?? http.Client(),
       _token = accessToken,
       _expiresAt = accessToken == null
           ? null
           : DateTime.now().add(const Duration(minutes: 50));

  final FirebaseAuth _auth;
  final http.Client _client;

  String? _token;
  DateTime? _expiresAt;

  @visibleForTesting
  bool get hasToken => _hasToken;

  bool get _hasToken =>
      _token != null &&
      _expiresAt != null &&
      DateTime.now().isBefore(_expiresAt!);

  @override
  Future<void> authorize() async {
    if (_hasToken) return;
    final user = _auth.currentUser;
    if (user == null) throw const GmailException('Sign in first.');
    final provider = GoogleAuthProvider()
      ..addScope(gmailSendScope)
      ..setCustomParameters({
        if (user.email != null) 'login_hint': user.email!,
      });
    final UserCredential credential;
    try {
      credential = kIsWeb
          ? await user.reauthenticateWithPopup(provider)
          : await user.reauthenticateWithProvider(provider);
    } on FirebaseAuthException catch (error) {
      throw GmailException(switch (error.code) {
        'popup-blocked' =>
          'Your browser blocked Google\'s permission popup. Allow popups '
              'for Tempo and try again.',
        'popup-closed-by-user' ||
        'cancelled-popup-request' => 'Sending was cancelled.',
        'user-mismatch' => 'Choose the same Google account you use for Tempo.',
        _ => 'Google did not give permission to send: ${error.message}',
      });
    }
    final token = credential.credential?.accessToken;
    if (token == null) {
      throw const GmailException('Google did not return a Gmail token.');
    }
    _token = token;
    // Google's access tokens last an hour; renew a little before.
    _expiresAt = DateTime.now().add(const Duration(minutes: 50));
  }

  @override
  Future<String> send(String raw) async {
    await authorize();
    final response = await _client.post(
      Uri.parse('https://gmail.googleapis.com/gmail/v1/users/me/messages/send'),
      headers: {
        'Authorization': 'Bearer $_token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'raw': raw}),
    );
    if (response.statusCode == 200) {
      final id = (jsonDecode(response.body) as Map<String, dynamic>)['id'];
      return id as String? ?? '';
    }
    if (response.statusCode == 401) {
      // Expired or revoked: ask again next time.
      _token = null;
      throw const GmailException('Gmail permission expired. Press Send again.');
    }
    throw GmailException(_describe(response));
  }

  static String _describe(http.Response response) {
    var message = response.body;
    try {
      final error =
          (jsonDecode(response.body) as Map<String, dynamic>)['error']
              as Map<String, dynamic>?;
      message = error?['message'] as String? ?? message;
    } catch (_) {}
    if (response.statusCode == 403 &&
        (message.contains('has not been used') ||
            message.contains('is disabled'))) {
      return 'The Gmail API is not enabled for this project yet. Enable it '
          'in the Google Cloud console and try again.';
    }
    return 'Gmail could not send the email (${response.statusCode}): $message';
  }
}
