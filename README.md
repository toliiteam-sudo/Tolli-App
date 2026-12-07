# TOLII — Master Architecture, Engineering Rules & Maintainer Guide

> **Repository:** `tolii` (Base Branch: `dev`)  
> **Last Updated:** December 7, 2026  
> **Stack:** Flutter (Android / iOS), Node.js Express Backend (Render), Cloud Firestore, Firebase Auth, Firebase Storage, Razorpay (Test Mode)  

This is the **single maintained project & rules document** for the TOLII repository. All redundant `.md` docs and old root report `.txt` files have been consolidated here to keep the Git repository clean and strictly limited to working source code, configuration, tests, and this maintainer guide.

---

## 1. Engineering, Security & Repository Rules

### Code & Git Hygiene
- **Daily Branch Rule (Mandatory):** Every new day, create a new dated branch from the latest `origin/dev` (e.g. `fix/<topic>-YYYY-MM-DD`) and push all work for that day to the dated branch. Only merge to `dev` when ready to deploy to Render.
- **Developer Account Status (Current):** Owner does **not** yet have a Google Play Developer or Apple Developer account:
  - Android App Links (`https://tolli-app.onrender.com/activity/<id>`) work on debug/sideloaded APKs using the debug keystore SHA-256 (`3E:B1:1C:44:F4:F6:B6:D1:3E:33:18:40:2E:99:08:59:2F:7B:36:22:15:B1:DF:EF:25:00:39:BD:A0:B9:B7:54`) baked into `DEFAULT_ANDROID_DEBUG_SHA256`. Add release SHA-256 via `ANDROID_CERT_SHA256_LIST` when publishing.
  - Web fallback store buttons (`PLAY_STORE_URL` / `APP_STORE_URL`) remain hidden unless configured on Render.
  - iOS Universal Links configuration is ready in git, but physical iOS signing/testing requires an Apple Developer Team ID (`APPLE_TEAM_ID`).
- **Keep Git clean:** Never commit `.env`, `server/serviceAccountKey.json`, `*.csv` (`rzp-key.csv`), `*.lnk`, build artifacts, or temporary `.txt`/duplicate `.md` reports. Maintain **this `README.md` only** at the repo root (`ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md` stays untouched for Xcode asset catalogs).
- **Zero fake auth or simulated payments:** Never fall back to simulated OTP success or simulated Razorpay payment success. Razorpay must remain in **Test Mode** (`rzp_test_...`) until explicit production approval.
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
| `activities/{activityId}` | Authenticated | Authenticated (`hostId == auth.uid`) | Host (`hostId` immutable); membership & capacity run via backend Admin transactions | Host only | Subcollections: `participants/{uid}` (host initial create; backend update/delete), `waitlist/{uid}` (server-only write), `requests/{uid}` (host or self) |
| `user_schedule_locks/{uid}` | `false` | `false` | `false` | `false` | Server-only per-user active activity schedule intervals for overlap checks |
| `activity_share_metrics/{activityId}` | `false` | `false` | `false` | `false` | Server-only share funnel metrics & unique visitor hash deduplication |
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

Production host: `https://tolli-app.onrender.com`

### Email OTP Dispatch Pipeline
1. **Tier 1 (Primary):** Brevo HTTP API (`BREVO_API_KEY`, ~350–800 ms, permanent key, Render IP restrictions disabled).
2. **Tier 2 (Backup):** Gmail API OAuth2 over HTTPS (`GMAIL_CLIENT_ID`, `GMAIL_CLIENT_SECRET`, `GMAIL_REFRESH_TOKEN`, `SMTP_USER`).
3. **Tier 3 (Fallbacks):** SendGrid (`SENDGRID_API_KEY`), Mailjet (`MAILJET_API_KEY`/`MAILJET_SECRET_KEY`), Resend (`RESEND_API_KEY`).

### HTTP Endpoints
| Endpoint | Purpose |
|---|---|
| `GET /.well-known/assetlinks.json` | Android App Links Digital Asset Links JSON (`com.tolli.app`) |
| `GET /.well-known/apple-app-site-association` | iOS Universal Links association JSON (`tolli-app.onrender.com`) |
| `GET /activity/:activityId` | Mobile-friendly public share fallback page (or `?format=json`) hiding participant PII |
| `GET /api/activities/:activityId/public` | Safe public activity snapshot with state detection (`NOT_FOUND`, `CANCELLED`, `EXPIRED`, `PRIVATE_RESTRICTED`, `FULL`) |
| `POST /api/activities/:activityId/share-events` | Share attribution funnel tracking (`link_opened`, `login_completed`, `join_initiated`, `join_succeeded`) |
| `POST /api/activities/:activityId/join` | Authenticated atomic open join / waitlist join enforcing non-overlapping user schedule |
| `POST /api/activities/:activityId/request-join` | Authenticated invite-only join request enforcing schedule lock & capacity |
| `POST /api/activities/:activityId/respond-request` | Host/co-host approve or decline with atomic overlap re-check |
| `POST /api/activities/:activityId/leave` | Releases seat and frees user's schedule interval lock |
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

