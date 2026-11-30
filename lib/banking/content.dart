// DEMO ONLY: the fake banking content (balances, activity, offers) for each kind of regulated entity. It lives in the
// app and never goes to Consenzy; every number here is fictional (DESIGN.md, section 3).

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../util/format.dart';

class QuickAction {
  const QuickAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// One row of recent activity. [amount] is null for rows that only record an event (no money moved).
class Activity {
  const Activity.credit(this.title, this.when, double this.amount) : credit = true;

  const Activity.debit(this.title, this.when, double this.amount) : credit = false;

  const Activity.event(this.title, this.when)
      : amount = null,
        credit = false;

  final String title;
  final String when;
  final double? amount;
  final bool credit;

  /// `+₹12,50,000.00`, `−₹486.00`, or null.
  String? get amountText => amount == null ? null : signedInr(amount!, credit: credit);
}

class Offer {
  const Offer(this.title, this.text, this.icon);

  final String title;
  final String text;
  final IconData icon;
}

class BankingContent {
  const BankingContent({
    required this.heroLabel,
    required this.heroAmount,
    required this.heroSub,
    required this.actions,
    required this.activity,
    required this.offers,
  });

  final String heroLabel;
  final String heroAmount;
  final String heroSub;
  final List<QuickAction> actions;
  final List<Activity> activity;
  final List<Offer> offers;
}

/// The content for [type]. [firstName] personalises the Payments UPI ID.
BankingContent bankingContentFor(ReType type, {required String firstName}) => switch (type) {
      ReType.bank => BankingContent(
          heroLabel: 'Savings account ••4821',
          heroAmount: formatInr(24580560.50),
          heroSub: 'Available balance',
          actions: const [
            QuickAction('Send money', Icons.north_east),
            QuickAction('Pay bills', Icons.receipt_long_outlined),
            QuickAction('Cards', Icons.credit_card),
            QuickAction('Statements', Icons.description_outlined),
          ],
          activity: const [
            Activity.credit('Salary credit', '25 Nov', 1250000),
            Activity.debit('Food order', 'Today', 486),
            Activity.debit('Electricity bill', '24 Nov', 2140),
            Activity.debit('UPI to Ravi', '23 Nov', 1200),
            Activity.credit('Interest credit', '21 Nov', 162312.40),
          ],
          offers: const [
            Offer('Pre-approved personal loan', 'Up to ₹50,00,000 at 10.5% p.a., money in your account in minutes',
                Icons.payments_outlined),
            Offer('Cashback credit card', '5% back on groceries and bills, no joining fee', Icons.credit_card),
            Offer('Fixed deposit at 7.4%', '444-day deposit, start with ₹1,00,000', Icons.savings_outlined),
          ],
        ),
      ReType.nbfc => BankingContent(
          heroLabel: 'Home loan ••7710',
          heroAmount: formatInr(11845800),
          heroSub: 'Outstanding · next EMI ₹1,12,450 on 5 Dec',
          actions: const [
            QuickAction('Pay EMI', Icons.calendar_month_outlined),
            QuickAction('Loan statement', Icons.description_outlined),
            QuickAction('Top-up loan', Icons.add_circle_outline),
            QuickAction('Foreclose', Icons.lock_open_outlined),
          ],
          activity: const [
            Activity.debit('EMI paid', '5 Nov', 112450),
            Activity.debit('EMI paid', '5 Oct', 112450),
            Activity.debit('Part prepayment', '18 Sep', 1000000),
            Activity.credit('Loan disbursed', '2 Jul', 15000000),
            Activity.debit('Processing fee', '2 Jul', 29500),
          ],
          offers: const [
            Offer('Top-up loan', 'Up to ₹25,00,000 more on your current loan, same EMI date', Icons.trending_up),
            Offer('Gold loan at 0.9% a month', 'Cash against gold in 30 minutes at a branch near you',
                Icons.diamond_outlined),
            Offer('Business loan', 'Up to ₹2,00,00,000 for your business', Icons.storefront_outlined),
          ],
        ),
      ReType.insurer => BankingContent(
          heroLabel: 'Term life cover',
          heroAmount: formatInr(50000000, paise: false),
          heroSub: 'Policy ••5521 · premium ₹62,400 due 12 Jan',
          actions: const [
            QuickAction('Pay premium', Icons.credit_card),
            QuickAction('File a claim', Icons.note_add_outlined),
            QuickAction('Policy documents', Icons.folder_outlined),
            QuickAction('Add nominee', Icons.person_add_alt_1_outlined),
          ],
          activity: const [
            Activity.debit('Premium paid', '12 Jan', 62400),
            Activity.credit('Claim settled', '3 Dec', 18240),
            Activity.event('Health check-up booked', '28 Nov'),
            Activity.event('Policy renewed', '12 Jan'),
            Activity.credit('Wellness reward', '20 Nov', 500),
          ],
          offers: const [
            Offer('Health top-up', '₹1 crore extra cover from ₹1,499 a month', Icons.health_and_safety_outlined),
            Offer('Critical illness rider', 'Lump sum on diagnosis of 34 illnesses', Icons.monitor_heart_outlined),
            Offer('Wellness rewards', 'Walk 8,000 steps a day, save up to 10% on renewal', Icons.directions_walk),
          ],
        ),
      ReType.amc => BankingContent(
          heroLabel: 'Portfolio value',
          heroAmount: formatInr(34825310.75),
          heroSub: '+₹42,18,420.10 (13.8%) all time',
          actions: const [
            QuickAction('Invest', Icons.add),
            QuickAction('Start SIP', Icons.repeat),
            QuickAction('Redeem', Icons.south_west),
            QuickAction('Statements', Icons.description_outlined),
          ],
          activity: const [
            Activity.debit('SIP · Flexi Cap Fund', '5 Nov', 50000),
            Activity.credit('Dividend · Balanced Advantage', '1 Nov', 124000),
            Activity.credit('Redemption · Liquid Fund', '20 Oct', 1000000),
            Activity.debit('SIP · Midcap Fund', '5 Oct', 25000),
            Activity.debit('Lump sum · Index Fund', '12 Sep', 2500000),
          ],
          offers: const [
            Offer('New fund offer: Midcap Opportunities', 'Open till 15 Dec, start with ₹500',
                Icons.rocket_launch_outlined),
            Offer('Tax saver (ELSS)', 'Save up to ₹46,800 in tax under section 80C', Icons.account_balance_outlined),
            Offer('Step-up SIP', 'Raise your SIP 10% a year automatically', Icons.stacked_line_chart),
          ],
        ),
      ReType.payments => BankingContent(
          heroLabel: 'Linked bank balance', // crores sit in the linked bank: RBI caps prepaid wallets at ₹2 lakh
          heroAmount: formatInr(13248900),
          heroSub: 'UPI ID: ${firstName.toLowerCase()}@onfipay',
          actions: const [
            QuickAction('Scan & pay', Icons.qr_code_scanner),
            QuickAction('Pay contacts', Icons.people_outline),
            QuickAction('Recharge', Icons.smartphone),
            QuickAction('Bills', Icons.receipt_long_outlined),
          ],
          activity: const [
            Activity.debit('Paid to Tea stall', 'Today', 30),
            Activity.credit('Received from Ravi', 'Today', 500),
            Activity.debit('Mobile recharge', '26 Nov', 299),
            Activity.credit('Cashback', '26 Nov', 25),
            Activity.debit('Electricity bill', '24 Nov', 1840),
          ],
          offers: const [
            Offer('10% cashback on bills', 'Up to ₹100 on your next electricity or gas bill', Icons.bolt),
            Offer('Refer and earn', '₹100 for you and a friend on their first payment', Icons.card_giftcard),
            Offer('Wallet top-up bonus', 'Add ₹2,000, get ₹50 back', Icons.account_balance_wallet_outlined),
          ],
        ),
    };
