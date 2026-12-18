# TOLII — Complete Standalone Backend Architecture & MySQL Specification (Node.js + Express + MySQL + Socket.IO)

> **Purpose of This Document**
> Complete, production-ready technical specification to replace all Firebase Firestore, Firebase Storage, Render free-tier workarounds, and hardcoded client datasets with a **standalone Node.js + Express + MySQL 8.0 + Socket.IO backend** hosted on your own domain and server.
> Once this backend is built and deployed, the Flutter repository (`tolii`) will contain **only native Flutter UI/app code and REST/WebSocket API clients** (keeping Firebase SDK **only** for Google Sign-In credential flow and FCM OS push delivery).

---

## Table of Contents
1. [Target Architecture & Separation of Concerns](#1-target-architecture--separation-of-concerns)
2. [Authentication & Security Architecture (Hybrid Google + Custom Email OTP + JWT)](#2-authentication--security-architecture)
3. [Dynamic vs. Static Audit (100% App Coverage — Zero Left Behind)](#3-dynamic-vs-static-audit)
4. [Complete MySQL 8.0 Database Schema (Normalized DDL + Indexes)](#4-complete-mysql-80-database-schema)
5. [Complete REST API Specification](#5-complete-rest-api-specification)
6. [Real-Time Layer (Socket.IO Protocol for Chat, Ticks, Polls & Notifications)](#6-real-time-layer-socketio-protocol)
7. [Critical Business Rules & Concurrency Guarantees](#7-critical-business-rules--concurrency-guarantees)
8. [Media & File Storage Architecture (Replacing Firebase Storage & Base64 Hacks)](#8-media--file-storage-architecture)
9. [Push Notifications (FCM Transport via MySQL Token Registry)](#9-push-notifications-fcm-transport)
10. [Deep Links, Universal Links & Public Web Fallback](#10-deep-links-universal-links--public-web-fallback)
11. [Hosting, Deployment & Environment Configuration (Hostinger / Production Node)](#11-hosting-deployment--environment-configuration)
12. [Flutter App Decoupling & Migration Checklist (Removing Render & Firestore)](#12-flutter-app-decoupling--migration-checklist)
13. [Mandatory Automated Test Suite Specification](#13-mandatory-automated-test-suite-specification)
14. [Ready-to-Use AI Agent Foundation Prompt](#14-ready-to-use-ai-agent-foundation-prompt)
15. [Questions Prompt to Send Your Backend Developer / Infra Lead](#15-questions-prompt-to-send-your-backend-developer--infra-lead)

---

## 1. Target Architecture & Separation of Concerns

### 1.1 High-Level Stack
- **Runtime & Framework:** Node.js (v20 LTS or v22 LTS) + Express.js (`express`)
- **Database:** MySQL 8.0+ (`mysql2/promise` with InnoDB ACID transactions + `SELECT ... FOR UPDATE`, or Prisma ORM backed by MySQL)
- **Real-Time Engine:** Socket.IO (`socket.io`) authenticated via JWT handshake for Group Chat, Delivery/Read Ticks, Live Polls, Typing indicators, and Instant Notification Badges
- **Push Transport:** `firebase-admin` (`admin.auth().verifyIdToken()` for Google Sign-In verification + `admin.messaging().sendEachForMulticast()` for OS push delivery only — **ZERO Firestore, ZERO Firebase Storage**)
- **Payments:** Razorpay Node SDK + HMAC-SHA256 webhook verification using raw request buffer (`req.rawBody`)
- **Email OTP:** Gmail SMTP/OAuth2 + Brevo / Mailjet / Resend HTTP API fallbacks
- **Media Storage:** S3-compatible object storage (Cloudflare R2 / AWS S3) or persistent server volume (`/uploads`) served cleanly over HTTPS/CDN
- **Frontend/Admin (Optional MERN Web Panel):** React + Tailwind/MUI consuming `/api/admin/*` endpoints on the same Node/Express + MySQL backend

### 1.2 Clean Repository Separation
| Repository | Contains | Does NOT Contain |
|---|---|---|
| **`tolii-backend/`** (New Standalone Repo) | Express routes, Socket.IO server, MySQL migrations/seeds, Razorpay webhooks, email OTP mailer, deep link HTML + `.well-known`, admin APIs, automated integration tests | Flutter/Dart code, Android/iOS build files |
| **`tolii/`** (Existing Flutter App Repo) | Native Flutter UI, state controllers, REST (`http`/`dio`) + `socket_io_client` services, `google_sign_in` + `firebase_auth` (Google only), `firebase_messaging` + `flutter_local_notifications`, Razorpay Flutter SDK, Health Connect/Google Fit | `server/` directory, `firestore.rules`, `firebase.json`, `.firebaserc`, `cloud_firestore`, `firebase_storage`, `tolli-app.onrender.com`, hardcoded venues/coupons/communities |

### 1.3 Standard Backend Folder Structure
```text
tolii-backend/
├── src/
│   ├── config/
│   │   ├── env.js                 # Validated env vars (fail-fast on missing prod secrets)
│   │   ├── db.js                  # MySQL connection pool (mysql2/promise) + tx helper
│   │   ├── firebase.js            # firebase-admin ONLY for verifyIdToken & messaging
│   │   └── razorpay.js            # Razorpay SDK client
│   ├── middleware/
│   │   ├── auth.js                # verifyJwt (required) & optionalJwt
│   │   ├── adminAuth.js           # Role check for admin portal routes
│   │   ├── rawBody.js             # Capture req.rawBody for Razorpay webhooks
│   │   ├── rateLimiter.js         # OTP, auth, upload & API rate limits
│   │   ├── validate.js            # Zod / Joi schema validation
│   │   └── errorHandler.js        # Consistent JSON error responses
│   ├── modules/
│   │   ├── auth/                  # Google Firebase-token exchange, Email OTP, JWT refresh
│   │   ├── users/                 # Profile, username uniqueness, interests, active stats, fitness sync
│   │   ├── catalog/               # Sports categories, skills, home banners, app config
│   │   ├── venues/                # Venues, courts, dynamic 30-min availability, holidays, blocks
│   │   ├── coupons/               # Promo rules, eligibility & redemption tracking
│   │   ├── bookings/              # Holds, prepare-payment, verify, Razorpay webhooks, cancel/refund
│   │   ├── activities/            # CRUD, explore filtering, schedule overlap locks, join/request/approve/leave, waitlist
│   │   ├── communities/           # Public communities, discover catalog, join/leave
│   │   ├── chat/                  # REST history + Socket.IO events, polls, locations, ticks, media metadata
│   │   ├── notifications/         # In-app feed, coalescing, read/delete, FCM token sync & multicast push
│   │   ├── media/                 # Multipart file upload (profile photos, chat images/videos, venue images)
│   │   ├── sharing/               # Share links, attribution metrics, .well-known assetlinks/AASA, public HTML fallback
│   │   └── admin/                 # Admin CRUD for venues, courts, holidays, coupons, banners, communities, sports
│   ├── sockets/
│   │   ├── index.js               # Socket.IO server + JWT handshake auth + room registry
│   │   └── chatHandlers.js        # message:send, message:delivered, message:read, poll:vote, typing
│   ├── db/
│   │   ├── migrations/            # Ordered SQL migrations (001_init.sql, etc.)
│   │   └── seeds/                 # Initial venues, courts, sports, coupons, communities, banners
│   ├── app.js                     # Express app builder (exported for tests)
│   └── server.js                  # HTTP + Socket.IO entrypoint listening on process.env.PORT
├── tests/                         # Full integration & concurrency test suite
├── .env.example
└── package.json
```

---

## 2. Authentication & Security Architecture

### 2.1 Google Sign-In (Firebase Auth → Backend JWT)
1. User taps **Continue with Google** in Flutter.
2. Flutter signs in using `google_sign_in` + `firebase_auth` (`signInWithCredential`) and obtains a short-lived **Firebase ID Token** (`await FirebaseAuth.instance.currentUser?.getIdToken()`).
3. Flutter sends `POST /api/auth/google` with `{ "idToken": "<firebase_id_token>" }`.
4. Backend verifies the token via `admin.auth().verifyIdToken(idToken)`:
   - Extracts `uid` (`firebase_uid`), `email` (`email_verified`), `name`, `picture`.
   - Upserts user in MySQL `users` table (`auth_provider = 'google'`, `firebase_uid = decoded.uid`).
   - If user has no `username` yet, sets `is_profile_complete = 0` so Flutter routes to onboarding (`Location` → `Interests` → `CreateProfile`).
5. Backend mints and returns:
   - `accessToken` (JWT HS256/RS256, expiry e.g. `15m` or `24h`, payload `{ sub: userId, role, email }`)
   - `refreshToken` (opaque cryptographically random 64-byte token, SHA-256 hash stored in MySQL `user_sessions` table, expiry `30d`, supports rotation & revocation on logout/account delete)
   - `user` profile object (`isProfileComplete`, `username`, etc.).

### 2.2 Email OTP Auth (100% Custom Node.js + MySQL — Zero Firebase Auth Needed)
1. User enters email in Flutter -> `POST /api/auth/request-otp` `{ "email": "..." }`.
2. Backend validates email syntax, enforces `60s` resend cooldown (`otp_sessions.resend_available_at`), generates cryptographically random 6-digit OTP (`crypto.randomInt(100000, 999999)`), computes `HMAC-SHA256(OTP_SECRET, email.toLowerCase() + ':' + otp)`, and inserts/updates MySQL `otp_sessions` (`expires_at = NOW() + 5 min`, `attempts = 0`).
3. Backend sends HTML OTP email via Gmail SMTP/OAuth2 (with Brevo/Mailjet/Resend HTTP fallbacks).
4. User submits OTP -> `POST /api/auth/verify-otp` `{ "email": "...", "otp": "123456" }`.
5. Backend runs MySQL transaction:
   - Locks `otp_sessions` row (`FOR UPDATE`).
   - Checks expiry & `attempts < 5` (increments `attempts` on mismatch using `crypto.timingSafeEqual`).
   - On match: deletes `otp_sessions` row, upserts user in MySQL `users` (`auth_provider = 'email_otp'`, `is_email_verified = 1`), creates `user_sessions` refresh token, and returns `{ success: true, accessToken, refreshToken, isNewUser, user }`.

### 2.3 Static Demo Login (Environment-Gated)
- Controlled strictly via env vars `ENABLE_STATIC_DEMO_LOGIN=false` (never active in production unless explicitly enabled for QA review) + `STATIC_LOGIN_EMAIL=tolli@gmail.com`.
- `POST /api/auth/static-login` validates exact email match, seeds demo profile in MySQL if missing, and issues JWT + refresh token.

### 2.4 Token Refresh, Logout & Account Deletion
- `POST /api/auth/refresh` -> rotates refresh token in `user_sessions` and returns new `{ accessToken, refreshToken }`.
- `POST /api/auth/logout` -> revokes current refresh token session + optionally removes device `fcm_token`.
- `DELETE /api/users/me` -> deletes/anonymizes user in MySQL transaction, releases `username` claim, revokes all `user_sessions` & `user_fcm_tokens`, leaves future non-host activities (cannot delete account while hosting active paid/confirmed future activities unless cancelled first — enforce cleanly!).

---

## 3. Dynamic vs. Static Audit

Every single item discovered across `lib/` and `server/` is classified below so **not one screen or feature is missed**.

### 3.1 Must Be 100% Dynamic (MySQL + API Driven)
| Area | Current State in Code | Target MySQL + API Implementation |
|---|---|---|
| **Users & Auth Profiles** | `users/{uid}`, `usernames/{norm}`, `SharedPreferences` cache | MySQL `users` + `user_sessions` + `user_interests`. Global uniqueness via `UNIQUE KEY uq_users_normalized_username`. |
| **Sports & Interests Catalog** | Hardcoded 20 interests (`interests_screen.dart`), 4 home categories (`home_screen.dart`), 5 venue sport filters (`venues_landing_screen.dart`) | MySQL `sports_categories` table (`slug`, `display_name`, `icon_key`, `bg_hex`, `is_explore_category`, `is_venue_sport`, `is_interest_option`, `sort_order`, `is_active`). |
| **Home Marketing Banners** | Hardcoded 3 banners (`_MarketingBannerCarouselState._marketingBanners`) | MySQL `banners` table (`badge`, `title`, `subtitle`, `gradient_start_hex`, `gradient_end_hex`, `image_url_or_key`, `cta_route`, `sort_order`, `is_active`, date window). |
| **Venues, Courts, Slots & Holidays** | `VenueRepository.defaultVenues`, `browse_locations_screen.dart` 5 mocks, `select_location_screen.dart` 5 mocks, `home_screen.dart` 2 mocks, `server/index.js` `TRUSTED_VENUE_CONFIGS` & `TRUSTED_COURT_CONFIGS` | MySQL `venues`, `venue_courts`, `venue_blocked_intervals`, `venue_holidays`, `bookings`. Distance computed dynamically via MySQL spatial/Haversine SQL from user's `lat/lng`! `Popular near you` fetched from `GET /api/venues?sort=popular&limit=5`. |
| **Venue Bookings, Slot Holds & Webhooks** | Firestore `bookings`, `slot_locks`, `processed_webhooks`, `server/index.js` | MySQL `bookings`, `booking_slot_locks`, `processed_webhooks` using InnoDB transactions (`SELECT ... FOR UPDATE`). |
| **Coupons & Promotions** | Hardcoded config inside `server/index.js` | MySQL `coupons` + `coupon_redemptions` tables with admin CRUD, usage counts, min amount, max discount, venue/sport targeting. |
| **Activities, Participants, Requests & Waitlist** | Firestore `activities`, subcollections `participants`, `requests`, `waitlist`, `user_schedule_locks` | MySQL `activities`, `activity_participants`, `activity_requests`, `activity_waitlist`, `user_schedule_commitments`. |
| **Public Communities & Discover Catalog** | Hardcoded `ChatHubPresenter.discoverAndLocalCatalog` (`comm_1..4`, `disc_1..3`) + Firestore `community` | MySQL `communities` (`is_discoverable`, `is_default_joined`, etc.) + `community_members`. |
| **Group Chat, Polls, Ticks & Location Messages** | Firestore `conversations`, `community`, `messages`, `pollVotes` | MySQL `chat_rooms`, `chat_room_members`, `chat_messages`, `chat_message_receipts`, `chat_polls`, `chat_poll_options`, `chat_poll_votes` + **Socket.IO** real-time events! |
| **Chat & Profile Media Uploads** | `FirebaseStorage` (`404` error) + `/api/chat-media/upload` Firestore base64 workaround | Multipart file upload (`POST /api/media/upload`) storing binaries in S3/R2 or `/uploads`, recording metadata in `media_assets` table, returning clean HTTPS URLs (including videos up to 25MB + thumbnails!). |
| **In-App & Push Notifications + Chat Badges** | Firestore `notifications`, `users/{uid}/fcmTokens`, `chat_read_state` | MySQL `notifications`, `user_fcm_tokens`, `user_chat_read_state` + Socket.IO push + `admin.messaging()` FCM push. |
| **Share Links & Attribution Analytics** | Firestore `activity_share_metrics` + hardcoded `tolli-app.onrender.com` | MySQL `activity_share_events` / `activity_share_metrics` + configurable `PUBLIC_WEB_ORIGIN` (your domain!). |
| **User Profile Activity Feed & Active Level** | Hardcoded 2 mock items (`Won a Football match`, `Joined Pickleball group`) & hardcoded `0.45` `Active` tier in `profile_screen.dart` | Dynamic `GET /api/users/me/activity-summary` returning real `activeLevel`, `progressFactor`, `gamesPlayedCount`, `gamesHostedCount`, and `recentFeed` derived from completed bookings, joined/hosted activities, community joins, and synced fitness stats! |
| **Daily Fitness Sync (Optional Server Backup)** | Local-only `HealthService` / `GoogleFitService` | `POST /api/users/me/fitness-sync` stores daily `{ date, steps, calories, distanceKm, source }` in MySQL `user_daily_fitness` so `Active Level` combines matches + fitness! |
| **Remote App Config / Maintenance** | None | `GET /api/config` backed by `app_configs` table (`min_supported_version`, `latest_version`, `force_update`, `razorpay_mode`, `support_email`). |

### 3.2 Acceptable to Keep Static in Flutter Client (UI/Device Constants)
- **Visual Design System:** `AppColors`, `AppTypography`, `AppTransitions`, `ToliiLogo`, `SportsIcon` vector/PNG asset resolution (backend returns `icon_key` like `'box_cricket'`; Flutter maps known `icon_key` to crisp local asset, falling back cleanly if an admin adds a new `icon_url`!).
- **Discover Macro Tiles (`HomeScreen`):** The 4 high-level lifestyle pillars (`Sports`, `Hangout`, `Creative`, `Explore`) with static local artwork, OR optional CMS override from `banners`/`categories`.
- **Special Sentinel Options & UI Labels:** `'Decide location later'` (`venue_decide_later`) card on `SelectLocationScreen`, venue filter chip labels (`All`, `Nearby`, `Bookable`, `Top Rated`), `SkillLevel` display colors (`Beginner`, `Intermediate`, `All Levels`, `Advanced`), 180-day `DateSelectorStrip` calendar helper, client-side `UsernameValidator` regex hints, onboarding step progress bar, and legal/policy static screen copy (unless legal URLs come from `app_configs`).
- **Native Device Sensors:** Health Connect / Google Fit permission prompts (`health` / `googleapis` packages), GPS location hardware calls (`geolocator`), native Maps intent (`MainActivity.kt` / `AppDelegate.swift`), OS share sheet (`share_plus`).

---

## 4. Complete MySQL 8.0 Database Schema

Use **InnoDB**, **`utf8mb4` / `utf8mb4_unicode_ci`**, and **`DATETIME(3)` in UTC** everywhere (store epoch milliseconds `BIGINT` where strict millisecond schedule/slot arithmetic is required alongside readable datetimes).

### 4.1 Auth, Users & Sessions
```sql
CREATE TABLE users (
  id VARCHAR(36) PRIMARY KEY, -- UUID v4 (or Firebase UID compatible VARCHAR(64))
  firebase_uid VARCHAR(128) NULL UNIQUE,
  email VARCHAR(255) NOT NULL UNIQUE,
  is_email_verified TINYINT(1) NOT NULL DEFAULT 0,
  phone_number VARCHAR(24) NULL,
  auth_provider ENUM('email_otp', 'google', 'static_email') NOT NULL DEFAULT 'email_otp',
  role ENUM('user', 'venue_partner', 'admin') NOT NULL DEFAULT 'user',
  first_name VARCHAR(80) NOT NULL DEFAULT '',
  last_name VARCHAR(80) NOT NULL DEFAULT '',
  username VARCHAR(40) NULL,
  normalized_username VARCHAR(40) NULL UNIQUE,
  photo_url VARCHAR(512) NULL,
  gender ENUM('Male', 'Female', 'Other', 'Prefer not to say') NULL,
  selected_state VARCHAR(80) NULL,
  selected_city VARCHAR(80) NOT NULL DEFAULT 'Bhavnagar',
  area_locality VARCHAR(160) NULL,
  street_address VARCHAR(255) NULL,
  pincode VARCHAR(16) NULL,
  landmark VARCHAR(160) NULL,
  location_summary VARCHAR(255) NOT NULL DEFAULT '',
  latitude DECIMAL(10,7) NULL,
  longitude DECIMAL(10,7) NULL,
  is_profile_complete TINYINT(1) NOT NULL DEFAULT 0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_users_city (selected_city),
  INDEX idx_users_location (latitude, longitude)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE user_sessions (
  id VARCHAR(36) PRIMARY KEY,
  user_id VARCHAR(36) NOT NULL,
  refresh_token_hash CHAR(64) NOT NULL UNIQUE,
  device_info VARCHAR(255) NULL,
  ip_address VARCHAR(64) NULL,
  expires_at DATETIME(3) NOT NULL,
  revoked_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_user_sessions_user (user_id, revoked_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE otp_sessions (
  email_hash CHAR(64) PRIMARY KEY, -- SHA-256 of normalized lowercase email
  email VARCHAR(255) NOT NULL,
  otp_hmac CHAR(64) NOT NULL,
  attempts INT NOT NULL DEFAULT 0,
  resend_available_at DATETIME(3) NOT NULL,
  expires_at DATETIME(3) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_otp_expires (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

### 4.2 Catalog, Interests, Banners & Fitness
```sql
CREATE TABLE sports_categories (
  id VARCHAR(36) PRIMARY KEY,
  slug VARCHAR(64) NOT NULL UNIQUE, -- e.g. 'boxCricket', 'pickleball', 'cafeHangout'
  name VARCHAR(80) NOT NULL,          -- e.g. 'Box Cricket', 'Pickleball'
  icon_key VARCHAR(64) NOT NULL,      -- matches Flutter asset resolver
  icon_url VARCHAR(512) NULL,         -- optional dynamic CDN override
  bg_hex VARCHAR(16) NOT NULL DEFAULT '#EFF6FF',
  is_explore_category TINYINT(1) NOT NULL DEFAULT 0,
  is_venue_sport TINYINT(1) NOT NULL DEFAULT 0,
  is_interest_option TINYINT(1) NOT NULL DEFAULT 1,
  sort_order INT NOT NULL DEFAULT 0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE user_interests (
  user_id VARCHAR(36) NOT NULL,
  sport_id VARCHAR(36) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, sport_id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (sport_id) REFERENCES sports_categories(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE banners (
  id VARCHAR(36) PRIMARY KEY,
  badge VARCHAR(64) NOT NULL,
  title VARCHAR(140) NOT NULL,
  subtitle VARCHAR(255) NOT NULL,
  gradient_start_hex VARCHAR(16) NOT NULL DEFAULT '#063E9E',
  gradient_end_hex VARCHAR(16) NOT NULL DEFAULT '#0284C7',
  image_key VARCHAR(64) NULL,
  image_url VARCHAR(512) NULL,
  cta_route VARCHAR(120) NULL, -- e.g. 'tab:explore', 'tab:venues', 'activity:<id>'
  sort_order INT NOT NULL DEFAULT 0,
  starts_at DATETIME(3) NULL,
  ends_at DATETIME(3) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE user_daily_fitness (
  user_id VARCHAR(36) NOT NULL,
  activity_date DATE NOT NULL,
  steps INT NOT NULL DEFAULT 0,
  calories INT NOT NULL DEFAULT 0,
  distance_km DECIMAL(8,3) NOT NULL DEFAULT 0.000,
  source ENUM('health_connect', 'google_fit', 'apple_health') NOT NULL DEFAULT 'health_connect',
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, activity_date),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE app_configs (
  config_key VARCHAR(80) PRIMARY KEY,
  config_value JSON NOT NULL,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

### 4.3 Venues, Courts, Blocked Intervals & Holidays
```sql
CREATE TABLE venues (
  id VARCHAR(36) PRIMARY KEY, -- e.g. 'venue_sidsar_arena'
  name VARCHAR(160) NOT NULL,
  address VARCHAR(255) NOT NULL,
  city VARCHAR(80) NOT NULL,
  latitude DECIMAL(10,7) NOT NULL,
  longitude DECIMAL(10,7) NOT NULL,
  rating DECIMAL(3,2) NOT NULL DEFAULT 4.50,
  reviews_count INT NOT NULL DEFAULT 0,
  supported_sports JSON NOT NULL, -- ["Box Cricket", "Pickleball"]
  image_urls JSON NOT NULL,       -- CDN URLs or asset keys
  facilities JSON NOT NULL,       -- ["Floodlights", "Free Parking", ...]
  operating_hours VARCHAR(64) NOT NULL DEFAULT '06:00 AM - 11:00 PM',
  open_minute INT NOT NULL DEFAULT 360,   -- 06:00 AM = 360
  close_minute INT NOT NULL DEFAULT 1380, -- 11:00 PM = 1380
  rules JSON NOT NULL,
  cancellation_policy TEXT NOT NULL,
  starting_price_paise INT NOT NULL DEFAULT 60000,
  timezone VARCHAR(64) NOT NULL DEFAULT 'Asia/Kolkata',
  utc_offset_minutes INT NOT NULL DEFAULT 330,
  is_popular TINYINT(1) NOT NULL DEFAULT 0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_venues_city_active (city, is_active),
  INDEX idx_venues_geo (latitude, longitude)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE venue_courts (
  id VARCHAR(36) PRIMARY KEY, -- e.g. 'court_sidsar_cricket_1'
  venue_id VARCHAR(36) NOT NULL,
  name VARCHAR(140) NOT NULL,
  sport_name VARCHAR(80) NOT NULL,
  capacity INT NOT NULL DEFAULT 10,
  surface_type VARCHAR(80) NOT NULL DEFAULT 'Turf',
  hourly_rate_paise INT NOT NULL DEFAULT 60000,
  min_booking_minutes INT NOT NULL DEFAULT 30,
  pricing_periods_json JSON NULL, -- optional peak/off-peak 30-min rate overrides
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  FOREIGN KEY (venue_id) REFERENCES venues(id) ON DELETE CASCADE,
  INDEX idx_courts_venue (venue_id, is_active)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE venue_holidays (
  id VARCHAR(36) PRIMARY KEY,
  venue_id VARCHAR(36) NOT NULL,
  holiday_date DATE NOT NULL,
  reason VARCHAR(255) NOT NULL DEFAULT 'Closed for holiday / maintenance',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_venue_holiday (venue_id, holiday_date),
  FOREIGN KEY (venue_id) REFERENCES venues(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE venue_blocked_intervals (
  id VARCHAR(36) PRIMARY KEY,
  venue_id VARCHAR(36) NOT NULL,
  court_id VARCHAR(36) NULL, -- NULL applies to whole venue
  block_date DATE NOT NULL,
  start_time VARCHAR(16) NOT NULL, -- '02:00 PM' or '14:00'
  end_time VARCHAR(16) NOT NULL,
  start_minute INT NOT NULL,
  end_minute INT NOT NULL,
  reason VARCHAR(255) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  FOREIGN KEY (venue_id) REFERENCES venues(id) ON DELETE CASCADE,
  FOREIGN KEY (court_id) REFERENCES venue_courts(id) ON DELETE CASCADE,
  INDEX idx_blocks_lookup (venue_id, court_id, block_date)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

### 4.4 Coupons, Bookings, Holds & Processed Webhooks
```sql
CREATE TABLE coupons (
  code VARCHAR(40) PRIMARY KEY,
  title VARCHAR(120) NOT NULL,
  description VARCHAR(255) NOT NULL,
  discount_type ENUM('FIXED_PAISE', 'PERCENTAGE') NOT NULL,
  discount_value INT NOT NULL,
  min_booking_paise INT NOT NULL DEFAULT 0,
  max_discount_paise INT NOT NULL DEFAULT 0,
  max_uses_per_user INT NOT NULL DEFAULT 1,
  max_total_uses INT NULL,
  current_total_uses INT NOT NULL DEFAULT 0,
  applicable_venue_ids JSON NULL, -- NULL = all venues
  applicable_sports JSON NULL,    -- NULL = all sports
  starts_at DATETIME(3) NULL,
  expires_at DATETIME(3) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE bookings (
  id VARCHAR(36) PRIMARY KEY, -- e.g. 'bk_<hex>'
  user_id VARCHAR(36) NOT NULL,
  venue_id VARCHAR(36) NOT NULL,
  court_id VARCHAR(36) NOT NULL,
  slot_id VARCHAR(80) NOT NULL,
  sport_id VARCHAR(64) NOT NULL,
  sport_name VARCHAR(80) NOT NULL,
  venue_name VARCHAR(160) NOT NULL,
  venue_address VARCHAR(255) NOT NULL,
  venue_image_url VARCHAR(512) NULL,
  venue_latitude DECIMAL(10,7) NULL,
  venue_longitude DECIMAL(10,7) NULL,
  court_name VARCHAR(140) NOT NULL,
  booking_date DATE NOT NULL,
  start_time VARCHAR(16) NOT NULL,
  end_time VARCHAR(16) NOT NULL,
  start_timestamp_ms BIGINT NOT NULL,
  end_timestamp_ms BIGINT NOT NULL,
  duration_minutes INT NOT NULL,
  amount_paise INT NOT NULL,
  discount_paise INT NOT NULL DEFAULT 0,
  fee_paise INT NOT NULL DEFAULT 0,
  final_amount_paise INT NOT NULL,
  currency CHAR(3) NOT NULL DEFAULT 'INR',
  booking_status ENUM(
    'PENDING', 'HELD', 'CONFIRMED', 'COMPLETED',
    'CANCELLED', 'REFUND_PENDING', 'REFUNDED',
    'CONFLICT_REFUND_PENDING', 'PAYMENT_FAILED'
  ) NOT NULL DEFAULT 'HELD',
  payment_status VARCHAR(32) NOT NULL DEFAULT 'CREATED',
  razorpay_order_id VARCHAR(80) NULL UNIQUE,
  razorpay_payment_id VARCHAR(80) NULL UNIQUE,
  applied_coupon_code VARCHAR(40) NULL,
  hold_expires_at_ms BIGINT NULL,
  cancellation_policy_snapshot TEXT NOT NULL,
  refund_amount_paise INT NOT NULL DEFAULT 0,
  refund_status VARCHAR(40) NULL,
  created_game_id VARCHAR(36) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (venue_id) REFERENCES venues(id),
  FOREIGN KEY (court_id) REFERENCES venue_courts(id),
  INDEX idx_bookings_user (user_id, created_at DESC),
  INDEX idx_bookings_slot_active (court_id, booking_date, booking_status, start_timestamp_ms, end_timestamp_ms),
  INDEX idx_bookings_hold_expiry (booking_status, hold_expires_at_ms)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE coupon_redemptions (
  id VARCHAR(36) PRIMARY KEY,
  coupon_code VARCHAR(40) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  booking_id VARCHAR(36) NOT NULL,
  discount_paise INT NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_redemption_booking (booking_id),
  FOREIGN KEY (coupon_code) REFERENCES coupons(code),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
  INDEX idx_redemption_user_coupon (user_id, coupon_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE processed_webhooks (
  event_id VARCHAR(120) PRIMARY KEY,
  event_type VARCHAR(80) NOT NULL,
  booking_id VARCHAR(36) NULL,
  payload_summary JSON NULL,
  processed_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

### 4.5 Activities, Participants, Requests, Waitlist & Schedule Locks
```sql
CREATE TABLE activities (
  id VARCHAR(36) PRIMARY KEY,
  host_id VARCHAR(36) NOT NULL,
  title VARCHAR(160) NOT NULL,
  subtitle VARCHAR(255) NOT NULL DEFAULT '',
  sport_category VARCHAR(48) NOT NULL DEFAULT 'boxCricket',
  skill_level ENUM('Beginner', 'Intermediate', 'All Levels', 'Advanced') NOT NULL DEFAULT 'All Levels',
  joined_players INT NOT NULL DEFAULT 1,
  total_players INT NOT NULL DEFAULT 8,
  price_per_person INT NOT NULL DEFAULT 0,
  note TEXT NULL,
  equipment VARCHAR(255) NOT NULL DEFAULT 'None',
  venue_id VARCHAR(36) NULL, -- NULL for custom venue or 'venue_decide_later'
  venue_name VARCHAR(160) NULL,
  venue_location VARCHAR(255) NULL,
  venue_confirmed TINYINT(1) NOT NULL DEFAULT 1,
  city VARCHAR(80) NOT NULL DEFAULT 'Bhavnagar',
  latitude DECIMAL(10,7) NULL,
  longitude DECIMAL(10,7) NULL,
  start_timestamp_ms BIGINT NOT NULL,
  end_timestamp_ms BIGINT NOT NULL,
  duration_minutes INT NOT NULL DEFAULT 60,
  status ENUM('scheduled', 'live', 'completed', 'cancelled', 'expired') NOT NULL DEFAULT 'scheduled',
  is_invite_only TINYINT(1) NOT NULL DEFAULT 1,
  allow_waitlist TINYINT(1) NOT NULL DEFAULT 0,
  is_private TINYINT(1) NOT NULL DEFAULT 0,
  linked_booking_id VARCHAR(36) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  FOREIGN KEY (host_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_activities_explore (status, start_timestamp_ms, city),
  INDEX idx_activities_host (host_id, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE activity_participants (
  activity_id VARCHAR(36) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  role ENUM('HOST', 'CO_HOST', 'MEMBER') NOT NULL DEFAULT 'MEMBER',
  skill_label VARCHAR(40) NOT NULL DEFAULT 'Intermediate',
  is_host TINYINT(1) NOT NULL DEFAULT 0,
  joined_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (activity_id, user_id),
  FOREIGN KEY (activity_id) REFERENCES activities(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_part_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE activity_requests (
  activity_id VARCHAR(36) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  status ENUM('pending', 'accepted', 'rejected', 'withdrawn', 'cancelled') NOT NULL DEFAULT 'pending',
  via_share_link TINYINT(1) NOT NULL DEFAULT 0,
  requested_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (activity_id, user_id),
  FOREIGN KEY (activity_id) REFERENCES activities(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_req_user_status (user_id, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE activity_waitlist (
  activity_id VARCHAR(36) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  position_order INT NOT NULL DEFAULT 1,
  joined_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (activity_id, user_id),
  FOREIGN KEY (activity_id) REFERENCES activities(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Fast indexed atomic overlap enforcement table per user
CREATE TABLE user_schedule_commitments (
  user_id VARCHAR(36) NOT NULL,
  activity_id VARCHAR(36) NOT NULL,
  commitment_kind ENUM('hosted', 'co_hosted', 'joined', 'pending_request') NOT NULL,
  start_timestamp_ms BIGINT NOT NULL,
  end_timestamp_ms BIGINT NOT NULL,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, activity_id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (activity_id) REFERENCES activities(id) ON DELETE CASCADE,
  INDEX idx_schedule_overlap (user_id, start_timestamp_ms, end_timestamp_ms)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

### 4.6 Communities, Real-Time Chat, Media, Polls & Location Messages
```sql
CREATE TABLE communities (
  id VARCHAR(64) PRIMARY KEY, -- e.g. 'comm_1', 'disc_1' or UUID
  title VARCHAR(140) NOT NULL,
  description TEXT NOT NULL,
  sport_category VARCHAR(64) NULL,
  city VARCHAR(80) NOT NULL DEFAULT 'Bhavnagar',
  avatar_initials VARCHAR(8) NOT NULL,
  icon_key VARCHAR(64) NOT NULL DEFAULT 'groups',
  icon_color_hex VARCHAR(16) NOT NULL DEFAULT '#063E9E',
  icon_bg_hex VARCHAR(16) NOT NULL DEFAULT '#EFF6FF',
  is_discoverable TINYINT(1) NOT NULL DEFAULT 1,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE community_members (
  community_id VARCHAR(64) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  joined_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (community_id, user_id),
  FOREIGN KEY (community_id) REFERENCES communities(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_comm_members_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Unified chat_rooms: activity_group rooms share id = activity_id; community rooms share id = community_id
CREATE TABLE chat_rooms (
  id VARCHAR(64) PRIMARY KEY,
  room_type ENUM('activity_group', 'community') NOT NULL,
  activity_id VARCHAR(36) NULL UNIQUE,
  community_id VARCHAR(64) NULL UNIQUE,
  title VARCHAR(180) NOT NULL,
  last_message_text VARCHAR(500) NULL,
  last_message_at DATETIME(3) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  FOREIGN KEY (activity_id) REFERENCES activities(id) ON DELETE CASCADE,
  FOREIGN KEY (community_id) REFERENCES communities(id) ON DELETE CASCADE,
  INDEX idx_rooms_active (room_type, is_active, last_message_at DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE chat_room_members (
  room_id VARCHAR(64) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  joined_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (room_id, user_id),
  FOREIGN KEY (room_id) REFERENCES chat_rooms(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_room_members_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE media_assets (
  id VARCHAR(36) PRIMARY KEY,
  uploader_id VARCHAR(36) NOT NULL,
  purpose ENUM('profile_photo', 'chat_image', 'chat_video', 'venue_image', 'banner_image') NOT NULL,
  storage_provider ENUM('local_disk', 's3', 'r2') NOT NULL DEFAULT 's3',
  storage_key VARCHAR(512) NOT NULL,
  public_url VARCHAR(512) NOT NULL,
  mime_type VARCHAR(120) NOT NULL,
  size_bytes BIGINT NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  FOREIGN KEY (uploader_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE chat_messages (
  id VARCHAR(36) PRIMARY KEY,
  room_id VARCHAR(64) NOT NULL,
  sender_id VARCHAR(36) NULL, -- NULL or actor UID for system events
  sender_name_snapshot VARCHAR(120) NOT NULL,
  sender_photo_snapshot VARCHAR(512) NULL,
  msg_type ENUM('text', 'image', 'video', 'location', 'poll', 'system') NOT NULL DEFAULT 'text',
  event_type VARCHAR(40) NULL, -- 'group_created', 'user_joined', 'user_left'
  target_user_id VARCHAR(36) NULL,
  text_content TEXT NOT NULL,
  media_asset_id VARCHAR(36) NULL,
  media_url VARCHAR(512) NULL,
  media_mime_type VARCHAR(120) NULL,
  media_name VARCHAR(255) NULL,
  location_lat DECIMAL(10,7) NULL,
  location_lng DECIMAL(10,7) NULL,
  location_name VARCHAR(160) NULL,
  location_address VARCHAR(255) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  FOREIGN KEY (room_id) REFERENCES chat_rooms(id) ON DELETE CASCADE,
  FOREIGN KEY (media_asset_id) REFERENCES media_assets(id) ON DELETE SET NULL,
  INDEX idx_chat_messages_room_time (room_id, created_at DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Normalized message ticks: sent (row in chat_messages), delivered (delivered_at), read (read_at)
CREATE TABLE chat_message_receipts (
  message_id VARCHAR(36) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  delivered_at DATETIME(3) NULL,
  read_at DATETIME(3) NULL,
  PRIMARY KEY (message_id, user_id),
  FOREIGN KEY (message_id) REFERENCES chat_messages(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_receipts_user_read (user_id, read_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE chat_polls (
  message_id VARCHAR(36) PRIMARY KEY,
  question VARCHAR(300) NOT NULL,
  allow_multiple TINYINT(1) NOT NULL DEFAULT 0,
  FOREIGN KEY (message_id) REFERENCES chat_messages(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE chat_poll_options (
  id VARCHAR(40) NOT NULL,
  poll_message_id VARCHAR(36) NOT NULL,
  option_text VARCHAR(200) NOT NULL,
  sort_order INT NOT NULL DEFAULT 0,
  PRIMARY KEY (poll_message_id, id),
  FOREIGN KEY (poll_message_id) REFERENCES chat_polls(message_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE chat_poll_votes (
  poll_message_id VARCHAR(36) NOT NULL,
  option_id VARCHAR(40) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  voted_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (poll_message_id, option_id, user_id),
  FOREIGN KEY (poll_message_id, option_id) REFERENCES chat_poll_options(poll_message_id, id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

### 4.7 Notifications, FCM Tokens & Share Attribution
```sql
CREATE TABLE notifications (
  id VARCHAR(80) PRIMARY KEY, -- deterministic key or UUID
  recipient_id VARCHAR(36) NOT NULL,
  type VARCHAR(48) NOT NULL, -- join_request, request_accepted, request_rejected, activity_updated, activity_cancelled, new_activity, chat_message, community_chat, broadcast, general
  title VARCHAR(200) NOT NULL,
  body VARCHAR(500) NOT NULL,
  is_read TINYINT(1) NOT NULL DEFAULT 0,
  related_activity_id VARCHAR(36) NULL,
  related_community_id VARCHAR(64) NULL,
  related_user_id VARCHAR(36) NULL,
  related_chat_room_id VARCHAR(64) NULL,
  chat_room_title VARCHAR(180) NULL,
  is_activity_group TINYINT(1) NOT NULL DEFAULT 0,
  action_type VARCHAR(64) NULL,
  sender_id VARCHAR(36) NULL,
  sender_name VARCHAR(120) NULL,
  sender_photo_url VARCHAR(512) NULL,
  request_status ENUM('PENDING', 'APPROVED', 'DECLINED') NULL,
  event_key VARCHAR(120) NULL,
  message_count INT NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  FOREIGN KEY (recipient_id) REFERENCES users(id) ON DELETE CASCADE,
  UNIQUE KEY uq_notif_recipient_event (recipient_id, event_key),
  INDEX idx_notif_feed (recipient_id, is_read, updated_at DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE user_fcm_tokens (
  user_id VARCHAR(36) NOT NULL,
  fcm_token VARCHAR(255) NOT NULL,
  platform ENUM('android', 'ios', 'web') NOT NULL DEFAULT 'android',
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, fcm_token),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE user_chat_read_state (
  user_id VARCHAR(36) NOT NULL,
  room_id VARCHAR(64) NOT NULL,
  last_read_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, room_id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (room_id) REFERENCES chat_rooms(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE activity_share_metrics (
  activity_id VARCHAR(36) PRIMARY KEY,
  link_opened_count INT NOT NULL DEFAULT 0,
  join_initiated_count INT NOT NULL DEFAULT 0,
  join_succeeded_count INT NOT NULL DEFAULT 0,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  FOREIGN KEY (activity_id) REFERENCES activities(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE activity_share_events (
  id VARCHAR(36) PRIMARY KEY,
  activity_id VARCHAR(36) NOT NULL,
  event_type ENUM('link_opened', 'login_completed', 'join_initiated', 'join_succeeded') NOT NULL,
  user_id VARCHAR(36) NULL,
  visitor_hash CHAR(24) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  FOREIGN KEY (activity_id) REFERENCES activities(id) ON DELETE CASCADE,
  UNIQUE KEY uq_share_dedup (activity_id, event_type, visitor_hash),
  INDEX idx_share_events_act (activity_id, event_type)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

## 5. Complete REST API Specification

All authenticated routes require `Authorization: Bearer <Backend_JWT>`. Return JSON with consistent `{ success: boolean, code?: string, message?: string, ... }`.

### 5.1 Health & App Config
- `GET /` -> `{ status: 'ok', service: 'tolii-api', timestampMs }`
- `GET /api/config` -> Returns `app_configs` (min version, support email, razorpay mode, feature flags)

### 5.2 Authentication (`/api/auth`)
- `POST /api/auth/request-otp` `{ email }` -> Rate-limited; emails 6-digit OTP via SMTP/HTTP providers
- `POST /api/auth/verify-otp` `{ email, otp }` -> Returns `{ success, accessToken, refreshToken, isNewUser, user }`
- `POST /api/auth/google` `{ idToken }` -> Verifies Firebase ID token (`admin.auth().verifyIdToken`), upserts MySQL user, returns `{ success, accessToken, refreshToken, isNewUser, user }`
- `POST /api/auth/static-login` `{ email }` -> Only active when `ENABLE_STATIC_DEMO_LOGIN=true`
- `POST /api/auth/refresh` `{ refreshToken }` -> Rotates session, returns `{ accessToken, refreshToken }`
- `POST /api/auth/logout` `{ refreshToken, fcmToken? }` -> Revokes session & unregisters device FCM token

### 5.3 Users, Profiles, Usernames & Stats (`/api/users`)
- `GET /api/users/me` -> Full profile + selected interests (`sports_categories`)
- `PATCH /api/users/me` -> Update onboarding/edit fields (`firstName`, `lastName`, `username`, `gender`, location fields, `interests[]`, `isProfileComplete`) atomically
- `DELETE /api/users/me` -> Account deletion & cleanup (blocks if user hosts active future confirmed/paid activities)
- `GET /api/users/username-available?username=...` -> `{ available: boolean, normalizedUsername }` (validates regex `^[a-z0-9_.]{3,20}$`)
- `POST /api/users/me/fitness-sync` `{ date, steps, calories, distanceKm, source }` -> Upserts `user_daily_fitness`
- `GET /api/users/me/activity-summary` -> Dynamic profile dashboard data replacing hardcoded stats:
  - Returns `{ activeLevel, progressFactor, gamesPlayedCount, gamesHostedCount, recentFeed: [{ id, title, timeAgoLabel, category, iconKey, createdAtMs }] }`

### 5.4 Dynamic Catalog: Sports, Banners & Communities
- `GET /api/catalog/sports` -> Returns active `sports_categories` partitioned by `exploreCategories`, `venueSports`, `interestOptions`
- `GET /api/catalog/banners` -> Returns active `banners` within date window
- `GET /api/communities` -> Lists user's `joinedCommunities` + `discoverCommunities` with live member counts & unread counts
- `POST /api/communities/:communityId/join` -> Adds member to `community_members` + `chat_room_members`, creates `user_joined` system chat pill ONCE, broadcasts via Socket.IO
- `POST /api/communities/:communityId/leave` -> Removes from `community_members` + `chat_room_members`

### 5.5 Venues, Availability & Coupons
- `GET /api/venues?city=&sport=&search=&lat=&lng=&filter=` -> Dynamic venue list (`All`, `Nearby`, `Bookable`, `Top Rated`, `Popular`) with distance in km and nested `courts`
- `GET /api/venues/:venueId` -> Full venue details, courts, facilities, rules, cancellation policy, ratings
- `GET /api/bookings/availability?venueId=&courtId=&date=YYYY-MM-DD` -> Server-authoritative 30-minute slots + IST/venue-local clock check (`PAST` vs `AVAILABLE` vs `HELD` vs `BOOKED` vs `BLOCKED` vs `HOLIDAY`), matching exact `AvailabilitySnapshot` response format
- `GET /api/coupons?userId=&venueId=&sportId=&amountPaise=` -> Evaluated coupons with `{ isEligible, discountPaise, discountRupees, ineligibilityReason }`
- `POST /api/coupons/validate` `{ code, venueId, sportId, amountPaise, bookingDate? }` -> Validates coupon & returns `{ isEligible, finalPayablePaise, ... }`

### 5.6 Bookings & Razorpay Payments (`/api/bookings`, `/api/payments`)
- `GET /api/bookings/me` -> User's bookings sorted newest first (`MyBookingsScreen`)
- `GET /api/bookings/:bookingId` -> Single booking detail (`BookingDetailScreen`)
- `POST /api/bookings/prepare-payment` -> Atomic MySQL tx (`SELECT ... FOR UPDATE` on court bookings): validates holiday, operating hours, non-past wall-clock time, overlap against active `CONFIRMED` + unexpired `HELD`, recalculates server-side `hourlyRatePaise` & coupon discount, inserts `HELD` booking (`10-min` expiry), creates Razorpay order -> returns `{ bookingId, razorpayOrderId, amountPaise, currency, keyId, holdExpiresAt }` (`409` on overlap)
- `POST /api/payments/verify` -> Constant-time HMAC-SHA256 verification of `razorpayOrderId|razorpayPaymentId`, idempotent `CONFIRMED` transition + `coupon_redemptions` insert + notification
- `POST /api/bookings/:bookingId/release-hold` -> Releases `HELD` booking immediately when user cancels Razorpay popup
- `POST /api/bookings/:bookingId/cancel` -> Enforces tiered cancellation refund policy (`>=24h -> 100%`, `12h..24h -> 50%`, `<12h -> 0% NO_REFUND`), initiates Razorpay refund if applicable (`REFUNDED` or `REFUND_PENDING`), updates status `CANCELLED`, frees slot locks
- `PATCH /api/bookings/:bookingId/link-game` `{ gameId }` -> Sets `created_game_id` after booking converts to an activity
- `POST /api/webhooks/razorpay` (and alias `/api/bookings/webhook`) -> Verifies `X-Razorpay-Signature` against `req.rawBody`, claims `event_id` in `processed_webhooks` atomically, handles `payment.captured` (confirming booking or marking `CONFLICT_REFUND_PENDING` if hold expired & slot taken!) and `payment.failed` (releasing held slot)

### 5.7 Activities (`/api/activities`)
- `GET /api/activities?city=&sport=&date=&lat=&lng=&radiusKm=&search=&includeMine=` -> Active, non-terminal, non-expired activities; hides full activities from non-participants; includes `membershipStatus`
- `GET /api/activities/mine` -> `{ hosted: [...], upcomingJoined: [...], pendingRequests: [...] }`
- `GET /api/activities/:activityId` -> Full activity detail, participants list, membership status (`host`/`joined`/`pending`/`notJoined`), and pending join requests (returned ONLY to host/co-host!)
- `POST /api/activities` -> Atomic MySQL tx: creates `activities` row + `activity_participants` (`HOST`) + `user_schedule_commitments` (`hosted`) + `chat_rooms` (`activity_group`) + `chat_room_members` + initial `group_created` system message (optionally links `linkedBookingId` if created from booking!)
- `PATCH /api/activities/:activityId` -> Host/co-host edit; updates schedule commitments if date/duration changed; dispatches deterministic `activity_updated` notification + FCM push to joined participants for schedule/venue/price/note/title changes
- `DELETE /api/activities/:activityId` (or `POST /api/activities/:activityId/cancel`) -> Host-only; sets `status = 'cancelled'`, frees all `user_schedule_commitments`, marks `chat_rooms.is_active = 0`, notifies all non-host participants (`activity_cancelled`), preserves associated venue booking
- `POST /api/activities/:activityId/join` -> Atomic schedule overlap check (`SELECT ... FOR UPDATE` on `user_schedule_commitments`) + capacity check + `viaShareLink` invite-only guard (`403 INVITE_ONLY` unless host approves) + waitlist opt-in (`allowWaitlist`) + paid guard + creates `activity_participants` + `chat_room_members` + `<Name> joined the group` system pill + broadcasts Socket.IO events
- `POST /api/activities/:activityId/request-join` -> Atomic schedule overlap check + creates `pending` row in `activity_requests` + locks `user_schedule_commitments` (`pending_request`) + creates `join_request` notification & FCM push for host
- `POST /api/activities/:activityId/respond-request` `{ targetUid, accept }` -> Host/co-host only (`403` otherwise); on accept re-validates capacity + target user's overlap lock (`409 TIME_CONFLICT` if user booked another overlapping game meanwhile!), admits participant, adds to `chat_room_members`, emits `<Name> joined the group` pill, deletes stale `join_request` notification, sends `request_accepted` (or `request_rejected` & frees pending schedule lock)
- `POST /api/activities/:activityId/leave` `{ targetUid? }` -> Self leave or host removal; blocks removing host; decrements `joined_players`, frees `user_schedule_commitments`, removes from `chat_room_members`, posts `<Name> left the group` system pill, optionally notifies waitlist or promotes policy

### 5.8 Chat & Media (`/api/chat`, `/api/media`)
- `GET /api/chat/rooms` -> Returns user's active `activity_group` chats (strictly filtered to active non-expired activities!) and joined `community` chats with latest message preview, timestamp, and `unreadCount`
- `GET /api/chat/rooms/:roomId/messages?before=&limit=50` -> Cursor-paginated messages (newest 50 reversed chronologically) with poll votes summary & tick status (`sent` / `delivered` / `read`)
- `POST /api/chat/rooms/:roomId/messages` -> Fallback REST endpoint (also triggered via Socket.IO) for text, image, video, location, or poll; coalesces `chat_message`/`community_chat` notifications + triggers Socket.IO + FCM push
- `POST /api/chat/rooms/:roomId/read` -> Marks unread room messages as read (`chat_message_receipts.read_at`) + updates `user_chat_read_state` + marks room's chat notifications read
- `POST /api/chat/polls/:messageId/vote` `{ optionId }` -> Transactional poll vote toggle in `chat_poll_votes` + broadcasts updated tally via Socket.IO
- `POST /api/media/upload` -> Multipart (`multer`, limit e.g. `10MB` images / `25MB` videos) authenticated upload -> stores in S3/R2 or `/uploads`, writes `media_assets` row, returns `{ mediaId, url, mimeType, sizeBytes }`

### 5.9 Notifications (`/api/notifications`)
- `GET /api/notifications?limit=50&offset=0` -> Returns recipient's notifications newest first + `unreadCount`
- `POST /api/notifications/register-token` `{ fcmToken, platform }` -> Upserts `user_fcm_tokens`
- `POST /api/notifications/:notificationId/read` -> Marks single notification read (ownership verified)
- `POST /api/notifications/read-all` -> Marks all unread notifications for user as read
- `DELETE /api/notifications/:notificationId` -> Deletes single notification (ownership verified)
- `DELETE /api/notifications/clear-all` -> Clears all notifications for user

### 5.10 Share, Deep Links & Web Fallback
- `GET /.well-known/assetlinks.json` -> Android App Links (`com.tolli.app`, configurable `ANDROID_CERT_SHA256_LIST`)
- `GET /.well-known/apple-app-site-association` & `GET /apple-app-site-association` -> iOS Universal Links
- `GET /api/activities/:activityId/public` -> Sanitized public preview (`OPEN`, `INVITE_ONLY`, `FULL`, `CANCELLED`, `COMPLETED`, `EXPIRED`, `NOT_FOUND`, `PRIVATE_RESTRICTED` — **never leaks participant phones/emails/UIDs**)
- `POST /api/activities/:activityId/share-events` -> Deduplicated attribution tracking (`link_opened`, `login_completed`, `join_initiated`, `join_succeeded`)
- `GET /activity/:activityId` -> Responsive HTML OpenGraph preview + Deep Link redirect (`https://<your-domain>/activity/...`, `tolii://activity/...`, Intent fallback)

---

## 6. Real-Time Layer (Socket.IO Protocol)

Since Firebase Firestore real-time `.snapshots()` are being removed from Flutter, Socket.IO provides instant bi-directional updates:

### 6.1 Connection & Auth
- Handshake auth: `auth: { token: "<Backend_JWT>" }` -> server verifies JWT and joins user automatically to personal channel `user:<userId>`.
- On connect: client joins subscribed rooms `room:<roomId>` (verified against `chat_room_members` before allowing join!).

### 6.2 Client → Server Events
| Event | Payload | Behavior |
|---|---|---|
| `room:join` | `{ roomId }` | Verifies membership; joins `room:<roomId>` & emits current online/delivered ack |
| `room:leave` | `{ roomId }` | Leaves `room:<roomId>` |
| `message:send` | `{ roomId, clientTempId, type, text, mediaUrl?, mediaAssetId?, location?, poll? }` | Inserts into MySQL `chat_messages` (with sender receipt), updates `chat_rooms.last_message*`, emits `message:new` to `room:<roomId>`, triggers coalesced notification + FCM for offline/other-room members |
| `message:delivered` | `{ roomId, messageIds[] }` | Upserts `delivered_at` in `chat_message_receipts`, notifies sender (`receipt:updated`) |
| `message:read` | `{ roomId, messageIds[] }` | Upserts `delivered_at` + `read_at`, updates `user_chat_read_state`, clears room notifications, emits `receipt:updated` |
| `poll:vote` | `{ roomId, messageId, optionId }` | Runs MySQL vote tx, broadcasts `poll:updated` with refreshed tallies to `room:<roomId>` |
| `typing:start` / `typing:stop` | `{ roomId }` | Ephemeral broadcast to others in `room:<roomId>` |

### 6.3 Server → Client Events
- `message:new` (including `system` messages like `<Name> joined the group`, media, poll, location)
- `receipt:updated` `{ roomId, messageId, deliveryStatus: 'sent' | 'delivered' | 'read', readByCount, deliveredToCount }` (drives WhatsApp single grey / double grey / double blue ticks!)
- `poll:updated` `{ roomId, messageId, votesSummary }`
- `room:updated` `{ roomId, lastMessageText, lastMessageAt, isActive }`
- `notification:new` / `notification:updated` / `notification:deleted` (emitted to `user:<recipientId>` to update badge & show foreground toast/banner immediately!)
- `activity:updated` `{ activityId, status, joinedPlayers }` (optional push refresh for open `ActivityDetailScreen`)

---

## 7. Critical Business Rules & Concurrency Guarantees

Preserve every production safeguard already verified in TOLII:
1. **Booking Double-Spend & Overlap Prevention (MySQL `SELECT ... FOR UPDATE`):**
   - Inside `BEGIN` transaction, lock active rows for `(court_id, booking_date)` where `booking_status IN ('CONFIRMED', 'COMPLETED') OR (booking_status IN ('HELD', 'PENDING') AND hold_expires_at_ms > NOW_MS)`.
   - Reject overlap iff `newStartMs < existingEndMs && existingStartMs < newEndMs` with `HTTP 409`.
   - Price MUST be computed on the server from `venue_courts.hourly_rate_paise` (supporting half-hour precision) minus server-verified `coupons` discount — ignore client-sent price tampering!
   - Enforce venue timezone wall-clock checks (reject past slots & in-progress slots, reject exceeding `close_minute`, reject `venue_holidays`, reject `venue_blocked_intervals`).
2. **Activity Schedule Overlap Locking:**
   - Serialize/lock `user_schedule_commitments WHERE user_id = ? FOR UPDATE`.
   - Active commitments include `hosted`, `co_hosted`, `joined`, and `pending_request` (configurable via `COUNT_PENDING_IN_OVERLAP`).
   - Support optional `travelBufferMinutes`: `(newStart - buffer) < existingEnd && existingStart < (newEnd + buffer)`.
   - Leaving/withdrawing/declining MUST delete/release the commitment immediately so the user can book another game in that time slot.
3. **Share-Link Host Approval Enforcement:**
   - Any join arriving with `viaShareLink: true` on an invite-only activity (or always via shared link policy) MUST return `403 INVITE_ONLY` on direct `/join` and go through `/request-join` -> Host Approval (`/respond-request`).
4. **Notification Anti-Duplicate & Coalescing:**
   - Use `UNIQUE KEY uq_notif_recipient_event (recipient_id, event_key)` and deterministic IDs (`join_${activityId}_${uid}`, `chat_act_${roomId}_${recipientId}`).
   - Never notify a user about their own action (`senderId === recipientId`).
   - Only emit notifications **after** the triggering MySQL transaction commits successfully (`COMMIT`).
   - Coalesce unread chat alerts per `(room_id, recipient_id)` by incrementing `message_count` (`"<Room> (3 new messages)"`) rather than spamming multiple rows; clear/mark read when user opens the room (`enterChatRoom` / `message:read`).
5. **Active-Only Chat Rooms:**
   - `GET /api/chat/rooms` MUST return activity group chats **only** if `activities.status IN ('scheduled', 'live') AND activities.end_timestamp_ms > NOW_MS`. Ended/cancelled/deleted activities never clutter the active Chat list.

  - **Booking Cancellation & Refund Verification:**
    - Match exact server refund tiers: `>= 24h` before `start_timestamp_ms` -> `100%` refund; `>= 12h` and `< 24h` -> `50%` refund; `< 12h` -> `0%` (`NO_REFUND`).

### 7.2 Initial Seed Catalog (Must Be Seeded via Migration/Seed Script)
- **4 Venues & 7 Courts (`Asia/Kolkata`, UTC+330):**
  1. `venue_sidsar_arena` (*Sports Arena Sidsar*, Bhavnagar, `06:00 AM - 11:00 PM`, `(21.7235, 72.1319)`): `court_sidsar_cricket_1` (`80000` paise/hr), `court_sidsar_pickleball_1` (`60000` paise/hr)
  2. `venue_bhavnagar_club` (*Bhavnagar Sports Club*, Bhavnagar, `05:30 AM - 10:30 PM`, `(21.7580, 72.1465)`): `court_bsc_badminton_1` (`50000` paise/hr), `court_bsc_tennis_1` (`90000` paise/hr)
  3. `venue_victoria_turf` (*Victoria Park Turf*, Bhavnagar, `06:00 AM - 11:30 PM`, `(21.7450, 72.1380)`): `court_vpt_football_1` (`120000` paise/hr), `court_vpt_cricket_1` (`100000` paise/hr)
  4. `venue_bodakdev_academy` (*Bodakdev Sports Academy*, Ahmedabad, `06:00 AM - 11:00 PM`, `(23.0395, 72.5066)`): `court_bsa_pickleball_1` (`70000` paise/hr)
- **4 Initial Coupons:** `TOLII150` (`FIXED_PAISE 15000`, min `50000`, cap `15000`, per-user `1`, global `1000`), `PLAYSPORTS20` (`PERCENTAGE 20`, min `60000`, cap `20000`, per-user `3`, global `5000`), `CRICKET100` (`FIXED_PAISE 10000`, min `70000`, cap `10000`, per-user `2`, global `2000`, sports `['Box Cricket', 'Cricket']`), `WEEKENDVIP` (`PERCENTAGE 15`, min `50000`, cap `15000`, per-user `2`, global `3000`).
- **20 Sports / Interests (`sports_categories`):** `Box Cricket`, `Football`, `Badminton`, `Pickleball`, `Table Tennis`, `Basketball`, `Running`, `Cycling`, `Gaming`, `Hiking`, `Yoga`, `Dance`, `Gym`, `Shopping`, `Photography`, `Volleyball`, `Movies`, `Walking`, `Hangouts`, `Cafe Hangouts` (mark `Box Cricket`, `Pickleball`, `Café`, `Badminton` with `is_explore_category = 1`; mark `Box Cricket`, `Pickleball`, `Badminton`, `Football`, `Tennis` with `is_venue_sport = 1`).
- **Communities (`communities`):** `comm_1` (*Box Cricket Bhavnagar*), `comm_2` (*Weekend Cyclists*), `comm_3` (*Pickleball Players*), `comm_4` (*Bhavnagar Football*), `disc_1` (*Sports & Games*), `disc_2` (*Cycling Crew*), `disc_3` (*Weekend Out*).
- **3 Home Marketing Banners (`banners`):** Seed the 3 initial promotional cards (*Find Your Next Game*, *Meet. Play. Repeat.*, *Host Your Own Match*).

---

## 8. Media & File Storage Architecture

Replace both `FirebaseStorage` (which returned `404` when no bucket was provisioned) and inline Firestore base64 `data:image/...` strings with real binary HTTP uploads:
1. **Option A (Recommended — S3 / Cloudflare R2):**
   - Store uploaded profile photos, chat images, chat videos, venue photos, and banners in Cloudflare R2 (10 GB free egress!) or AWS S3.
   - Serve via public CDN URL (e.g. `https://cdn.<yourdomain>.com/chat-images/<uuid>.jpg`).
2. **Option B (Hostinger Local Persistent Disk):**
   - Save uploaded files via `multer` to a persistent directory outside the deploy folder (e.g. `STORAGE_ROOT=/home/<user>/tolii-uploads`) and serve via Express `GET /uploads/:folder/:filename` (with strict MIME allowlist: `image/jpeg`, `image/png`, `image/webp`, `video/mp4`).
   - **Important:** Do NOT store uploads inside the transient Git repo folder if Hostinger overwrites the app directory on Git redeploy — configure `UPLOAD_DIR` safely or use R2/S3!

---

## 9. Push Notifications (FCM Transport)

Even after moving 100% of business data to MySQL, **FCM (`firebase-admin` messaging)** remains the standard free cross-platform transport to wake up killed/background Android & iOS devices:
1. Flutter app gets device FCM token via `firebase_messaging` and sends `POST /api/notifications/register-token` `{ fcmToken, platform }` -> stored in MySQL `user_fcm_tokens`.
2. Whenever backend creates/coalesces a notification in MySQL `notifications`:
   - If user is connected via Socket.IO: emit `notification:new` / `notification:updated` immediately.
   - Query `user_fcm_tokens WHERE user_id = ?`, call `admin.messaging().sendEachForMulticast(...)` with `android.notification.channelId = 'tolii_high_importance_channel'` + deep-link `data` payload (`type`, `notificationId`, `relatedActivityId`, `relatedChatRoomId`, `chatRoomTitle`, `isActivityGroup`).
   - Auto-prune expired/unregistered tokens (`messaging/registration-token-not-registered`, `messaging/invalid-registration-token`) from `user_fcm_tokens`.

---

## 10. Deep Links, Universal Links & Public Web Fallback

1. Replace hardcoded `tolli-app.onrender.com` across backend & app with **`PUBLIC_WEB_ORIGIN`** (e.g., `https://api.yourdomain.com` or `https://yourdomain.com`).
2. Serve dynamically from `PUBLIC_WEB_ORIGIN`:
   - `GET /.well-known/assetlinks.json` (Android `com.tolli.app`, using `ANDROID_CERT_SHA256_LIST` env var including debug + release SHA-256)
   - `GET /.well-known/apple-app-site-association` (iOS Team ID + `com.tolli.app` `/activity/*`)
   - `GET /activity/:activityId` (OpenGraph HTML + `intent://<your-host>/activity/<id>#Intent;...` + `tolii://activity/<id>` custom scheme fallback — fix old hardcoded `tolli-app.onrender.com` inside `androidIntentUrl`!).
3. Ensure SSL/HTTPS is active on your domain because Android App Links verification (`autoVerify="true"`) **requires valid HTTPS** with no redirects on `/.well-known/assetlinks.json`.

---

## 11. Hosting, Deployment & Environment Configuration

### 11.1 Hostinger Deployment Notes (`₹199` Node.js / Business Hosting vs VPS)
- **Port Binding:** Server MUST listen on `process.env.PORT || 3000` cleanly.
- **Root Directory / Entry Script:** Set `package.json` `"main": "src/server.js"` and `"scripts": { "start": "node src/server.js" }`.
- **MySQL Connection Pool:** On shared/Business hosting, tune `mysql2` pool cautiously (`connectionLimit: 10`, `waitForConnections: true`, `enableKeepAlive: true`) so you don't hit Hostinger MySQL concurrent connection caps.
- **Socket.IO Transport:** Always configure Flutter `socket_io_client` and Express Socket.IO server with `transports: ['websocket', 'polling']` so if a shared hosting reverse proxy restricts raw WebSocket upgrades, it seamlessly falls back to HTTP long-polling without failing chat!
- **Cron / Cleanup Jobs:** Schedule lightweight interval or cron cleanup in Node (guarded safely) to expire stale `HELD` bookings past `hold_expires_at_ms`, delete expired `otp_sessions`, and transition past `activities` to `'completed'` / `'expired'`.

### 11.2 Required `.env` Variables on Production Server
```env
NODE_ENV=production
PORT=3000
PUBLIC_WEB_ORIGIN=https://api.yourdomain.com

# MySQL Database
DB_HOST=127.0.0.1
DB_PORT=3306
DB_NAME=tolii_prod
DB_USER=tolii_db_user
DB_PASSWORD=REPLACE_ME
DB_POOL_LIMIT=10

# Backend Auth & Security
JWT_ACCESS_SECRET=REPLACE_64_CHAR_HEX
JWT_REFRESH_SECRET=REPLACE_64_CHAR_HEX
JWT_ACCESS_EXPIRES_IN=1d
JWT_REFRESH_EXPIRES_IN=30d
OTP_SECRET=REPLACE_RANDOM_SECRET
ENABLE_STATIC_DEMO_LOGIN=false
STATIC_LOGIN_EMAIL=tolli@gmail.com

# Firebase Admin (ONLY for Google ID token verification & FCM Push — NO Firestore)
FIREBASE_SERVICE_ACCOUNT={"type":"service_account",...}

# Email OTP Providers
SMTP_USER=tolii.team@gmail.com
SMTP_PASS=REPLACE_APP_PASSWORD
GMAIL_CLIENT_ID=
GMAIL_CLIENT_SECRET=
GMAIL_REFRESH_TOKEN=
BREVO_API_KEY=
MAILJET_API_KEY=
MAILJET_SECRET_KEY=
RESEND_API_KEY=

# Razorpay
RAZORPAY_KEY_ID=
RAZORPAY_KEY_SECRET=
RAZORPAY_WEBHOOK_SECRET=

# Media Storage (S3/R2 or persistent upload directory)
MEDIA_STORAGE_DRIVER=local_disk
UPLOAD_DIR=/home/USER/tolii-uploads
CDN_BASE_URL=https://api.yourdomain.com/uploads

# Deep Links & Store Links
ANDROID_CERT_SHA256_LIST=3E:B1:1C:...,B7:E4:88:...
APPLE_TEAM_ID=
PLAY_STORE_URL=
APP_STORE_URL=
COUNT_PENDING_IN_OVERLAP=true
TRAVEL_BUFFER_MINUTES=0
```

---

## 12. Flutter App Decoupling & Migration Checklist

Execute this checklist **after** the new Node.js + MySQL backend is deployed and passing all API tests:

1. **Create Central `ApiClient` & `SocketService` in Flutter (`lib/services/`):**
   - Replace `baseUrl = 'https://tolli-app.onrender.com'` in `otp_service.dart`, `activity_backend_service.dart`, `booking_backend_service.dart`, `deep_link_service.dart` with a single `AppEnvironment.apiBaseUrl` (`https://api.yourdomain.com`).
   - Store `accessToken` + `refreshToken` securely (`flutter_secure_storage` or encrypted prefs), auto-refresh on `401 TOKEN_EXPIRED`.
2. **Swap `AuthController` Session Flow:**
   - Email OTP: remove `FirebaseAuth.instance.signInWithCustomToken(firebaseToken)`! Instead call `/api/auth/verify-otp` -> receive Backend JWT + user profile -> route to Home or Onboarding.
   - Google Sign-In: sign in via Google + Firebase -> grab Firebase ID Token -> call `POST /api/auth/google` -> store Backend JWT + user profile.
3. **Replace All Firestore Repositories with REST + Socket.IO Calls:**
   - Remove `firestore_service.dart`, `cloud_firestore`, and `firebase_storage` from `pubspec.yaml`.
   - Convert: `UserRepository`, `UsernameRepository`, `VenueRepository`, `BookingRepository`, `ActivityRepository`, `CommunityRepository`, `NotificationRepository`.
   - Convert `ChatHubPresenter`, `ChatRoomPresenter`, `ActivitiesController`, `NotificationController` from Firestore `.snapshots()` streams to **REST initial fetch + Socket.IO real-time listeners**.
4. **Replace Hardcoded Mock Screens with API Data:**
   - `HomeScreen`: explore categories from `/api/catalog/sports`, banners from `/api/catalog/banners`, popular venues from `/api/venues?filter=popular`.
   - `InterestsScreen` & `VenuesLandingScreen`: sports list from `/api/catalog/sports`.
   - `BrowseLocationsScreen` & `SelectLocationScreen`: real venues from `/api/venues` (keep only `'venue_decide_later'` client option).
   - `ProfileScreen`: real `Active Level` & `Recent Activity` from `/api/users/me/activity-summary` (+ optional `/api/users/me/fitness-sync`).
   - `ChatHubPresenter`: discover communities from `/api/communities`.
5. **Update Native Deep Link Hosts:**
   - `android/app/src/main/AndroidManifest.xml`: add/replace `android:host="<your-new-domain>"` (keep `tolli-app.onrender.com` temporarily only if you want old shared links to still open the app during migration).
   - `ios/Runner/Runner.entitlements`: update `applinks:<your-new-domain>`.
6. **Delete Legacy Backend Artifacts from Flutter Repo:**
   - Delete `server/`, `firestore.rules`, `firebase.json`, `.firebaserc` once fully verified on production domain.

---

## 13. Mandatory Automated Test Suite Specification

The backend is NOT complete until an automated suite (e.g. `npm test` using `supertest` / HTTP against a test MySQL schema) passes 100% covering:
1. **Auth:** Email OTP request cooldown, max 5 attempts lock, valid OTP -> JWT + refresh rotation; Google token mock/verifier -> creates/links MySQL user; `401` on missing/expired JWT.
2. **User & Profile:** Atomic username claim rejects duplicate case-insensitive usernames (`409`); dynamic `activity-summary` returns real counts.
3. **Venues, Slots & Holidays:** Half-hour & multi-hour pricing computed strictly on server; holiday rejects `prepare-payment`; past/in-progress wall-clock slots rejected; blocked intervals rejected.
4. **Booking Concurrency & Webhooks:** Concurrent `prepare-payment` on overlapping court intervals lets **1 win (200)** and rejects others (`409`); HMAC verification rejects invalid signatures; duplicate Razorpay webhook `event_id` is idempotent; hold release & tiered cancellation refund math (`100%`/`50%`/`0%`).
5. **Coupons:** Flat & percentage calculation, min spend rejection, exhausted per-user usage rejection (`coupon_redemptions` inside tx).
6. **Activities & Schedule Locks:** Concurrent overlapping activity join/request allows at most 1; `pending_request` blocks overlap and decline frees lock; share-link direct join blocked (`403 INVITE_ONLY`) until host approves (`403` for non-host approver); leaving decrements count & frees schedule.
7. **Chat, Polls, Ticks & Media:** Active-only rooms filter excludes cancelled/expired; Socket.IO & REST message delivery, read receipts, poll single vs multi-select voting, multipart image upload (`200`), invalid MIME rejection (`400`).
8. **Notifications:** Host receives `join_request`; requester receives `request_accepted`/`rejected`; failed `409` creates zero notifications; chat alerts exclude sender & coalesce unread `messageCount`; read/delete enforce recipient ownership (`403`); FCM token upsert & dead-token cleanup.
9. **Deep Links & Web Fallback:** `/.well-known/assetlinks.json`, `/.well-known/apple-app-site-association`, `/api/activities/:id/public` redacts private participant PII, share attribution deduplicates visitors.

---

## 14. Ready-to-Use AI Agent Foundation Prompt

Copy and paste the prompt below directly to your backend AI agent alongside this file (`TOLII_BACKEND_ARCHITECTURE_MYSQL_SPEC.md`):

```text
You are building the standalone production Node.js + Express + MySQL 8.0 + Socket.IO backend for the TOLII mobile app, replacing all Firebase Firestore, Firebase Storage, and Render dependencies.

Read `TOLII_BACKEND_ARCHITECTURE_MYSQL_SPEC.md` completely first, then scaffold and implement the entire backend cleanly in a new project directory `tolii-backend/` following EVERY requirement in that specification:

1. Use Node.js + Express + `mysql2/promise` (InnoDB ACID transactions with `SELECT ... FOR UPDATE`) + `socket.io` + `firebase-admin` (ONLY for Google `verifyIdToken` and FCM push delivery) + `razorpay` + `multer` + `zod` + `jsonwebtoken`.
2. Create ordered SQL migration files (`001_schema.sql`, etc.) and idempotent seed scripts (`venues`, `venue_courts`, `sports_categories`, `banners`, `coupons`, `communities`, `app_configs`) covering every table, constraint, and index defined in Section 4.
3. Implement Hybrid Auth cleanly:
   - `POST /api/auth/google`: verify Firebase ID token via `firebase-admin`, upsert MySQL `users`, issue our own Backend JWT access + refresh tokens.
   - `POST /api/auth/request-otp` & `POST /api/auth/verify-otp`: 100% standalone Node + MySQL `otp_sessions` + email sender, issuing our own Backend JWT access + refresh tokens (NO Firebase Custom Tokens).
   - `POST /api/auth/refresh`, `POST /api/auth/logout`, and env-gated `POST /api/auth/static-login`.
4. Implement ALL REST APIs in Section 5 and Socket.IO events in Section 6, preserving ALL concurrency locks, booking holds, Razorpay HMAC + idempotent webhooks, schedule overlap validation, share-link host approval guard, coalesced notifications, WhatsApp-style chat system pills/ticks/polls/media/location, and deep link routes (`/.well-known/*`, `/activity/:id`).
5. Make every catalog/UI dataset dynamic via MySQL (`sports_categories`, `banners`, `venues`, `venue_courts`, `coupons`, `communities`, `user_daily_fitness`, `activity-summary`), avoiding all hardcoded production mock arrays inside routes.
6. Ensure clean environment configuration for our own domain & server (`process.env.PORT || 3000`, `PUBLIC_WEB_ORIGIN`, configurable media storage driver for R2/S3 or persistent local disk).
7. Write a comprehensive automated integration & concurrency test suite covering all scenarios in Section 13, run every test against MySQL, and fix any failures until 100% pass.

Start by inspecting my environment/answers (ask if DB credentials, domain, or storage driver aren't configured in `.env`), then build module-by-module cleanly.
```

---

## 15. Questions Prompt to Send Your Backend Developer / Infra Lead

Send these exact questions to your backend developer / infra person — their answers give the AI agent everything needed to configure production deployment on the first pass:

```text
Hi, we are setting up the standalone TOLII Node.js + Express + MySQL + Socket.IO backend on our own hosting & domain (replacing Firebase Firestore/Storage and Render). Please confirm these exact details before coding & deployment:

1. Domain & Subdomain URL:
   - What exact HTTPS domain/subdomain will host this API & deep links? (e.g., https://api.yourdomain.com or https://yourdomain.com)
   - Is SSL (HTTPS) active on that domain for Android App Links (/.well-known/assetlinks.json) and Razorpay Webhooks?

2. Hosting Plan & Runtime Limits (Hostinger ₹199 Node.js / VPS):
   - Are we deploying on Hostinger shared Business Web Hosting (managed Node.js hPanel) or a Hostinger KVM VPS?
   - Does the plan allow persistent long-lived WebSocket connections (Socket.IO) and background timers, or should Socket.IO enable HTTP long-polling fallback?
   - What Node.js version is selected (Node 20 LTS or 22 LTS)?

3. MySQL Database Details:
   - Is MySQL 8.0+ hosted locally on the same server (127.0.0.1) or remote managed MySQL?
   - What is the max concurrent MySQL connection limit (`connectionLimit`) allowed on our plan?
   - Do we have a separate test database schema for running automated integration tests safely?

4. Media File Storage (Chat Photos/Videos, Profile Photos, Venue/Banner Images):
   - Where should uploaded media live persistently?
     Option A: Cloudflare R2 / AWS S3 bucket (recommended so files survive Git redeploys & scale cleanly).
     Option B: Hostinger persistent directory outside the app deploy folder (please share exact writable directory path & max upload size allowed by proxy).

5. Third-Party Keys & Production Config:
   - Razorpay: Are we launching with Test keys (`rzp_test_*`) or Live keys (`rzp_live_*`), and will you update the Razorpay Webhook URL to our new domain?
   - Email OTP: Which primary email provider should stay active (`Gmail OAuth2` / `Gmail App Password` / `Brevo` / `Resend`)?
   - Firebase Admin JSON: Confirm we keep the existing `serviceAccountKey` ONLY for verifying Google Sign-In ID tokens and sending FCM push notifications.
   - Admin Panel: Do you also want `/api/admin/*` routes + React Admin web dashboard built in Phase 2 (for managing Venues, Courts, Holidays, Coupons, Banners, Communities & Sports)?
```
