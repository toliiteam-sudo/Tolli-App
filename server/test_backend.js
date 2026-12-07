const http = require('http');
const crypto = require('crypto');

// Configure test environment secrets before requiring server
process.env.NODE_ENV = 'test';
process.env.RAZORPAY_KEY_ID = process.env.RAZORPAY_KEY_ID || 'rzp_test_MOCK_SUITE_KEY';
process.env.RAZORPAY_KEY_SECRET = process.env.RAZORPAY_KEY_SECRET || 'test_secret_for_suite_2026';
process.env.RAZORPAY_WEBHOOK_SECRET = process.env.RAZORPAY_WEBHOOK_SECRET || 'test_webhook_secret_for_suite_2026';

const app = require('./index');

const SECRET_KEY = process.env.RAZORPAY_KEY_SECRET;
const WEBHOOK_SECRET = process.env.RAZORPAY_WEBHOOK_SECRET;

let BASE_URL = '';

function makeRequest(method, path, body = null, headers = {}) {
  return new Promise((resolve, reject) => {
    const url = new URL(path, BASE_URL);
    const options = {
      method,
      hostname: url.hostname,
      port: url.port,
      path: url.pathname + url.search,
      headers: {
        'Content-Type': 'application/json',
        ...headers,
      },
    };

    const req = http.request(options, (res) => {
      let data = '';
      res.on('data', chunk => data += chunk);
      res.on('end', () => {
        try {
          const parsed = data ? JSON.parse(data) : {};
          resolve({ statusCode: res.statusCode, body: parsed, rawData: data });
        } catch (e) {
          resolve({ statusCode: res.statusCode, body: data });
        }
      });
    });

    req.on('error', reject);
    if (body) {
      const payload = typeof body === 'string' ? body : JSON.stringify(body);
      req.write(payload);
    }
    req.end();
  });
}

