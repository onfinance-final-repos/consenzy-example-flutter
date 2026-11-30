// The signed-in customer as the screens see them: the SDK session plus the demo customer they picked.

import '../util/format.dart';
import 'app_session.dart';
import 'backend.dart';

class Account {
  const Account({required this.session, required this.customer});

  final AppSession session;
  final DemoCustomer customer;

  /// "Asha", "Kabir".
  String get firstName => firstNameOf(customer.label);

  /// The label up to the first "(": "Asha", "Kabir, 12".
  String get displayName => displayNameOf(customer.label);

  String get initials => avatarInitials(customer.label);

  String get externalRef => customer.externalRef;

  /// A parent or guardian acting for a child (session minted with acting_as=guardian).
  bool get isGuardian => session.isGuardian;

  /// A child signed in as themself: consent must come from a parent or guardian (DPDP s.9).
  bool get isMinorChild => customer.actsThroughGuardian && !session.isGuardian;

  String get guardianRequiredMessage => 'A parent or guardian must give consent for $firstName (DPDP Act s.9).';
}
