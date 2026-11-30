// Small pure helpers for display text: money, dates, names, greetings. No packages, so they are easy to test.

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// INR with Indian digit grouping: `formatInr(24580560.5)` → `₹2,45,80,560.50`; `formatInr(5e7, paise: false)` →
/// `₹5,00,00,000`.
String formatInr(num amount, {bool paise = true}) {
  final fixed = amount.abs().toStringAsFixed(paise ? 2 : 0).split('.');
  final whole = fixed.first;
  var grouped = whole;
  if (whole.length > 3) {
    var rest = whole.substring(0, whole.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    grouped = '${groups.join(',')},${whole.substring(whole.length - 3)}';
  }
  return '₹$grouped${paise ? '.${fixed.last}' : ''}';
}

/// `+₹12,50,000.00` for a credit, `−₹486.00` (U+2212 minus) for a debit.
String signedInr(num amount, {required bool credit}) => '${credit ? '+' : '−'}${formatInr(amount)}';

/// `27 Nov 2026` (local time).
String formatDay(DateTime d) {
  final l = d.toLocal();
  return '${l.day} ${_months[l.month - 1]} ${l.year}';
}

/// `27 Nov 2026, 16:05` (local time).
String formatDayTime(DateTime d) {
  final l = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${formatDay(l)}, ${two(l.hour)}:${two(l.minute)}';
}

/// The first word of a demo customer label, without trailing punctuation: "Kabir, 12 (minor…)" → "Kabir".
String firstNameOf(String label) {
  final words = label.trim().split(RegExp(r'\s+'));
  final first = words.isEmpty ? '' : words.first;
  final cleaned = first.replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+$', unicode: true), '');
  return cleaned.isEmpty ? first : cleaned;
}

/// The label up to the first "(": "Asha (adult customer)" → "Asha".
String displayNameOf(String label) {
  final i = label.indexOf('(');
  final name = (i < 0 ? label : label.substring(0, i)).trim();
  return name.isEmpty ? label.trim() : name;
}

String _firstLetter(String word) => word.isEmpty ? '' : String.fromCharCode(word.runes.first).toUpperCase();

/// Avatar initials: the first letter of the first word of the label.
String avatarInitials(String label) {
  final letter = _firstLetter(firstNameOf(label));
  return letter.isEmpty ? '?' : letter;
}

/// Logo initials: drop a leading "OnFi ", then the first letter of the first two remaining words.
/// "Demo Bank" → "DB", "OnFi Demo Life Insurance" → "DL".
String logoInitials(String orgName) {
  var name = orgName.trim();
  if (name.toLowerCase().startsWith('onfi ')) name = name.substring(5).trim();
  final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2);
  final initials = words.map(_firstLetter).join();
  return initials.isEmpty ? 'DB' : initials;
}

/// `Good morning` before 12:00, `Good afternoon` from 12:00 to 17:00, `Good evening` after.
String greetingFor(DateTime now) => now.hour < 12
    ? 'Good morning'
    : now.hour < 17
        ? 'Good afternoon'
        : 'Good evening';

/// Notice language codes shown to people.
String languageName(String code) => const {'en': 'English', 'hi': 'हिन्दी'}[code] ?? code;

/// `device_id` → `Device id`.
String humanise(String code) {
  final s = code.replaceAll('_', ' ').trim();
  return s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
}

/// A free-text field name as the API's lower_snake_case key: "Address line 1" → `address_line_1`.
String toFieldKey(String input) {
  var key = input.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  if (key.isEmpty) return '';
  if (!RegExp('^[a-z]').hasMatch(key)) key = 'field_$key';
  return key.length > 64 ? key.substring(0, 64) : key;
}

/// A phone number as E.164 for the SDK: a 10-digit Indian mobile gets +91; spaces and dashes are dropped.
String toE164(String input) {
  final digits = input.replaceAll(RegExp(r'[\s\-()]'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('+')) return digits;
  if (RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) return '+91$digits';
  if (RegExp(r'^0[6-9]\d{9}$').hasMatch(digits)) return '+91${digits.substring(1)}';
  return '+$digits';
}
