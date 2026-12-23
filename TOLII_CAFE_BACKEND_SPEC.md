# TOLII — Café Discovery, Offers & Owner Portal Backend Specification

> **Target Backend Repo:** Standalone `tolii-backend` (Node.js + Express + MySQL 8.0) at `https://api.tolii.in`  
> **Payment Mode:** Razorpay **Test Mode** (`rzp_test_...`) — **Never** trust client-supplied prices or payment status.  
> **Out of Scope:** Table booking and food delivery are explicitly excluded.

---

## 1. MySQL 8.0 Database Schema (`002_cafes_module.sql`)

```sql
CREATE TABLE cafes (
  id VARCHAR(36) PRIMARY KEY,
  owner_user_id VARCHAR(36) NOT NULL,
  name VARCHAR(160) NOT NULL,
  slug VARCHAR(180) NOT NULL UNIQUE,
  category VARCHAR(80) NOT NULL,
  short_description VARCHAR(280) DEFAULT '',
  about TEXT,
  city VARCHAR(100) NOT NULL,
  area VARCHAR(120) DEFAULT '',
  address VARCHAR(320) NOT NULL,
  latitude DECIMAL(10, 7) NOT NULL,
  longitude DECIMAL(10, 7) NOT NULL,
  opening_hours VARCHAR(180) DEFAULT '',
  is_open_now TINYINT(1) DEFAULT 1,
  phone VARCHAR(40) DEFAULT '',
  email VARCHAR(160),
  instagram_handle VARCHAR(80),
  website VARCHAR(255),
  cover_image_url VARCHAR(512) DEFAULT '',
  gallery_urls JSON,
  facilities JSON,
  average_cost_for_two_rupees INT DEFAULT 0,
  rating DECIMAL(3, 2) DEFAULT 0.00,
  review_count INT DEFAULT 0,
  is_active TINYINT(1) DEFAULT 1,
  is_verified TINYINT(1) DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX idx_cafes_city_active (city, is_active),
  INDEX idx_cafes_category (category),
  INDEX idx_cafes_owner (owner_user_id),
  FOREIGN KEY (owner_user_id) REFERENCES users(id)
) ENGINE=InnoDB;

CREATE TABLE cafe_staff (
  id VARCHAR(36) PRIMARY KEY,
  cafe_id VARCHAR(36) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  role ENUM('OWNER', 'MANAGER', 'STAFF') NOT NULL DEFAULT 'STAFF',
  is_active TINYINT(1) DEFAULT 1,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_cafe_staff (cafe_id, user_id),
  FOREIGN KEY (cafe_id) REFERENCES cafes(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE cafe_menu_items (
  id VARCHAR(36) PRIMARY KEY,
  cafe_id VARCHAR(36) NOT NULL,
  name VARCHAR(160) NOT NULL,
  description VARCHAR(400) DEFAULT '',
  category ENUM('coffee','beverages','food','bakery','desserts','combos') NOT NULL DEFAULT 'food',
  price_paise INT NOT NULL CHECK (price_paise > 0),
  image_url VARCHAR(512),
  is_veg TINYINT(1) DEFAULT 1,
  is_available TINYINT(1) DEFAULT 1,
  is_bestseller TINYINT(1) DEFAULT 0,
  display_order INT DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX idx_menu_cafe (cafe_id, is_available),
  FOREIGN KEY (cafe_id) REFERENCES cafes(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE cafe_offers (
  id VARCHAR(36) PRIMARY KEY,
  cafe_id VARCHAR(36) NOT NULL,
  title VARCHAR(180) NOT NULL,
  description TEXT,
  badge_text VARCHAR(60) DEFAULT '',
  offer_type ENUM('percent_off','flat_off','bogo','freebie','paid_voucher') NOT NULL,
  discount_percent INT DEFAULT 0,
  discount_flat_paise INT DEFAULT 0,
  min_bill_paise INT DEFAULT 0,
  price_paise INT NOT NULL DEFAULT 0 CHECK (price_paise >= 0),
  original_value_paise INT DEFAULT 0,
  max_total_claims INT DEFAULT 0,
  claimed_count INT DEFAULT 0,
  per_user_limit INT DEFAULT 1,
  valid_from DATETIME NULL,
  valid_until DATETIME NULL,
  terms_and_conditions TEXT,
  is_active TINYINT(1) DEFAULT 1,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX idx_offers_cafe_active (cafe_id, is_active),
  FOREIGN KEY (cafe_id) REFERENCES cafes(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE cafe_coupons (
  id VARCHAR(36) PRIMARY KEY,
  cafe_id VARCHAR(36) NOT NULL,
  offer_id VARCHAR(36) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  redemption_code VARCHAR(32) NOT NULL UNIQUE,
  qr_payload VARCHAR(255) NOT NULL UNIQUE,
  status ENUM('PENDING_PAYMENT','ACTIVE','REDEEMED','EXPIRED','CANCELLED','REFUNDED') NOT NULL DEFAULT 'PENDING_PAYMENT',
  amount_paid_paise INT NOT NULL DEFAULT 0,
  razorpay_order_id VARCHAR(80) UNIQUE,
  razorpay_payment_id VARCHAR(80),
  claimed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  expires_at DATETIME NULL,
  redeemed_at DATETIME NULL,
  redeemed_by_staff_id VARCHAR(36) NULL,
  INDEX idx_coupons_user (user_id, status),
  INDEX idx_coupons_cafe (cafe_id, status),
  FOREIGN KEY (cafe_id) REFERENCES cafes(id),
  FOREIGN KEY (offer_id) REFERENCES cafe_offers(id),
  FOREIGN KEY (user_id) REFERENCES users(id)
) ENGINE=InnoDB;

CREATE TABLE cafe_reviews (
  id VARCHAR(36) PRIMARY KEY,
  cafe_id VARCHAR(36) NOT NULL,
  user_id VARCHAR(36) NOT NULL,
  rating TINYINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment TEXT NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_cafe_user_review (cafe_id, user_id),
  FOREIGN KEY (cafe_id) REFERENCES cafes(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
```

