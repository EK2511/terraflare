## Live demo

Try the app here: https://terraflare-production.up.railway.app

This is a demo. The data can reset at any time (when the server restarts or redeploys), and the first load can take a moment.

Citizen demo login:
- Phone: `01012344821`
- Password: `Citizen#1234`

# TerraFlare v16, phases one to three

Arabic RTL Flutter project with a dependency-free Node.js demo backend. All six roles (Citizen, Officer, Firefighter, EMS, Agency, Admin) are native responsive Flutter screens, including Agency and Admin; the old Scene renderer is removed. Live data comes from the local NASA FIRMS archive for Egypt and a trained risk model; forecasts are shown as a relative ranking, not as official probabilities. The audit report FINAL-AUDIT.md (coverage, known limits, what was checked) is not inside this ZIP. It sits in the same Google Drive folder as the ZIP. This is not a production-ready emergency service.

## Run the included web build

Requires Node.js 18 or newer. From this folder:

```sh
node backend/server.js
```

Open http://localhost:8080. The server serves `web_app/` and `/api`. A local JSON database is created at `backend/db.json`. Do not use demo accounts or this database for real personal data.

## Flutter development

Verified with Flutter 3.35.7 / Dart 3.9.2.

```sh
flutter pub get
node backend/server.js
```

In another terminal:

```sh
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080
```

For Android emulator, the default is http://10.0.2.2:8080. For iOS simulator and desktop, the default is http://localhost:8080. For a physical phone, use your computer's reachable LAN address or an HTTPS backend, never the phone's localhost:

```sh
flutter run --dart-define=API_BASE_URL=https://your-backend.example
```

Web defaults to the same origin as the page. When using Flutter's development server on a different port, supply API_BASE_URL as shown above. API_URL is no longer used. The value is fixed at build time, so rebuild after changing it.

Native Android/iOS builds and device back gestures were not executed. Platform network-security rules still apply. HTTPS is recommended. The included web build is the tested target.

Rebuild the bundled web app:

```sh
flutter build web --release
```

Then replace `web_app/` with `build/web/`. Do not serve an older bundle after changing Dart source.

## Tests

```sh
flutter analyze
flutter test
node backend/test.js
node backend/production_otp_test.js
node backend/phase_two_test.js
TF_TEST_SKIP_2FA=1 node backend/phase_three_test.js
```

`flutter test` runs 79 widget tests, including the responsive checks at 360x800, 390x844 and 800x1280. The backend scripts are API tests that start their own server on a temporary database. Previous Scene diagnostic scripts are archived under `audit/legacy_tests` in the full project and are not counted as passing tests. This is not an all-role end-to-end certification.

## Demo accounts

Sign in with the phone number shown below and the password.

| Role | Phone | Password |
| --- | --- | --- |
| Citizen | 01012344821 | Citizen#1234 |
| Officer | 01012340002 | Officer#1234 |
| Firefighter | 01012340004 | Fire#1234 |
| EMS | 01012340005 | Ems#1234 |
| Agency | 01012340003 | Agency#1234 |
| Admin | 01012340001 | Admin#1234 |

New citizen registration requires the OTP step. New team accounts require admin approval. By default (not in production, `DEV_OTP` not set to 0) one-time codes are shown on screen instead of being sent, and the Admin login asks for a two-factor code that is shown the same way. With `NODE_ENV=production` or `DEV_OTP=0` the codes are never returned, and real delivery needs mail credentials or a two-factor webhook; without them OTP delivery is reported as unavailable. Five wrong passwords lock an account for 15 minutes. Secrets (FIRMS key, mail password, Firebase service account) are set as environment variables, see `backend/ENV.md`, and are not in this ZIP.

## Phase-one changes

- Startup loads only Shared. Each role Scene loads after a successful login for that role, or restoration of its saved session.
- One light theme with Cairo, warm white surfaces, dark text and orange primary color.
- API_BASE_URL configuration, JSON session storage with shared_preferences, restore and server session validation. Offline validation keeps the local session; an explicit 401/403 clears it.
- All request methods share a 15-second deadline across headers and body. Arabic connection, timeout, malformed-response and API errors.
- Splash is the only automatic timed transition. Android system-back callbacks pop the actual flow history; Auth has its own nested history via PopScope.
- Responsive onboarding, welcome, role selection, login, registration, OTP and password reset, using SafeArea, scrolling, Form and TextFormField. Arabic/name fields RTL; identifier/email/phone/password fields explicitly LTR and left aligned. OTP remains RTL per the requested limited LTR rule.
- Kept earlier citizen report navigation, detail row routing and text-run merging fixes.
- Removed the redundant web image_path under flutter_launcher_icons, retaining the shared icon path.

## Phase-two coverage

Citizen: API-backed home and personal/shared incident lists; report with manual coordinates, up to three PNG/JPEG/WebP images (2 MB each), local text draft save/restore, report details/history, requested extra information, alerts, notifications, saved areas, profile/password/preferences/help, statistics calculated from available incidents.

Officer: incident list/detail, confirm/reject/request information, severity/confidence, active team selection and dispatch, response status/history, published alerts, notifications, resource-request decisions, profile/password/preferences/help.

Firefighter and EMS: assigned/unassigned team tasks, accept/decline, en route, arrival, control and final closure, field updates, additional-resource requests, final report and task history. EMS also saves injured count, medical needs and chosen hospital text. Team/account/profile/preferences are real API screens.

All four roles use native scrolling widgets, not Positioned Scene overlays. Loading/error/retry/empty/content are dynamic states of the same data page. Data pages support pull-to-refresh, a refresh button and server-sent event invalidation while connected. If the stream drops, pull-to-refresh is the fallback. There is no high-frequency polling.

## Phase-three coverage

Agency: summary, forecasts and early warnings from the risk model ranking, assigned incidents, resources and support requests, coordination with other departments, response reports and organization profile. Admin: accounts, registration requests and role changes, system health, data pipeline status, settings and thresholds, satellite integration, audit log and security audit, reports (CSV), local backups and maintenance, and the self-service password reset. Citizen also has real account deletion (password required), notification and alert settings, saved areas, an area analysis built from the FIRMS archive, and safety guidance. Every screen was compared against the Figma frames; the frames win over the design-token table.

## Remaining limits

- Frame states that only simulate a result (such as the "simulate the result" chips and skip buttons) are not built. Unavailable data shows "غير متاح" instead of invented numbers.
- Forecasts show a relative ranking among regions, never raw percentages. The FIRMS feed covers Egypt only.
- Not connected: real SMS, emergency calls, GPS routing and evacuation directions, social sign-in (Google, Apple), and external sharing. Push delivery works only when a Firebase service account is configured. Email OTP works only when mail credentials are configured.
- Saved areas do not create geofenced alerts. Resource approval records the officer's decision; it does not contact responders or order anything. Hospital choice is saved text, not live availability.
- Attachments are images only, not video. Drafts save one report's text per account and device.
- Some screens differ from the frames by design: for example the agency forecast uses a real map and ranking, and the alert-settings page has a real radius map.
- Native Android and iOS builds, device back gestures and physical keyboards were not fully tested. The included web build and the widget tests are the tested target.
- Shared preferences is not encrypted credential storage. The JSON backend and password hashing are demo infrastructure, not production authentication hardening. Do not deploy publicly without a security review or use it for real emergencies.
