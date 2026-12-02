# Phase-one validation, TerraFlare v15

Verified 2026-12-01 using Flutter 3.35.7, Dart 3.9.2, Node.js and real headless Chrome.

## Results

- `flutter analyze`: No issues found.
- `flutter test`: 12 tests passed.
- `flutter build web --release`: successful. The matching output is in `web_app/`.
- `node backend/test.js`: all API regression tests passed.
- `node backend/production_otp_test.js`: production hides devCode even with DEV_OTP=1; development returns it.

The web build emits the normal optional Wasm dry-run notice. Wasm itself was not built or tested.

## Active test coverage

1. Login saves a JSON session; restart restoration and logout clearing.
2. GET/POST/PUT/DELETE methods and body handling.
3. Invalid JSON and HTTP error responses map to Arabic API errors.
4. Connection, raw SocketException and timeout handling.
5. A hanging request actually hits the 15-second deadline.
6. Corrupt saved JSON is removed.
7. Expired session is cleared; offline validation keeps the saved session.
8. Previous report/detail/forecast navigation fixes, list-row routes, back-stack regression and metadata parsing of every Scene frame.
9. Responsive Auth at 320px, field direction, password visibility and system-back callback to the picker.
10. Successful login loads only the chosen role, and system-back pops role history. A no-button loading Scene does not auto-advance.
11. Saved-session validation shows a loading UI after runApp, rather than blocking startup on network.
12. Splash advances once, onboarding does not advance automatically.

## Real browser checks

Real mouse clicks and keyboard typing against a fresh Node backend:

- Wrong password shows the Arabic server error.
- Citizen login succeeds. Reload retains the session and validates `/api/me`.
- Network evidence: Shared JSON before login, Citizen JSON after successful login, no other role Scene requested in that path.
- Citizen registration, OTP send, OTP verification and immediate login succeed.
- Password reset via OTP succeeds, followed by login with the new password.
- All six demo roles log in and open their dashboards. This does not certify their downstream workflows.
- No uncaught browser page errors in those runs.

## Visual inspection

Inspected actual browser screenshots, not just widget properties:

- Onboarding at 390x844.
- Login and wrong-password state at 390x844.
- Filled identifier/password left alignment at 390x844.
- Registration with Arabic name RTL, email/phone/password LTR and left aligned.
- OTP with explicit development-only code label.
- Registration at 320x640, including scrolled bottom with submit button reachable.
- Desktop login at 1280x800 with centered, capped-width form.

Evidence images are in `audit/phase_one/`. Fields remain readable, no overlap was seen, and the short screen scrolls rather than shrinking the form. Responsive Shared/Auth intentionally uses native layout rather than pixel-identical Figma coordinates.

## Scope and caveats

No Android/iOS build, emulator or physical-device execution was performed. PopScope's system-back callback was exercised through Flutter's platform back-route test, not a physical Android gesture. Mobile keyboard layout was simulated in tests only where described; the browser screenshots are desktop Chrome viewports.

Old diagnostic tests have been retained as `.dart.txt` in `audit/legacy_tests/`. They assume Scene-based Auth; several write reports without asserting failures. They are not counted as current passing tests. Their useful phase-one navigation checks were added to the new asserted suite. The older audit is preserved as `audit/AUDIT_PRE_PHASE_ONE.md` and is historical, not a current quality claim.

Role dashboards and other non-Auth Scene flows remain legacy implementation. Forecast and map output are demo data, not AI or live safety data. Production OTP has no connected SMS gateway. This is a university/demo implementation, not production authentication or an emergency dispatch service. No six-role finished interactive video is part of this handoff. Phase two has not started.