---

## 2. REST API Endpoints

### Public / Discovery
| Method | Path | Auth | Notes |
|---|---|---|---|
| `GET` | `/api/cafes` | Optional | Query: `city`, `category`, `search`, `filter` (`nearby`\|`top_rated`\|`has_offers`\|`open_now`), `sort`, `lat`, `lng`. Returns `{ success, cafes: [...] }`. |
| `GET` | `/api/cafes/:cafeId` | Optional | Returns `{ success, cafe: { ..., menuItems, offers, reviews } }`. |
| `POST` | `/api/cafes/:cafeId/reviews` | JWT | Upserts review, recomputes `cafes.rating` & `review_count` inside a MySQL transaction. |

### Offers, Coupons & Razorpay Test Mode Payments
| Method | Path | Auth | Notes |
|---|---|---|---|
| `POST` | `/api/cafe-offers/:offerId/prepare` | JWT | Locks `cafe_offers` row (`FOR UPDATE`). Checks `is_active`, validity window, `max_total_claims`, and `per_user_limit`. Computes `price_paise` strictly from DB. If `0`, inserts `ACTIVE` coupon immediately (`isFreeClaim: true`). If `>0`, inserts `PENDING_PAYMENT` coupon, creates Razorpay order in Test Mode, and returns `{ couponId, razorpayOrderId, amountPaise, keyId, currency: 'INR' }`. |
| `POST` | `/api/cafe-payments/verify` | JWT | Verifies `HMAC-SHA256(razorpay_order_id + '|' + razorpay_payment_id, RAZORPAY_KEY_SECRET)` using `crypto.timingSafeEqual`. Inside a transaction, transitions `PENDING_PAYMENT` -> `ACTIVE`, increments `claimed_count`, and returns `{ success, coupon }`. |
| `POST` | `/api/cafe-coupons/:couponId/cancel-pending` | JWT | Marks owner's unpaid `PENDING_PAYMENT` coupon as `CANCELLED`. |
| `GET` | `/api/cafe-coupons/me` | JWT | Optional `?status=ACTIVE\|REDEEMED\|EXPIRED`. Returns user's coupons joined with café & offer details. |
| `POST` | `/api/webhooks/razorpay` | Raw HMAC | Reconcile `payment.captured` / `payment.failed` events idempotently via `processed_webhooks`. |

### Separate Authorized Café Owner / Staff Portal
All routes require `verifyJwt` + `requireCafeStaffRole(cafeId)` checking `cafes.owner_user_id = req.user.id` OR active row in `cafe_staff`.

