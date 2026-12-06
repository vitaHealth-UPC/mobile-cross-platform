import 'dart:convert';

import 'access_code_text.dart';

/// What the adult types to accept a care link: normally the 8-character code
/// alone (`R4WD-8KTN`), which identifies the pending link by itself. The older
/// `tata-link:v1:` envelope, which also carried the caregiver, is still read.
/// It is a transport value, not a session or proof that consent was granted.
final class CareLinkInvitation {
  CareLinkInvitation({this.caregiverId, required String code})
    : code = code.trim().toUpperCase() {
    final caregiver = caregiverId;
    if ((caregiver != null &&
            (caregiver.isEmpty ||
                caregiver != caregiver.trim() ||
                RegExp(r'\s').hasMatch(caregiver))) ||
        this.code.isEmpty ||
        this.code.length > 32) {
      throw const FormatException('Invalid care invitation');
    }
  }

  /// Null when only the code was typed; the server then resolves the caregiver.
  final String? caregiverId;
  final String code;
  static const _prefix = 'tata-link:v1:';
  static final _legacyCode = RegExp(r'^TATA-[0-9]{4}$');

  static String? standaloneCode(String raw) {
    final code = AccessCodeText.tryParse(raw);
    return code != null && !_legacyCode.hasMatch(code) ? code : null;
  }

  /// Shares only the code where supported, or the legacy invitation otherwise.
  String toShareText() {
    if (standaloneCode(code) case final shortCode?) return shortCode;
    if (caregiverId == null) throw const FormatException('Missing caregiver');
    return _prefix +
        base64Url.encode(
          utf8.encode(jsonEncode({'caregiverId': caregiverId, 'code': code})),
        );
  }

  /// Parses bounded text typed or pasted by the user without accepting URLs.
  factory CareLinkInvitation.fromText(String value) {
    if (standaloneCode(value) case final code?) {
      return CareLinkInvitation(code: code);
    }
    final text = value.trim();
    if (text.length > 2048 || !text.startsWith(_prefix)) {
      throw const FormatException('Invalid care invitation');
    }
    final encoded = base64Url.normalize(text.substring(_prefix.length));
    final body = jsonDecode(utf8.decode(base64Url.decode(encoded)));
    if (body is! Map<String, dynamic> ||
        body['caregiverId'] is! String ||
        body['code'] is! String) {
      throw const FormatException('Invalid care invitation');
    }
    return CareLinkInvitation(
      caregiverId: body['caregiverId'] as String,
      code: body['code'] as String,
    );
  }

  @override
  String toString() => 'CareLinkInvitation[REDACTED]';
}
