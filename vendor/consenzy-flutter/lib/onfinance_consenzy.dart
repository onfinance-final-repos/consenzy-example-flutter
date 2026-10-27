// Copyright 2026 OnFinance. SPDX-License-Identifier: Apache-2.0

/// Consenzy (Consent Data Master) Flutter SDK: principal-session client,
/// models and Material 3 consent widgets for the DPDP Act, 2023.
library;

export 'src/client.dart' show ConsentSession, SessionProvider, BackoffPolicy, defaultBackoff, uuidV4;
export 'src/controller.dart';
export 'src/data_request.dart';
export 'src/exceptions.dart';
export 'src/models.dart';
export 'src/widgets/breach_notices_view.dart';
export 'src/widgets/consent_manager_view.dart';
export 'src/widgets/consent_sheet.dart';
export 'src/widgets/rights_request_form.dart';
export 'src/widgets/strings.dart';