### December 7, 2026 (`feat/whatsapp-chat-mvp-2026-12-07`)
- **Modular MVP Chat Architecture (`lib/modules/chat/`):**
  - Organized chat into `models/` (`chat_module_models.dart`, `ChatMessageModel` with ticks, system events, media, polls, location), `presenters/` (`ChatHubPresenter`, `ChatRoomPresenter`), `views/` (`ActivityGroupDetailScreen`, `ChatLocationPickerScreen`), and `widgets/` (`ChatTabSlider`, `ChatMessageTicks`, `ChatSystemPill`, `ChatPollBubble`, `CreatePollSheet`, `ChatMediaBubble`, `ChatLocationBubble`, `ChatAttachmentSheet`).
- **Active-Only Activity Groups & Slide Bar (`CommunityScreen`):**
  - Separated Chat tab with animated `Activities | Communities` slide bar (`ChatTabSlider`).
  - Strictly filtered out expired, cancelled, completed, and deleted/orphaned conversations so only active upcoming activities appear in **Activities**, while keeping `ActivitiesController` streams authoritative.
- **WhatsApp Group Info, Ticks, System Pills, Polls, Media & Location:**
  - Tapping activity chat DP/title opens `ActivityGroupDetailScreen` (activity details, member list, host approval notice, leave group, and share link).
  - Added single/double-grey/double-blue message receipt ticks (`deliveredTo` / `readBy`), centered system event pills (`joined the group`, `left the group`, `created this activity group`), interactive polls (`voteOnPoll` transaction), photo/video upload (`uploadChatMedia`), and interactive `FlutterMap` + `Geolocator` location sharing/viewing.
  - Updated `firestore.rules` message update rules (`diff().affectedKeys().hasOnly(['deliveredTo', 'readBy', 'pollVotes'])`) so participants can mark read receipts and vote on polls safely.
- **Single System Share & Link Approval Guard:**
  - Simplified activity & chat sharing to invoke only the regular OS share popup (`ToliShareService.shareActivity` / `Share.share`), removing the multi-option custom sheet from `ActivityDetailScreen` and `CommunityChatScreen`.
  - Enforced host approval for any join arriving from a shared activity link (`ActivityDetailScreen` `openedFromShareLink` + backend `/join` `viaShareLink` check).
- **Resilient Chat Photo Sharing & Exact GPS / Google Maps:**
  - Added backend media upload/serve endpoints (`POST /api/chat-media/upload`, `GET /api/chat-media/:mediaId` backed by `chat_media/{mediaId}` in Firestore + `firestore.rules` read rule) and inline `data:image/...;base64,...` fallback (`CommunityRepository.uploadChatMedia`, `ChatMediaBubble` `Image.memory`) so photos send even without a provisioned Firebase Storage bucket.
  - Upgraded `ChatLocationPickerScreen` to `LocationAccuracy.best` (`getLastKnownPosition` warm-up + live GPS status pill + `Current Location` default) and added native `openGoogleMaps` deep-linking (`DeepLinkService.openInGoogleMaps`, `MainActivity.kt`, `AppDelegate.swift`, `AndroidManifest.xml`) accessible directly from `ChatLocationBubble` (`Open in Google Maps`) and the map viewer.

### December 5, 2026 (`fix/activity-create-rules-share-2026-12-05`)
- **Firestore Batch Rule Fix (`firestore.rules`):**
  - Fixed `[cloud_firestore/permission-denied]` when creating new activities (`ActivityRepository.createActivity` `WriteBatch` creates `activities/{id}`, `participants/{hostUid}`, and `conversations/{id}` atomically): added `isActivityHostAfter(activityId)` using `existsAfter`/`getAfter` for `participants/{uid}` `allow create` because pre-batch `get()` failed before the parent activity document was committed.
