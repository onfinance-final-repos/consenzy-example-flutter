# Vendored Consenzy Flutter SDK

Vendored copy of the Consenzy Flutter SDK (Apache-2.0, Copyright 2026 OnFinance) from version 0.1.0 (including the
`DataRequestRecord.channel` / `channelReference` change listed under "Unreleased" in [CHANGELOG.md](CHANGELOG.md)).
Temporary until the SDK is published to pub.dev (`onfinance_consenzy`); switch to the registry dependency then.

The files here (`lib/`, `pubspec.yaml`, `analysis_options.yaml`, `CHANGELOG.md`, `LICENSE`, `NOTICE`) are unmodified.
They are licensed under the Apache License, Version 2.0 (see [LICENSE](LICENSE) and [NOTICE](NOTICE)), not under this
repository's MIT licence.

The example app uses it as a path dependency:

```yaml
dependencies:
  onfinance_consenzy:
    path: vendor/consenzy-flutter
```

Once the package is on pub.dev, replace that with `onfinance_consenzy: ^0.1.0` and delete this directory.
