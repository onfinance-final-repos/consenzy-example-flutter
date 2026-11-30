// Profile: who is signed in, links to the Privacy centre and the session details, and Log out
// (ConsentSession.logout → POST /v1/me/logout revokes the session) back to sign-in.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../session/account.dart';
import '../session/session_server_backend.dart';
import '../theme/brand.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'sign_in_screen.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key, required this.account, required this.onOpenPrivacy, required this.onOpenHelp});

  final Account account;
  final VoidCallback onOpenPrivacy;
  final VoidCallback onOpenHelp;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  bool _loggingOut = false;

  Future<void> _logOut() async {
    final navigator = Navigator.of(context);
    setState(() => _loggingOut = true);
    try {
      await widget.account.session.logout();
    } catch (_) {
      // Already expired or unreachable: the token is dropped either way.
    }
    await navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final org = AppScope.of(context).organization;
    final brand = BrandColors.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        const ScreenTitle('Profile'),
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Avatar(account.initials, size: 72),
            const SizedBox(height: 12),
            Text(account.displayName, style: AppText.title, textAlign: TextAlign.center, key: const Key('profile-name')),
            const SizedBox(height: 2),
            Text(account.externalRef, style: AppText.caption.copyWith(color: Palette.secondary)),
            if (account.isGuardian) ...[
              const SizedBox(height: 10),
              Pill('Guardian', key: const Key('guardian-pill'), foreground: brand.primaryDark, background: brand.tint),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            _ProfileRow(
              key: const Key('profile-privacy'),
              icon: Icons.shield_outlined,
              label: 'Privacy centre',
              onTap: widget.onOpenPrivacy,
            ),
            const RowDivider(indent: 64),
            _ProfileRow(
              key: const Key('profile-help'),
              icon: Icons.help_outline,
              label: 'Help and support',
              onTap: widget.onOpenHelp,
            ),
            const RowDivider(indent: 64),
            _ProfileRow(
              key: const Key('profile-session'),
              icon: Icons.info_outline,
              label: 'Session details',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => SessionDetailsScreen(account: account),
              )),
            ),
            const RowDivider(indent: 64),
            _ProfileRow(
              key: const Key('log-out'),
              icon: Icons.logout,
              label: 'Log out',
              danger: true,
              busy: _loggingOut,
              onTap: _loggingOut ? null : _logOut,
            ),
          ]),
        ),
        const SizedBox(height: 24),
        Text(
          '${org.name} · demo app · consents are recorded in Consenzy',
          style: AppText.caption.copyWith(color: Palette.secondary),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final color = danger ? Palette.danger : null;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            TintIcon(
              icon,
              size: 36,
              iconSize: 18,
              background: danger ? Palette.dangerBg : null,
              color: danger ? Palette.danger : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: AppText.body.copyWith(fontWeight: FontWeight.w500, color: color)),
            ),
            if (busy)
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            else if (!danger)
              const Icon(Icons.chevron_right, color: Palette.secondary),
          ]),
        ),
      ),
    );
  }
}

/// What the old home screen showed: mode, session server URL, acting_as, capabilities and session expiry.
class SessionDetailsScreen extends StatelessWidget {
  const SessionDetailsScreen({super.key, required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final appSession = account.session;
    final g = appSession.grant;
    final backend = appSession.backend;
    final mode = switch (g.mode) {
      'in-app-demo' => 'In-app demo',
      'demo' => 'Session server (demo)',
      'live' => 'Session server (live)',
      final other => other,
    };
    final rows = <(String, String)>[
      ('Mode', mode),
      (
        'Session server URL',
        backend is SessionServerBackend ? backend.serverUrl.toString() : 'Not used: everything runs on the device',
      ),
      ('Consenzy base URL', g.baseUrl),
      ('Customer', account.externalRef),
      ('Acting as', g.actingAs),
      ('Capabilities', g.capabilities.join(', ')),
      ('Session expires', formatDayTime(g.expiresAt)),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Session details')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final (i, (label, value)) in rows.indexed) ...[
                if (i > 0) const RowDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: AppText.caption.copyWith(color: Palette.secondary)),
                    const SizedBox(height: 2),
                    SizedBox(
                      width: double.infinity,
                      child: SelectableText(value, key: Key('session-$label'), style: AppText.body),
                    ),
                  ]),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          Text(
            'The app only ever holds a short-lived principal session token (cps_…), never an organisation key.',
            style: AppText.caption.copyWith(color: Palette.secondary),
          ),
        ],
      ),
    );
  }
}