| Method | Path | Notes |
|---|---|---|
| `GET` | `/api/cafe-owner/cafes` | Returns cafés where current user is owner or active staff (`403` if none / unauthorized). |
| `GET` | `/api/cafe-owner/cafes/:cafeId/summary` | Returns `{ totalActiveOffers, totalCouponsIssued, totalCouponsRedeemed, totalRevenuePaise, totalMenuItems }`. |
| `PATCH` | `/api/cafe-owner/cafes/:cafeId` | Updates café details, hours, contact, photos & facilities. |
| `POST` | `/api/cafe-owner/cafes/:cafeId/menu` | Creates menu item (`price_paise > 0`). |
| `PATCH` | `/api/cafe-owner/cafes/:cafeId/menu/:itemId` | Updates menu item. |
| `DELETE` | `/api/cafe-owner/cafes/:cafeId/menu/:itemId` | Deletes menu item. |
| `POST` | `/api/cafe-owner/cafes/:cafeId/offers` | Creates offer (`price_paise >= 0`). |
| `PATCH` | `/api/cafe-owner/cafes/:cafeId/offers/:offerId` | Updates / pauses offer. |
| `DELETE` | `/api/cafe-owner/cafes/:cafeId/offers/:offerId` | Soft-deletes or deletes offer. |
| `GET` | `/api/cafe-owner/cafes/:cafeId/coupons` | Lists coupons issued for this café (excluding sensitive payment secrets). |
| `POST` | `/api/cafe-owner/cafes/:cafeId/coupons/verify` | Preview lookup by `code` (either `redemption_code` or `qr_payload`). Rejects wrong café, expired, pending, or already-redeemed coupons. |
| `POST` | `/api/cafe-owner/cafes/:cafeId/coupons/redeem` | **Atomic** `SELECT ... FOR UPDATE` on `cafe_coupons`: validates `status = 'ACTIVE'` and `cafe_id = :cafeId` and not expired, updates `status = 'REDEEMED'`, `redeemed_at = NOW()`, `redeemed_by_staff_id = req.user.id`. Prevents double redemption under concurrent scans. |


---

## 3. Outings & Unified Discovery Extension (`003_outings_and_admin.sql`)

```sql
ALTER TABLE cafes ADD COLUMN tags JSON NULL AFTER facilities;

ALTER TABLE cafe_menu_items
  MODIFY COLUMN category ENUM(
    'coffee','tea','cold_drinks','snacks','pizza_burgers','desserts','meals','special_items'
  ) NOT NULL DEFAULT 'snacks',
  ADD COLUMN discounted_price_paise INT NULL AFTER price_paise,
  ADD COLUMN offer_label VARCHAR(80) NULL AFTER discounted_price_paise;

CREATE TABLE outing_places (
  id VARCHAR(36) PRIMARY KEY,
  name VARCHAR(160) NOT NULL,
  category VARCHAR(80) NOT NULL,
  kind ENUM('place','activity') NOT NULL DEFAULT 'place',
  short_description VARCHAR(280) DEFAULT '',
  description TEXT,
  city VARCHAR(100) NOT NULL,
  area VARCHAR(120) DEFAULT '',
  address VARCHAR(320) NOT NULL,
  latitude DECIMAL(10, 7) NOT NULL,
  longitude DECIMAL(10, 7) NOT NULL,
  cover_image_url VARCHAR(512) DEFAULT '',
  gallery_urls JSON,
  things_to_do JSON,
  facilities JSON,
  best_time_to_visit VARCHAR(160) DEFAULT '',
  rating DECIMAL(3, 2) DEFAULT 0.00,
  review_count INT DEFAULT 0,
  is_featured TINYINT(1) DEFAULT 0,
  is_active TINYINT(1) DEFAULT 1,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX idx_outings_city_active (city, is_active),
  INDEX idx_outings_category (category)
) ENGINE=InnoDB;
```

### Outings Endpoints
| Method | Path | Auth | Notes |
|---|---|---|---|
| `GET` | `/api/outings` | Optional | Query: `city`, `category`, `search`, `filter` (`places`\|`activities`\|`popular`\|`nearby`\|`top_rated`), `lat`, `lng`. Returns `{ success, outings: [...] }` with `upcomingActivityCount` aggregated from the existing `activities` table. |
| `GET` | `/api/outings/:outingId` | Optional | Returns `{ success, outing: { ..., reviews } }`. |

### TOLII Admin Endpoints (Role: `ADMIN`)
- `POST/PATCH/DELETE /api/admin/cafes`, `/api/admin/cafes/:id/menu`, `/api/admin/cafes/:id/offers`
- `POST/PATCH/DELETE /api/admin/outings`
- `GET /api/admin/coupons` (claims & redemption audit log across all cafés)
- `POST /api/admin/cafes/:id/feature` & `POST /api/admin/outings/:id/feature`
- `DELETE /api/admin/reviews/:type/:id` (review moderation)
