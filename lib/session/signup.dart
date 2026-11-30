// "Open an account": the on-device checks for POST /signup. Same rules and same messages as the session server's
// parseSignup, so the customer sees one wording whether the device or the server catches a problem.

const signupNameMessage = 'Enter your full name.';
const signupNameTooLongMessage = 'Your name must be 200 characters or fewer.';
const signupPhoneMessage = 'Enter a 10-digit Indian mobile number.';
const signupEmailMessage = 'Enter a valid email address, or leave it empty.';

final _indianMobile = RegExp(r'^(?:\+91|0)?([6-9]\d{9})$');
final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// The name as the server stores it: trimmed, inner whitespace collapsed.
String normaliseFullName(String input) => input.trim().replaceAll(RegExp(r'\s+'), ' ');

String? validateFullName(String input) {
  final name = normaliseFullName(input);
  if (name.isEmpty) return signupNameMessage;
  if (name.length > 200) return signupNameTooLongMessage;
  return null;
}

/// The 10 digits of an Indian mobile number (first digit 6-9), or null. Spaces, dashes, a leading +91 or 0 are allowed,
/// as on the server. The app sends these digits; the server adds +91.
String? mobileDigits(String input) => _indianMobile.firstMatch(input.replaceAll(RegExp(r'[\s-]'), ''))?.group(1);

String? validateMobile(String input) => mobileDigits(input) == null ? signupPhoneMessage : null;

/// Email is optional; when given it must look like an address.
String? validateOptionalEmail(String input) {
  final email = input.trim();
  return email.isEmpty || _email.hasMatch(email) ? null : signupEmailMessage;
}
