# TOLII — Master Architecture, Engineering Rules & Maintainer Guide

> **Repository:** `tolii` (Base Branch: `dev`)  
> **Last Updated:** December 3, 2026  
> **Stack:** Flutter (Android / iOS), Node.js Express Backend (Render), Cloud Firestore, Firebase Auth, Firebase Storage, Razorpay (Test Mode)  

This is the **single maintained project & rules document** for the TOLII repository. All redundant `.md` docs and old root report `.txt` files have been consolidated here to keep the Git repository clean and strictly limited to working source code, configuration, tests, and this maintainer guide.

---

## 1. Engineering, Security & Repository Rules

### Code, Git & Deployment Rules
- **Daily Branch Rule (Mandatory):** Every new day, create a new dated branch from the latest `origin/dev` (e.g. `fix/<topic>-YYYY-MM-DD`) and push all work for that day to the dated branch.
- **`dev` & Render Auto-Deploy Rule:**
  - Normally the repository owner merges dated branches into `dev`. **However, when a change updates `server/index.js` or is required for a live Render deployment**, push/merge the verified changes into `dev` and fast-forward `origin/email-otp-auth` to `origin/dev` (`git push origin origin/dev:email-otp-auth`).
  - Live Render (`https://tolli-app.onrender.com`) tracks GitHub branch **`email-otp-auth`** (not `dev` directly). After syncing `email-otp-auth`, wait ~60s for Render's auto-build and verify live endpoints (`GET /api/bookings/availability`, `POST /api/auth/static-login`).
- **Keep Git clean:** Never commit `.env`, `server/serviceAccountKey.json`, `*.csv` (`rzp-key.csv`), `*.lnk`, build artifacts, or temporary `.txt`/duplicate `.md` reports. Maintain **this `README.md` only** at the repo root (`ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md` stays untouched for Xcode asset catalogs).
- **No regressions across features:** When fixing one feature, verify adjacent TOLII flows (My Bookings, Activities, Chat, Profile, Notifications, Navigation) remain intact. Always provide clear step-by-step manual test instructions after every fix.
- **Zero fake auth or simulated payments:** Never fall back to simulated OTP success or simulated Razorpay payment success. Razorpay must remain in **Test Mode** (`rzp_test_...`) until explicit production approval. For quick OTP-less testing with a real Firebase Auth + Firestore session, use static test account `tolli@gmail.com`.
- **UI & performance discipline:**
  - Brand tokens: Primary `#063E9E` (`AppColors.primary`), background `#F8FAFC`, borders `#E2E8F0` / `#EFF2F6`, typography `Inter` (`AppTypography`).
  - Use `HapticFeedback.lightImpact()` / `mediumImpact()` on interactive actions and sheets; avoid pixel overflows with `SafeArea` and `BouncingScrollPhysics()`.
  - Never double-mount tab screens inside `IndexedStack`.
  - Wrap repeating animations/carousels in `RepaintBoundary` and set `cacheWidth`/`cacheHeight` when decoding large PNG assets.
  - Always run `flutter analyze` (zero issues) and `flutter test` before committing Dart changes; run `npm test` in `server/` (in a Node.js environment) before deploying backend changes.

### Venue Booking & Payment Integrity Rules
- **Authoritative backend source of truth:** Never trust client-supplied prices, discounts, or timestamps. `server/index.js` calculates prices in integer paise, validates coupons against Firestore, creates Razorpay orders, verifies signatures via constant-time `crypto.timingSafeEqual`, deduplicates webhooks via `processed_webhooks`, and locks intervals atomically.
- **Unified slot states & real-time sync:**
  - Slot statuses: `AVAILABLE`, `SELECTED`, `TEMPORARILY_LOCKED` / `HELD`, `BOOKED`, `BLOCKED`, `HOLIDAY`, `EXPIRED`, `PAST`, `UNAVAILABLE`.
  - Confirmed (`BOOKED`) and held (`HELD`) slots must remain visibly marked unavailable across Firestore snapshot streams and API refreshes until genuinely cancelled, released, or expired.
  - Concurrency control uses per-`(court, date)` server mutex (`withCourtDateLock`) + Firestore Transaction `slot_locks`.
- **Venue-local timezone enforcement (Client + Backend):**
  - Evaluate "today" cutoffs against the **venue's local timezone** (`timezone` / `utcOffsetMinutes`, defaulting to IST `+330` / `Asia/Kolkata`) using IANA/DST helpers (`getZonedParts`, `zonedWallTimeToEpochMs` on server; `BookingTimeUtils` on client).
  - For today's date, exclude all past and currently in-progress slots (`isSlotStartInPastOrInProgress`) on both backend and UI. Handle midnight closing (`12:00 AM` = `1440`), `closedDates` (holidays), and `blockedIntervals`.
  - Release temporary holds cleanly on checkout cancellation/back/dispose (`release-hold`).

