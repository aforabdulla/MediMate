# MediMate

A Flutter app that helps a **guardian** manage a **patient's** medicines. They are linked through a shared care group, and Supabase keeps both phones in sync in real time.

## Features

| # | Feature | Where |
|---|---|---|
| 1.1–1.4 | Sign up / log in, roles, create a care group with a 6-character join code, join with the code | `lib/screens/onboarding/` |
| 2.1, 2.7 | Add / edit medicines (dose, timings, dates, stock and low-stock alert) | `lib/screens/guardian/medicine_form_screen.dart`, `medicines_screen.dart` |
| 2.2 | Live dashboard showing doses update as the patient ticks them | `lib/screens/guardian/guardian_home.dart` |
| 2.3, 2.4 | Send a reminder or an emergency alert to the patient | Guardian home → Quick Actions |
| 2.5 | Dose logs with date and medicine filters and patient notes | `lib/screens/guardian/dose_logs_screen.dart` |
| 2.6 | Analytics (7 / 30 days), chart, per-medicine adherence, PDF report | `lib/screens/shared/analytics_screen.dart` |
| 3.1, 3.2 | Patient schedule, tick a dose as taken (with a note), undo | `lib/screens/patient/schedule_screen.dart`, `dose_confirm_screen.dart` |
| 3.3 | Reminders at dose time and 10 minutes later, snooze, voice reminder | `lib/services/notification_service.dart` |
| 3.4 | SOS button that alerts the guardian, with a call button | `lib/screens/patient/patient_home.dart`, `lib/screens/shared/emergency_screen.dart` |
| 3.5 | History calendar and streaks | `lib/screens/patient/history_screen.dart` |
| 4.1 | Real-time sync (Supabase Realtime) | `lib/state/app_state.dart` |
| 4.2 | A dose not taken 30 minutes after its time is marked Missed and the guardian is alerted (pg_cron) | `supabase/migrations/` |
| 4.4 | Offline support: cached data and queued ticks that sync later | `lib/services/local_store.dart` |

## Setup

### 1. Supabase

**Hosted project:** create a project at supabase.com. In **Database → Extensions**, enable `pg_cron`. Then run
`supabase/migrations/20261213000000_medimate_schema.sql` in the SQL editor, or run:

```bash
supabase link --project-ref <your-ref>
supabase db push
```

To skip email confirmation while testing, turn off **Authentication → Providers → Email → Confirm email**.

**Local (Docker):** run `supabase start`. The migration runs automatically. The app's defaults point to the local stack from the Android emulator (`http://10.0.2.2:59621`). Change that port in `lib/config.dart` if your `supabase status` shows a different API URL.

### 2. Run the app

```bash
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
            --dart-define=SUPABASE_ANON_KEY=<anon or publishable key>
```

### 3. Try it

1. On phone A, sign up as a **Guardian** → Create Group → copy the join code.
2. On phone B (or an emulator), sign up as a **Patient** → Join Group → enter the code.
3. On the guardian phone, add a medicine with a time a few minutes from now.
4. The patient gets a reminder. Tick the dose and watch the guardian dashboard update.

## Tests

```bash
flutter analyze
flutter test
```

The tests cover the scheduling logic: dose status, missed detection, streaks and adherence.

## Project layout

```
lib/
  config.dart            Supabase URL/key, timing rules (missed after 30 min, etc.)
  theme.dart             Colours and Material theme
  models/                Profile, CareGroup, Medicine, DoseLog, DoseSlot, AppAlert
  logic/                 Pure schedule / adherence / streak functions
  services/              Supabase repository, offline store, notifications + TTS
  state/app_state.dart   App state: auth, sync, offline queue, alerts, reminders
  widgets/common.dart    Shared UI pieces
  screens/               onboarding/, guardian/, patient/, shared/
supabase/migrations/     Tables, row-level security, RPCs, triggers, cron job
```
