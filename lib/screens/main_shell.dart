// The signed-in app: four tabs (Home, Offers, Privacy, Profile) in a Material 3 NavigationBar. A tab is built
// fresh each time it is opened, so Offers checks consent "on open" and every tab shows the latest consents.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../session/account.dart';
import 'home_tab.dart';
import 'offers_tab.dart';
import 'privacy_tab.dart';
import 'profile_tab.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.account, this.initialTab = 0});

  final Account account;
  final int initialTab;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _index = widget.initialTab;
  bool _scrollToRequests = false;

  void _select(int index, {bool scrollToRequests = false}) => setState(() {
        _index = index;
        _scrollToRequests = scrollToRequests;
      });

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final tab = switch (_index) {
      0 => HomeTab(account: account),
      1 => OffersTab(account: account),
      2 => PrivacyTab(account: account, scrollToRequests: _scrollToRequests),
      _ => ProfileTab(
          account: account,
          onOpenPrivacy: () => _select(2),
          onOpenHelp: () => _select(2, scrollToRequests: true),
        ),
    };
    return Scaffold(
      body: SafeArea(bottom: false, child: KeyedSubtree(key: ValueKey(_index), child: tab)),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).dividerColor))),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: const [
            NavigationDestination(
              key: Key('tab-home'),
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              key: Key('tab-offers'),
              icon: Icon(Icons.local_offer_outlined),
              selectedIcon: Icon(Icons.local_offer),
              label: 'Offers',
            ),
            NavigationDestination(
              key: Key('tab-privacy'),
              icon: Icon(Icons.shield_outlined),
              selectedIcon: Icon(Icons.shield),
              label: 'Privacy',
            ),
            NavigationDestination(
              key: Key('tab-profile'),
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