### Authentication, Profile & Database Rules
- **Email OTP:** Dispatch uses HMAC-SHA256 salted hashes (5-min TTL, 60s cooldown, max 5 failed attempts) persisted in Firestore `otp_sessions`, and requires a real Firebase Custom Token minted by Firebase Admin on verification (`verifyOtp` rejects missing custom tokens).
- **Google Sign-In:** Package ID `com.tolli.app` requires matching SHA-1/SHA-256 fingerprints and Android OAuth client (`client_type: 1`) in `android/app/google-services.json`; uses explicit account selection (`signInWithGoogle`) and full remote profile hydration/reset on session change.
- **Profiles, Usernames & Deletion:**
  - Preserve `createdAt` across `SetOptions(merge: true)` profile updates (`UserRepository`).
  - Claim/rotate handles atomically in `/usernames/{username}` transactions (`UsernameRepository`).
  - Upload profile avatars to Firebase Storage (`uploadProfilePhoto`).
  - Account deletion (`AuthController.deleteAccount()` -> `UserRepository.deleteUserAccountData`) deletes owned `/users/{uid}` and `/usernames/{username}` records atomically with Firebase Auth deletion.

---

## 2. Firestore Collections & Security Rules (`firestore.rules`)

Deploy rules with: `firebase deploy --only firestore:rules`

| Collection / Path | Read | Create | Update | Delete | Notes |
|---|---|---|---|---|---|
| `users/{uid}` (+ `joined_communities`) | Authenticated | Owner (`uid == auth.uid`) | Owner (`uid` immutable) | Owner (`isOwner(uid)`) | Stores profile, location, interests, `authProvider`, `isProfileComplete`, timestamps |
| `usernames/{username}` | Authenticated | Authenticated (`data.uid == auth.uid`) | `false` | Owner (`resource.data.uid == auth.uid`) | Global handle uniqueness lock |
| `activities/{activityId}` | Authenticated | Authenticated (`hostId == auth.uid`) | Host (`hostId` immutable) or participant membership diff (`participantIds`, `joinedPlayers`, `updatedAt`) | Host only | Subcollections: `participants/{uid}`, `requests/{uid}` (host or self) |
| `community/{communityId}` | Authenticated | `members`: Owner; `messages`: Sender (`senderId == auth.uid`) | `messages`: Sender only (`senderId` immutable) | `members`: Owner; `messages`: Sender | Group chat + Firebase Storage image URLs |
| `conversations/{conversationId}` (+ `messages`) | Participants only | Participant (`auth.uid in participantIds`) | Existing/target participant | `messages`: Sender only | Activity group & direct chats |
| `notifications/{notificationId}` | Recipient (`recipientId == auth.uid`) | Sender (`senderId == auth.uid`) | Recipient | Recipient | In-app join request & status notifications |
| `venues/{venueId}` (+ `courts`, `slots`) | Authenticated | `false` | `false` | `false` | Admin/Seeded data only |
| `bookings/{bookingId}` | Authenticated | Owner (`HELD`/`PENDING` only) | Owner (cannot self-set `CONFIRMED`) | `false` | Server Admin sets `CONFIRMED` / payment fields |
| `slot_locks/{lockId}` | Authenticated | `false` | `false` | `false` | Managed exclusively by Firebase Admin transactions |
| `processed_webhooks/{eventId}` | `false` | `false` | `false` | `false` | Server-only webhook idempotency log |
| `otp_sessions/{sessionId}` | `false` | `false` | `false` | `false` | Server-only persistent OTP state |

---

## 3. Repository Structure

```text
tolii/
├── README.md                              # Single master guide, rules & work log
├── firestore.rules                        # Production Firestore security rules
├── pubspec.yaml                           # Flutter dependencies & assets
├── lib/
│   ├── controllers/                       # AuthController, ActivitiesController, NotificationController
│   ├── models/                            # AuthState, UserProfileModel, VenueModel, BookingModel, ActivityModel, etc.
│   ├── repositories/                      # VenueRepository, UserRepository, UsernameRepository, ActivityRepository, CommunityRepository, NotificationRepository
│   ├── services/                          # BookingBackendService, OtpService, FirestoreService, HealthService, GoogleFitService, ToliShareService
│   ├── utils/                             # BookingTimeUtils & shared helpers
│   ├── views/                             # Auth, Home, Venue Booking, Checkout/Coupons, Activities, Community, Profile screens
│   └── widgets/                           # Reusable UI components & bottom sheets
├── server/
│   ├── index.js                           # Express backend (OTP, Venue availability/locking, Coupons, Razorpay verify & webhooks)
│   ├── test_backend.js                    # Node backend integration & concurrency test suite (40 tests)
│   ├── package.json / package-lock.json
│   ├── .env.example                       # Backend environment template
│   └── scripts/get_gmail_token.js         # Gmail OAuth2 refresh token helper
├── test/                                  # Flutter unit & widget tests (126 tests across booking, auth, UI, activities, usernames)
└── tools/                                 # benchmark_otp.dart, get_refresh_token.dart, generate_icons.ps1
```