- **Removed Remaining `tolii.app` Share URLs:**
  - Updated `InvitePlayersBottomSheet` (Add Players -> Copy Link & public share), `ToliShareService` (`shareProfile`, `shareCommunity`, `shareVenue`), and `CommunityChatScreen` copy/share links to use `DeepLinkService.buildActivityShareUrl` / `DeepLinkService.renderBaseUrl` (`https://tolli-app.onrender.com/...`) so WhatsApp & Copy Link open TOLII via verified Android App Links.
- **Venues Navigation Bar Icon:**
  - Normalized uploaded building+pin icon to `assets/images/venues_nav.png` (`88x88` transparent ARGB, `82x74` visible content matching `community_nav.png`/`activities_nav.png`/`HOME_NAV.png`), registered `AppAssets.venuesNavPng`, and wired `CustomBottomNavBar` (`24x24` `BoxFit.contain` with uniform active `#063E9E` / inactive `#94A3B8` tinting).
- **Verification:** `flutter analyze --no-pub` (`0 issues`), `flutter test --no-pub` (`153/153 passed`), `flutter build apk --debug --no-pub` passed.

### December 4, 2026 (`fix/notifications-community-groups-2026-12-04`)
- **Activity Share Links, App/Universal Links & Web Fallback:**
  - Added canonical Render share links (`https://tolli-app.onrender.com/activity/<docId>`) with WhatsApp, Instagram/native share (`share_plus`), and Copy Link bottom sheet (`ActivityShareSheet`, `ToliShareService`, `DeepLinkService`).
  - Configured Android App Links (`autoVerify="true"` in `AndroidManifest.xml`, `MainActivity.kt` channels, `/.well-known/assetlinks.json`) and iOS Universal Links (`Runner.entitlements`, `AppDelegate.swift`, `SceneDelegate.swift`, `/.well-known/apple-app-site-association`).
  - Added mobile-friendly public web fallback (`GET /activity/:activityId`, `GET /api/activities/:activityId/public`) handling deleted/cancelled/completed/expired/private/full states without exposing PII, post-login activity redirect (`HomeScreen`, `ActivityDetailScreen`), and share attribution (`activity_share_metrics`).
- **Overlapping Activity Join Validation:**
  - Enforced strict interval overlap blocking (`newStart < existingEnd && existingStart < newEnd`, optional `travelBufferMinutes`) on client (`ActivityScheduleValidator`, `ActivityRepository`) and atomically on backend (`requireAuthenticatedUser`, `withUserScheduleLock`, Firestore `user_schedule_locks/{uid}` transactions).
  - Handled active confirmed/hosted/co-hosted/pending commitments, excluded cancelled/rejected/withdrawn/completed states, preserved leave/rejoin schedule release, capacity/waitlist (`allowWaitlist`), and conflict `View` snackbar UX.
- **Notifications, Community Search & Activity Group Chats (Morning Session):**
  - Removed handled join-request notifications after approve/decline (`NotificationsScreen`), fixed community search filtering (`CommunityScreen`), and auto-created/synced activity group chats.

### December 3, 2026 (`fix/ui-calendar-static-login-2026-12-03`)
- **Navigation Bar & Homepage Redirects:**
  - Enlarged the 3rd navigation bar `+` icon/button (`CustomBottomNavBar`: `50x50` container, `32px` icon; aligned stadium icon to `24px`).
  - Redirected Home `Popular near you` (`See all`, venue cards, and banner) to the Venues tab (`_onTabTapped(3)` -> `VenuesLandingScreen`) and prevented narrow-screen header `Row` overflow.
- **Calendar & Activity Date/Time Guards:**
  - Restricted `DatePickerBottomSheet` so users cannot navigate back to past months or select dates before `minDate`/today, clamped past `initialDate`, and wrapped layout in `SingleChildScrollView`.
  - Guarded `CreateActivityScreen` against past start times, initialized future default time if today's `6:30 PM` already passed, replaced hardcoded `2025` fallback in `EditActivityScreen`, clamped `ActivitiesController.selectDateByDateTime` to today, and normalized `FiltersBottomSheet` `showDatePicker` dates.
- **Static Direct Login (`tolli@gmail.com`):**
  - Added `POST /api/auth/static-login` in `server/index.js` + `AuthController.signInWithStaticEmail()` / `OtpService.staticLogin()` + `EmailScreen` direct `Continue` flow (bypasses OTP and establishes a real Firebase Custom Token session).
- **Test Coverage:** `flutter analyze` (`0` issues), `flutter test` (`132/132` passing), and `server/test_backend.js` updated to `42` tests (pending Node.js/Render deployment).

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
