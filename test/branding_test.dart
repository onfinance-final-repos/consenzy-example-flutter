// Branding and the fake banking content (DESIGN.md sections 1 and 3): re_type parsing, colours and taglines, logo
// initials, INR formatting, names and greetings.

import 'package:consenzy_example/banking/content.dart';
import 'package:consenzy_example/theme/brand.dart';
import 'package:consenzy_example/util/format.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('re_type parsing: the five kinds, case-insensitive; null or unknown → Bank', () {
    expect(ReType.parse('Bank'), ReType.bank);
    expect(ReType.parse('NBFC'), ReType.nbfc);
    expect(ReType.parse('insurer'), ReType.insurer);
    expect(ReType.parse('AMC'), ReType.amc);
    expect(ReType.parse('Payments'), ReType.payments);
    expect(ReType.parse(null), ReType.bank);
    expect(ReType.parse('Broker'), ReType.bank);
  });

  test('brand colours and taglines per re_type', () {
    final b = {for (final t in ReType.values) t: Brand.of(t)};
    expect(
      [for (final t in ReType.values) (b[t]!.primary, b[t]!.primaryDark, b[t]!.tint)],
      [
        (const Color(0xFF1D4ED8), const Color(0xFF1E3A8A), const Color(0xFFEFF4FF)),
        (const Color(0xFF0F766E), const Color(0xFF134E4A), const Color(0xFFE8FAF6)),
        (const Color(0xFF15803D), const Color(0xFF14532D), const Color(0xFFECFBF1)),
        (const Color(0xFF6D28D9), const Color(0xFF4C1D95), const Color(0xFFF4EFFF)),
        (const Color(0xFFC2410C), const Color(0xFF7C2D12), const Color(0xFFFFF3EC)),
      ],
    );
    expect([for (final t in ReType.values) b[t]!.tagline], [
      'Banking that respects your data',
      'Loans in minutes, on your terms',
      'Cover for every stage of life',
      'Invest with clarity',
      'Pay anyone, instantly',
    ]);
  });

  test('logo initials drop a leading "OnFi " and take the first two words', () {
    expect(logoInitials('Demo Bank'), 'DB');
    expect(logoInitials('OnFi Demo Life Insurance'), 'DL');
    expect(logoInitials('OnFi Demo Bank'), 'DB');
    expect(logoInitials('Acme'), 'A');
  });

  test('INR with Indian grouping and signed amounts', () {
    expect(formatInr(124560.50), '₹1,24,560.50');
    expect(formatInr(10000000, paise: false), '₹1,00,00,000');
    expect(formatInr(312.4), '₹312.40');
    expect(formatInr(3240), '₹3,240.00');
    expect(formatInr(1000), '₹1,000.00');
    expect(formatInr(999), '₹999.00');
    expect(signedInr(85000, credit: true), '+₹85,000.00');
    expect(signedInr(486, credit: false), '−₹486.00');
  });

  test('names, initials, greetings and dates', () {
    expect(firstNameOf('Asha (adult customer)'), 'Asha');
    expect(firstNameOf('Kabir, 12 (minor: consent by a verified guardian)'), 'Kabir');
    expect(firstNameOf('Asha (adult customer) · OnFi Demo Finance'), 'Asha');
    expect(displayNameOf('Asha (adult customer)'), 'Asha');
    expect(displayNameOf('Kabir, 12 (minor: consent by a verified guardian)'), 'Kabir, 12');
    expect(displayNameOf('CUST-DEMO-0001'), 'CUST-DEMO-0001');
    expect(avatarInitials('Asha (adult customer)'), 'A');
    expect(greetingFor(DateTime(2026, 11, 27, 9)), 'Good morning');
    expect(greetingFor(DateTime(2026, 11, 27, 12)), 'Good afternoon');
    expect(greetingFor(DateTime(2026, 11, 27, 16, 59)), 'Good afternoon');
    expect(greetingFor(DateTime(2026, 11, 27, 17)), 'Good evening');
    expect(formatDay(DateTime(2027, 2, 25)), '25 Feb 2027');
    expect(toFieldKey('Address line 1'), 'address_line_1');
    expect(toFieldKey('1st name'), 'field_1st_name');
    expect(toE164('98000 00007'), '+919800000007');
    expect(toE164('+44 20 7946 0000'), '+442079460000');
  });

  test('fake banking content: hero, 4 actions, 5 activity rows and 3 offers for every re_type', () {
    for (final t in ReType.values) {
      final c = bankingContentFor(t, firstName: 'Asha');
      expect(c.actions, hasLength(4), reason: '$t');
      expect(c.activity, hasLength(5), reason: '$t');
      expect(c.offers, hasLength(3), reason: '$t');
    }
    final hero = {
      for (final t in ReType.values)
        t: (bankingContentFor(t, firstName: 'Asha').heroLabel, bankingContentFor(t, firstName: 'Asha').heroAmount)
    };
    expect(hero[ReType.bank], ('Savings account ••4821', '₹2,45,80,560.50'));
    expect(hero[ReType.nbfc], ('Home loan ••7710', '₹1,18,45,800.00'));
    expect(hero[ReType.insurer], ('Term life cover', '₹5,00,00,000'));
    expect(hero[ReType.amc], ('Portfolio value', '₹3,48,25,310.75'));
    expect(hero[ReType.payments], ('Linked bank balance', '₹1,32,48,900.00'));
    expect(bankingContentFor(ReType.payments, firstName: 'Asha').heroSub, 'UPI ID: asha@onfipay');

    final insurer = bankingContentFor(ReType.insurer, firstName: 'Asha').activity;
    expect(insurer.map((a) => a.amountText), [
      '−₹62,400.00',
      '+₹18,240.00',
      null, // Health check-up booked: no amount
      null, // Policy renewed: no amount
      '+₹500.00',
    ]);
    expect(bankingContentFor(ReType.bank, firstName: 'Asha').activity.map((a) => a.amountText), [
      '+₹12,50,000.00',
      '−₹486.00',
      '−₹2,140.00',
      '−₹1,200.00',
      '+₹1,62,312.40',
    ]);
  });

  test('crore-scale figures exactly as in DESIGN.md section 3', () {
    String amounts(ReType t) =>
        bankingContentFor(t, firstName: 'Asha').activity.map((a) => a.amountText ?? '').join(' | ');
    String sub(ReType t) => bankingContentFor(t, firstName: 'Asha').heroSub;
    List<String> offers(ReType t) => [for (final o in bankingContentFor(t, firstName: 'Asha').offers) o.text];

    expect(amounts(ReType.nbfc), '−₹1,12,450.00 | −₹1,12,450.00 | −₹10,00,000.00 | +₹1,50,00,000.00 | −₹29,500.00');
    expect(amounts(ReType.amc), '−₹50,000.00 | +₹1,24,000.00 | +₹10,00,000.00 | −₹25,000.00 | −₹25,00,000.00');
    expect(amounts(ReType.payments), '−₹30.00 | +₹500.00 | −₹299.00 | +₹25.00 | −₹1,840.00');
    expect(sub(ReType.nbfc), 'Outstanding · next EMI ₹1,12,450 on 5 Dec');
    expect(sub(ReType.insurer), 'Policy ••5521 · premium ₹62,400 due 12 Jan');
    expect(sub(ReType.amc), '+₹42,18,420.10 (13.8%) all time');
    expect(offers(ReType.bank), [
      'Up to ₹50,00,000 at 10.5% p.a., money in your account in minutes',
      '5% back on groceries and bills, no joining fee',
      '444-day deposit, start with ₹1,00,000',
    ]);
    expect(offers(ReType.nbfc), [
      'Up to ₹25,00,000 more on your current loan, same EMI date',
      'Cash against gold in 30 minutes at a branch near you',
      'Up to ₹2,00,00,000 for your business',
    ]);
    expect(offers(ReType.insurer).first, '₹1 crore extra cover from ₹1,499 a month');
  });
}