---

## 4. Backend Architecture & API Reference (`server/index.js`)

Production host: `https://tolli-app.onrender.com` (auto-deploys from GitHub branch **`email-otp-auth`**)

### Email OTP Dispatch Pipeline
1. **Tier 1 (Primary):** Brevo HTTP API (`BREVO_API_KEY`, ~350–800 ms, permanent key, Render IP restrictions disabled).
2. **Tier 2 (Backup):** Gmail API OAuth2 over HTTPS (`GMAIL_CLIENT_ID`, `GMAIL_CLIENT_SECRET`, `GMAIL_REFRESH_TOKEN`, `SMTP_USER`).
3. **Tier 3 (Fallbacks):** SendGrid (`SENDGRID_API_KEY`), Mailjet (`MAILJET_API_KEY`/`MAILJET_SECRET_KEY`), Resend (`RESEND_API_KEY`).

### HTTP Endpoints
| Endpoint | Purpose |
|---|---|
| `GET /` | Health check & server warmup (`EmailScreen` pre-warms Render on load) |
| `GET /api/test-transports` | Email transport diagnostics |
| `POST /api/request-otp` | Validates email, enforces 60s cooldown, stores HMAC-SHA256 OTP in `otp_sessions`, sends email |
| `POST /api/verify-otp` | Verifies OTP (5-min TTL, max 5 attempts), creates/fetches Firebase user, mints Custom Token |
| `POST /api/auth/static-login` | Passwordless/OTP-less direct Firebase Custom Token login strictly for `tolli@gmail.com` |
| `GET /api/bookings/availability` | Authoritative court/date slot availability (`BOOKED`, `HELD`, `PAST`, `HOLIDAY`, `BLOCKED`) |
| `POST /api/bookings/prepare-payment` | Validates timezone/operating hours/coupon, acquires `slot_locks` transaction, creates Razorpay Order |
| `POST /api/bookings/release-hold` | Releases unpaid temporary slot lock/hold cleanly |
| `POST /api/bookings/cancel` | Server-validated booking cancellation & slot release |
| `POST /api/payments/verify` | Constant-time HMAC-SHA256 verification; atomically confirms booking or flags expired-hold conflict |
| `POST /api/webhooks/razorpay` | Raw-body `X-Razorpay-Signature` verification + `processed_webhooks` deduplication |
| `GET /api/coupons` & `POST /api/coupons/validate` | Coupon listing and server-side eligibility/usage validation |

### Required Backend Environment Variables (`server/.env` / Render Dashboard)
- `PORT` (default `3000`)
- `OTP_SECRET` (HMAC-SHA256 salt)
- `FIREBASE_SERVICE_ACCOUNT` (Raw JSON string, or local `server/serviceAccountKey.json` ignored by Git)
- `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET` (Test Mode keys)
- `BREVO_API_KEY` (Primary email provider)
- `GMAIL_CLIENT_ID`, `GMAIL_CLIENT_SECRET`, `GMAIL_REFRESH_TOKEN`, `SMTP_USER` (Backup email provider)
- Optional fallbacks: `SENDGRID_API_KEY`, `MAILJET_API_KEY`, `MAILJET_SECRET_KEY`, `RESEND_API_KEY`

---

## 5. Development, Testing & Emulator Commands

### Flutter Verification
```powershell
flutter analyze
flutter test
```

### Lightweight Android Emulator (`Tolii_Fast_Phone`)
Configured with Android 13 (`system-images;android-33;google_apis;x86_64`), `720x1560 @ 280 dpi`, `hw.ramSize=1408`, `hw.cpu.ncore=2`, `hw.gpu.mode=host`:
```powershell
flutter emulators --launch Tolii_Fast_Phone
flutter run
```

### Backend & Tools (Node.js environment)
```powershell
cd server
npm test                       # Runs server/test_backend.js
node scripts/get_gmail_token.js <CLIENT_ID> <CLIENT_SECRET>
```
```powershell
dart tools/benchmark_otp.dart
```

---

## 6. Developer Work Log

### December 3, 2026 (`fix/ui-calendar-static-login-2026-12-03`)
- **Navigation Bar & Homepage Redirects:**
  - Enlarged the 3rd navigation bar `+` icon/button (`CustomBottomNavBar`: `50x50` container, `32px` icon; aligned stadium icon to `24px`).
  - Redirected Home `Popular near you` (`See all`, venue cards, and banner) to the Venues tab (`_onTabTapped(3)` -> `VenuesLandingScreen`) and prevented narrow-screen header `Row` overflow.
