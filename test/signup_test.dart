// "Open an account": the on-device checks mirror the session server's parseSignup (same rules, same messages).

import 'package:consenzy_example/session/signup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('full name: required, whitespace collapsed, at most 200 characters', () {
    expect(validateFullName(''), 'Enter your full name.');
    expect(validateFullName('   '), 'Enter your full name.');
    expect(validateFullName('Ravi Kumar'), isNull);
    expect(normaliseFullName('  Ravi   Kumar '), 'Ravi Kumar');
    expect(validateFullName('a' * 201), 'Your name must be 200 characters or fewer.');
    expect(validateFullName('a' * 200), isNull);
  });

  test('mobile: 10 digits starting 6-9; spaces, dashes, +91 or 0 allowed; the app sends the 10 digits', () {
    for (final bad in ['', '12345', '5876543210', '98765432101', '98765abcde', '+1 9876543210']) {
      expect(validateMobile(bad), 'Enter a 10-digit Indian mobile number.', reason: bad);
    }
    expect(mobileDigits('9876543210'), '9876543210');
    expect(mobileDigits('98765 43210'), '9876543210');
    expect(mobileDigits('+91 98765-43210'), '9876543210');
    expect(mobileDigits('09876543210'), '9876543210');
    expect(validateMobile('6000000000'), isNull);
  });

  test('email: optional, but must look like an address when given', () {
    expect(validateOptionalEmail(''), isNull);
    expect(validateOptionalEmail('  '), isNull);
    expect(validateOptionalEmail('ravi@example.com'), isNull);
    for (final bad in ['ravi', 'ravi@', 'ravi@example', 'ra vi@example.com']) {
      expect(validateOptionalEmail(bad), 'Enter a valid email address, or leave it empty.', reason: bad);
    }
  });
}
