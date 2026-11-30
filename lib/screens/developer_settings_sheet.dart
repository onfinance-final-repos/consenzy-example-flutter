// Developer settings on the sign-in screen: where sessions come from. Changing the mode or the URL reloads the
// customers and the branding.

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme/brand.dart';

Future<void> showDeveloperSettings(BuildContext context, {required Future<void> Function() onChanged}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DeveloperSettings(app: AppScope.read(context), onChanged: onChanged),
    );

class _DeveloperSettings extends StatefulWidget {
  const _DeveloperSettings({required this.app, required this.onChanged});

  final AppState app;
  final Future<void> Function() onChanged;

  @override
  State<_DeveloperSettings> createState() => _DeveloperSettingsState();
}

class _DeveloperSettingsState extends State<_DeveloperSettings> {
  late final _url = TextEditingController(text: widget.app.serverUrl);

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _setMode(ExampleMode mode) {
    setState(() => widget.app.mode = mode);
    unawaited(widget.onChanged());
  }

  void _connect() {
    widget.app.serverUrl = _url.text.trim();
    unawaited(widget.onChanged());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.app.mode;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: const Text('Developer settings', style: AppText.headline)),
        const SizedBox(height: 4),
        Text(
          'Where sessions come from. Changing this reloads the customers and branding.',
          style: AppText.caption.copyWith(color: Palette.secondary),
        ),
        const SizedBox(height: 16),
        SegmentedButton<ExampleMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: ExampleMode.inAppDemo,
              label: Text('In-app demo', key: Key('mode-in-app-demo')),
            ),
            ButtonSegment(
              value: ExampleMode.sessionServer,
              label: Text('Session server', key: Key('mode-session-server')),
            ),
          ],
          selected: {mode},
          onSelectionChanged: (s) => _setMode(s.first),
        ),
        const SizedBox(height: 12),
        if (mode == ExampleMode.inAppDemo)
          Text(
            'Everything runs on the device: the real SDK talks to a fake HTTP transport (lib/demo/).',
            style: AppText.body.copyWith(color: Palette.secondary),
          )
        else ...[
          Text(
            'The example session server mints cps_ sessions and answers consent checks.',
            style: AppText.body.copyWith(color: Palette.secondary),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('server-url'),
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Session server URL'),
            onSubmitted: (_) => _connect(),
          ),
          const SizedBox(height: 12),
          FilledButton(key: const Key('connect'), onPressed: _connect, child: const Text('Connect')),
        ],
      ]),
    );
  }
}