- **Calendar & Activity Date/Time Guards:**
  - Restricted `DatePickerBottomSheet` so users cannot navigate back to past months or select dates before `minDate`/today, clamped past `initialDate`, and wrapped layout in `SingleChildScrollView`.
  - Guarded `CreateActivityScreen` against past start times, initialized future default time if today's `6:30 PM` already passed, replaced hardcoded `2025` fallback in `EditActivityScreen`, clamped `ActivitiesController.selectDateByDateTime` to today, and normalized `FiltersBottomSheet` `showDatePicker` dates.
- **Static Direct Login (`tolli@gmail.com`):**
  - Added `POST /api/auth/static-login` in `server/index.js` + `AuthController.signInWithStaticEmail()` / `OtpService.staticLogin()` + `EmailScreen` direct `Continue` flow (bypasses OTP and establishes a real Firebase Custom Token session).
- **Live Render Deployment & Rulebook:**
  - Merged into `dev` (`1939271`), fast-forwarded `origin/email-otp-auth` to `origin/dev`, and verified live Render `200 OK` on `/api/auth/static-login` (`tolli@gmail.com`) and `/api/bookings/availability` (plus `403` rejection for non-static emails).
  - Documented Daily Branch + `email-otp-auth` Render deployment + QA test-steps rules in `README.md`.
- **Test Coverage:** `flutter analyze` (`0` issues), `flutter test` (`132/132` passing), and `server/test_backend.js` updated to `42` tests (pending Node.js/CI execution).

### December 2, 2026 (`fix/booking-auth-perf-2026-12-02` -> merged into `dev` via PR #2)
- **Venue Booking Bug Fixes & Locking:**
  - Fixed disappearing booked red slots (`VenueRepository.streamSlots`: removed 3s `.timeout`, merged Firestore snapshots + `/api/bookings/availability` via `mergeBookingRecords`, added 30s re-evaluation timer & `generateGranularSlots`).
  - Fixed morning/past/in-progress slots showing for today by enforcing venue-local timezone cutoffs (`BookingTimeUtils`, `SelectCourtDateSlotScreen`, and `server/index.js` DST/IANA helpers + `computeAvailabilityForCourtDate`).
  - Added per-`(court, date)` mutex (`withCourtDateLock`), Firestore Transaction `slot_locks`, holiday/blocked interval support (`closedDates`, `blockedIntervals`), `DURATION` selector chips, AppBar Refresh + `RefreshIndicator`, hold release on checkout cancel/back/dispose (`BookingReviewScreen`), and `BookingDetailScreen` map coordinates.
- **Auth, Google Sign-In, Profile & Security Fixes:**
  - Fixed email regex (`isValidEmailFormat` supporting `+` & long TLDs), persisted `otp_sessions` in Firestore, auto-loaded `server/serviceAccountKey.json`, and strictly required Firebase Custom Tokens in `verifyOtp`.
  - Fixed `signInWithGoogle` account picker flow, remote profile sync/reset, `createdAt` preservation, Firebase Storage `uploadProfilePhoto`, `CreateProfileScreen` contact saving/validation, `EditProfileScreen` / `ProfileScreen` account deletion, and updated `firestore.rules`.
- **Performance & Emulator:**
  - Removed duplicate `HomeScreen` mount in `IndexedStack`, added `RepaintBoundary` & `cacheWidth`/`cacheHeight` decoding limits on large PNG assets, and configured `Tolii_Fast_Phone` (verified debug APK install).
- **Test Coverage:**
  - Added `test/venue_booking_slot_logic_test.dart`, `test/venue_ui_and_asset_test.dart`, `test/auth_flow_test.dart` (126 Flutter tests passing), plus expanded `server/test_backend.js` to 40 tests (to run in Node.js environment / Render CI).
- **Pre-Push & Manual QA Checklist:**
  1. Push `dev`, deploy `server/index.js` + env credentials (`FIREBASE_SERVICE_ACCOUNT`) to Render, and deploy `firestore.rules` to Firebase.
  2. Test today's slots (past/in-progress hidden, red `Slot Filled` persistent across refreshes/streams, `DURATION` chips, checkout hold release), future dates, Razorpay Test Mode checkout, My Bookings/map view, Email OTP, Google Sign-In, Profile photo upload, and Delete Account.

### November 2, 2026 (Archive)
- Promoted Brevo HTTP API to Tier 1 OTP delivery (~798 ms verified against Render), renewed Gmail OAuth2 backup token (`tools/get_refresh_token.dart`), and added Android debug SHA-1 (`3D:AB:CE:F6:DE:16:54:B9:75:8B:52:01:DD:CA:31:C1:D2:3B:FF:25`) + Android OAuth `client_type: 1` for `com.tolli.app` in `android/app/google-services.json`.
