import 'package:flutter/material.dart';
import 'package:onfinance_consenzy/onfinance_consenzy.dart';

import '../session/backend.dart';

/// One line for any error the example can hit.
String describeError(Object e) => switch (e) {
      ConsentApiException() => 'Consenzy API ${e.status}: ${e.message}',
      ConsentNetworkException() => 'Network error: ${e.cause}',
      InvalidSessionTokenException() => e.message,
      BackendException() => 'Backend ${e.status}: ${e.message}',
      ArgumentError() => 'Not sent (checked on the device): ${e.message}',
      _ => '$e',
    };

class MessageCard extends StatelessWidget {
  const MessageCard({super.key, required this.text, this.error = false, this.icon});

  final String text;
  final bool error;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: error ? scheme.errorContainer : scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Icon(icon ?? (error ? Icons.error_outline : Icons.info_outline),
              color: error ? scheme.onErrorContainer : scheme.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(color: error ? scheme.onErrorContainer : scheme.onSecondaryContainer)),
          ),
        ]),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

/// A short label/value row, e.g. "consent_id  9c8d…".
class KeyValue extends StatelessWidget {
  const KeyValue(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(label, style: Theme.of(context).textTheme.labelMedium)),
          Expanded(child: SelectableText(value, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
        ]),
      );
}

String formatDate(DateTime d) => d.toLocal().toString().substring(0, 16);