async function runBackendTests() {
  console.log('====================================================');
  console.log('🧪 RUNNING NODE BACKEND INTEGRATION TEST SUITE');
  console.log('   Security, Webhooks, Razorpay & Overlap Validation');
  console.log('====================================================\n');

  let passed = 0;
  let failed = 0;

  function assert(condition, testName) {
    if (condition) {
      console.log(` ✅ PASS: ${testName}`);
      passed++;
    } else {
      console.error(` ❌ FAIL: ${testName}`);
      failed++;
    }
  }

  // Start self-contained HTTP server on an ephemeral port
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => {
      const port = s.address().port;
      BASE_URL = `http://127.0.0.1:${port}`;
      console.log(`[TEST RUNNER] ephemeral server listening at ${BASE_URL}\n`);
      resolve(s);
    });
  });

  try {
    const engine = app._bookingEngine;
    const futureDt = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
    const futureDate = futureDt.toISOString().split('T')[0];
    const futureDate2 = new Date(Date.now() + 8 * 24 * 60 * 60 * 1000).toISOString().split('T')[0];
    const couponFutureDate = new Date(Date.now() + 10 * 24 * 60 * 60 * 1000).toISOString().split('T')[0];

    // Test 1: Health Check
    const health = await makeRequest('GET', '/');
    assert(health.statusCode === 200 && health.body.status === 'online', '1. Server Health Endpoint (GET /)');

    // Test 2: Selecting a 10:30 AM start time for 30 minutes
    const prep30Min = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_test_30m',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_pickleball_1', // Rate: 60000 paise/hr (₹600)
      sportId: 'Pickleball',
      bookingDate: futureDate,
      startTime: '10:30 AM',
      endTime: '11:00 AM',
      durationMinutes: 30,
    });
    assert(
      prep30Min.statusCode === 200 &&
      prep30Min.body.success &&
      prep30Min.body.amountPaise === 30000,
      '2. 30-minute Booking at 10:30 AM with correct half-hour price (30,000 paise / ₹300)'
    );

    // Test 3: Booking for 1 hour
    const prep1Hr = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_test_1hr',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_pickleball_1',
      sportId: 'Pickleball',
      bookingDate: futureDate,
      startTime: '02:00 PM',
      endTime: '03:00 PM',
      durationMinutes: 60,
    });
    assert(
      prep1Hr.statusCode === 200 &&
      prep1Hr.body.success &&
      prep1Hr.body.amountPaise === 60000,
      '3. 1-Hour Booking (2:00 PM–3:00 PM) with standard rate: 60,000 paise (₹600)'
    );

    // Test 4: Booking for 2 hours (120 minutes)
    const prep2Hr = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_test_2hr',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1', // Rate: 80000 paise/hr (₹800)
      sportId: 'Box Cricket',
      bookingDate: futureDate,
      startTime: '10:30 AM',
      endTime: '12:30 PM',
      durationMinutes: 120,
    });
    assert(
      prep2Hr.statusCode === 200 &&
      prep2Hr.body.success &&
      prep2Hr.body.amountPaise === 160000,
      '4. 2-Hour Consecutive Booking (10:30 AM–12:30 PM) with trusted server price: 160,000 paise (₹1,600)'
    );
    const booking2HrId = prep2Hr.body.bookingId;
    const order2HrId = prep2Hr.body.razorpayOrderId;

    // Test 5: Booking ending exactly at venue closing time (11:00 PM for Sidsar Arena)
    const prepClosingExact = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_test_close_exact',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      sportId: 'Box Cricket',
      bookingDate: futureDate,
      startTime: '10:00 PM',
      endTime: '11:00 PM',
      durationMinutes: 60,
    });
    assert(
      prepClosingExact.statusCode === 200 && prepClosingExact.body.success,
      '5. Booking ending exactly at venue closing time (10:00 PM - 11:00 PM) is allowed'
    );

    // Test 6: Booking extending beyond venue closing time (10:30 PM for 1 hour -> 11:30 PM)
    const prepExceedClose = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_test_exceed_close',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      sportId: 'Box Cricket',
      bookingDate: futureDate,
      startTime: '10:30 PM',
      endTime: '11:30 PM',
      durationMinutes: 60,
    });
    assert(
      prepExceedClose.statusCode === 400 && !prepExceedClose.body.success,
      '6. Reject booking extending beyond venue closing time (HTTP 400)'
    );

    // Test 7: Overlapping active hold rejection
    const holdOverlap = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_other_intruder',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      sportId: 'Box Cricket',
      bookingDate: futureDate,
      startTime: '11:00 AM',
      endTime: '12:00 PM',
      durationMinutes: 60,
    });
    assert(
      holdOverlap.statusCode === 409 && !holdOverlap.body.success,
      '7. Reject overlapping request inside active 10-minute hold (HTTP 409 Conflict)'
    );

    // Test 8: Security - Reject missing payment signature
    const missingSig = await makeRequest('POST', '/api/payments/verify', {
      bookingId: booking2HrId,
      razorpayOrderId: order2HrId,
      razorpayPaymentId: 'pay_test_missing_sig',
    });
    assert(
      missingSig.statusCode === 400 && !missingSig.body.success,
      '8. Security: Reject payment verification request when signature is missing (HTTP 400)'
    );

    // Test 9: Security - Reject invalid payment signature
    const invalidSig = await makeRequest('POST', '/api/payments/verify', {
      bookingId: booking2HrId,
      razorpayOrderId: order2HrId,
      razorpayPaymentId: 'pay_test_invalid_sig',
      razorpaySignature: 'bad_signature_forged_hash_123',
    });
    assert(
      invalidSig.statusCode === 400 && !invalidSig.body.success,
      '9. Security: Reject invalid payment signature via constant-time verification (HTTP 400)'
    );

    // Test 10: Security - Reject mismatched order ID
    const mismatchedOrder = await makeRequest('POST', '/api/payments/verify', {
      bookingId: booking2HrId,
      razorpayOrderId: 'order_wrong_fake_9999',
      razorpayPaymentId: 'pay_test_mismatched',
      razorpaySignature: crypto.createHmac('sha256', SECRET_KEY).update('order_wrong_fake_9999|pay_test_mismatched').digest('hex'),
    });
    assert(
      mismatchedOrder.statusCode === 400 && !mismatchedOrder.body.success,
      '10. Security: Reject mismatched Razorpay order ID (HTTP 400)'
    );

    // Test 11: Confirm booking with authentic valid signature
    const payment2HrId = 'pay_2hr_' + crypto.randomBytes(6).toString('hex');
    const validSignature = crypto.createHmac('sha256', SECRET_KEY)
      .update(`${order2HrId}|${payment2HrId}`)
      .digest('hex');

    const verifyRes = await makeRequest('POST', '/api/payments/verify', {
      bookingId: booking2HrId,
      razorpayOrderId: order2HrId,
      razorpayPaymentId: payment2HrId,
      razorpaySignature: validSignature,
    });
    assert(
      verifyRes.statusCode === 200 &&
      verifyRes.body.success &&
      verifyRes.body.booking.bookingStatus === 'CONFIRMED',
      '11. Payment verification with valid signature confirms booking (HTTP 200)'
    );

    // Test 12: Idempotent repeat verification returns confirmed without error
    const repeatVerify = await makeRequest('POST', '/api/payments/verify', {
      bookingId: booking2HrId,
      razorpayOrderId: order2HrId,
      razorpayPaymentId: payment2HrId,
      razorpaySignature: validSignature,
    });
    assert(
      repeatVerify.statusCode === 200 && repeatVerify.body.success,
      '12. Idempotency: Repeated verification call with same payment ID safely succeeds (HTTP 200)'
    );

    // Test 13: Overlapping confirmed booking rejection across partial intervals
    const confirmedOverlap = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_overlap_boundary',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      sportId: 'Box Cricket',
      bookingDate: futureDate,
      startTime: '12:00 PM',
      endTime: '01:00 PM',
      durationMinutes: 60,
    });
    assert(
      confirmedOverlap.statusCode === 409 && !confirmedOverlap.body.success,
      '13. Reject partial interval overlap with confirmed booking (HTTP 409)'
    );

    // Test 14: Two concurrent requests for overlapping intervals
    const concurrentA = makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_conc_A',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_pickleball_1',
      sportId: 'Pickleball',
      bookingDate: futureDate,
      startTime: '04:00 PM',
      endTime: '06:00 PM',
      durationMinutes: 120,
    });
    const concurrentB = makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_conc_B',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_pickleball_1',
      sportId: 'Pickleball',
      bookingDate: futureDate,
      startTime: '05:00 PM',
      endTime: '07:00 PM',
      durationMinutes: 120,
    });
    const [resA, resB] = await Promise.all([concurrentA, concurrentB]);
    const onePassedOneFailed =
      (resA.statusCode === 200 && resB.statusCode === 409) ||
      (resB.statusCode === 200 && resA.statusCode === 409);
    assert(
      onePassedOneFailed,
      '14. Concurrency: Exactly one concurrent overlapping request succeeds (200), other is rejected (409)'
    );

    // Test 15: Release Hold safely on payment cancellation
    const winningBookingId = resA.statusCode === 200 ? resA.body.bookingId : resB.body.bookingId;
    const releaseRes = await makeRequest('POST', `/api/bookings/${winningBookingId}/release-hold`);
    assert(
      releaseRes.statusCode === 200 && releaseRes.body.success,
      '15. Release hold endpoint frees held interval on cancellation'
    );

    // Test 16: Released interval is now available again
    const rebookRes = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_rebook_after_release',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_pickleball_1',
      sportId: 'Pickleball',
      bookingDate: futureDate,
      startTime: '04:00 PM',
      endTime: '05:30 PM',
      durationMinutes: 90,
    });
    assert(
      rebookRes.statusCode === 200 && rebookRes.body.success,
      '16. Previously held interval is immediately re-bookable after release'
    );

    // Test 17: Webhook - Reject missing X-Razorpay-Signature header
    const webhookMissingSig = await makeRequest('POST', '/api/webhooks/razorpay', {
      event: 'payment.captured',
    });
    assert(
      webhookMissingSig.statusCode === 400 && webhookMissingSig.body.status === 'missing_signature',
      '17. Webhook Security: Reject webhook request missing X-Razorpay-Signature header (HTTP 400)'
    );

    // Test 18: Webhook - Reject invalid signature
    const webhookInvalidSig = await makeRequest('POST', '/api/webhooks/razorpay', {
      event: 'payment.captured',
    }, {
      'X-Razorpay-Signature': 'invalid_forged_webhook_signature',
    });
    assert(
      webhookInvalidSig.statusCode === 400 && webhookInvalidSig.body.status === 'invalid_signature',
      '18. Webhook Security: Reject webhook request with invalid signature (HTTP 400)'
    );

    // Test 19: Webhook - Valid signature processing payment.captured
    const webhookOrderId = rebookRes.body.razorpayOrderId;
    const webhookPaymentId = 'pay_hook_' + crypto.randomBytes(6).toString('hex');
    const webhookEventId = 'evt_' + crypto.randomBytes(6).toString('hex');
    const webhookPayload = JSON.stringify({
      id: webhookEventId,
      event: 'payment.captured',
      payload: {
        payment: {
          entity: {
            id: webhookPaymentId,
            order_id: webhookOrderId,
            status: 'captured',
          }
        }
      }
    });

    const validWebhookSig = crypto.createHmac('sha256', WEBHOOK_SECRET)
      .update(webhookPayload)
      .digest('hex');

    const webhookRes = await makeRequest('POST', '/api/webhooks/razorpay', webhookPayload, {
      'X-Razorpay-Signature': validWebhookSig,
    });
    assert(
      webhookRes.statusCode === 200 && webhookRes.body.status === 'ok',
      '19. Webhook: Valid signed webhook confirms booking on payment.captured (HTTP 200)'
    );

    // Test 20: Webhook - Idempotent deduplication rejects repeated event ID
    const duplicateWebhookRes = await makeRequest('POST', '/api/webhooks/razorpay', webhookPayload, {
      'X-Razorpay-Signature': validWebhookSig,
    });
    assert(
      duplicateWebhookRes.statusCode === 200 && duplicateWebhookRes.body.status === 'already_processed',
      '20. Webhook Idempotency: Duplicate webhook event delivery is safely recognized as already_processed'
    );

    // Test 21: Cancellation & Refund Processing
    const cancelRes = await makeRequest('POST', `/api/bookings/${booking2HrId}/cancel`, {
      userId: 'user_test_2hr',
    });
    assert(
      cancelRes.statusCode === 200 && cancelRes.body.success,
      '21. Booking cancellation & refund calculation'
    );

    // ==========================================
    // COUPON SYSTEM & SLOT BLOCKING TESTS
    // ==========================================

    // Test 22: GET /api/coupons returns configured offers
    const couponsListRes = await makeRequest('GET', '/api/coupons?amountPaise=80000');
    assert(
      couponsListRes.statusCode === 200 &&
      couponsListRes.body.success &&
      Array.isArray(couponsListRes.body.coupons) &&
      couponsListRes.body.coupons.length >= 4,
      '22. GET /api/coupons returns configured promotions with eligibility evaluated'
    );

    // Test 23: POST /api/coupons/validate accepts valid coupon (TOLII150)
    const validateToli150 = await makeRequest('POST', '/api/coupons/validate', {
      code: 'TOLII150',
      amountPaise: 80000,
    });
    assert(
      validateToli150.statusCode === 200 &&
      validateToli150.body.isEligible === true &&
      validateToli150.body.discountPaise === 15000 &&
      validateToli150.body.finalPayablePaise === 65000,
      '23. Coupon Validation: Valid flat coupon (TOLII150) calculates exact 15,000 paise (₹150) discount'
    );

    // Test 24: POST /api/coupons/validate evaluates percentage coupon (PLAYSPORTS20)
    const validatePct = await makeRequest('POST', '/api/coupons/validate', {
      code: 'PLAYSPORTS20',
      amountPaise: 80000,
    });
    assert(
      validatePct.statusCode === 200 &&
      validatePct.body.isEligible === true &&
      validatePct.body.discountPaise === 16000 && // 20% of 80000 = 16000 paise (₹160)
      validatePct.body.finalPayablePaise === 64000,
      '24. Coupon Validation: Percentage coupon (PLAYSPORTS20) calculates 20% discount (16,000 paise)'
    );

    // Test 25: POST /api/coupons/validate rejects invalid/non-existent coupon
    const validateBogus = await makeRequest('POST', '/api/coupons/validate', {
      code: 'FAKEPROMO99',
      amountPaise: 80000,
    });
    assert(
      validateBogus.statusCode === 400 && validateBogus.body.isEligible === false,
      '25. Coupon Validation: Non-existent coupon code is rejected (HTTP 400)'
    );

    // Test 26: POST /api/coupons/validate rejects coupon when minBookingPaise is not met
    const validateMinReq = await makeRequest('POST', '/api/coupons/validate', {
      code: 'CRICKET100', // min booking: 70000 paise
      amountPaise: 50000, // only 50000 paise
    });
    assert(
      validateMinReq.statusCode === 400 && validateMinReq.body.isEligible === false,
      '26. Coupon Validation: Ineligible booking below minimum required amount is rejected (HTTP 400)'
    );

    // Test 27: POST /api/bookings/prepare-payment with coupon applies discount to order
    const couponBookingRes = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_coupon_tester',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      bookingDate: couponFutureDate,
      startTime: '04:00 PM',
      endTime: '05:00 PM',
      durationMinutes: 60,
      pricePaise: 80000,
      hourlyRatePaise: 80000,
      couponCode: 'TOLII150',
    });
    assert(
      couponBookingRes.statusCode === 200 &&
      couponBookingRes.body.discountPaise === 15000 &&
      couponBookingRes.body.amountPaise === 65000 &&
      couponBookingRes.body.appliedCouponCode === 'TOLII150',
      '27. Checkout: Razorpay order created for server-discounted amount (65,000 paise)'
    );

    // Confirm the coupon booking
    const couponBookingId = couponBookingRes.body.bookingId;
    const couponOrderId = couponBookingRes.body.razorpayOrderId;
    const couponPayId = 'pay_coup_' + crypto.randomBytes(6).toString('hex');
    const couponSig = crypto.createHmac('sha256', SECRET_KEY)
      .update(`${couponOrderId}|${couponPayId}`)
      .digest('hex');

    const couponConfirmRes = await makeRequest('POST', '/api/payments/verify', {
      bookingId: couponBookingId,
      razorpayOrderId: couponOrderId,
      razorpayPaymentId: couponPayId,
      razorpaySignature: couponSig,
      userId: 'user_coupon_tester',
    });
    assert(
      couponConfirmRes.statusCode === 200 && couponConfirmRes.body.success,
      '28. Payment Verification: Booking confirmed with coupon details saved'
    );

    // Test 29: Per-user usage limit prevents reusing TOLII150 (usageLimitPerUser: 1)
    const reuseCouponRes = await makeRequest('POST', '/api/coupons/validate', {
      code: 'TOLII150',
      userId: 'user_coupon_tester',
      amountPaise: 80000,
    });
    assert(
      reuseCouponRes.statusCode === 400 && reuseCouponRes.body.isEligible === false,
      '29. Coupon Security: Per-user usage limit rejects exhausted coupon reuse'
    );

    // Test 30: Permanent Slot Blocking - Availability query reflects confirmed slot as booked
    const availabilityRes = await makeRequest(
      'GET',
      `/api/bookings/availability?courtId=court_sidsar_cricket_1&date=${couponFutureDate}`
    );
    assert(
      availabilityRes.statusCode === 200 &&
      availabilityRes.body.bookings.some(b => b.bookingId === couponBookingId && b.bookingStatus === 'CONFIRMED') &&
      availabilityRes.body.slots.some(s => s.startTime === '04:00 PM' && s.status === 'BOOKED'),
      '30. Permanent Slot Blocking: GET /api/bookings/availability returns confirmed slot as permanently booked'
    );

    // Test 31: Overlapping request for another user on the same court/date/interval is rejected
    const overlapAttempt = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_other_competitor',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      bookingDate: couponFutureDate,
      startTime: '04:30 PM', // Partial overlap with 04:00 PM - 05:00 PM
      durationMinutes: 60,
      pricePaise: 80000,
    });
    assert(
      overlapAttempt.statusCode === 409,
      '31. Permanent Slot Blocking: Future overlapping request on confirmed slot is rejected (HTTP 409 Conflict)'
    );

    // Test 32: Different court on the same date and time interval is NOT blocked
    const diffCourtBooking = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_other_competitor',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_pickleball_1', // Different court!
      bookingDate: couponFutureDate,
      startTime: '04:00 PM',
      durationMinutes: 60,
      pricePaise: 60000,
      hourlyRatePaise: 60000,
    });
    assert(
      diffCourtBooking.statusCode === 200 && diffCourtBooking.body.success,
      '32. Isolation: Different court on the exact same date and time interval is available and allowed'
    );

    // Test 33: Different date on the same court and time interval is NOT blocked
    const diffDateBooking = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_other_competitor',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      bookingDate: futureDate2, // Different date!
      startTime: '04:00 PM',
      durationMinutes: 60,
      pricePaise: 80000,
      hourlyRatePaise: 80000,
    });
    assert(
      diffDateBooking.statusCode === 200 && diffDateBooking.body.success,
      '33. Isolation: Different date on the same court and time interval is available and allowed'
    );

    // ==========================================
    // TIMEZONE, PAST/IN-PROGRESS SLOTS, HOLIDAYS, BLOCKS & CONCURRENCY STRESS TESTS
    // ==========================================

    // Test 34: Past Date & In-Progress / Morning Slot Enforcement at 7:00 PM IST
    const ist7PmMs = engine.zonedWallTimeToEpochMs(futureDate, 19 * 60, 'Asia/Kolkata', 330);
    const availAt7Pm = await engine.computeAvailabilityForCourtDate({
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      dateStr: futureDate,
      nowMsOverride: ist7PmMs,
    });
    const morningSlot7Pm = availAt7Pm.slots.find(s => s.startTime === '09:00 AM');
    const started7PmSlot = availAt7Pm.slots.find(s => s.startTime === '07:00 PM');
    const upcoming730PmSlot = availAt7Pm.slots.find(s => s.startTime === '07:30 PM');
    assert(
      morningSlot7Pm.status === 'PAST' &&
      started7PmSlot.status === 'PAST' &&
      upcoming730PmSlot.status === 'AVAILABLE',
      '34. Time Enforcement at 7:00 PM IST: Morning and already-started 7:00 PM slots are PAST; 7:30 PM+ is AVAILABLE'
    );

    // Test 35: Backend rejects booking past / already-started slot (HTTP 400)
    const pastSlotReject = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_past_tester',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      bookingDate: futureDate,
      startTime: '09:00 AM',
      durationMinutes: 60,
      _testNowMs: ist7PmMs,
    });
    assert(
      pastSlotReject.statusCode === 400 && !pastSlotReject.body.success,
      '35. Backend rejects morning/past slot booking when current venue time is 7:00 PM (HTTP 400)'
    );

    // Test 36: Backend rejects in-progress slot (e.g. 7:15 PM tries to book 7:00 PM)
    const ist715PmMs = ist7PmMs + 15 * 60 * 1000;
    const inProgressReject = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_inprog_tester',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      bookingDate: futureDate,
      startTime: '07:00 PM',
      durationMinutes: 60,
      _testNowMs: ist715PmMs,
    });
    assert(
      inProgressReject.statusCode === 400 && !inProgressReject.body.success,
      '36. Backend rejects in-progress slot (07:00 PM at 07:15 PM) (HTTP 400)'
    );

    // Test 37: 6 AM, 12 PM, 10 PM & Midnight IST checks
    const ist6AmMs = engine.zonedWallTimeToEpochMs(futureDate, 6 * 60, 'Asia/Kolkata', 330);
    const ist12PmMs = engine.zonedWallTimeToEpochMs(futureDate, 12 * 60, 'Asia/Kolkata', 330);
    const ist10PmMs = engine.zonedWallTimeToEpochMs(futureDate, 22 * 60, 'Asia/Kolkata', 330);
    const istMidnightMs = engine.zonedWallTimeToEpochMs(futureDate, 0, 'Asia/Kolkata', 330);
    const a6am = await engine.computeAvailabilityForCourtDate({ venueId: 'venue_sidsar_arena', courtId: 'court_sidsar_pickleball_1', dateStr: futureDate, nowMsOverride: ist6AmMs });
    const a12pm = await engine.computeAvailabilityForCourtDate({ venueId: 'venue_sidsar_arena', courtId: 'court_sidsar_pickleball_1', dateStr: futureDate, nowMsOverride: ist12PmMs });
    const a10pm = await engine.computeAvailabilityForCourtDate({ venueId: 'venue_sidsar_arena', courtId: 'court_sidsar_pickleball_1', dateStr: futureDate, nowMsOverride: ist10PmMs });
    const aMidnight = await engine.computeAvailabilityForCourtDate({ venueId: 'venue_sidsar_arena', courtId: 'court_sidsar_pickleball_1', dateStr: futureDate, nowMsOverride: istMidnightMs });
    assert(
      a6am.slots.find(s => s.startTime === '06:00 AM').status === 'PAST' &&
      a6am.slots.find(s => s.startTime === '06:30 AM').status === 'AVAILABLE' &&
      a12pm.slots.find(s => s.startTime === '11:30 AM').status === 'PAST' &&
      a12pm.slots.find(s => s.startTime === '12:30 PM').status === 'AVAILABLE' &&
      a10pm.slots.find(s => s.startTime === '10:00 PM').status === 'PAST' &&
      a10pm.slots.find(s => s.startTime === '10:30 PM').status === 'AVAILABLE' &&
      aMidnight.slots.every(s => s.status !== 'PAST'),
      '37. Boundary Check: 6 AM, 12 PM, 10 PM & Midnight IST evaluate remaining slots accurately'
    );

    // Test 38: Holidays & Blocked Slots Enforcement
    engine.inMemoryHolidays.set(`venue_sidsar_arena::${futureDate2}`, 'Republic Day Holiday');
    const holidayAvail = await engine.computeAvailabilityForCourtDate({ venueId: 'venue_sidsar_arena', courtId: 'court_sidsar_cricket_1', dateStr: futureDate2, nowMsOverride: istMidnightMs });
    const holidayReject = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'user_holiday',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_cricket_1',
      bookingDate: futureDate2,
      startTime: '08:00 AM',
      durationMinutes: 60,
    });
    engine.inMemoryHolidays.delete(`venue_sidsar_arena::${futureDate2}`);
    assert(
      holidayAvail.isHoliday === true &&
      holidayAvail.slots.every(s => s.status === 'BLOCKED') &&
      holidayReject.statusCode === 400,
      '38. Holiday Enforcement: Holiday date blocks all slots and rejects prepare-payment (HTTP 400)'
    );

    // Test 39: 5-User Simultaneous Race Condition Stress Test
    const raceRequests = ['u1', 'u2', 'u3', 'u4', 'u5'].map(uid =>
      makeRequest('POST', '/api/bookings/prepare-payment', {
        userId: uid,
        venueId: 'venue_sidsar_arena',
        courtId: 'court_sidsar_pickleball_1',
        bookingDate: futureDate2,
        startTime: '08:00 PM',
        durationMinutes: 60,
      })
    );
    const raceResponses = await Promise.all(raceRequests);
    const raceWins = raceResponses.filter(r => r.statusCode === 200).length;
    const raceConflicts = raceResponses.filter(r => r.statusCode === 409).length;
    assert(
      raceWins === 1 && raceConflicts === 4,
      '39. High-Concurrency Stress: Out of 5 simultaneous users, exactly 1 wins (200) and 4 rejected (409)'
    );

    // Test 40: payment.failed webhook safely releases hold for next user
    const winner = raceResponses.find(r => r.statusCode === 200);
    const failEventId = 'evt_fail_' + crypto.randomBytes(6).toString('hex');
    const failPayload = JSON.stringify({
      id: failEventId,
      event: 'payment.failed',
      payload: { payment: { entity: { id: 'pay_fail_123', order_id: winner.body.razorpayOrderId } } }
    });
    const failSig = crypto.createHmac('sha256', WEBHOOK_SECRET).update(failPayload).digest('hex');
    await makeRequest('POST', '/api/webhooks/razorpay', failPayload, { 'X-Razorpay-Signature': failSig });
    const rebookAfterFail = await makeRequest('POST', '/api/bookings/prepare-payment', {
      userId: 'u_recovery',
      venueId: 'venue_sidsar_arena',
      courtId: 'court_sidsar_pickleball_1',
      bookingDate: futureDate2,
      startTime: '08:00 PM',
      durationMinutes: 60,
    });
    assert(
      rebookAfterFail.statusCode === 200 && rebookAfterFail.body.success,
      '40. payment.failed webhook safely releases held slot for subsequent bookings'
    );

    // Test 41: Static direct login succeeds for tolli@gmail.com without OTP
    const staticLoginOk = await makeRequest('POST', '/api/auth/static-login', {
      email: '  Tolli@Gmail.com  ',
    });
    assert(
      staticLoginOk.statusCode === 200 &&
        staticLoginOk.body.success === true &&
        staticLoginOk.body.email === 'tolli@gmail.com',
      '41. Static direct login allows tolli@gmail.com without OTP'
    );

    // Test 42: Static direct login rejects non-static emails with 403
    const staticLoginDenied = await makeRequest('POST', '/api/auth/static-login', {
      email: 'random@gmail.com',
    });
    assert(
      staticLoginDenied.statusCode === 403 && staticLoginDenied.body.success === false,
      '42. Static direct login rejects unauthorized email addresses with 403'
    );

    // ── Activity Sharing Links & Schedule Validation Tests (43–59) ──
    const actEngine = app._activityEngine;
    const baseMs = Date.now() + 3 * 24 * 60 * 60 * 1000;
    const hourMs = 60 * 60 * 1000;

    actEngine.inMemoryActivitiesStore.set('act_open_1', {
      title: 'Evening Box Cricket',
      sportCategory: 'boxCricket',
      hostId: 'host_u1',
      coHostIds: ['cohost_u1'],
      hostName: 'Aarav Patel',
      hostUsername: 'aarav',
      venueName: 'Turf Arena',
      city: 'Bhavnagar',
      startTimestampMs: baseMs,
      endTimestampMs: baseMs + hourMs,
      durationMinutes: 60,
      joinedPlayers: 1,
      totalPlayers: 4,
      participantIds: ['host_u1'],
      isInviteOnly: false,
      allowWaitlist: false,
      isPrivate: false,
      pricePerPerson: 0,
      status: 'scheduled',
      privateNotes: 'SECRET_PHONE_9999999999',
    });

    actEngine.inMemoryActivitiesStore.set('act_cancelled_1', {
      title: 'Cancelled Match',
      hostId: 'host_u1',
      startTimestampMs: baseMs,
      endTimestampMs: baseMs + hourMs,
      status: 'cancelled',
      participantIds: ['host_u1'],
      joinedPlayers: 1,
      totalPlayers: 6,
    });

    actEngine.inMemoryActivitiesStore.set('act_completed_1', {
      title: 'Completed Match',
      hostId: 'host_u1',
      startTimestampMs: baseMs,
      endTimestampMs: baseMs + hourMs,
      status: 'completed',
      participantIds: ['host_u1'],
      joinedPlayers: 1,
      totalPlayers: 6,
    });

    actEngine.inMemoryActivitiesStore.set('act_expired_1', {
      title: 'Past Match',
      hostId: 'host_u1',
      startTimestampMs: Date.now() - 3 * hourMs,
      endTimestampMs: Date.now() - 2 * hourMs,
      status: 'scheduled',
      participantIds: ['host_u1'],
      joinedPlayers: 1,
      totalPlayers: 6,
    });

    actEngine.inMemoryActivitiesStore.set('act_private_1', {
      title: 'Private Group Match',
      hostId: 'host_u1',
      startTimestampMs: baseMs + 5 * hourMs,
      endTimestampMs: baseMs + 6 * hourMs,
      isPrivate: true,
      status: 'scheduled',
      participantIds: ['host_u1'],
      joinedPlayers: 1,
      totalPlayers: 6,
    });

    // Test 43: Android assetlinks.json well-known endpoint
    const assetLinksRes = await makeRequest('GET', '/.well-known/assetlinks.json');
    assert(
      assetLinksRes.statusCode === 200 &&
        Array.isArray(assetLinksRes.body) &&
        assetLinksRes.body[0]?.target?.package_name === 'com.tolli.app' &&
        assetLinksRes.body[0]?.target?.sha256_cert_fingerprints?.length > 0,
      '43. /.well-known/assetlinks.json returns valid Android App Links JSON'
    );

    // Test 44: iOS apple-app-site-association well-known endpoint
    const aasaRes = await makeRequest('GET', '/.well-known/apple-app-site-association');
    assert(
      aasaRes.statusCode === 200 &&
        aasaRes.body?.applinks?.details?.[0]?.appID?.endsWith('.com.tolli.app') &&
        aasaRes.body?.applinks?.details?.[0]?.paths?.includes('/activity/*'),
      '44. /.well-known/apple-app-site-association returns valid Universal Links AASA'
    );

    // Test 45: Public HTML fallback & JSON API redact private participant lists and internal phones
    const htmlRes = await makeRequest('GET', '/activity/act_open_1');
    const jsonPubRes = await makeRequest('GET', '/api/activities/act_open_1/public');
    assert(
      htmlRes.statusCode === 200 &&
        typeof htmlRes.body === 'string' &&
        htmlRes.body.includes('Evening Box Cricket') &&
        !htmlRes.body.includes('SECRET_PHONE_9999999999') &&
        jsonPubRes.statusCode === 200 &&
        jsonPubRes.body.activity.shareUrl === 'https://tolli-app.onrender.com/activity/act_open_1' &&
        !jsonPubRes.body.activity.participantIds,
      '45. /activity/:id HTML fallback and public JSON omit sensitive participant PII'
    );

    // Test 46: Invalid / cancelled / completed / expired shared links return friendly 404/410 states
    const invalidPub = await makeRequest('GET', '/api/activities/missing_id_xyz/public');
    const cancelPub = await makeRequest('GET', '/api/activities/act_cancelled_1/public');
    const completePub = await makeRequest('GET', '/api/activities/act_completed_1/public');
    const expiredPub = await makeRequest('GET', '/api/activities/act_expired_1/public');
    assert(
      invalidPub.statusCode === 404 &&
        invalidPub.body.availabilityState === 'NOT_FOUND' &&
        cancelPub.statusCode === 410 &&
        cancelPub.body.availabilityState === 'CANCELLED' &&
        completePub.statusCode === 410 &&
        completePub.body.availabilityState === 'COMPLETED' &&
        expiredPub.statusCode === 410 &&
        expiredPub.body.availabilityState === 'EXPIRED',
      '46. Invalid, cancelled, completed, and expired links return exact states'
    );

    // Test 47: Private activity blocks non-members
    const privPub = await makeRequest('GET', '/api/activities/act_private_1/public');
    assert(
      privPub.statusCode === 403 && privPub.body.availabilityState === 'PRIVATE_RESTRICTED',
      '47. Private activity returns 403 PRIVATE_RESTRICTED to unauthorized viewers'
    );

    // Test 48: Unauthenticated join rejected with 401
    const unauthJoin = await makeRequest('POST', '/api/activities/act_open_1/join', {
      userName: 'Anon',
      userUsername: 'anon',
    });
    assert(
      unauthJoin.statusCode === 401 && unauthJoin.body.code === 'UNAUTHORIZED',
      '48. Unauthenticated join request fails with 401 UNAUTHORIZED'
    );

    // Test 49: Authenticated user joins open activity cleanly
    const authUser1 = { Authorization: 'Bearer test-uid:player_1' };
    const join1 = await makeRequest('POST', '/api/activities/act_open_1/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    assert(
      join1.statusCode === 200 &&
        join1.body.success === true &&
        actEngine.inMemoryActivitiesStore.get('act_open_1').joinedPlayers === 2,
      '49. Valid open activity join succeeds and increments joinedPlayers'
    );

    // Test 50: Exact overlapping activity BLOCKS with 409 TIME_CONFLICT
    actEngine.inMemoryActivitiesStore.set('act_exact_overlap', {
      title: 'Conflicting Badminton',
      hostId: 'host_u2',
      startTimestampMs: baseMs,
      endTimestampMs: baseMs + hourMs,
      isInviteOnly: false,
      totalPlayers: 6,
      joinedPlayers: 1,
      participantIds: ['host_u2'],
      status: 'scheduled',
    });
    const overlapExact = await makeRequest('POST', '/api/activities/act_exact_overlap/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    assert(
      overlapExact.statusCode === 409 &&
        overlapExact.body.code === 'TIME_CONFLICT' &&
        overlapExact.body.conflictingActivity?.id === 'act_open_1',
      '50. Exact time overlap blocks join with 409 TIME_CONFLICT and conflicting activity ref'
    );

    // Test 51: Partial overlapping activity (starts 30 mins into existing 60m activity) BLOCKS
    actEngine.inMemoryActivitiesStore.set('act_partial_overlap', {
      title: 'Partial Overlap Football',
      hostId: 'host_u2',
      startTimestampMs: baseMs + 30 * 60 * 1000,
      endTimestampMs: baseMs + 90 * 60 * 1000,
      isInviteOnly: false,
      totalPlayers: 6,
      joinedPlayers: 1,
      participantIds: ['host_u2'],
      status: 'scheduled',
    });
    const overlapPartial = await makeRequest('POST', '/api/activities/act_partial_overlap/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    assert(
      overlapPartial.statusCode === 409 && overlapPartial.body.code === 'TIME_CONFLICT',
      '51. Partial time overlap blocks join with 409 TIME_CONFLICT'
    );

    // Test 52: Back-to-back allowed with 0 buffer, blocked when travelBufferMinutes > 0
    actEngine.inMemoryActivitiesStore.set('act_back_to_back', {
      title: 'Next Hour Pickleball',
      hostId: 'host_u2',
      startTimestampMs: baseMs + hourMs,
      endTimestampMs: baseMs + 2 * hourMs,
      isInviteOnly: false,
      totalPlayers: 6,
      joinedPlayers: 1,
      participantIds: ['host_u2'],
      status: 'scheduled',
    });
    const backToBackBuffered = await makeRequest('POST', '/api/activities/act_back_to_back/join', {
      userName: 'Player One',
      userUsername: 'p1',
      travelBufferMinutes: 15,
    }, authUser1);
    const backToBackAllowed = await makeRequest('POST', '/api/activities/act_back_to_back/join', {
      userName: 'Player One',
      userUsername: 'p1',
      travelBufferMinutes: 0,
    }, authUser1);
    assert(
      backToBackBuffered.statusCode === 409 &&
        backToBackBuffered.body.code === 'TIME_CONFLICT' &&
        backToBackAllowed.statusCode === 200 &&
        backToBackAllowed.body.success === true,
      '52. Back-to-back activity respects travelBufferMinutes (blocked at 15m, allowed at 0m)'
    );

    // Test 53: Different date at same hour is ALLOWED
    actEngine.inMemoryActivitiesStore.set('act_next_day', {
      title: 'Tomorrow Cricket',
      hostId: 'host_u2',
      startTimestampMs: baseMs + 24 * hourMs,
      endTimestampMs: baseMs + 25 * hourMs,
      isInviteOnly: false,
      totalPlayers: 6,
      joinedPlayers: 1,
      participantIds: ['host_u2'],
      status: 'scheduled',
    });
    const nextDayJoin = await makeRequest('POST', '/api/activities/act_next_day/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    assert(
      nextDayJoin.statusCode === 200 && nextDayJoin.body.success === true,
      '53. Same clock time on different date is allowed'
    );

    // Test 54: Pending request counts toward schedule conflict; rejected request does NOT block
    actEngine.inMemoryActivitiesStore.set('act_pending_slot', {
      title: 'Invite Only Tennis',
      hostId: 'host_u3',
      startTimestampMs: baseMs + 10 * hourMs,
      endTimestampMs: baseMs + 11 * hourMs,
      isInviteOnly: true,
      totalPlayers: 4,
      joinedPlayers: 1,
      participantIds: ['host_u3'],
      status: 'scheduled',
    });
    actEngine.inMemoryActivitiesStore.set('act_conflict_with_pending', {
      title: 'Open Tennis Same Slot',
      hostId: 'host_u4',
      startTimestampMs: baseMs + 10 * hourMs,
      endTimestampMs: baseMs + 11 * hourMs,
      isInviteOnly: false,
      totalPlayers: 4,
      joinedPlayers: 1,
      participantIds: ['host_u4'],
      status: 'scheduled',
    });
    const reqJoin = await makeRequest('POST', '/api/activities/act_pending_slot/request-join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    const conflictWhilePending = await makeRequest('POST', '/api/activities/act_conflict_with_pending/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    // Host declines request -> schedule lock released
    await makeRequest('POST', '/api/activities/act_pending_slot/respond-request', {
      targetUid: 'player_1',
      accept: false,
      userName: 'Player One',
    }, { Authorization: 'Bearer test-uid:host_u3' });
    const afterDecline = await makeRequest('POST', '/api/activities/act_conflict_with_pending/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    assert(
      reqJoin.statusCode === 200 &&
        conflictWhilePending.statusCode === 409 &&
        conflictWhilePending.body.code === 'TIME_CONFLICT' &&
        afterDecline.statusCode === 200,
      '54. Active pending request blocks overlap; declined request frees time slot'
    );

    // Test 55: Duplicate join & host/co-host join blocked cleanly
    const dupJoin = await makeRequest('POST', '/api/activities/act_open_1/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    const hostJoin = await makeRequest('POST', '/api/activities/act_open_1/join', {
      userName: 'Host',
      userUsername: 'host',
    }, { Authorization: 'Bearer test-uid:host_u1' });
    const coHostJoin = await makeRequest('POST', '/api/activities/act_open_1/join', {
      userName: 'CoHost',
      userUsername: 'cohost',
    }, { Authorization: 'Bearer test-uid:cohost_u1' });
    assert(
      dupJoin.statusCode === 409 &&
        dupJoin.body.code === 'ALREADY_JOINED' &&
        hostJoin.statusCode === 409 &&
        hostJoin.body.code === 'HOST_CANNOT_JOIN' &&
        coHostJoin.statusCode === 409 &&
        coHostJoin.body.code === 'HOST_CANNOT_JOIN',
      '55. Duplicate join and host/co-host double-entry are blocked cleanly'
    );

    // Test 56: Capacity & waitlist enforcement (with no duplicate waitlist entry)
    actEngine.inMemoryActivitiesStore.set('act_full_waitlist', {
      title: 'Full Waitlist Game',
      hostId: 'host_u5',
      startTimestampMs: baseMs + 14 * hourMs,
      endTimestampMs: baseMs + 15 * hourMs,
      isInviteOnly: false,
      allowWaitlist: true,
      totalPlayers: 2,
      joinedPlayers: 2,
      participantIds: ['host_u5', 'other_u1'],
      status: 'scheduled',
    });
    const fullReject = await makeRequest('POST', '/api/activities/act_full_waitlist/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    const waitJoin = await makeRequest('POST', '/api/activities/act_full_waitlist/join', {
      userName: 'Player One',
      userUsername: 'p1',
      joinWaitlist: true,
    }, authUser1);
    const waitDup = await makeRequest('POST', '/api/activities/act_full_waitlist/join', {
      userName: 'Player One',
      userUsername: 'p1',
      joinWaitlist: true,
    }, authUser1);
    assert(
      fullReject.statusCode === 409 &&
        fullReject.body.code === 'ACTIVITY_FULL' &&
        fullReject.body.allowWaitlist === true &&
        waitJoin.statusCode === 200 &&
        waitJoin.body.status === 'waitlisted' &&
        waitDup.statusCode === 409 &&
        waitDup.body.code === 'ALREADY_WAITLISTED',
      '56. Full activity enforces waitlist opt-in and prevents duplicate waitlist entries'
    );

    // Test 57: Concurrent overlapping joins for same user & concurrent 1-spot capacity race across users
    actEngine.inMemoryActivitiesStore.set('act_race_slot_a', {
      title: 'Race Overlap A',
      hostId: 'host_r1',
      startTimestampMs: baseMs + 18 * hourMs,
      endTimestampMs: baseMs + 19 * hourMs,
      isInviteOnly: false,
      totalPlayers: 4,
      joinedPlayers: 1,
      participantIds: ['host_r1'],
      status: 'scheduled',
    });
    actEngine.inMemoryActivitiesStore.set('act_race_slot_b', {
      title: 'Race Overlap B',
      hostId: 'host_r2',
      startTimestampMs: baseMs + 18 * hourMs,
      endTimestampMs: baseMs + 19 * hourMs,
      isInviteOnly: false,
      totalPlayers: 4,
      joinedPlayers: 1,
      participantIds: ['host_r2'],
      status: 'scheduled',
    });
    const [raceA, raceB] = await Promise.all([
      makeRequest('POST', '/api/activities/act_race_slot_a/join', { userName: 'P2', userUsername: 'p2' }, { Authorization: 'Bearer test-uid:player_2' }),
      makeRequest('POST', '/api/activities/act_race_slot_b/join', { userName: 'P2', userUsername: 'p2' }, { Authorization: 'Bearer test-uid:player_2' }),
    ]);
    actEngine.inMemoryActivitiesStore.set('act_last_spot', {
      title: 'Last Spot Race',
      hostId: 'host_r3',
      startTimestampMs: baseMs + 20 * hourMs,
      endTimestampMs: baseMs + 21 * hourMs,
      isInviteOnly: false,
      totalPlayers: 2,
      joinedPlayers: 1,
      participantIds: ['host_r3'],
      status: 'scheduled',
    });
    const [capA, capB] = await Promise.all([
      makeRequest('POST', '/api/activities/act_last_spot/join', { userName: 'P3', userUsername: 'p3' }, { Authorization: 'Bearer test-uid:player_3' }),
      makeRequest('POST', '/api/activities/act_last_spot/join', { userName: 'P4', userUsername: 'p4' }, { Authorization: 'Bearer test-uid:player_4' }),
    ]);
    const overlapSuccessCount = [raceA, raceB].filter((r) => r.statusCode === 200).length;
    const capSuccessCount = [capA, capB].filter((r) => r.statusCode === 200).length;
    assert(
      overlapSuccessCount === 1 &&
        capSuccessCount === 1 &&
        actEngine.inMemoryActivitiesStore.get('act_last_spot').joinedPlayers === 2,
      '57. Concurrent overlapping and capacity races admit at most 1 valid winner'
    );

    // Test 58: Leave releases seat and frees schedule lock for rejoin/conflict slot
    const leaveRes = await makeRequest('POST', '/api/activities/act_open_1/leave', {}, authUser1);
    const rejoinExactAfterLeave = await makeRequest('POST', '/api/activities/act_exact_overlap/join', {
      userName: 'Player One',
      userUsername: 'p1',
    }, authUser1);
    assert(
      leaveRes.statusCode === 200 &&
        leaveRes.body.success === true &&
        actEngine.inMemoryActivitiesStore.get('act_open_1').joinedPlayers === 1 &&
        rejoinExactAfterLeave.statusCode === 200,
      '58. Leaving releases seat and frees overlapping schedule lock'
    );

    // Test 59: Paid activity payment enforcement & share attribution unique visitor deduplication
    actEngine.inMemoryActivitiesStore.set('act_paid_1', {
      title: 'Paid Turf Match',
      hostId: 'host_u6',
      startTimestampMs: baseMs + 30 * hourMs,
      endTimestampMs: baseMs + 31 * hourMs,
      isInviteOnly: false,
      requiresOnlinePayment: true,
      pricePerPerson: 250,
      totalPlayers: 6,
      joinedPlayers: 1,
      participantIds: ['host_u6'],
      status: 'scheduled',
    });
    const unpaidJoin = await makeRequest('POST', '/api/activities/act_paid_1/join', {
      userName: 'Player One',
      userUsername: 'p1',
      paymentVerified: false,
    }, authUser1);
    await makeRequest('POST', '/api/activities/act_share_dedup_test/share-events', { eventType: 'link_opened', visitorId: 'vis_abc' });
    await makeRequest('POST', '/api/activities/act_share_dedup_test/share-events', { eventType: 'link_opened', visitorId: 'vis_abc' });
    const shareEvRes = await makeRequest('POST', '/api/activities/act_share_dedup_test/share-events', { eventType: 'link_opened', visitorId: 'vis_def' });
    assert(
      unpaidJoin.statusCode === 402 &&
        unpaidJoin.body.code === 'PAYMENT_REQUIRED' &&
        shareEvRes.statusCode === 200 &&
        shareEvRes.body.summary?.uniqueVisitorCount === 2,
      '59. Paid activity blocks unpaid join (402) and share attribution deduplicates repeat visitors'
    );

    // Test 60: Shared link joins require host approval even on public activities
    actEngine.inMemoryActivitiesStore.set('act_public_shared', {
      title: 'Public Shared Match',
      hostId: 'host_u7',
      startTimestampMs: baseMs + 34 * hourMs,
      endTimestampMs: baseMs + 35 * hourMs,
      isInviteOnly: false,
      totalPlayers: 6,
      joinedPlayers: 1,
      participantIds: ['host_u7'],
      status: 'scheduled',
    });
    const sharedDirectBlocked = await makeRequest('POST', '/api/activities/act_public_shared/join', {
      userName: 'Player One',
      userUsername: 'p1',
      viaShareLink: true,
    }, authUser1);
    assert(
      sharedDirectBlocked.statusCode === 403 &&
        sharedDirectBlocked.body.code === 'INVITE_ONLY',
      '60. Shared link direct join is blocked (403 INVITE_ONLY) until host approves request'
    );

    // Test 61: Chat media fallback upload and binary image retrieval
    const sampleB64 = Buffer.from('fake-jpeg-bytes-for-test').toString('base64');
    const uploadRes = await makeRequest('POST', '/api/chat-media/upload', {
      communityId: 'act_open_1',
      contentType: 'image/jpeg',
      dataBase64: sampleB64,
    }, authUser1);
    const uploadedId = uploadRes.body?.mediaId;
    const fetchMediaRes = uploadedId
      ? await makeRequest('GET', `/api/chat-media/${uploadedId}`)
      : { statusCode: 404, body: '' };
    assert(
      uploadRes.statusCode === 200 &&
        uploadRes.body.success === true &&
        uploadRes.body.url?.includes('/api/chat-media/') &&
        fetchMediaRes.statusCode === 200 &&
        fetchMediaRes.body === 'fake-jpeg-bytes-for-test',
      '61. Chat media fallback endpoint uploads and serves photo bytes'
    );

    // ── Notification Module Tests (62-66) ──
    const notifEngine = app._notificationEngine;
    const hostAuth = { Authorization: 'Bearer test-uid:host_notif_1' };
    const reqUserAuth = { Authorization: 'Bearer test-uid:player_notif_1' };
    const otherUserAuth = { Authorization: 'Bearer test-uid:player_notif_2' };

    actEngine.inMemoryActivitiesStore.set('act_notif_1', {
      title: 'Night Pickleball',
      hostId: 'host_notif_1',
      startTimestampMs: baseMs + 48 * hourMs,
      endTimestampMs: baseMs + 49 * hourMs,
      isInviteOnly: true,
      totalPlayers: 4,
      joinedPlayers: 1,
      participantIds: ['host_notif_1'],
      status: 'scheduled',
    });

    // Test 62: Join Request -> Host receives deterministic join_request notification
    const reqJoinNotif = await makeRequest('POST', '/api/activities/act_notif_1/request-join', {
      userName: 'Vatsal',
      userUsername: 'vatsal',
    }, reqUserAuth);
    const hostNotifsAfterReq = await makeRequest('GET', '/api/notifications', null, hostAuth);
    assert(
      reqJoinNotif.statusCode === 200 &&
        hostNotifsAfterReq.statusCode === 200 &&
        hostNotifsAfterReq.body.notifications.some(
          (n) =>
            n.type === 'join_request' &&
            n.recipientId === 'host_notif_1' &&
            n.relatedActivityId === 'act_notif_1' &&
            n.senderId === 'player_notif_1'
        ),
      '62. Join request creates join_request notification for host (recipientId == hostId)'
    );

    // Test 63: Unauthorized non-host respond returns 403; host approve notifies requester & clears pending
    const unauthRespond = await makeRequest('POST', '/api/activities/act_notif_1/respond-request', {
      targetUid: 'player_notif_1',
      accept: true,
      userName: 'Vatsal',
    }, otherUserAuth);
    const hostApprove = await makeRequest('POST', '/api/activities/act_notif_1/respond-request', {
      targetUid: 'player_notif_1',
      accept: true,
      userName: 'Vatsal',
    }, hostAuth);
    const hostNotifsAfterApprove = await makeRequest('GET', '/api/notifications', null, hostAuth);
    const playerNotifsAfterApprove = await makeRequest('GET', '/api/notifications', null, reqUserAuth);
    assert(
      unauthRespond.statusCode === 403 &&
        hostApprove.statusCode === 200 &&
        !hostNotifsAfterApprove.body.notifications.some((n) => n.id === 'join_act_notif_1_player_notif_1') &&
        playerNotifsAfterApprove.body.notifications.filter(
          (n) => n.type === 'request_accepted' && n.relatedActivityId === 'act_notif_1'
        ).length === 1,
      '63. Non-host respond returns 403; host approval removes stale request & notifies requester once'
    );

    // Test 64: Transaction failure rollback (409 full / conflict) creates ZERO notifications
    actEngine.inMemoryActivitiesStore.set('act_full_notif', {
      title: 'Full Game',
      hostId: 'host_notif_full',
      startTimestampMs: baseMs + 52 * hourMs,
      endTimestampMs: baseMs + 53 * hourMs,
      isInviteOnly: true,
      totalPlayers: 2,
      joinedPlayers: 2,
      participantIds: ['host_notif_full', 'p_existing'],
      status: 'scheduled',
    });
    const beforeFailCount = notifEngine.inMemoryNotificationsStore.size;
    const failedFullReq = await makeRequest('POST', '/api/activities/act_full_notif/request-join', {
      userName: 'Blocked Player',
      userUsername: 'blocked',
    }, otherUserAuth);
    const afterFailCount = notifEngine.inMemoryNotificationsStore.size;
    assert(
      failedFullReq.statusCode === 409 && beforeFailCount === afterFailCount,
      '64. Failed transaction (409 ACTIVITY_FULL) does NOT create any notification'
    );

    // Test 65: Notification Auth & Ownership Check (401 unauth, 403 cross-user, 200 owner read/delete)
    const unauthNotifList = await makeRequest('GET', '/api/notifications');
    const createdNotifId = playerNotifsAfterApprove.body.notifications[0]?.id;
    const crossRead = await makeRequest('POST', `/api/notifications/${createdNotifId}/read`, {}, otherUserAuth);
    const crossDelete = await makeRequest('DELETE', `/api/notifications/${createdNotifId}`, null, otherUserAuth);
    const ownerRead = await makeRequest('POST', `/api/notifications/${createdNotifId}/read`, {}, reqUserAuth);
    const ownerListAfterRead = await makeRequest('GET', '/api/notifications', null, reqUserAuth);
    const ownerDelete = await makeRequest('DELETE', `/api/notifications/${createdNotifId}`, null, reqUserAuth);
    assert(
      unauthNotifList.statusCode === 401 &&
        crossRead.statusCode === 403 &&
        crossDelete.statusCode === 403 &&
        ownerRead.statusCode === 200 &&
        ownerListAfterRead.body.unreadCount === 0 &&
        ownerDelete.statusCode === 200,
      '65. Notification endpoints enforce 401 unauth, 403 ownership, and 200 owner read/delete'
    );

    // Test 66: Chat notification coalescing, sender exclusion, and activity update/cancel notifications
    const chatNotify1 = await makeRequest('POST', '/api/chat/notify', {
      roomId: 'act_notif_1',
      isActivityGroup: true,
      roomTitle: 'Night Pickleball Chat',
      senderName: 'Host',
      messagePreview: 'Bringing rackets!',
      messageType: 'text',
      messageId: 'msg_1',
    }, hostAuth);
    const chatNotify2 = await makeRequest('POST', '/api/chat/notify', {
      roomId: 'act_notif_1',
      isActivityGroup: true,
      roomTitle: 'Night Pickleball Chat',
      senderName: 'Host',
      messagePreview: 'Also bringing shuttlecocks',
      messageType: 'text',
      messageId: 'msg_2',
    }, hostAuth);
    // Duplicate messageId retry must be idempotent
    const chatNotify2Dup = await makeRequest('POST', '/api/chat/notify', {
      roomId: 'act_notif_1',
      isActivityGroup: true,
      roomTitle: 'Night Pickleball Chat',
      senderName: 'Host',
      messagePreview: 'Also bringing shuttlecocks',
      messageType: 'text',
      messageId: 'msg_2',
    }, hostAuth);

    const playerChatNotifs = (await makeRequest('GET', '/api/notifications', null, reqUserAuth))
      .body.notifications.filter((n) => n.type === 'chat_message' && n.relatedChatRoomId === 'act_notif_1');
    const hostSelfChatNotifs = (await makeRequest('GET', '/api/notifications', null, hostAuth))
      .body.notifications.filter((n) => n.type === 'chat_message' && n.relatedChatRoomId === 'act_notif_1');

    // Activity update + cancel notifications
    const nonHostUpdate = await makeRequest('POST', '/api/activities/act_notif_1/notify-update', {
      changedFields: ['venue'],
      summary: 'Venue changed to Sidsar',
    }, reqUserAuth);
    const hostUpdate = await makeRequest('POST', '/api/activities/act_notif_1/notify-update', {
      changedFields: ['venue'],
      summary: 'Venue changed to Sidsar',
      updateVersion: 'v_1',
    }, hostAuth);
    const hostCancel = await makeRequest('POST', '/api/activities/act_notif_1/cancel', {
      reason: 'Heavy rain',
    }, hostAuth);
    const playerAllNotifs = (await makeRequest('GET', '/api/notifications', null, reqUserAuth)).body.notifications;

    assert(
      chatNotify1.statusCode === 200 &&
        chatNotify2.statusCode === 200 &&
        chatNotify2Dup.statusCode === 200 &&
        chatNotify2Dup.body.deduplicated === 1 &&
        hostSelfChatNotifs.length === 0 &&
        playerChatNotifs.length === 1 &&
        playerChatNotifs[0].messageCount === 2 &&
        nonHostUpdate.statusCode === 403 &&
        hostUpdate.statusCode === 200 &&
        hostUpdate.body.notifiedCount === 1 &&
        hostCancel.statusCode === 200 &&
        hostCancel.body.notifiedCount === 1 &&
        playerAllNotifs.some((n) => n.type === 'activity_updated') &&
        playerAllNotifs.some((n) => n.type === 'activity_cancelled'),
      '66. Chat notifications coalesce & exclude sender; activity update & cancel notify participants'
    );

    // Test 67: FCM token registration & Clear All notifications endpoint
    const regTokenUnauth = await makeRequest('POST', '/api/notifications/register-token', {
      token: 'fcm_tok_123',
    });
    const regTokenOk = await makeRequest('POST', '/api/notifications/register-token', {
      token: 'fcm_tok_123',
      platform: 'android',
    }, reqUserAuth);
    const clearAllOk = await makeRequest('DELETE', '/api/notifications/clear-all', null, reqUserAuth);
    const listAfterClear = await makeRequest('GET', '/api/notifications', null, reqUserAuth);
    assert(
      regTokenUnauth.statusCode === 401 &&
        regTokenOk.statusCode === 200 &&
        notifEngine.inMemoryUserFcmTokens.get('player_notif_1')?.has('fcm_tok_123') &&
        clearAllOk.statusCode === 200 &&
        listAfterClear.body.notifications.length === 0 &&
        listAfterClear.body.unreadCount === 0,
      '67. FCM token registration & Clear All notifications endpoint work with auth checks'
    );

  } catch (err) {
    console.error('❌ Error executing integration test suite:', err);
    failed++;
  } finally {
    server.close();
  }

  console.log('\n====================================================');
  console.log(`📊 INTEGRATION TEST SUMMARY: ${passed} PASSED, ${failed} FAILED`);
  console.log('====================================================\n');

  if (failed > 0) {
    process.exit(1);
  } else {
    process.exit(0);
  }
}

runBackendTests();
