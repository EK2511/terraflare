# TerraFlare v16: phase-two validation

Verified 2026-12-01 with Flutter 3.35.7 / Dart 3.9.2, Node.js and Chrome 157.

## Result and implementation

Citizen, Officer, Firefighter and EMS authenticated runtime paths now render native Flutter widgets in `lib/roles.dart`. They do not use SceneView or Positioned Scene overlays. Shared/Auth stays native from phase one. Agency and Admin are unchanged legacy roles, reserved for phase three.

One DataPage handles API loading, error/retry, empty and populated states. Lists and long forms scroll, use SafeArea and keyboard inset resizing. Forms validate values, show review/confirmation, disable duplicate submission, show API failures and preserve input on failure. Layout uses capped-width cards, flexible rows and responsive navigation. Status and severity values have Arabic labels. Confirmation content scrolls at narrow sizes.

Live updates use authenticated server-sent events to invalidate API reads. No polling timer is used. A stream interruption falls back to the refresh button or pull-to-refresh. Reconnecting a stream automatically is not implemented. Notifications displayed here are in-app, not OS push delivery.

## Validation

- `flutter analyze`: No issues found.
- `flutter test`: 16 tests passed, including the 12 phase-one tests updated for native role entry, dynamic loading/error/retry/empty/content states, 320px form layout, local text draft round-trip and task-status actions.
- `flutter build web --release`: successful. Matching output is included in `web_app/`.
- `node backend/test.js`: API regression passed.
- `node backend/phase_two_test.js`: report, request-info, citizen extra information, verify, unit selection/assignment, cross-role task denial, accept/enroute/arrive/control/close, field updates, medical detail storage, resource decisions, alerts and saved-area lifecycle passed.
- `node backend/production_otp_test.js`: production hides devCode even with DEV_OTP=1.

## Real browser operations

Actual mouse clicks and keyboard typing against the real backend verified:

- Citizen report with a real image attachment persisted in the database.
- Officer verification and firefighter/EMS unit assignment.
- Citizen detail updated after officer/team changes via server events, without pressing refresh.
- Firefighter acceptance, en route, arrival, field update, resource request, control and final report/closure.
- EMS same lifecycle plus injured count, medical needs and hospital details, saved in backend.
- Officer resource approval and alert publication, persisted and visible after return.
- Draft text restoration. Chrome's accessibility input value stayed stale, but the painted field showed the saved value; submitting the restored report proved the backend received the original saved area rather than the changed text.

The team runs were split to stay within runtime limits. They are not a continuous finished video. Tests used scratch JSON databases, not user data.

## Visual evidence

Actual browser pixels inspected for Citizen home at 320x640, report form with reachable bottom action at 320x640, Citizen image/report detail at 390px, Officer assignment at 390px and dashboard at 1280px, Firefighter task and EMS saved medical details at 390px, resource decisions, published alerts and draft restoration. Evidence is under `audit/phase_two/`.

Two visual defects found during validation were fixed: a redundant Citizen floating button covered footer text at 320px, and alert publication was hidden by a snackbar in a capture. Report entry remains in the home card. Alert publication is now a full-width top action, verified visible at 320px after snackbar dismissal. The seeded alert is explicitly marked as sample data and no longer claims a computed nearby distance. Older evidence screenshots are historical where the final screen differs.

## Coverage and remaining limits

Citizen: report, image upload, one local text draft, personal/shared incidents, details/status history, extra information, alerts, notifications, incident-derived statistics, saved-area list, profile/password/preferences/help.

Officer: incident verification/rejection/info request, severity/confidence, active-unit selection/dispatch, response status/history, resource decisions, alerts/notifications/account.

Teams: tasks, acceptance/decline and lifecycle, field/resource updates, final report; EMS medical/hospital details; account/preferences.

Design frames that only express loading, error, empty or confirmation states are now states of these screens, not separate destinations. Demo-state chooser screens are intentionally absent. This is a native redesign of the feature flows, not a promise of pixel-identical replacement for every exported frame.

Not connected: real AI predictions, satellite ingestion, live maps/GPS, evacuation routing, social sign-in, SMS provider, OS push, external sharing, emergency calling or hospital availability. Statistics are calculated from visible incidents. Forecast is labeled unavailable rather than displaying fake probabilities. Saved areas are stored names, not geofences. Resource approval records a decision, not automatic procurement or dispatch. Hospital text is a saved destination label, not a booking. Attachments support PNG/JPEG/WebP images only, max three at 2 MB each, no video. Draft saves text only for one report per account/device.

Native Android/iOS compilation, physical-device gestures and production deployment were not tested. Keyboard-sized narrow layout was tested in Flutter; browser screenshots use Chrome viewports. Backend remains a JSON-file demo with basic authentication, not hardened emergency infrastructure. Do not use for real incidents. Phase three and the requested six-role interactive video have not started/resumed.
