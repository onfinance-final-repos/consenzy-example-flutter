## Unreleased

- `DataRequestRecord.channel` and `channelReference`: where a rights request came in (`app`,
  `web`, `whatsapp`, `email`, `branch`, ...). Nullable, so older servers still decode.
  `RightsRequestForm` shows the channel in the past-requests list.

## 0.1.0

- First public release.
- `ConsentSession`: principal-session client for the Consenzy `/v1/me/*` API with token
  caching, one token refresh on 401, retries with exponential backoff (honouring
  `Retry-After`) and `Idempotency-Key` handling.
- Immutable models (`Me`, `Notice`, `NoticePurpose`, `Consent`, `DataRequestRecord`,
  `BreachNotice`) and a sealed `DataRequest` hierarchy for DPDP rights requests.
- Material 3 widgets: `ConsentSheet`, `ConsentManagerView`, `RightsRequestForm`,
  `BreachNoticesView` and `BreachNoticesBadge`, driven by `ConsentController`, with
  English and Hindi labels.
