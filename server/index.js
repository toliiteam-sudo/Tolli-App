const express = require('express');
const cors = require('cors');
const crypto = require('crypto');
const https = require('https');
const nodemailer = require('nodemailer');
const { Resend } = require('resend');
const admin = require('firebase-admin');
const Razorpay = require('razorpay');
require('dotenv').config();

const RAZORPAY_KEY_ID = process.env.RAZORPAY_KEY_ID || '';
const RAZORPAY_KEY_SECRET = process.env.RAZORPAY_KEY_SECRET || '';
const RAZORPAY_WEBHOOK_SECRET = process.env.RAZORPAY_WEBHOOK_SECRET || '';

// Razorpay SDK Client (initialized when credentials are provided)
let razorpay = null;
if (RAZORPAY_KEY_ID && RAZORPAY_KEY_SECRET) {
  razorpay = new Razorpay({
    key_id: RAZORPAY_KEY_ID,
    key_secret: RAZORPAY_KEY_SECRET,
  });
}

// Constant-time string comparison to prevent timing attacks
function constantTimeCompare(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  const bufA = Buffer.from(a, 'utf8');
  const bufB = Buffer.from(b, 'utf8');
  if (bufA.length !== bufB.length) {
    crypto.timingSafeEqual(bufA, bufA);
    return false;
  }
  return crypto.timingSafeEqual(bufA, bufB);
}

const app = express();

// Capture raw body buffer for precise HMAC signature verification (Webhooks)
app.use(express.json({
  limit: '2mb',
  verify: (req, res, buf) => {
    req.rawBody = buf;
  }
}));
app.use(cors());

// Safe environment configuration audit (never prints secrets)
function validateEnvironmentConfig() {
  const isProd = process.env.NODE_ENV === 'production';
  const hasKeyId = !!process.env.RAZORPAY_KEY_ID;
  const hasKeySecret = !!process.env.RAZORPAY_KEY_SECRET;
  const hasWebhookSecret = !!process.env.RAZORPAY_WEBHOOK_SECRET;

  console.log(`[CONFIG] Server Environment: ${process.env.NODE_ENV || 'development'}`);
  console.log(`[CONFIG] Razorpay Key ID: ${hasKeyId ? 'Configured' : 'Not Configured'}`);
  console.log(`[CONFIG] Razorpay Key Secret: ${hasKeySecret ? 'Configured' : 'Not Configured'}`);
  console.log(`[CONFIG] Razorpay Webhook Secret: ${hasWebhookSecret ? 'Configured' : 'Not Configured'}`);

  if (isProd && (!hasKeyId || !hasKeySecret)) {
    console.warn('[CONFIG WARN] Missing Razorpay credentials in production mode!');
  }
}
validateEnvironmentConfig();

// 1. Gmail SMTP (App Password over SSL Port 465) — 100% RELIABLE, PERMANENT, ZERO EXPIRY
const SMTP_USER = process.env.SMTP_USER ? process.env.SMTP_USER.trim() : 'tolii.team@gmail.com';
const SMTP_PASS = process.env.SMTP_PASS ? process.env.SMTP_PASS.replace(/\s+/g, '') : null;
const GMAIL_SENDER = SMTP_USER;

function createGmailTransport() {
  return nodemailer.createTransport({
    host: 'smtp.gmail.com',
    port: 465,
    secure: true,
    auth: { user: SMTP_USER, pass: SMTP_PASS },
    connectionTimeout: 15000,
    greetingTimeout: 15000,
    socketTimeout: 20000,
  });
}

// 2. Gmail API (OAuth2 over HTTPS) — INBOX guaranteed, 500/day free
const GMAIL_CLIENT_ID = process.env.GMAIL_CLIENT_ID ? process.env.GMAIL_CLIENT_ID.trim() : null;
const GMAIL_CLIENT_SECRET = process.env.GMAIL_CLIENT_SECRET ? process.env.GMAIL_CLIENT_SECRET.trim() : null;
const GMAIL_REFRESH_TOKEN = process.env.GMAIL_REFRESH_TOKEN ? process.env.GMAIL_REFRESH_TOKEN.trim() : null;

async function getGmailAccessToken() {
  return new Promise((resolve, reject) => {
    const payload = new URLSearchParams({
      client_id: GMAIL_CLIENT_ID,
      client_secret: GMAIL_CLIENT_SECRET,
      refresh_token: GMAIL_REFRESH_TOKEN,
      grant_type: 'refresh_token'
    }).toString();

    const options = {
      hostname: 'oauth2.googleapis.com',
      path: '/token',
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded', 'Content-Length': Buffer.byteLength(payload) }
    };
    const req = https.request(options, (res) => {
      let data = '';
      res.on('data', chunk => data += chunk);
      res.on('end', () => {
        const json = JSON.parse(data);
        if (json.access_token) resolve(json.access_token);
        else reject(new Error(`Token error: ${data}`));
      });
    });
    req.on('error', reject);
    req.write(payload);
    req.end();
  });
}

async function sendViaGmailApi(to, subject, htmlContent) {
  const accessToken = await getGmailAccessToken();

  // Build RFC 2822 message
  const message = [
    `From: "TOLII App" <${GMAIL_SENDER}>`,
    `To: ${to}`,
    `Subject: ${subject}`,
    'MIME-Version: 1.0',
    'Content-Type: text/html; charset=utf-8',
    '',
    htmlContent
  ].join('\r\n');

  const encoded = Buffer.from(message).toString('base64')
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

  return new Promise((resolve, reject) => {
    const payload = JSON.stringify({ raw: encoded });
    const options = {
      hostname: 'gmail.googleapis.com',
      path: '/gmail/v1/users/me/messages/send',
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(payload)
      }
    };
    const req = https.request(options, (res) => {
      let data = '';
      res.on('data', chunk => data += chunk);
      res.on('end', () => {
        if (res.statusCode >= 200 && res.statusCode < 300) resolve({ success: true });
        else reject(new Error(`Gmail API ${res.statusCode}: ${data}`));
      });
    });
    req.on('error', reject);
    req.write(payload);
    req.end();
  });
}

// 2. SendGrid HTTP API — Free 100/day, any recipient, no IP restriction, HTTPS only
const SENDGRID_API_KEY = process.env.SENDGRID_API_KEY ? process.env.SENDGRID_API_KEY.trim() : null;

async function sendViaSendGrid(to, subject, htmlContent) {
  return new Promise((resolve, reject) => {
    const payload = JSON.stringify({
      personalizations: [{ to: [{ email: to }] }],
      from: { email: SMTP_USER || 'tolii.team@gmail.com', name: 'TOLII App' },
      subject: subject,
      content: [{ type: 'text/html', value: htmlContent }]
    });
    const options = {
      hostname: 'api.sendgrid.com',
      path: '/v3/mail/send',
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${SENDGRID_API_KEY}`,
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(payload)
      }
    };
    const req = https.request(options, (res) => {
      let data = '';
      res.on('data', (chunk) => data += chunk);
      res.on('end', () => {
        // SendGrid returns 202 on success (no body)
        if (res.statusCode === 202) resolve({ success: true });
        else reject(new Error(`SendGrid ${res.statusCode}: ${data}`));
      });
    });
    req.on('error', reject);
    req.write(payload);
    req.end();
  });
}

// 3. Brevo HTTP API (Permanent, free 300/day, no IP restrictions)
const BREVO_API_KEY = process.env.BREVO_API_KEY ? process.env.BREVO_API_KEY.trim() : null;

async function sendViaBrevoApi(to, subject, htmlContent) {
  return new Promise((resolve, reject) => {
    const payload = JSON.stringify({
      sender: { email: SMTP_USER || 'tolii.team@gmail.com', name: 'TOLII App' },
      to: [{ email: to }],
      subject: subject,
      htmlContent: htmlContent
    });
    const options = {
      hostname: 'api.brevo.com',
      path: '/v3/smtp/email',
      method: 'POST',
      headers: {
        'accept': 'application/json',
        'api-key': BREVO_API_KEY,
        'content-type': 'application/json',
        'content-length': Buffer.byteLength(payload)
      }
    };
    const req = https.request(options, (res) => {
      let data = '';
      res.on('data', (chunk) => data += chunk);
      res.on('end', () => {
        if (res.statusCode >= 200 && res.statusCode < 300) resolve({ success: true });
        else reject(new Error(`Brevo API ${res.statusCode}: ${data}`));
      });
    });
    req.on('error', reject);
    req.write(payload);
    req.end();
  });
}

// 4. Mailjet HTTP API fallback
const MAILJET_API_KEY = process.env.MAILJET_API_KEY ? process.env.MAILJET_API_KEY.trim() : null;
const MAILJET_SECRET_KEY = process.env.MAILJET_SECRET_KEY ? process.env.MAILJET_SECRET_KEY.trim() : null;

async function sendViaMailjet(to, subject, htmlContent) {
  return new Promise((resolve, reject) => {
    const payload = JSON.stringify({
      Messages: [{
        From: { Email: SMTP_USER || 'tolii.team@gmail.com', Name: 'TOLII App' },
        To: [{ Email: to }],
        Subject: subject,
        HTMLPart: htmlContent
      }]
    });
    const auth = Buffer.from(`${MAILJET_API_KEY}:${MAILJET_SECRET_KEY}`).toString('base64');
    const options = {
      hostname: 'api.mailjet.com',
      path: '/v3.1/send',
      method: 'POST',
      headers: {
        'Authorization': `Basic ${auth}`,
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(payload)
      }
    };
    const req = https.request(options, (res) => {
      let data = '';
      res.on('data', (chunk) => data += chunk);
      res.on('end', () => {
        if (res.statusCode >= 200 && res.statusCode < 300) resolve({ success: true });
        else reject(new Error(`Mailjet ${res.statusCode}: ${data}`));
      });
    });
    req.on('error', reject);
    req.write(payload);
    req.end();
  });
}

// 3. Resend last-resort fallback
const RESEND_API_KEY = process.env.RESEND_API_KEY;
const resend = RESEND_API_KEY ? new Resend(RESEND_API_KEY) : null;


// 3. Initialize Firebase Admin safely (supports FIREBASE_SERVICE_ACCOUNT env, local serviceAccountKey.json, or Emulator)
let isFirebaseAdminInitialized = false;
try {
  const fs = require('fs');
  const path = require('path');
  const localKeyPath = path.join(__dirname, 'serviceAccountKey.json');

  if (process.env.FIREBASE_SERVICE_ACCOUNT) {
    const serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount)
    });
    isFirebaseAdminInitialized = true;
    console.log('[FIREBASE] Admin initialized successfully with FIREBASE_SERVICE_ACCOUNT');
  } else if (process.env.FIRESTORE_EMULATOR_HOST) {
    admin.initializeApp();
    isFirebaseAdminInitialized = true;
    console.log('[FIREBASE] Admin initialized with Firestore Emulator');
  } else if (process.env.NODE_ENV !== 'test' && fs.existsSync(localKeyPath)) {
    const serviceAccount = JSON.parse(fs.readFileSync(localKeyPath, 'utf8'));
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount)
    });
    isFirebaseAdminInitialized = true;
    console.log('[FIREBASE] Admin initialized successfully with local serviceAccountKey.json');
  } else {
    console.log('[FIREBASE] Admin initialization deferred (no SERVICE_ACCOUNT or EMULATOR provided)');
  }
} catch (e) {
  console.warn('[FIREBASE WARN] Firebase Admin initialization skipped:', e.message);
  isFirebaseAdminInitialized = false;
}

// 4. In-Memory Store for OTPs and Rate Limiting
const otpStore = new Map();
const OTP_SECRET = process.env.OTP_SECRET || 'tolii_secure_secret_salt_2026';
const OTP_EXPIRY_MS = 5 * 60 * 1000; // 5 minutes
const RESEND_COOLDOWN_MS = 60 * 1000; // 60 seconds
const MAX_ATTEMPTS = 5;
const STATIC_LOGIN_EMAIL = (process.env.STATIC_LOGIN_EMAIL || 'tolli@gmail.com').trim().toLowerCase();

async function mintFirebaseCustomTokenForEmail(cleanEmail, { seedStaticProfile = false } = {}) {
  let customToken = null;
  let firebaseUid = null;

  if (isFirebaseAdminInitialized) {
    try {
      let userRecord;
      try {
        userRecord = await admin.auth().getUserByEmail(cleanEmail);
      } catch (_) {
        userRecord = await admin.auth().createUser({
          email: cleanEmail,
          emailVerified: true,
          ...(seedStaticProfile ? { displayName: 'Tolii Player' } : {}),
        });
      }

      firebaseUid = userRecord.uid;

      if (seedStaticProfile) {
        try {
          const db = admin.firestore();
          const userRef = db.collection('users').doc(firebaseUid);
          const userSnap = await userRef.get();
          if (!userSnap.exists) {
            const candidateUsername = 'tolli';
            const unameRef = db.collection('usernames').doc(candidateUsername);
            const unameSnap = await unameRef.get();
            const chosenUsername = (!unameSnap.exists || unameSnap.data()?.uid === firebaseUid)
              ? candidateUsername
              : `tolli_${firebaseUid.slice(0, 6).toLowerCase()}`;

            const batch = db.batch();
            batch.set(db.collection('usernames').doc(chosenUsername), {
              uid: firebaseUid,
              username: chosenUsername,
              createdAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            batch.set(userRef, {
              uid: firebaseUid,
              firstName: 'Tolii',
              lastName: 'Player',
              username: chosenUsername,
              normalizedUsername: chosenUsername,
              email: cleanEmail,
              phoneNumber: '',
              selectedCity: 'Bhavnagar',
              locationSummary: 'Bhavnagar',
              interests: ['Box Cricket', 'Badminton'],
              authProvider: 'static_email',
              isProfileComplete: true,
              createdAt: admin.firestore.FieldValue.serverTimestamp(),
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            await batch.commit();
          }
        } catch (profileSeedErr) {
          console.warn('[AUTH WARN] Static profile seed skipped:', profileSeedErr.message);
        }
      }

      customToken = await admin.auth().createCustomToken(firebaseUid);
      console.log(`[AUTH] Minted Firebase Custom Token for user ${cleanEmail} (${firebaseUid})`);
    } catch (authErr) {
      console.error('[AUTH ERROR]:', authErr.message);
    }
  }

  return { customToken, firebaseUid };
}

// Hash OTP with SHA256 + salt
function hashOtp(email, otp) {
  return crypto.createHmac('sha256', OTP_SECRET).update(`${email.toLowerCase()}:${otp}`).digest('hex');
}

function getOtpSessionDocId(email) {
  return crypto.createHash('sha256').update(email.toLowerCase()).digest('hex');
}

async function getOtpRecord(email) {
  if (isFirebaseAdminInitialized) {
    try {
      const snap = await admin.firestore().collection('otp_sessions').doc(getOtpSessionDocId(email)).get();
      if (snap.exists) return snap.data();
    } catch (e) {
      console.warn('[OTP STORE WARN] Firestore read fallback:', e.message);
    }
  }
  return otpStore.get(email) || null;
}

async function saveOtpRecord(email, record) {
  otpStore.set(email, record);
  if (isFirebaseAdminInitialized) {
    try {
      await admin.firestore().collection('otp_sessions').doc(getOtpSessionDocId(email)).set(record);
    } catch (e) {
      console.warn('[OTP STORE WARN] Firestore write fallback:', e.message);
    }
  }
}

async function deleteOtpRecord(email) {
  otpStore.delete(email);
  if (isFirebaseAdminInitialized) {
    try {
      await admin.firestore().collection('otp_sessions').doc(getOtpSessionDocId(email)).delete();
    } catch (e) {
      console.warn('[OTP STORE WARN] Firestore delete fallback:', e.message);
    }
  }
}

// Clean expired OTPs periodically (every 10 minutes; unref so tests exit cleanly)
const otpCleanupTimer = setInterval(() => {
  const now = Date.now();
  for (const [email, record] of otpStore.entries()) {
    if (now > record.expiresAt) {
      otpStore.delete(email);
    }
  }
}, 10 * 60 * 1000);
if (otpCleanupTimer.unref) otpCleanupTimer.unref();

// Helper to generate aesthetic sports email HTML
function generateOtpHtml(otp) {
  return `
    <!DOCTYPE html>
    <html>
    <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>TOLII Verification Code</title>
    </head>
    <body style="margin: 0; padding: 0; background-color: #F8FAFC; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif;">
      <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color: #F8FAFC; padding: 40px 16px;">
        <tr>
          <td align="center">
            <table role="presentation" width="100%" max-width="520px" cellspacing="0" cellpadding="0" border="0" style="max-width: 520px; background-color: #FFFFFF; border-radius: 24px; overflow: hidden; box-shadow: 0 10px 30px rgba(6, 62, 158, 0.08); border: 1px solid #E2E8F0;">
              
              <!-- Hero Header -->
              <tr>
                <td style="background: linear-gradient(135deg, #063E9E 0%, #032561 100%); padding: 36px 32px; text-align: center;">
                  <div style="display: inline-block; background: rgba(255, 255, 255, 0.15); border: 1px solid rgba(255, 255, 255, 0.25); border-radius: 12px; padding: 6px 16px; margin-bottom: 14px;">
                    <span style="font-size: 14px; font-weight: 700; color: #FFFFFF; letter-spacing: 2px; text-transform: uppercase;">⚽ 🏏 🏸 🎾 🚴</span>
                  </div>
                  <h1 style="margin: 0; font-size: 32px; font-weight: 900; color: #FFFFFF; letter-spacing: -0.5px;">TOLII</h1>
                  <p style="margin: 6px 0 0 0; font-size: 14px; color: #BFDBFE; font-weight: 500; letter-spacing: 0.3px;">Play Sports • Meet Players • Join Games</p>
                </td>
              </tr>

              <!-- Content Body -->
              <tr>
                <td style="padding: 36px 32px 28px 32px; text-align: center;">
                  <h2 style="margin: 0 0 10px 0; font-size: 20px; font-weight: 700; color: #0F172A;">Your Login Verification Code</h2>
                  <p style="margin: 0 0 24px 0; font-size: 15px; color: #64748B; line-height: 1.5;">
                    Use the 6-digit code below to securely sign in to your TOLII account.
                  </p>

                  <!-- High-Impact OTP Display Box -->
                  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="margin: 0 auto 24px auto;">
                    <tr>
                      <td style="background-color: #F0F5FF; border: 2px dashed #063E9E; border-radius: 16px; padding: 22px 16px; text-align: center;">
                        <span style="font-family: 'Courier New', Courier, monospace, sans-serif; font-size: 38px; font-weight: 800; letter-spacing: 10px; color: #063E9E; display: inline-block; margin-left: 10px;">${otp}</span>
                      </td>
                    </tr>
                  </table>

                  <!-- Expiry & Security Badges -->
                  <div style="background-color: #FFFBEB; border: 1px solid #FEF3C7; border-radius: 12px; padding: 12px 16px; margin-bottom: 24px; text-align: left;">
                    <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0">
                      <tr>
                        <td width="24" valign="top" style="font-size: 16px; line-height: 1;">⏱️</td>
                        <td style="font-size: 13px; color: #92400E; font-weight: 500; padding-left: 8px;">
                          This code is valid for <strong>5 minutes</strong> only and can be used once.
                        </td>
                      </tr>
                    </table>
                  </div>

                  <p style="margin: 0; font-size: 13px; color: #94A3B8; line-height: 1.4;">
                    If you didn't request this verification code, please disregard this email. Your account remains completely safe.
                  </p>
                </td>
              </tr>

              <!-- Footer -->
              <tr>
                <td style="background-color: #F8FAFC; border-top: 1px solid #E2E8F0; padding: 20px 32px; text-align: center;">
                  <p style="margin: 0 0 6px 0; font-size: 12px; color: #64748B; font-weight: 600;">
                    TOLII Sports Community App
                  </p>
                  <p style="margin: 0; font-size: 11px; color: #94A3B8;">
                    Connecting athletes, turf players & sports lovers everywhere.
                  </p>
                </td>
              </tr>

            </table>
          </td>
        </tr>
      </table>
    </body>
    </html>
  `;
}

// Health check endpoint
app.get('/', (req, res) => {
  res.json({
    status: 'online',
    service: 'TOLII OTP Authentication Service',
    gmailSmtpConfigured: !!(SMTP_USER && SMTP_PASS),
    brevoConfigured: !!BREVO_API_KEY,
    gmailApiConfigured: !!(GMAIL_CLIENT_ID && GMAIL_CLIENT_SECRET && GMAIL_REFRESH_TOKEN),
    sendgridConfigured: !!SENDGRID_API_KEY,
    mailjetConfigured: !!(MAILJET_API_KEY && MAILJET_SECRET_KEY),
    resendConfigured: !!resend,
    timestamp: new Date().toISOString()
  });
});

// Diagnostic endpoint to test all configured email transports
app.get('/api/test-transports', async (req, res) => {
  const testEmail = req.query.email || SMTP_USER || 'tolii.team@gmail.com';
  const results = {};

  // 1. Gmail API test
  if (GMAIL_CLIENT_ID && GMAIL_CLIENT_SECRET && GMAIL_REFRESH_TOKEN) {
    try {
      const token = await Promise.race([
        getGmailAccessToken(),
        new Promise((_, reject) => setTimeout(() => reject(new Error('Token fetch timeout (5s)')), 5000))
      ]);
      results.gmailApi = { success: true, message: 'OAuth2 token obtained successfully', tokenPrefix: token.substring(0, 10) + '...' };
    } catch (e) {
      results.gmailApi = {
        success: false,
        error: e.message,
        configuredClientId: GMAIL_CLIENT_ID ? (GMAIL_CLIENT_ID.substring(0, 25) + '...' + GMAIL_CLIENT_ID.slice(-10)) : null
      };
    }
  } else {
    results.gmailApi = { success: false, error: 'Not configured (missing CLIENT_ID, CLIENT_SECRET or REFRESH_TOKEN)' };
  }

  // 2. Brevo API test
  if (BREVO_API_KEY) {
    try {
      await Promise.race([
        sendViaBrevoApi(testEmail, 'TOLII Test Diagnostic', '<p>Test</p>'),
        new Promise((_, reject) => setTimeout(() => reject(new Error('Brevo timeout (6s)')), 6000))
      ]);
      results.brevo = { success: true, message: 'Brevo email sent successfully' };
    } catch (e) {
      results.brevo = { success: false, error: e.message };
    }
  } else {
    results.brevo = { success: false, error: 'Not configured (missing BREVO_API_KEY)' };
  }

  // 3. Mailjet test
  if (MAILJET_API_KEY && MAILJET_SECRET_KEY) {
    try {
      await Promise.race([
        sendViaMailjet(testEmail, 'TOLII Test Diagnostic', '<p>Test</p>'),
        new Promise((_, reject) => setTimeout(() => reject(new Error('Mailjet timeout (6s)')), 6000))
      ]);
      results.mailjet = { success: true, message: 'Mailjet email sent successfully' };
    } catch (e) {
      results.mailjet = { success: false, error: e.message };
    }
  } else {
    results.mailjet = { success: false, error: 'Not configured (missing MAILJET keys)' };
  }

  // 4. Gmail SMTP test
  if (SMTP_USER && SMTP_PASS) {
    try {
      const transport = createGmailTransport();
      await Promise.race([
        transport.verify(),
        new Promise((_, reject) => setTimeout(() => reject(new Error('Gmail SMTP verify timeout (4s)')), 4000))
      ]);
      transport.close();
      results.gmailSmtp = { success: true, message: 'SMTP connection verified' };
    } catch (e) {
      results.gmailSmtp = { success: false, error: e.message };
    }
  } else {
    results.gmailSmtp = { success: false, error: 'Not configured (missing SMTP_USER or SMTP_PASS)' };
  }

  return res.json({ timestamp: new Date().toISOString(), testEmail, results });
});

// ─────────────────────────────────────────────────────────
// Endpoint 1: Request OTP
// ─────────────────────────────────────────────────────────
app.post('/api/request-otp', async (req, res) => {
  try {
    const { email } = req.body;
    if (!email || typeof email !== 'string') {
      return res.status(400).json({ success: false, message: 'Valid email is required' });
    }

    const cleanEmail = email.trim().toLowerCase();
    const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
    if (!emailRegex.test(cleanEmail)) {
      return res.status(400).json({ success: false, message: 'Invalid email address format' });
    }

    const now = Date.now();

    // Check resend cooldown across Firestore & memory
    const existing = await getOtpRecord(cleanEmail);
    if (existing && (now - existing.lastRequestedAt < RESEND_COOLDOWN_MS)) {
      const waitSeconds = Math.ceil((RESEND_COOLDOWN_MS - (now - existing.lastRequestedAt)) / 1000);
      return res.status(429).json({
        success: false,
        message: `Please wait ${waitSeconds} seconds before requesting a new code.`
      });
    }

    // Generate cryptographically secure 6-digit OTP
    const otp = crypto.randomInt(100000, 999999).toString();
    const otpHash = hashOtp(cleanEmail, otp);

    // Save record in Firestore (if active) + memory
    await saveOtpRecord(cleanEmail, {
      email: cleanEmail,
      hash: otpHash,
      expiresAt: now + OTP_EXPIRY_MS,
      attempts: 0,
      lastRequestedAt: now,
      used: false
    });

    const emailSubject = `${otp} is your TOLII verification code`;
    const emailHtml = generateOtpHtml(otp);

    // Fast multi-tier dispatch — Prioritize fast HTTPS APIs to avoid blocked SMTP ports hanging
    let emailSent = false;
    const transportErrors = [];

    // Attempt 1: Brevo HTTP API — fast (~400ms), permanent static key, NEVER expires
    if (!emailSent && BREVO_API_KEY) {
      try {
        await Promise.race([
          sendViaBrevoApi(cleanEmail, emailSubject, emailHtml),
          new Promise((_, reject) => setTimeout(() => reject(new Error('Brevo timeout')), 6000))
        ]);
        console.log(`[OTP] ✅ Dispatched via Brevo API to ${cleanEmail}`);
        emailSent = true;
      } catch (err) {
        console.warn(`[OTP] ⚠️ Brevo API failed (${err.message}), trying Gmail API...`);
        transportErrors.push({ transport: 'Brevo API', error: err.message });
      }
    }

    // Attempt 2: Gmail API over HTTPS (OAuth2) — fast fallback (~500ms), 500/day
    if (!emailSent && GMAIL_CLIENT_ID && GMAIL_CLIENT_SECRET && GMAIL_REFRESH_TOKEN) {
      try {
        await Promise.race([
          sendViaGmailApi(cleanEmail, emailSubject, emailHtml),
          new Promise((_, reject) => setTimeout(() => reject(new Error('Gmail API timeout')), 8000))
        ]);
        console.log(`[OTP] ✅ Dispatched via Gmail API to ${cleanEmail}`);
        emailSent = true;
      } catch (err) {
        console.warn(`[OTP] ⚠️ Gmail API failed (${err.message}), trying SendGrid...`);
        transportErrors.push({ transport: 'Gmail API', error: err.message });
      }
    }

    // Attempt 3: SendGrid HTTP API — fast (~400ms)
    if (!emailSent && SENDGRID_API_KEY) {
      try {
        await Promise.race([
          sendViaSendGrid(cleanEmail, emailSubject, emailHtml),
          new Promise((_, reject) => setTimeout(() => reject(new Error('SendGrid timeout')), 6000))
        ]);
        console.log(`[OTP] ✅ Dispatched via SendGrid to ${cleanEmail}`);
        emailSent = true;
      } catch (err) {
        console.warn(`[OTP] ⚠️ SendGrid failed (${err.message}), trying Mailjet...`);
        transportErrors.push({ transport: 'SendGrid', error: err.message });
      }
    }

    // Attempt 4: Mailjet HTTP API
    if (!emailSent && MAILJET_API_KEY && MAILJET_SECRET_KEY) {
      try {
        await Promise.race([
          sendViaMailjet(cleanEmail, emailSubject, emailHtml),
          new Promise((_, reject) => setTimeout(() => reject(new Error('Mailjet timeout')), 6000))
        ]);
        console.log(`[OTP] ✅ Dispatched via Mailjet to ${cleanEmail}`);
        emailSent = true;
      } catch (err) {
        console.warn(`[OTP] ⚠️ Mailjet failed (${err.message}), trying Resend...`);
        transportErrors.push({ transport: 'Mailjet', error: err.message });
      }
    }

    // Attempt 5: Resend HTTP API
    if (!emailSent && resend) {
      try {
        const emailResult = await resend.emails.send({
          from: 'TOLII <onboarding@resend.dev>',
          to: cleanEmail,
          subject: emailSubject,
          html: emailHtml
        });
        if (emailResult.error) throw new Error(emailResult.error.message || 'Resend error');
        console.log(`[OTP] ✅ Dispatched via Resend to ${cleanEmail}`);
        emailSent = true;
      } catch (err) {
        console.warn(`[OTP] ⚠️ Resend failed (${err.message})`);
        transportErrors.push({ transport: 'Resend', error: err.message });
      }
    }

    // Attempt 6: Gmail SMTP fallback (short 4s timeout so it doesn't hang if port 465 is blocked on cloud)
    if (!emailSent && SMTP_USER && SMTP_PASS) {
      try {
        const transport = createGmailTransport();
        await Promise.race([
          transport.sendMail({
            from: `"TOLII App" <${SMTP_USER}>`,
            to: cleanEmail,
            subject: emailSubject,
            html: emailHtml
          }),
          new Promise((_, reject) => setTimeout(() => reject(new Error('Gmail SMTP port blocked or timed out')), 4000))
        ]);
        transport.close();
        console.log(`[OTP] ✅ Dispatched via Gmail SMTP to ${cleanEmail}`);
        emailSent = true;
      } catch (err) {
        console.warn(`[OTP] ⚠️ Gmail SMTP failed (${err.message})`);
        transportErrors.push({ transport: 'Gmail SMTP', error: err.message });
      }
    }

    if (!emailSent) {
      const errorSummary = transportErrors.map(e => `${e.transport}: ${e.error}`).join(' | ');
      console.error(`[OTP Error] All email transports failed: ${errorSummary}`);
      return res.status(500).json({
        success: false,
        message: `Failed to send email: ${errorSummary || 'No email transport available. Please check server configuration.'}`,
        transportErrors
      });
    }

    return res.json({
      success: true,
      message: 'OTP sent to your email successfully.'
    });
  } catch (error) {
    console.error('[OTP Error in /request-otp]:', error.message || error);
    return res.status(500).json({
      success: false,
      message: `Failed to send email: ${error.message || 'Check server configuration'}`
    });
  }
});

// ─────────────────────────────────────────────────────────
// Endpoint 2: Verify OTP
// ─────────────────────────────────────────────────────────
app.post('/api/verify-otp', async (req, res) => {
  try {
    const { email, otp } = req.body;
    if (!email || !otp) {
      return res.status(400).json({ success: false, message: 'Email and 6-digit OTP are required' });
    }

    const cleanEmail = email.trim().toLowerCase();
    const cleanOtp = otp.toString().trim();

    const record = await getOtpRecord(cleanEmail);
    if (!record) {
      return res.status(400).json({
        success: false,
        message: 'No active OTP request found. Please request a new code.'
      });
    }

    if (Date.now() > record.expiresAt) {
      await deleteOtpRecord(cleanEmail);
      return res.status(400).json({
        success: false,
        message: 'OTP has expired. Please request a new code.'
      });
    }

    if (record.used) {
      return res.status(400).json({
        success: false,
        message: 'This OTP has already been used. Please request a new code.'
      });
    }

    if (record.attempts >= MAX_ATTEMPTS) {
      await deleteOtpRecord(cleanEmail);
      return res.status(429).json({
        success: false,
        message: 'Too many incorrect attempts. Please request a new code.'
      });
    }

    // Verify hash (constant-time comparison)
    const expectedHash = hashOtp(cleanEmail, cleanOtp);
    if (!constantTimeCompare(record.hash, expectedHash)) {
      record.attempts += 1;
      await saveOtpRecord(cleanEmail, record);
      return res.status(400).json({
        success: false,
        message: `Incorrect OTP code. ${MAX_ATTEMPTS - record.attempts} attempts remaining.`
      });
    }

    // OTP Verified! Consume & delete record
    record.used = true;
    await deleteOtpRecord(cleanEmail);

    // Mint Firebase Custom Token using shared helper
    const { customToken, firebaseUid } = await mintFirebaseCustomTokenForEmail(cleanEmail);

    if (!customToken && process.env.NODE_ENV !== 'test') {
      return res.status(503).json({
        success: false,
        message: 'Authentication token service unavailable on server. Please contact support or use Google Sign-In.'
      });
    }

    return res.json({
      success: true,
      message: 'OTP verified successfully.',
      email: cleanEmail,
      firebaseToken: customToken,
      uid: firebaseUid
    });
  } catch (error) {
    console.error('[OTP Error in /verify-otp]:', error);
    return res.status(500).json({
      success: false,
      message: 'Verification failed. Please try again.'
    });
  }
});

// ─────────────────────────────────────────────────────────
// Endpoint 2B: Static Direct Login (No OTP for configured static test email)
// ─────────────────────────────────────────────────────────
app.post('/api/auth/static-login', async (req, res) => {
  try {
    const { email } = req.body || {};
    if (!email || typeof email !== 'string') {
      return res.status(400).json({ success: false, message: 'Valid email is required.' });
    }

    const cleanEmail = email.trim().toLowerCase();
    if (cleanEmail !== STATIC_LOGIN_EMAIL) {
      return res.status(403).json({
        success: false,
        message: 'Direct login without OTP is only enabled for the designated static account.'
      });
    }

    const { customToken, firebaseUid } = await mintFirebaseCustomTokenForEmail(cleanEmail, {
      seedStaticProfile: true,
    });

    if (!customToken && process.env.NODE_ENV !== 'test') {
      return res.status(503).json({
        success: false,
        message: 'Authentication token service unavailable on server. Please verify Firebase Admin configuration.'
      });
    }

    return res.json({
      success: true,
      message: 'Static direct login verified.',
      email: cleanEmail,
      firebaseToken: customToken,
      uid: firebaseUid
    });
  } catch (error) {
    console.error('[AUTH Error in /api/auth/static-login]:', error);
    return res.status(500).json({
      success: false,
      message: 'Direct login failed. Please try again.'
    });
  }
});

// ─────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────
// VENUE BOOKING & RAZORPAY INTEGRATION ENDPOINTS
// ─────────────────────────────────────────────────────────

// Trusted Venue & Court configuration for server-side authoritative pricing, timezone & operating hours
const TRUSTED_VENUE_CONFIGS = {
  'venue_sidsar_arena': {
    venueId: 'venue_sidsar_arena',
    name: 'Sports Arena Sidsar',
    timezone: 'Asia/Kolkata',
    utcOffsetMinutes: 330,
    operatingHours: '06:00 AM - 11:00 PM',
    closedDates: [],
    blockedSlots: [],
  },
  'venue_bhavnagar_club': {
    venueId: 'venue_bhavnagar_club',
    name: 'Bhavnagar Sports Club',
    timezone: 'Asia/Kolkata',
    utcOffsetMinutes: 330,
    operatingHours: '05:30 AM - 10:30 PM',
    closedDates: [],
    blockedSlots: [],
  },
  'venue_victoria_turf': {
    venueId: 'venue_victoria_turf',
    name: 'Victoria Park Turf',
    timezone: 'Asia/Kolkata',
    utcOffsetMinutes: 330,
    operatingHours: '06:00 AM - 11:30 PM',
    closedDates: [],
    blockedSlots: [],
  },
  'venue_bodakdev_academy': {
    venueId: 'venue_bodakdev_academy',
    name: 'Bodakdev Sports Academy',
    timezone: 'Asia/Kolkata',
    utcOffsetMinutes: 330,
    operatingHours: '06:00 AM - 11:00 PM',
    closedDates: [],
    blockedSlots: [],
  },
};

const TRUSTED_COURT_CONFIGS = {
  'court_sidsar_cricket_1': { venueId: 'venue_sidsar_arena', hourlyRatePaise: 80000, operatingHours: '06:00 AM - 11:00 PM', minMinutes: 30, timezone: 'Asia/Kolkata' },
  'court_sidsar_pickleball_1': { venueId: 'venue_sidsar_arena', hourlyRatePaise: 60000, operatingHours: '06:00 AM - 11:00 PM', minMinutes: 30, timezone: 'Asia/Kolkata' },
  'court_bsc_badminton_1': { venueId: 'venue_bhavnagar_club', hourlyRatePaise: 50000, operatingHours: '05:30 AM - 10:30 PM', minMinutes: 30, timezone: 'Asia/Kolkata' },
  'court_bsc_tennis_1': { venueId: 'venue_bhavnagar_club', hourlyRatePaise: 90000, operatingHours: '05:30 AM - 10:30 PM', minMinutes: 30, timezone: 'Asia/Kolkata' },
  'court_vpt_football_1': { venueId: 'venue_victoria_turf', hourlyRatePaise: 120000, operatingHours: '06:00 AM - 11:30 PM', minMinutes: 30, timezone: 'Asia/Kolkata' },
  'court_vpt_cricket_1': { venueId: 'venue_victoria_turf', hourlyRatePaise: 100000, operatingHours: '06:00 AM - 11:30 PM', minMinutes: 30, timezone: 'Asia/Kolkata' },
  'court_bsa_pickleball_1': { venueId: 'venue_bodakdev_academy', hourlyRatePaise: 70000, operatingHours: '06:00 AM - 11:00 PM', minMinutes: 30, timezone: 'Asia/Kolkata' },
};

// In-Memory store for bookings, active holds & blocked/holiday overrides (supports test/local standalone execution)
const inMemoryBookingsStore = new Map();
const inMemoryBlockedSlots = new Map(); // key: `${venueId}::${courtId}::${dateStr}` -> Array<{ startTime, endTime, reason }>
const inMemoryHolidays = new Map(); // key: `${venueId}::${dateStr}` -> reason string

// Per-(courtId, date) mutex queue to serialize overlapping reserve/lock checks cleanly
const courtDateLockQueues = new Map();
function withCourtDateLock(courtId, dateStr, taskFn) {
  const key = `${courtId}::${dateStr}`;
  const prev = courtDateLockQueues.get(key) || Promise.resolve();
  const run = prev.then(() => taskFn(), () => taskFn());
  const cleanup = run.finally(() => {
    if (courtDateLockQueues.get(key) === cleanup) {
      courtDateLockQueues.delete(key);
    }
  });
  courtDateLockQueues.set(key, cleanup);
  return run;
}

function parseTimeToMinutes(timeStr) {
  if (!timeStr) return 0;
  const cleaned = String(timeStr).trim().toUpperCase();
  const parts = cleaned.split(' ');
  const timeParts = parts[0].split(':');
  let hour = parseInt(timeParts[0], 10) || 0;
  const minute = timeParts.length > 1 ? (parseInt(timeParts[1], 10) || 0) : 0;
  if (parts.length > 1) {
    const period = parts[1];
    if (period === 'PM' && hour < 12) hour += 12;
    else if (period === 'AM' && hour === 12) hour = 0;
  }
  return hour * 60 + minute;
}

function formatMinutesToTime(minutes) {
  let totalMinutes = ((minutes % 1440) + 1440) % 1440;
  const hour24 = Math.floor(totalMinutes / 60);
  const minute = totalMinutes % 60;
  const period = hour24 >= 12 ? 'PM' : 'AM';
  let hour12 = hour24 % 12;
  if (hour12 === 0) hour12 = 12;
  return `${String(hour12).padStart(2, '0')}:${String(minute).padStart(2, '0')} ${period}`;
}

function parseOperatingHours(opHoursStr) {
  try {
    const parts = String(opHoursStr).split('-');
    if (parts.length === 2) {
      const openMinutes = parseTimeToMinutes(parts[0]);
      let closeMinutes = parseTimeToMinutes(parts[1]);
      const closeTrimmed = parts[1].trim().toUpperCase();
      if (closeMinutes === 0 && (closeTrimmed.startsWith('12:00 AM') || closeTrimmed === '24:00' || openMinutes > 0)) {
        closeMinutes = 1440;
      }
      return { openMinutes, closeMinutes };
    }
  } catch (_) {}
  return { openMinutes: 360, closeMinutes: 1380 };
}

function doIntervalsOverlap(startA, endA, startB, endB) {
  return startA < endB && startB < endA;
}

// Get wall-clock date/time components in an IANA timezone (handles DST & UTC servers reliably)
function getZonedParts(epochMs, timeZone = 'Asia/Kolkata', fallbackOffsetMinutes = 330) {
  try {
    const dtf = new Intl.DateTimeFormat('en-US', {
      timeZone,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hour12: false,
      hourCycle: 'h23',
    });
    const parts = dtf.formatToParts(new Date(epochMs));
    const map = {};
    for (const p of parts) {
      if (p.type !== 'literal') map[p.type] = parseInt(p.value, 10);
    }
    const year = map.year;
    const month = map.month;
    const day = map.day;
    const hour = map.hour === 24 ? 0 : map.hour;
    const minute = map.minute;
    const dateStr = `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
    const minutesFromMidnight = hour * 60 + minute;
    // Compute effective UTC offset at this epoch instant
    const wallAsUtcMs = Date.UTC(year, month - 1, day, hour, minute, map.second || 0);
    const utcSecMs = Math.floor(epochMs / 1000) * 1000;
    const offsetMinutes = Math.round((wallAsUtcMs - utcSecMs) / 60000);
    return { year, month, day, hour, minute, dateStr, minutesFromMidnight, offsetMinutes };
  } catch (_) {
    const shifted = new Date(epochMs + fallbackOffsetMinutes * 60000);
    const year = shifted.getUTCFullYear();
    const month = shifted.getUTCMonth() + 1;
    const day = shifted.getUTCDate();
    const hour = shifted.getUTCHours();
    const minute = shifted.getUTCMinutes();
    const dateStr = `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
    return {
      year,
      month,
      day,
      hour,
      minute,
      dateStr,
      minutesFromMidnight: hour * 60 + minute,
      offsetMinutes: fallbackOffsetMinutes,
    };
  }
}

// Convert wall-clock (YYYY-MM-DD, minutesFromMidnight) in venue's IANA timezone to UTC epoch ms
function zonedWallTimeToEpochMs(dateStr, minutesFromMidnight, timeZone = 'Asia/Kolkata', fallbackOffsetMinutes = 330) {
  const [y, m, d] = String(dateStr).split('-').map(Number);
  const dayOffset = Math.floor(minutesFromMidnight / 1440);
  const normMins = ((minutesFromMidnight % 1440) + 1440) % 1440;
  const targetHours = Math.floor(normMins / 60);
  const targetMins = normMins % 60;
  const targetWallUtcMs = Date.UTC(y, m - 1, d + dayOffset, targetHours, targetMins, 0);

  // Two-step fixed-point convergence handles DST transitions cleanly
  let guessMs = targetWallUtcMs - fallbackOffsetMinutes * 60000;
  for (let i = 0; i < 3; i++) {
    const zoned = getZonedParts(guessMs, timeZone, fallbackOffsetMinutes);
    const zonedWallMs = Date.UTC(zoned.year, zoned.month - 1, zoned.day, zoned.hour, zoned.minute, 0);
    const diffMs = targetWallUtcMs - zonedWallMs;
    if (diffMs === 0) break;
    guessMs += diffMs;
  }
  return guessMs;
}

async function resolveVenueAndCourtConfig(venueId, courtId) {
  let venueCfg = TRUSTED_VENUE_CONFIGS[venueId] ? { ...TRUSTED_VENUE_CONFIGS[venueId] } : null;
  let courtCfg = TRUSTED_COURT_CONFIGS[courtId] ? { ...TRUSTED_COURT_CONFIGS[courtId] } : null;

  if (!venueCfg && courtCfg && TRUSTED_VENUE_CONFIGS[courtCfg.venueId]) {
    venueCfg = { ...TRUSTED_VENUE_CONFIGS[courtCfg.venueId] };
  }

  // Pull dynamic venue / court / holiday / pricing metadata from Firestore when initialized
  if (isFirebaseAdminInitialized && venueId) {
    try {
      const venueDoc = await admin.firestore().collection('venues').doc(venueId).get();
      if (venueDoc.exists) {
        const vData = venueDoc.data() || {};
        venueCfg = {
          ...(venueCfg || {}),
          venueId,
          name: vData.name || (venueCfg && venueCfg.name) || 'Tolii Partner Venue',
          operatingHours: vData.operatingHours || (venueCfg && venueCfg.operatingHours) || '06:00 AM - 11:00 PM',
          timezone: vData.timezone || (venueCfg && venueCfg.timezone) || 'Asia/Kolkata',
          utcOffsetMinutes: typeof vData.utcOffsetMinutes === 'number'
            ? vData.utcOffsetMinutes
            : ((venueCfg && venueCfg.utcOffsetMinutes) || 330),
          closedDates: Array.isArray(vData.closedDates) ? vData.closedDates : ((venueCfg && venueCfg.closedDates) || []),
          blockedSlots: Array.isArray(vData.blockedIntervals)
            ? vData.blockedIntervals
            : (Array.isArray(vData.blockedSlots) ? vData.blockedSlots : ((venueCfg && venueCfg.blockedSlots) || [])),
        };
        if (Array.isArray(vData.courts)) {
          const foundCourt = vData.courts.find(c => c && c.id === courtId);
          if (foundCourt) {
            courtCfg = {
              ...(courtCfg || {}),
              ...foundCourt,
              venueId,
              operatingHours: foundCourt.operatingHours || venueCfg.operatingHours,
              timezone: venueCfg.timezone,
            };
          }
        }
      }
    } catch (err) {
      console.warn('[VENUE CONFIG WARN] Could not load Firestore venue config:', err.message);
    }
  }

  const effectiveTimezone = (venueCfg && venueCfg.timezone) || (courtCfg && courtCfg.timezone) || 'Asia/Kolkata';
  const effectiveOffset = (venueCfg && typeof venueCfg.utcOffsetMinutes === 'number') ? venueCfg.utcOffsetMinutes : 330;
  const operatingHours = (courtCfg && courtCfg.operatingHours) || (venueCfg && venueCfg.operatingHours) || '06:00 AM - 11:00 PM';
  const closedDates = (venueCfg && venueCfg.closedDates) || [];
  const blockedSlots = (venueCfg && venueCfg.blockedSlots) || [];

  return {
    venueId: venueId || (courtCfg && courtCfg.venueId) || 'unknown_venue',
    courtId,
    venueCfg,
    courtCfg,
    timezone: effectiveTimezone,
    utcOffsetMinutes: effectiveOffset,
    operatingHours,
    closedDates,
    blockedSlots,
  };
}

// Compute trusted interval price in paise, supporting optional per-slot pricing periods (e.g. peakHours)
function calculateIntervalPricePaise({ courtCfg, fallbackHourlyRatePaise, startMinutes, durationMinutes }) {
  const baseHourly = (courtCfg && courtCfg.hourlyRatePaise) || fallbackHourlyRatePaise || 60000;
  const pricingPeriods = (courtCfg && Array.isArray(courtCfg.pricingPeriods)) ? courtCfg.pricingPeriods : null;
  if (!pricingPeriods || pricingPeriods.length === 0) {
    return Math.round((baseHourly * durationMinutes) / 60);
  }

  let totalPaise = 0;
  for (let m = startMinutes; m < startMinutes + durationMinutes; m += 30) {
    let slotRate = baseHourly;
    for (const p of pricingPeriods) {
      const pStart = parseTimeToMinutes(p.startTime);
      let pEnd = parseTimeToMinutes(p.endTime);
      if (pEnd === 0 && pStart > 0) pEnd = 1440;
      if (doIntervalsOverlap(m, m + 30, pStart, pEnd) && typeof p.hourlyRatePaise === 'number') {
        slotRate = p.hourlyRatePaise;
        break;
      }
    }
    totalPaise += Math.round((slotRate * 30) / 60);
  }
  return totalPaise;
}

// Helper to gather active candidate bookings from both Firestore and In-Memory store
async function collectCandidateBookingsForCourtDate(courtId, dateStr) {
  const byId = new Map();
  const extras = [];

  if (isFirebaseAdminInitialized) {
    const db = admin.firestore();
    const snapshot = await db.collection('bookings')
      .where('courtId', '==', courtId)
      .where('bookingDate', '==', dateStr)
      .get();
    for (const doc of snapshot.docs) {
      const b = doc.data();
      if (b.bookingId) byId.set(b.bookingId, b);
      else extras.push(b);
    }
  }

  for (const b of inMemoryBookingsStore.values()) {
    if (b.courtId === courtId && b.bookingDate === dateStr) {
      if (b.bookingId) {
        if (!byId.has(b.bookingId)) byId.set(b.bookingId, b);
      } else {
        extras.push(b);
      }
    }
  }

  return [...byId.values(), ...extras];
}

// Single Authoritative Source of Truth for Court/Date Slot Availability
async function computeAvailabilityForCourtDate({ venueId, courtId, dateStr, nowMsOverride = null, timeZoneOverride = null }) {
  const now = typeof nowMsOverride === 'number' ? nowMsOverride : Date.now();
  const cfg = await resolveVenueAndCourtConfig(venueId, courtId);
  const tz = timeZoneOverride || cfg.timezone;
  const opHours = parseOperatingHours(cfg.operatingHours);
  const venueNowParts = getZonedParts(now, tz, cfg.utcOffsetMinutes);

  const memHolidayKey = `${cfg.venueId}::${dateStr}`;
  const isHoliday = cfg.closedDates.includes(dateStr) || inMemoryHolidays.has(memHolidayKey);
  const holidayReason = inMemoryHolidays.get(memHolidayKey) || (isHoliday ? 'Venue closed for holiday / maintenance.' : null);

  const blockedIntervals = [...cfg.blockedSlots];
  const memBlockedSpecific = inMemoryBlockedSlots.get(`${cfg.venueId}::${courtId}::${dateStr}`) || [];
  const memBlockedVenueWide = inMemoryBlockedSlots.get(`${cfg.venueId}::ALL::${dateStr}`) || [];
  blockedIntervals.push(...memBlockedSpecific, ...memBlockedVenueWide);

  const candidateBookings = await collectCandidateBookingsForCourtDate(courtId, dateStr);
  const activeBookings = [];
  let hasExpiredHold = false;

  for (const b of candidateBookings) {
    const st = (b.bookingStatus || '').toUpperCase();
    if (st === 'CANCELLED' || st === 'REFUNDED' || st === 'REFUND_PENDING' || st === 'CONFLICT_REFUND_PENDING' || st === 'PAYMENT_FAILED' || st === 'EXPIRED') {
      continue;
    }
    if (st === 'HELD' || st === 'TEMPORARILY_LOCKED') {
      if (!b.holdExpiresAt || now >= b.holdExpiresAt) {
        hasExpiredHold = true;
        continue;
      }
    }
    activeBookings.push({
      bookingId: b.bookingId,
      courtId: b.courtId,
      venueId: b.venueId,
      bookingDate: b.bookingDate,
      startTime: b.startTime,
      endTime: b.endTime,
      startTimestamp: b.startTimestamp,
      endTimestamp: b.endTimestamp,
      durationMinutes: b.durationMinutes,
      bookingStatus: b.bookingStatus,
      holdExpiresAt: b.holdExpiresAt,
      userId: b.userId,
    });
  }

  const slots = [];
  for (let startMin = opHours.openMinutes; startMin < opHours.closeMinutes; startMin += 30) {
    const endMin = startMin + 30;
    const startTimeStr = formatMinutesToTime(startMin);
    const endTimeStr = formatMinutesToTime(endMin);
    const slotStartMs = zonedWallTimeToEpochMs(dateStr, startMin, tz, cfg.utcOffsetMinutes);
    const slotEndMs = zonedWallTimeToEpochMs(dateStr, endMin, tz, cfg.utcOffsetMinutes);

    let status = 'AVAILABLE';
    let heldByUserId = null;
    let holdExpiresAt = null;
    let bookingId = null;

    if (isHoliday) {
      status = 'BLOCKED';
    } else {
      for (const blk of blockedIntervals) {
        if ((!blk.courtId || blk.courtId === courtId) && (!blk.date || blk.date === dateStr)) {
          const bStart = parseTimeToMinutes(blk.startTime);
          let bEnd = parseTimeToMinutes(blk.endTime);
          if (bEnd === 0 && bStart > 0) bEnd = 1440;
          if (doIntervalsOverlap(startMin, endMin, bStart, bEnd)) {
            status = 'BLOCKED';
            break;
          }
        }
      }
    }

    if (status !== 'BLOCKED') {
      for (const b of activeBookings) {
        let bStartMin = parseTimeToMinutes(b.startTime);
        let bEndMin = b.endTime ? parseTimeToMinutes(b.endTime) : (bStartMin + (b.durationMinutes || 60));
        if (bEndMin === 0 && bStartMin > 0 && !b.durationMinutes) bEndMin = 1440;
        if (bEndMin <= bStartMin && b.durationMinutes) bEndMin = bStartMin + b.durationMinutes;

        if (doIntervalsOverlap(startMin, endMin, bStartMin, bEndMin)) {
          const st = (b.bookingStatus || '').toUpperCase();
          if (st === 'CONFIRMED' || st === 'COMPLETED') {
            status = 'BOOKED';
            bookingId = b.bookingId;
            break;
          } else if (st === 'BLOCKED') {
            status = 'BLOCKED';
            bookingId = b.bookingId;
            break;
          } else if (st === 'HELD' || st === 'TEMPORARILY_LOCKED') {
            status = 'TEMPORARILY_LOCKED';
            heldByUserId = b.userId;
            holdExpiresAt = b.holdExpiresAt;
            bookingId = b.bookingId;
          }
        }
      }
    }

    const isPastDate = dateStr < venueNowParts.dateStr;
    const isPastOrStartedToday = dateStr === venueNowParts.dateStr && slotStartMs <= now;
    if (status !== 'BOOKED' && status !== 'BLOCKED' && (isPastDate || isPastOrStartedToday)) {
      status = isPastDate ? 'EXPIRED' : 'PAST';
      heldByUserId = null;
      holdExpiresAt = null;
    }

    slots.push({
      id: `${courtId}_${dateStr}_slot_${startMin}`,
      startTime: startTimeStr,
      endTime: endTimeStr,
      startMinutes: startMin,
      endMinutes: endMin,
      startTimestampMs: slotStartMs,
      endTimestampMs: slotEndMs,
      status,
      isBookable: status === 'AVAILABLE',
      bookingId,
      heldByUserId,
      holdExpiresAt,
      pricePaise: calculateIntervalPricePaise({
        courtCfg: cfg.courtCfg,
        startMinutes: startMin,
        durationMinutes: 30,
      }),
    });
  }

  return {
    success: true,
    venueId: cfg.venueId,
    courtId,
    bookingDate: dateStr,
    serverNowMs: now,
    venueTimezone: tz,
    venueUtcOffsetMinutes: venueNowParts.offsetMinutes,
    venueLocalDate: venueNowParts.dateStr,
    venueCurrentMinutes: venueNowParts.minutesFromMidnight,
    operatingHours: cfg.operatingHours,
    isHoliday,
    holidayReason,
    hasExpiredHold,
    bookings: activeBookings,
    slots,
  };
}

// Helper to synchronize slot_locks collection in Firestore
async function releaseSlotLocksForBooking({ bookingId, courtId, bookingDate, startTime, durationMinutes }) {
  if (!isFirebaseAdminInitialized || !courtId || !bookingDate) return;
  try {
    const db = admin.firestore();
    const startMin = parseTimeToMinutes(startTime || '06:00 AM');
    const dur = parseInt(durationMinutes, 10) || 60;
    const batch = db.batch();
    let ops = 0;
    for (let m = startMin; m < startMin + dur; m += 30) {
      const lockRef = db.collection('slot_locks').doc(`${courtId}_${bookingDate}_${m}`);
      const snap = await lockRef.get();
      if (snap.exists && snap.data().bookingId === bookingId) {
        batch.delete(lockRef);
        ops++;
      }
    }
    if (ops > 0) await batch.commit();
  } catch (err) {
    console.warn('[LOCK RELEASE WARN]:', err.message);
  }
}

async function markSlotLocksStatus({ bookingId, courtId, bookingDate, startTime, durationMinutes, status, userId, holdExpiresAt = null }) {
  if (!isFirebaseAdminInitialized || !courtId || !bookingDate) return;
  try {
    const db = admin.firestore();
    const startMin = parseTimeToMinutes(startTime || '06:00 AM');
    const dur = parseInt(durationMinutes, 10) || 60;
    const batch = db.batch();
    for (let m = startMin; m < startMin + dur; m += 30) {
      const lockRef = db.collection('slot_locks').doc(`${courtId}_${bookingDate}_${m}`);
      batch.set(lockRef, {
        bookingId,
        courtId,
        bookingDate,
        slotStartMin: m,
        userId: userId || null,
        status,
        holdExpiresAt,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  } catch (err) {
    console.warn('[LOCK UPDATE WARN]:', err.message);
  }
}

// ─────────────────────────────────────────────────────────
// SERVER-AUTHORITATIVE PROMOTION & COUPON ENGINE
// ─────────────────────────────────────────────────────────

const PROMO_COUPONS = [
  {
    code: 'TOLII150',
    title: 'First Booking Special',
    description: 'Flat ₹150 OFF on venue bookings of ₹500 or more',
    discountType: 'FIXED_PAISE',
    discountValue: 15000, // ₹150 in paise
    minBookingPaise: 50000, // ₹500 min booking
    maxDiscountPaise: 15000,
    validFrom: '2026-01-01',
    validUntil: '2026-12-31',
    usageLimitPerUser: 1,
    globalUsageLimit: 1000,
    applicableSports: [],
    applicableVenues: [],
  },
  {
    code: 'PLAYSPORTS20',
    title: 'Play More, Save More',
    description: '20% OFF up to ₹200 on all sports arenas',
    discountType: 'PERCENTAGE',
    discountValue: 20, // 20%
    minBookingPaise: 60000, // ₹600 min booking
    maxDiscountPaise: 20000, // ₹200 max cap
    validFrom: '2026-01-01',
    validUntil: '2026-12-31',
    usageLimitPerUser: 3,
    globalUsageLimit: 5000,
    applicableSports: [],
    applicableVenues: [],
  },
  {
    code: 'CRICKET100',
    title: 'Box Cricket Blast',
    description: 'Flat ₹100 OFF on Cricket arenas (min ₹700)',
    discountType: 'FIXED_PAISE',
    discountValue: 10000, // ₹100 in paise
    minBookingPaise: 70000, // ₹700 min booking
    maxDiscountPaise: 10000,
    validFrom: '2026-01-01',
    validUntil: '2026-12-31',
    usageLimitPerUser: 2,
    globalUsageLimit: 2000,
    applicableSports: ['Box Cricket', 'Cricket'],
    applicableVenues: [],
  },
  {
    code: 'WEEKENDVIP',
    title: 'Weekend Champion',
    description: '15% OFF up to ₹150 on weekend games',
    discountType: 'PERCENTAGE',
    discountValue: 15,
    minBookingPaise: 50000,
    maxDiscountPaise: 15000,
    validFrom: '2026-01-01',
    validUntil: '2026-12-31',
    usageLimitPerUser: 2,
    globalUsageLimit: 3000,
    applicableSports: [],
    applicableVenues: [],
  },
];

// Server-authoritative coupon validation & discount calculation (checks Firestore + In-Memory usage)
async function validateAndCalculateCoupon({ couponCode, userId, venueId, sportId, courtPricePaise, bookingDate }) {
  if (!couponCode || typeof couponCode !== 'string' || !couponCode.trim()) {
    return { valid: false, message: 'Coupon code is required.' };
  }
  const code = couponCode.trim().toUpperCase();
  const coupon = PROMO_COUPONS.find(c => c.code.toUpperCase() === code);
  if (!coupon) {
    return { valid: false, message: `Coupon code '${code}' is invalid or does not exist.` };
  }

  const venueParts = getZonedParts(Date.now(), 'Asia/Kolkata', 330);
  const todayStr = venueParts.dateStr;
  if (coupon.validFrom && todayStr < coupon.validFrom) {
    return { valid: false, message: `Coupon '${coupon.code}' is not yet active.` };
  }
  if (coupon.validUntil && todayStr > coupon.validUntil) {
    return { valid: false, message: `Coupon '${coupon.code}' has expired.` };
  }

  // Minimum booking value in paise
  const price = parseInt(courtPricePaise, 10) || 0;
  if (coupon.minBookingPaise && price < coupon.minBookingPaise) {
    const minRupees = Math.round(coupon.minBookingPaise / 100);
    return {
      valid: false,
      message: `Coupon '${coupon.code}' requires a minimum booking value of ₹${minRupees}.`
    };
  }

  // Sport restriction
  if (coupon.applicableSports && coupon.applicableSports.length > 0 && sportId) {
    const matchesSport = coupon.applicableSports.some(s => s.toLowerCase() === sportId.toLowerCase());
    if (!matchesSport) {
      return {
        valid: false,
        message: `Coupon '${coupon.code}' is only applicable for ${coupon.applicableSports.join(', ')}.`
      };
    }
  }

  // Venue restriction
  if (coupon.applicableVenues && coupon.applicableVenues.length > 0 && venueId) {
    const matchesVenue = coupon.applicableVenues.includes(venueId);
    if (!matchesVenue) {
      return {
        valid: false,
        message: `Coupon '${coupon.code}' is not applicable at this venue.`
      };
    }
  }

  // Usage limit per user check against confirmed/completed bookings (Firestore first + memory)
  if (userId && userId !== 'anonymous_user') {
    const seenBookingIds = new Set();
    let usedCount = 0;

    if (isFirebaseAdminInitialized) {
      try {
        const snapshot = await admin.firestore().collection('bookings')
          .where('userId', '==', userId)
          .where('appliedCouponCode', '==', coupon.code)
          .get();
        for (const doc of snapshot.docs) {
          const b = doc.data();
          seenBookingIds.add(b.bookingId || doc.id);
          const st = (b.bookingStatus || '').toUpperCase();
          if (st === 'CONFIRMED' || st === 'COMPLETED') {
            usedCount++;
          }
        }
      } catch (err) {
        console.warn('[COUPON WARN] Could not query Firestore usage:', err.message);
      }
    }

    for (const b of inMemoryBookingsStore.values()) {
      if (b.userId === userId && b.appliedCouponCode === coupon.code && !seenBookingIds.has(b.bookingId)) {
        const st = (b.bookingStatus || '').toUpperCase();
        if (st === 'CONFIRMED' || st === 'COMPLETED') {
          usedCount++;
        }
      }
    }

    if (coupon.usageLimitPerUser && usedCount >= coupon.usageLimitPerUser) {
      return {
        valid: false,
        message: `You have reached the maximum usage limit (${coupon.usageLimitPerUser}) for coupon '${coupon.code}'.`
      };
    }
  }

  // Authoritative discount calculation
  let discountPaise = 0;
  if (coupon.discountType === 'FIXED_PAISE') {
    discountPaise = coupon.discountValue;
  } else if (coupon.discountType === 'PERCENTAGE') {
    discountPaise = Math.round((price * coupon.discountValue) / 100);
  }

  if (coupon.maxDiscountPaise && discountPaise > coupon.maxDiscountPaise) {
    discountPaise = coupon.maxDiscountPaise;
  }

  // Discount cannot exceed the court price
  if (discountPaise > price) {
    discountPaise = price;
  }

  const finalPayablePaise = Math.max(0, price - discountPaise);

  return {
    valid: true,
    code: coupon.code,
    title: coupon.title,
    description: coupon.description,
    discountType: coupon.discountType,
    discountValue: coupon.discountValue,
    discountPaise,
    discountRupees: Math.round(discountPaise / 100),
    courtPricePaise: price,
    finalPayablePaise,
    message: `Coupon '${coupon.code}' applied! Saved ₹${Math.round(discountPaise / 100)}.`,
    coupon,
  };
}

// Endpoint: GET /api/coupons - List all available promotion coupons with eligibility evaluated
app.get('/api/coupons', async (req, res) => {
  try {
    const { userId, venueId, sportId, amountPaise } = req.query;
    const price = parseInt(amountPaise, 10) || 60000;

    const evaluatedCoupons = await Promise.all(PROMO_COUPONS.map(async c => {
      const evaluation = await validateAndCalculateCoupon({
        couponCode: c.code,
        userId: userId || 'anonymous_user',
        venueId,
        sportId,
        courtPricePaise: price,
      });

      return {
        code: c.code,
        title: c.title,
        description: c.description,
        discountType: c.discountType,
        discountValue: c.discountValue,
        minBookingPaise: c.minBookingPaise,
        maxDiscountPaise: c.maxDiscountPaise,
        isEligible: evaluation.valid,
        discountPaise: evaluation.valid ? evaluation.discountPaise : 0,
        discountRupees: evaluation.valid ? evaluation.discountRupees : 0,
        ineligibilityReason: evaluation.valid ? null : evaluation.message,
      };
    }));

    return res.json({
      success: true,
      coupons: evaluatedCoupons,
    });
  } catch (err) {
    console.error('[COUPON ERROR /api/coupons]:', err);
    return res.status(500).json({ success: false, message: 'Server error retrieving coupons.' });
  }
});

// Endpoint: POST /api/coupons/validate - Validate a single coupon code
app.post('/api/coupons/validate', async (req, res) => {
  try {
    const { code, userId, venueId, sportId, amountPaise, bookingDate } = req.body;
    if (!code) {
      return res.status(400).json({ success: false, message: 'Coupon code is required.' });
    }

    const price = parseInt(amountPaise, 10) || 60000;
    const evaluation = await validateAndCalculateCoupon({
      couponCode: code,
      userId: userId || 'anonymous_user',
      venueId,
      sportId,
      courtPricePaise: price,
      bookingDate,
    });

    if (!evaluation.valid) {
      return res.status(400).json({
        success: false,
        message: evaluation.message,
        isEligible: false,
      });
    }

    return res.json({
      success: true,
      message: evaluation.message,
      isEligible: true,
      code: evaluation.code,
      title: evaluation.title,
      description: evaluation.description,
      discountPaise: evaluation.discountPaise,
      discountRupees: evaluation.discountRupees,
      courtPricePaise: evaluation.courtPricePaise,
      finalPayablePaise: evaluation.finalPayablePaise,
    });
  } catch (err) {
    console.error('[COUPON ERROR /api/coupons/validate]:', err);
    return res.status(500).json({ success: false, message: 'Server error validating coupon.' });
  }
});

// Endpoint: GET /api/bookings/availability - Authoritative Single Source of Truth for court/date slot availability
app.get('/api/bookings/availability', async (req, res) => {
  try {
    const { venueId, courtId, date } = req.query;
    if (!courtId || !date) {
      return res.status(400).json({ success: false, message: 'Missing required query parameters: courtId and date.' });
    }

    if (!/^\d{4}-\d{2}-\d{2}$/.test(String(date))) {
      return res.status(400).json({ success: false, message: 'Invalid date format. Expected YYYY-MM-DD.' });
    }

    const result = await computeAvailabilityForCourtDate({
      venueId,
      courtId: String(courtId),
      dateStr: String(date),
    });

    return res.json(result);
  } catch (err) {
    console.error('[AVAILABILITY ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error retrieving slot availability.' });
  }
});

// Authentication middleware: validates Firebase ID Token if Bearer header is passed
async function authenticateOptionalUser(req, res, next) {
  try {
    const authHeader = req.headers.authorization;
    if (authHeader && authHeader.startsWith('Bearer ')) {
      const token = authHeader.split('Bearer ')[1].trim();
      if (isFirebaseAdminInitialized) {
        try {
          const decoded = await admin.auth().verifyIdToken(token);
          req.user = decoded;
          req.authenticatedUid = decoded.uid;
          if (req.body && !req.body.userId) {
            req.body.userId = decoded.uid;
          }
        } catch (err) {
          console.warn('[AUTH WARN] Token validation failed:', err.message);
        }
      }
    }
  } catch (_) {}
  next();
}

// Strict Authentication middleware: requires verified Firebase ID Token (or signed test identity in NODE_ENV=test)
async function requireAuthenticatedUser(req, res, next) {
  try {
    const authHeader = req.headers.authorization;
    if (authHeader && authHeader.startsWith('Bearer ')) {
      const token = authHeader.split('Bearer ')[1].trim();
      if (isFirebaseAdminInitialized) {
        try {
          const decoded = await admin.auth().verifyIdToken(token);
          req.user = decoded;
          req.authenticatedUid = decoded.uid;
          return next();
        } catch (err) {
          return res.status(401).json({
            success: false,
            code: 'UNAUTHORIZED',
            message: 'Invalid or expired authentication token. Please sign in again.',
          });
        }
      }
      if (process.env.NODE_ENV === 'test' && token.startsWith('test-uid:')) {
        req.authenticatedUid = token.slice('test-uid:'.length).trim();
        if (req.authenticatedUid) return next();
      }
    }

    if (process.env.NODE_ENV === 'test' && !isFirebaseAdminInitialized && req.headers['x-test-uid']) {
      req.authenticatedUid = String(req.headers['x-test-uid']).trim();
      if (req.authenticatedUid) return next();
    }

    return res.status(401).json({
      success: false,
      code: 'UNAUTHORIZED',
      message: 'Authentication required. Please log in to continue.',
    });
  } catch (_) {
    return res.status(401).json({
      success: false,
      code: 'UNAUTHORIZED',
      message: 'Authentication check failed.',
    });
  }
}

// ─────────────────────────────────────────────────────────
// ACTIVITY SHARING (APP LINKS / UNIVERSAL LINKS / WEB FALLBACK)
// AND OVERLAPPING ACTIVITY JOIN VALIDATION SYSTEM
// ─────────────────────────────────────────────────────────

const DEFAULT_ANDROID_DEBUG_SHA256 =
  '3E:B1:1C:44:F4:F6:B6:D1:3E:33:18:40:2E:99:08:59:2F:7B:36:22:15:B1:DF:EF:25:00:39:BD:A0:B9:B7:54,' +
  'B7:E4:88:D9:8A:92:1C:CD:89:86:72:31:63:92:5B:DE:31:11:63:37:CA:D8:0C:61:4F:A6:F1:40:43:D1:9D:21';

const ANDROID_CERT_SHA256_LIST = (
  process.env.ANDROID_CERT_SHA256_LIST || DEFAULT_ANDROID_DEBUG_SHA256
)
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

const IOS_APPLE_TEAM_ID = (process.env.APPLE_TEAM_ID || 'TEAM_ID_PENDING').trim();
const PLAY_STORE_URL = (process.env.PLAY_STORE_URL || '').trim();
const APP_STORE_URL = (process.env.APP_STORE_URL || '').trim();
const PUBLIC_RENDER_ORIGIN = (process.env.PUBLIC_RENDER_ORIGIN || 'https://tolli-app.onrender.com').replace(/\/$/, '');

const ACTIVITY_SCHEDULE_POLICY = {
  countPendingRequestsInOverlap: process.env.COUNT_PENDING_IN_OVERLAP !== 'false',
  defaultTravelBufferMinutes: Math.max(0, Number(process.env.TRAVEL_BUFFER_MINUTES || 0) || 0),
};

// In-memory stores (used cleanly when running automated tests without Firestore Admin)
const inMemoryActivitiesStore = new Map();
const inMemoryActivityParticipants = new Map(); // activityId -> Map(uid -> data)
const inMemoryActivityRequests = new Map(); // activityId -> Map(uid -> data)
const inMemoryActivityWaitlist = new Map(); // activityId -> Map(uid -> data)
const inMemoryShareMetrics = new Map(); // activityId -> { linkOpenedCount, uniqueVisitorHashes: Set, loginCompletedUids: Set, joinInitiatedUids: Set, joinSucceededUids: Set }
const inMemoryNotificationsStore = new Map(); // notificationId -> doc
const inMemoryChatRoomsStore = new Map(); // roomId -> { participantIds: Set/Array, title, isActivityGroup }
const inMemoryUserFcmTokens = new Map(); // uid -> Set<token>

async function sendFcmPushForNotification(notification) {
  if (!isFirebaseAdminInitialized || !notification || !notification.recipientId) {
    return { sent: 0 };
  }
  try {
    const db = admin.firestore();
    const userRef = db.collection('users').doc(notification.recipientId);
    const [userSnap, tokensSnap] = await Promise.all([
      userRef.get(),
      userRef.collection('fcmTokens').get().catch(() => ({ docs: [] })),
    ]);

    const tokensSet = new Set();
    if (userSnap.exists) {
      const arr = userSnap.data()?.fcmTokens;
      if (Array.isArray(arr)) {
        for (const t of arr) {
          if (typeof t === 'string' && t.trim()) tokensSet.add(t.trim());
        }
      }
    }
    for (const tDoc of tokensSnap.docs) {
      const tok = tDoc.data()?.token || tDoc.id;
      if (typeof tok === 'string' && tok.trim()) tokensSet.add(tok.trim());
    }

    const tokens = Array.from(tokensSet);
    if (tokens.length === 0) return { sent: 0 };

    const message = {
      tokens,
      notification: {
        title: String(notification.title || 'TOLII'),
        body: String(notification.body || ''),
      },
      android: {
        priority: 'high',
        notification: {
          channelId: 'tolii_high_importance_channel',
          sound: 'default',
          color: '#063E9E',
          tag: notification.relatedChatRoomId
            ? `chat_${notification.relatedChatRoomId}`
            : String(notification.id || notification.type || 'tolii'),
        },
      },
      apns: {
        payload: {
          aps: {
            sound: 'default',
            badge: 1,
          },
        },
      },
      data: {
        notificationId: String(notification.id || ''),
        type: String(notification.type || 'general'),
        title: String(notification.title || 'TOLII'),
        body: String(notification.body || ''),
        relatedActivityId: String(notification.relatedActivityId || ''),
        relatedCommunityId: String(notification.relatedCommunityId || ''),
        relatedChatRoomId: String(notification.relatedChatRoomId || ''),
        chatRoomTitle: String(notification.chatRoomTitle || ''),
        isActivityGroup: notification.isActivityGroup ? 'true' : 'false',
      },
    };

    const response = await admin.messaging().sendEachForMulticast(message);
    const deadTokens = [];
    response.responses.forEach((resp, idx) => {
      if (!resp.success && resp.error) {
        const code = resp.error.code || '';
        if (
          code === 'messaging/registration-token-not-registered' ||
          code === 'messaging/invalid-registration-token'
        ) {
          deadTokens.push(tokens[idx]);
        }
      }
    });
    if (deadTokens.length > 0) {
      await userRef.update({
        fcmTokens: admin.firestore.FieldValue.arrayRemove(...deadTokens),
      }).catch(() => {});
      for (const dt of deadTokens) {
        await userRef.collection('fcmTokens').doc(dt).delete().catch(() => {});
      }
    }
    return { sent: response.successCount };
  } catch (err) {
    console.warn('[FCM PUSH WARN]:', err.message);
    return { sent: 0 };
  }
}

async function dispatchNotification({
  docId = null,
  recipientId,
  type,
  title,
  body,
  relatedActivityId = null,
  relatedCommunityId = null,
  relatedUserId = null,
  relatedChatRoomId = null,
  chatRoomTitle = null,
  isActivityGroup = false,
  actionType = null,
  senderId = null,
  senderName = null,
  senderPhotoUrl = null,
  requestStatus = null,
  eventKey = null,
  coalesceUnreadRoom = false,
}) {
  if (!recipientId || typeof recipientId !== 'string') {
    return { created: false, reason: 'missing_recipient' };
  }
  if (senderId && senderId === recipientId) {
    return { created: false, reason: 'self_excluded' };
  }

  const normalizedRoomId = relatedChatRoomId || (type === 'chat_message' ? relatedActivityId : relatedCommunityId) || null;
  const effectiveDocId = coalesceUnreadRoom && normalizedRoomId
    ? (docId || `chat_${isActivityGroup ? 'act' : 'comm'}_${normalizedRoomId}_${recipientId}`)
    : (docId || eventKey || `notif_${Date.now()}_${crypto.randomBytes(6).toString('hex')}`);
  const effectiveEventKey = eventKey || effectiveDocId;
  const nowMs = Date.now();

  if (!isFirebaseAdminInitialized) {
    const existing = inMemoryNotificationsStore.get(effectiveDocId);
    if (existing) {
      if (effectiveEventKey && existing.eventKey === effectiveEventKey && type !== 'join_request') {
        return { created: false, deduplicated: true, id: effectiveDocId };
      }
      if (coalesceUnreadRoom) {
        const nextCount = existing.isRead === false ? Number(existing.messageCount || 1) + 1 : 1;
        const updated = {
          ...existing,
          type,
          title: nextCount > 1 && chatRoomTitle ? `${chatRoomTitle} (${nextCount} new messages)` : title,
          body,
          createdAtMs: nowMs,
          createdAt: new Date(nowMs).toISOString(),
          isRead: false,
          relatedActivityId,
          relatedCommunityId,
          relatedUserId,
          relatedChatRoomId: normalizedRoomId,
          chatRoomTitle,
          isActivityGroup: Boolean(isActivityGroup),
          actionType,
          senderId,
          senderName,
          senderPhotoUrl,
          requestStatus,
          eventKey: effectiveEventKey,
          messageCount: nextCount,
        };
        inMemoryNotificationsStore.set(effectiveDocId, updated);
        return { created: true, coalesced: true, id: effectiveDocId, notification: updated };
      }
    }

    if (effectiveEventKey) {
      for (const item of inMemoryNotificationsStore.values()) {
        if (item.recipientId === recipientId && item.eventKey === effectiveEventKey && item.id !== effectiveDocId) {
          return { created: false, deduplicated: true, id: item.id };
        }
      }
    }

    const record = {
      id: effectiveDocId,
      recipientId,
      type,
      title,
      body,
      createdAtMs: nowMs,
      createdAt: new Date(nowMs).toISOString(),
      isRead: false,
      relatedActivityId,
      relatedCommunityId,
      relatedUserId,
      relatedChatRoomId: normalizedRoomId,
      chatRoomTitle,
      isActivityGroup: Boolean(isActivityGroup),
      actionType,
      senderId,
      senderName,
      senderPhotoUrl,
      requestStatus,
      eventKey: effectiveEventKey,
      messageCount: 1,
    };
    inMemoryNotificationsStore.set(effectiveDocId, record);
    return { created: true, id: effectiveDocId, notification: record };
  }

  const db = admin.firestore();
  const docRef = db.collection('notifications').doc(effectiveDocId);
  const res = await db.runTransaction(async (tx) => {
    const snap = await tx.get(docRef);
    const existing = snap.exists ? (snap.data() || {}) : null;

    if (existing && effectiveEventKey && existing.eventKey === effectiveEventKey && type !== 'join_request') {
      return { created: false, deduplicated: true, id: effectiveDocId };
    }

    let nextCount = 1;
    let resolvedTitle = title;
    if (coalesceUnreadRoom && existing && existing.isRead === false) {
      nextCount = Number(existing.messageCount || 1) + 1;
      if (nextCount > 1 && chatRoomTitle) {
        resolvedTitle = `${chatRoomTitle} (${nextCount} new messages)`;
      }
    }

    const payload = {
      recipientId,
      type,
      title: resolvedTitle,
      body,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      isRead: false,
      relatedActivityId,
      relatedCommunityId,
      relatedUserId,
      ...(normalizedRoomId ? { relatedChatRoomId: normalizedRoomId } : {}),
      ...(chatRoomTitle ? { chatRoomTitle } : {}),
      ...(isActivityGroup || type === 'chat_message' || type === 'community_chat'
        ? { isActivityGroup: Boolean(isActivityGroup) }
        : {}),
      actionType,
      senderId,
      senderName,
      senderPhotoUrl,
      requestStatus,
      eventKey: effectiveEventKey,
      ...(nextCount > 1 ? { messageCount: nextCount } : { messageCount: 1 }),
    };

    tx.set(docRef, payload, { merge: true });
    return {
      created: true,
      coalesced: Boolean(coalesceUnreadRoom && existing),
      id: effectiveDocId,
      notification: { id: effectiveDocId, ...payload },
    };
  });

  if (res.created && res.notification) {
    sendFcmPushForNotification(res.notification).catch(() => {});
  }

  return res;
}

async function resolveJoinRequestNotification({ activityId, targetUid }) {
  if (!activityId || !targetUid) return;
  const docId = `join_${activityId}_${targetUid}`;
  if (!isFirebaseAdminInitialized) {
    inMemoryNotificationsStore.delete(docId);
    return;
  }
  try {
    await admin.firestore().collection('notifications').doc(docId).delete();
  } catch (_) {}
}

const userScheduleMutexChains = new Map();
async function withUserScheduleLock(uid, task) {
  const prev = userScheduleMutexChains.get(uid) || Promise.resolve();
  let release;
  const next = new Promise((resolve) => { release = resolve; });
  userScheduleMutexChains.set(uid, prev.then(() => next));
  await prev;
  try {
    return await task();
  } finally {
    release();
    if (userScheduleMutexChains.get(uid) === next) {
      userScheduleMutexChains.delete(uid);
    }
  }
}

function toEpochMsSafe(raw) {
  if (raw == null) return null;
  if (typeof raw === 'number' && Number.isFinite(raw)) return raw;
  if (typeof raw === 'string') {
    const parsed = Date.parse(raw);
    return Number.isNaN(parsed) ? null : parsed;
  }
  if (typeof raw.toMillis === 'function') return raw.toMillis();
  if (typeof raw.toDate === 'function') return raw.toDate().getTime();
  if (typeof raw._seconds === 'number') return raw._seconds * 1000;
  return null;
}

function resolveActivityIntervalMs(data) {
  if (!data) return { startMs: null, endMs: null, durationMinutes: 60 };
  const durationMinutes = Math.max(1, Number(data.durationMinutes || 60) || 60);
  const startMs =
    toEpochMsSafe(data.startTimestamp) ??
    toEpochMsSafe(data.date) ??
    toEpochMsSafe(data.startTimestampMs);
  if (startMs == null) {
    return { startMs: null, endMs: null, durationMinutes };
  }
  const explicitEndMs =
    toEpochMsSafe(data.endTimestamp) ??
    toEpochMsSafe(data.endTimestampMs);
  const endMs = explicitEndMs != null && explicitEndMs > startMs
    ? explicitEndMs
    : startMs + durationMinutes * 60 * 1000;
  return { startMs, endMs, durationMinutes };
}

function doActivityIntervalsOverlap(startA, endA, startB, endB, bufferMinutes = 0) {
  if (startA == null || endA == null || startB == null || endB == null) return false;
  const bufMs = Math.max(0, Number(bufferMinutes || 0) || 0) * 60 * 1000;
  if (bufMs <= 0) {
    return startA < endB && startB < endA;
  }
  return (startA - bufMs) < endB && (startB - bufMs) < endA;
}

function isActivityTerminalStatus(statusRaw) {
  const s = String(statusRaw || 'scheduled').trim().toLowerCase();
  return s === 'cancelled' || s === 'canceled' || s === 'completed' || s === 'expired' || s === 'deleted';
}

function escapeHtml(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function formatReadableActivityDateTime(startMs, timezone = 'Asia/Kolkata') {
  if (!startMs) return { dateText: 'Upcoming', timeText: 'Time TBA' };
  try {
    const dt = new Date(startMs);
    const dateText = new Intl.DateTimeFormat('en-IN', {
      timeZone: timezone,
      weekday: 'short',
      day: 'numeric',
      month: 'short',
      year: 'numeric',
    }).format(dt);
    const timeText = new Intl.DateTimeFormat('en-IN', {
      timeZone: timezone,
      hour: 'numeric',
      minute: '2-digit',
      hour12: true,
    }).format(dt);
    return { dateText, timeText };
  } catch (_) {
    const dt = new Date(startMs);
    return { dateText: dt.toDateString(), timeText: dt.toTimeString().slice(0, 5) };
  }
}

function buildPublicActivitySnapshot(activityId, raw, { viewerUid = null, nowMs = Date.now() } = {}) {
  if (!raw || raw.status === 'deleted') {
    return {
      found: false,
      httpStatus: 404,
      availabilityState: 'NOT_FOUND',
      message: 'This activity link is invalid or the activity has been removed.',
    };
  }

  const participantIds = Array.isArray(raw.participantIds) ? raw.participantIds.map(String) : [];
  const coHostIds = Array.isArray(raw.coHostIds) ? raw.coHostIds.map(String) : [];
  const isViewerMember = !!viewerUid && (raw.hostId === viewerUid || coHostIds.includes(viewerUid) || participantIds.includes(viewerUid));

  const isPrivateRestricted = raw.isPrivate === true || String(raw.visibility || '').toLowerCase() === 'private';
  if (isPrivateRestricted && !isViewerMember) {
    return {
      found: true,
      restricted: true,
      httpStatus: 403,
      availabilityState: 'PRIVATE_RESTRICTED',
      message: 'This activity is private. Ask the host for an invite or access.',
    };
  }

  const rawStatus = String(raw.status || 'scheduled').trim().toLowerCase();
  const { startMs, endMs, durationMinutes } = resolveActivityIntervalMs(raw);
  const isExpiredByTime = endMs != null && endMs <= nowMs;

  let availabilityState = 'AVAILABLE';
  let httpStatus = 200;
  let statusMessage = null;

  if (rawStatus === 'cancelled' || rawStatus === 'canceled') {
    availabilityState = 'CANCELLED';
    httpStatus = 410;
    statusMessage = 'This activity has been cancelled by the host.';
  } else if (rawStatus === 'completed') {
    availabilityState = 'COMPLETED';
    httpStatus = 410;
    statusMessage = 'This activity has already been completed.';
  } else if (rawStatus === 'expired' || isExpiredByTime) {
    availabilityState = 'EXPIRED';
    httpStatus = 410;
    statusMessage = 'This activity has already ended.';
  }

  const totalPlayers = Math.max(1, Number(raw.totalPlayers || 8));
  const joinedPlayers = Math.max(0, Number(raw.joinedPlayers || 1));
  const spotsLeft = Math.max(0, totalPlayers - joinedPlayers);

  if (availabilityState === 'AVAILABLE' && spotsLeft <= 0) {
    availabilityState = 'FULL';
    statusMessage = raw.allowWaitlist ? 'This activity is full. Waitlist is available in the app.' : 'This activity is currently full.';
  }

  const rawHostName = String(raw.hostName || 'TOLII Host').trim();
  const hostDisplayFirst = rawHostName.split(/\s+/)[0] || 'TOLII Host';
  const hostHandle = raw.hostUsername ? `@${String(raw.hostUsername).replace(/^@/, '')}` : '';
  const { dateText, timeText } = formatReadableActivityDateTime(startMs, raw.timezone || 'Asia/Kolkata');

  const publicImageUrl = (typeof raw.publicImageUrl === 'string' && /^https:\/\//i.test(raw.publicImageUrl))
    ? raw.publicImageUrl
    : null;

  // Strictly redact participant lists, phone numbers, emails, internal IDs, or private notes
  return {
    found: true,
    restricted: false,
    httpStatus,
    availabilityState,
    message: statusMessage,
    activity: {
      id: activityId,
      title: String(raw.title || 'Sports Activity'),
      sportCategory: String(raw.sportCategory || 'boxCricket'),
      subtitle: String(raw.subtitle || `${dateText} · ${timeText}`),
      dateFormatted: dateText,
      timeFormatted: timeText,
      startTimestampMs: startMs,
      endTimestampMs: endMs,
      durationMinutes,
      venueName: String(raw.venueName || 'Local Venue'),
      venueCity: String(raw.city || 'Bhavnagar'),
      venueLocation: String(raw.venueLocation || raw.city || 'Bhavnagar'),
      description: String(raw.publicDescription || raw.note || `Join ${hostDisplayFirst} for ${raw.title || 'this activity'} on TOLII!`),
      hostDisplayName: hostDisplayFirst,
      hostUsername: hostHandle,
      joinedPlayers,
      totalPlayers,
      spotsLeft,
      isInviteOnly: raw.isInviteOnly !== false,
      allowWaitlist: raw.allowWaitlist === true,
      pricePerPerson: Math.max(0, Number(raw.pricePerPerson || 0)),
      status: rawStatus,
      publicImageUrl,
      shareUrl: `${PUBLIC_RENDER_ORIGIN}/activity/${encodeURIComponent(activityId)}`,
    },
  };
}

async function fetchActivityRecord(activityId) {
  if (!activityId) return null;
  if (isFirebaseAdminInitialized) {
    const snap = await admin.firestore().collection('activities').doc(activityId).get();
    if (!snap.exists) return null;
    return { id: snap.id, ...snap.data() };
  }
  const mem = inMemoryActivitiesStore.get(activityId);
  return mem ? { id: activityId, ...mem } : null;
}

async function recordShareAttributionEvent(activityId, { eventType, visitorKey, uid = null }) {
  if (!activityId || !eventType) return null;
  const normalizedVisitor = visitorKey
    ? crypto.createHash('sha256').update(String(visitorKey)).digest('hex').slice(0, 24)
    : null;

  if (!isFirebaseAdminInitialized) {
    let bucket = inMemoryShareMetrics.get(activityId);
    if (!bucket) {
      bucket = {
        linkOpenedCount: 0,
        uniqueVisitorHashes: new Set(),
        loginCompletedUids: new Set(),
        joinInitiatedUids: new Set(),
        joinSucceededUids: new Set(),
      };
      inMemoryShareMetrics.set(activityId, bucket);
    }
    if (eventType === 'link_opened') {
      bucket.linkOpenedCount += 1;
      if (normalizedVisitor) bucket.uniqueVisitorHashes.add(normalizedVisitor);
    } else if (eventType === 'login_completed' && uid) {
      bucket.loginCompletedUids.add(uid);
    } else if (eventType === 'join_initiated' && uid) {
      bucket.joinInitiatedUids.add(uid);
    } else if (eventType === 'join_succeeded' && uid) {
      bucket.joinSucceededUids.add(uid);
    }
    return {
      linkOpenedCount: bucket.linkOpenedCount,
      uniqueVisitorCount: bucket.uniqueVisitorHashes.size,
      loginCompletedCount: bucket.loginCompletedUids.size,
      joinInitiatedCount: bucket.joinInitiatedUids.size,
      joinSucceededCount: bucket.joinSucceededUids.size,
    };
  }

  try {
    const db = admin.firestore();
    const metricsRef = db.collection('activity_share_metrics').doc(activityId);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(metricsRef);
      const data = snap.exists ? (snap.data() || {}) : {};
      const updates = {
        activityId,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      };
      if (eventType === 'link_opened') {
        updates.linkOpenedCount = (data.linkOpenedCount || 0) + 1;
        if (normalizedVisitor) {
          const visitorDocRef = metricsRef.collection('visitors').doc(normalizedVisitor);
          const vSnap = await tx.get(visitorDocRef);
          if (!vSnap.exists) {
            tx.set(visitorDocRef, { firstSeenAt: admin.firestore.FieldValue.serverTimestamp() });
            updates.uniqueVisitorCount = (data.uniqueVisitorCount || 0) + 1;
          }
        }
      } else if (eventType === 'login_completed' && uid) {
        updates.loginCompletedUids = admin.firestore.FieldValue.arrayUnion(uid);
      } else if (eventType === 'join_initiated' && uid) {
        updates.joinInitiatedUids = admin.firestore.FieldValue.arrayUnion(uid);
      } else if (eventType === 'join_succeeded' && uid) {
        updates.joinSucceededUids = admin.firestore.FieldValue.arrayUnion(uid);
      }
      tx.set(metricsRef, updates, { merge: true });
    });
  } catch (err) {
    console.warn('[SHARE ATTRIBUTION WARN]:', err.message);
  }
  return null;
}

// ── Well-Known Android App Links & iOS Universal Links ──
app.get('/.well-known/assetlinks.json', (req, res) => {
  res.setHeader('Content-Type', 'application/json');
  res.setHeader('Cache-Control', 'public, max-age=300');
  return res.json([
    {
      relation: ['delegate_permission/common.handle_all_urls'],
      target: {
        namespace: 'android_app',
        package_name: 'com.tolli.app',
        sha256_cert_fingerprints: ANDROID_CERT_SHA256_LIST,
      },
    },
  ]);
});

function serveAppleAppSiteAssociation(req, res) {
  res.setHeader('Content-Type', 'application/json');
  res.setHeader('Cache-Control', 'public, max-age=300');
  return res.json({
    applinks: {
      apps: [],
      details: [
        {
          appID: `${IOS_APPLE_TEAM_ID}.com.tolli.app`,
          paths: ['/activity/*', '/activity'],
        },
      ],
    },
    webcredentials: {
      apps: [`${IOS_APPLE_TEAM_ID}.com.tolli.app`],
    },
  });
}

app.get('/.well-known/apple-app-site-association', serveAppleAppSiteAssociation);
app.get('/apple-app-site-association', serveAppleAppSiteAssociation);

// ── Public Activity Share API & Mobile Web Fallback Page ──
app.get('/api/activities/:activityId/public', authenticateOptionalUser, async (req, res) => {
  try {
    const { activityId } = req.params;
    const raw = await fetchActivityRecord(activityId);
    const snapshot = buildPublicActivitySnapshot(activityId, raw, {
      viewerUid: req.authenticatedUid || null,
    });
    return res.status(snapshot.httpStatus).json({
      success: snapshot.httpStatus === 200,
      ...snapshot,
    });
  } catch (err) {
    console.error('[PUBLIC ACTIVITY API ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Could not load activity details.' });
  }
});

app.post('/api/activities/:activityId/share-events', authenticateOptionalUser, async (req, res) => {
  try {
    const { activityId } = req.params;
    const { eventType, visitorId } = req.body || {};
    const allowed = new Set(['link_opened', 'login_completed', 'join_initiated', 'join_succeeded']);
    if (!allowed.has(eventType)) {
      return res.status(400).json({ success: false, message: 'Invalid share event type.' });
    }
    const visitorKey = visitorId || req.authenticatedUid || `${req.ip || 'anon'}:${req.headers['user-agent'] || ''}`;
    const summary = await recordShareAttributionEvent(activityId, {
      eventType,
      visitorKey,
      uid: req.authenticatedUid || null,
    });
    return res.json({ success: true, eventType, summary });
  } catch (err) {
    return res.status(500).json({ success: false, message: 'Could not record share metric.' });
  }
});

app.get('/activity/:activityId', authenticateOptionalUser, async (req, res) => {
  try {
    const { activityId } = req.params;
    const raw = await fetchActivityRecord(activityId);
    const snapshot = buildPublicActivitySnapshot(activityId, raw, {
      viewerUid: req.authenticatedUid || null,
    });

    const visitorKey = `${req.ip || 'anon'}:${req.headers['user-agent'] || ''}`;
    await recordShareAttributionEvent(activityId, { eventType: 'link_opened', visitorKey });

    const wantsJson =
      (req.headers.accept && req.headers.accept.includes('application/json')) ||
      req.query.format === 'json';
    if (wantsJson) {
      return res.status(snapshot.httpStatus).json({
        success: snapshot.httpStatus === 200,
        ...snapshot,
      });
    }

    const act = snapshot.activity;
    const title = act ? act.title : 'TOLII Activity';
    const availabilityLabel = (() => {
      switch (snapshot.availabilityState) {
        case 'AVAILABLE':
          return `${act.spotsLeft} spot${act.spotsLeft === 1 ? '' : 's'} left (${act.joinedPlayers}/${act.totalPlayers} joined)`;
        case 'FULL':
          return act && act.allowWaitlist ? 'Full · Waitlist available in app' : 'Activity Full';
        case 'CANCELLED':
          return 'Activity Cancelled';
        case 'COMPLETED':
          return 'Activity Completed';
        case 'EXPIRED':
          return 'Activity Expired';
        case 'PRIVATE_RESTRICTED':
          return 'Private / Invite-Only Activity';
        default:
          return 'Activity Unavailable';
      }
    })();

    const encodedId = encodeURIComponent(activityId);
    const customSchemeUrl = `tolii://activity/${encodedId}`;
    const fallbackBrowserUrl = PLAY_STORE_URL || `${PUBLIC_RENDER_ORIGIN}/activity/${encodedId}`;
    const androidIntentUrl = `intent://tolli-app.onrender.com/activity/${encodedId}#Intent;scheme=https;package=com.tolli.app;S.browser_fallback_url=${encodeURIComponent(fallbackBrowserUrl)};end`;
    const priceBadge = act ? (act.pricePerPerson === 0 ? 'Free' : `₹${act.pricePerPerson} / person`) : '';

    res.status(snapshot.httpStatus).setHeader('Content-Type', 'text/html; charset=utf-8');
    return res.send(`<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${escapeHtml(title)} · TOLII</title>
  <meta property="og:title" content="${escapeHtml(title)} on TOLII" />
  <meta property="og:description" content="${escapeHtml(act ? `${act.dateFormatted} · ${act.timeFormatted} at ${act.venueName}` : (snapshot.message || 'Join sports activities near you on TOLII.'))}" />
  <meta property="og:type" content="website" />
  <meta property="og:url" content="${escapeHtml(`${PUBLIC_RENDER_ORIGIN}/activity/${encodedId}`)}" />
  ${act && act.publicImageUrl ? `<meta property="og:image" content="${escapeHtml(act.publicImageUrl)}" />` : ''}
  <style>
    body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background: #F8FAFC; color: #0F172A; }
    .hero { background: linear-gradient(135deg, #063E9E 0%, #0284C7 100%); color: #fff; padding: 28px 20px 56px; }
    .brand { font-size: 13px; font-weight: 800; letter-spacing: 1.5px; opacity: 0.9; margin-bottom: 10px; }
    h1 { margin: 0; font-size: 26px; font-weight: 800; line-height: 1.2; }
    .pill { display: inline-block; margin-top: 12px; padding: 6px 12px; border-radius: 999px; font-size: 12px; font-weight: 700; background: rgba(255,255,255,0.18); color: #fff; }
    .wrap { max-width: 520px; margin: -36px auto 32px; padding: 0 16px; }
    .card { background: #fff; border: 1px solid #E2E8F0; border-radius: 20px; padding: 20px; box-shadow: 0 10px 25px rgba(15,23,42,0.06); }
    .row { display: flex; justify-content: space-between; padding: 10px 0; border-bottom: 1px solid #F1F5F9; gap: 12px; font-size: 14px; }
    .row:last-child { border-bottom: none; }
    .lbl { color: #64748B; font-weight: 600; }
    .val { color: #0F172A; font-weight: 700; text-align: right; }
    .desc { margin-top: 14px; font-size: 14px; line-height: 1.55; color: #475569; }
    .btn-primary { display: block; width: 100%; box-sizing: border-box; text-align: center; background: #063E9E; color: #fff; text-decoration: none; font-weight: 700; font-size: 15px; padding: 14px 18px; border-radius: 14px; margin-top: 18px; }
    .btn-secondary { display: block; width: 100%; box-sizing: border-box; text-align: center; background: #EFF6FF; color: #063E9E; text-decoration: none; font-weight: 700; font-size: 14px; padding: 12px 18px; border-radius: 14px; margin-top: 10px; }
    .banner { background: #FEF2F2; color: #991B1B; padding: 12px 14px; border-radius: 12px; font-size: 13.5px; font-weight: 600; margin-bottom: 14px; }
    .cover { width: 100%; max-height: 190px; object-fit: cover; border-radius: 14px; margin-bottom: 14px; }
  </style>
</head>
<body>
  <div class="hero">
    <div style="max-width: 520px; margin: 0 auto;">
      <div class="brand">TOLII</div>
      <h1>${escapeHtml(title)}</h1>
      <div class="pill">${escapeHtml(availabilityLabel)}</div>
    </div>
  </div>
  <div class="wrap">
    <div class="card">
      ${act && act.publicImageUrl ? `<img class="cover" src="${escapeHtml(act.publicImageUrl)}" alt="${escapeHtml(title)}" />` : ''}
      ${snapshot.message ? `<div class="banner">${escapeHtml(snapshot.message)}</div>` : ''}
      ${act ? `
      <div class="row"><span class="lbl">Hosted by</span><span class="val">${escapeHtml(act.hostDisplayName)}${act.hostUsername ? ` (${escapeHtml(act.hostUsername)})` : ''}</span></div>
      <div class="row"><span class="lbl">Date & Time</span><span class="val">${escapeHtml(act.dateFormatted)} · ${escapeHtml(act.timeFormatted)}</span></div>
      <div class="row"><span class="lbl">Duration</span><span class="val">${act.durationMinutes} min</span></div>
      <div class="row"><span class="lbl">Venue</span><span class="val">${escapeHtml(act.venueName)}, ${escapeHtml(act.venueCity)}</span></div>
      <div class="row"><span class="lbl">Entry</span><span class="val">${escapeHtml(priceBadge)}</span></div>
      <div class="desc">${escapeHtml(act.description)}</div>
      ` : ''}
      <a class="btn-primary" href="${escapeHtml(customSchemeUrl)}" onclick="if(/Android/i.test(navigator.userAgent)){window.location='${escapeHtml(androidIntentUrl)}';return false;}">Open in TOLII App</a>
      ${PLAY_STORE_URL ? `<a class="btn-secondary" href="${escapeHtml(PLAY_STORE_URL)}">Get TOLII on Android</a>` : ''}
      ${APP_STORE_URL ? `<a class="btn-secondary" href="${escapeHtml(APP_STORE_URL)}">Get TOLII on iOS</a>` : ''}
      ${(!PLAY_STORE_URL && !APP_STORE_URL) ? `<p class="desc" style="text-align:center;margin-top:14px;color:#64748B;">Using a TOLII test build / APK? Install the app first, then tap <strong>Open in TOLII App</strong> above.</p>` : ''}
    </div>
  </div>
</body>
</html>`);
  } catch (err) {
    console.error('[ACTIVITY FALLBACK PAGE ERROR]:', err);
    return res.status(500).send('Unable to load activity right now.');
  }
});

// ── Activity Participation & Schedule Overlap Validation Helpers ──
async function evaluateUserScheduleConflict({ uid, targetActivityId, targetStartMs, targetEndMs, bufferMinutes = ACTIVITY_SCHEDULE_POLICY.defaultTravelBufferMinutes }) {
  if (!uid || targetStartMs == null || targetEndMs == null) {
    return null;
  }

  if (!isFirebaseAdminInitialized) {
    for (const [actId, act] of inMemoryActivitiesStore.entries()) {
      if (actId === targetActivityId) continue;
      if (isActivityTerminalStatus(act.status)) continue;

      const { startMs, endMs } = resolveActivityIntervalMs(act);
      if (startMs == null || endMs == null) continue;

      const pMap = inMemoryActivityParticipants.get(actId);
      const isHost = act.hostId === uid;
      const isCoHost = Array.isArray(act.coHostIds) && act.coHostIds.includes(uid);
      const isConfirmedParticipant = (Array.isArray(act.participantIds) && act.participantIds.includes(uid)) ||
        (pMap && pMap.has(uid) && !['left', 'withdrawn', 'removed'].includes(String(pMap.get(uid).status || '').toLowerCase()));

      let isPending = false;
      if (ACTIVITY_SCHEDULE_POLICY.countPendingRequestsInOverlap) {
        const reqMap = inMemoryActivityRequests.get(actId);
        const reqDoc = reqMap ? reqMap.get(uid) : null;
        isPending = !!reqDoc && String(reqDoc.status || '').toLowerCase() === 'pending';
      }

      if (!isHost && !isCoHost && !isConfirmedParticipant && !isPending) continue;

      if (doActivityIntervalsOverlap(targetStartMs, targetEndMs, startMs, endMs, bufferMinutes)) {
        return {
          id: actId,
          title: act.title || 'Existing Activity',
          startMs,
          endMs,
          venueName: act.venueName || 'Venue',
          reason: isPending ? 'pending_request' : (isHost ? 'host' : 'joined'),
        };
      }
    }
    return null;
  }

  const db = admin.firestore();
  const candidates = new Map();

  const [participantSnap, hostSnap, pendingReqSnap] = await Promise.all([
    db.collection('activities').where('participantIds', 'array-contains', uid).get(),
    db.collection('activities').where('hostId', '==', uid).get(),
    ACTIVITY_SCHEDULE_POLICY.countPendingRequestsInOverlap
      ? db.collectionGroup('requests').where('uid', '==', uid).where('status', '==', 'pending').get().catch(() => ({ docs: [] }))
      : Promise.resolve({ docs: [] }),
  ]);

  for (const doc of [...participantSnap.docs, ...hostSnap.docs]) {
    candidates.set(doc.id, { id: doc.id, data: doc.data() || {}, reason: doc.data()?.hostId === uid ? 'host' : 'joined' });
  }

  for (const rDoc of pendingReqSnap.docs) {
    const rData = rDoc.data() || {};
    const parentActId = rData.activityId || rDoc.ref.parent.parent?.id;
    if (parentActId && !candidates.has(parentActId)) {
      const actSnap = await db.collection('activities').doc(parentActId).get();
      if (actSnap.exists) {
        candidates.set(parentActId, { id: parentActId, data: actSnap.data() || {}, reason: 'pending_request' });
      }
    }
  }

  for (const [actId, entry] of candidates.entries()) {
    if (actId === targetActivityId) continue;
    const act = entry.data;
    if (isActivityTerminalStatus(act.status)) continue;

    const { startMs, endMs } = resolveActivityIntervalMs(act);
    if (startMs == null || endMs == null) continue;

    if (doActivityIntervalsOverlap(targetStartMs, targetEndMs, startMs, endMs, bufferMinutes)) {
      return {
        id: actId,
        title: act.title || 'Existing Activity',
        startMs,
        endMs,
        venueName: act.venueName || 'Venue',
        reason: entry.reason,
      };
    }
  }
  return null;
}

function validateTargetActivityEligibility(actData, uid, nowMs = Date.now()) {
  if (!actData) {
    return { ok: false, status: 404, code: 'NOT_FOUND', message: 'Activity not found or has been deleted.' };
  }
  const rawStatus = String(actData.status || 'scheduled').trim().toLowerCase();
  if (rawStatus === 'cancelled' || rawStatus === 'canceled') {
    return { ok: false, status: 410, code: 'CANCELLED', message: 'This activity has been cancelled.' };
  }
  if (rawStatus === 'completed') {
    return { ok: false, status: 410, code: 'COMPLETED', message: 'This activity has already been completed.' };
  }
  const { startMs, endMs } = resolveActivityIntervalMs(actData);
  if (rawStatus === 'expired' || (endMs != null && endMs <= nowMs)) {
    return { ok: false, status: 410, code: 'EXPIRED', message: 'This activity has already expired.' };
  }
  if (actData.hostId === uid || (Array.isArray(actData.coHostIds) && actData.coHostIds.includes(uid))) {
    return { ok: false, status: 409, code: 'HOST_CANNOT_JOIN', message: 'You are already hosting or co-hosting this activity.' };
  }
  const pIds = Array.isArray(actData.participantIds) ? actData.participantIds : [];
  if (pIds.includes(uid)) {
    return { ok: false, status: 409, code: 'ALREADY_JOINED', message: 'You have already joined this activity.' };
  }
  return { ok: true, startMs, endMs };
}

// Shared helper to process both direct join & invite-only request atomically
async function processActivityJoinOrRequest({ activityId, uid, userName, userUsername, userPhotoUrl, mode, joinWaitlist = false, paymentVerified = false, viaShareLink = false, travelBufferMinutes }) {
  const nowMs = Date.now();
  const effectiveBuffer = typeof travelBufferMinutes === 'number' && travelBufferMinutes >= 0
    ? travelBufferMinutes
    : ACTIVITY_SCHEDULE_POLICY.defaultTravelBufferMinutes;

  return withUserScheduleLock(uid, async () => {
    if (!isFirebaseAdminInitialized) {
      const act = inMemoryActivitiesStore.get(activityId);
      const elig = validateTargetActivityEligibility(act, uid, nowMs);
      if (!elig.ok) {
        return { httpStatus: elig.status, body: { success: false, code: elig.code, message: elig.message } };
      }

      if (act.requiresOnlinePayment === true && !paymentVerified && Number(act.pricePerPerson || 0) > 0) {
        return {
          httpStatus: 402,
          body: {
            success: false,
            code: 'PAYMENT_REQUIRED',
            message: 'Payment verification is required before joining this paid activity.',
          },
        };
      }

      const conflict = await evaluateUserScheduleConflict({
        uid,
        targetActivityId: activityId,
        targetStartMs: elig.startMs,
        targetEndMs: elig.endMs,
        bufferMinutes: effectiveBuffer,
      });
      if (conflict) {
        return {
          httpStatus: 409,
          body: {
            success: false,
            code: 'TIME_CONFLICT',
            message: 'You already have another activity scheduled during this time. Please choose a different activity.',
            conflictingActivity: conflict,
          },
        };
      }

      const totalPlayers = Number(act.totalPlayers || 4);
      const joinedPlayers = Number(act.joinedPlayers || 1);
      if (joinedPlayers >= totalPlayers) {
        if (act.allowWaitlist === true && joinWaitlist) {
          let wMap = inMemoryActivityWaitlist.get(activityId);
          if (!wMap) { wMap = new Map(); inMemoryActivityWaitlist.set(activityId, wMap); }
          if (wMap.has(uid)) {
            return { httpStatus: 409, body: { success: false, code: 'ALREADY_WAITLISTED', message: 'You are already on the waitlist for this activity.' } };
          }
          wMap.set(uid, { uid, userName, joinedAt: nowMs });
          return { httpStatus: 200, body: { success: true, status: 'waitlisted', message: 'Activity is full. You have been added to the waitlist.' } };
        }
        return { httpStatus: 409, body: { success: false, code: 'ACTIVITY_FULL', allowWaitlist: act.allowWaitlist === true, message: 'This activity is already full.' } };
      }

      if (mode === 'request') {
        let reqMap = inMemoryActivityRequests.get(activityId);
        if (!reqMap) { reqMap = new Map(); inMemoryActivityRequests.set(activityId, reqMap); }
        const existingReq = reqMap.get(uid);
        if (existingReq && existingReq.status === 'pending') {
          return { httpStatus: 409, body: { success: false, code: 'ALREADY_PENDING', message: 'Your join request is already pending host approval.' } };
        }
        reqMap.set(uid, { activityId, uid, status: 'pending', userName, userUsername, userPhotoUrl, requestedAt: nowMs });
        return { httpStatus: 200, body: { success: true, status: 'pending', hostId: act.hostId, activityTitle: act.title || 'Activity', message: 'Join request sent to host for approval.' } };
      }

      if (act.isInviteOnly === true || viaShareLink === true) {
        return { httpStatus: 403, body: { success: false, code: 'INVITE_ONLY', message: 'Host approval is required to join via a shared link. Please submit a join request.' } };
      }

      let pMap = inMemoryActivityParticipants.get(activityId);
      if (!pMap) { pMap = new Map(); inMemoryActivityParticipants.set(activityId, pMap); }
      pMap.set(uid, { name: userName, role: 'MEMBER', isHost: false, joinedAt: nowMs });
      act.participantIds = [...new Set([...(act.participantIds || []), uid])];
      act.joinedPlayers = joinedPlayers + 1;
      inMemoryActivitiesStore.set(activityId, act);
      return { httpStatus: 200, body: { success: true, status: 'joined', hostId: act.hostId, activityTitle: act.title || 'Activity', message: 'Successfully joined activity.' } };
    }

    // Firestore Transaction: check user schedule & atomically update activity + user_schedule_locks
    const db = admin.firestore();
    const activityRef = db.collection('activities').doc(activityId);
    const lockRef = db.collection('user_schedule_locks').doc(uid);
    const participantRef = activityRef.collection('participants').doc(uid);
    const requestRef = activityRef.collection('requests').doc(uid);
    const waitlistRef = activityRef.collection('waitlist').doc(uid);
    const convRef = db.collection('conversations').doc(activityId);

    // Pre-fetch candidate user activities for overlap comparison, then verify inside transaction via lock version + snapshots
    const preActSnap = await activityRef.get();
    if (!preActSnap.exists) {
      return { httpStatus: 404, body: { success: false, code: 'NOT_FOUND', message: 'Activity not found or has been deleted.' } };
    }
    const preInterval = resolveActivityIntervalMs(preActSnap.data());
    const preConflict = await evaluateUserScheduleConflict({
      uid,
      targetActivityId: activityId,
      targetStartMs: preInterval.startMs,
      targetEndMs: preInterval.endMs,
      bufferMinutes: effectiveBuffer,
    });
    if (preConflict) {
      return {
        httpStatus: 409,
        body: {
          success: false,
          code: 'TIME_CONFLICT',
          message: 'You already have another activity scheduled during this time. Please choose a different activity.',
          conflictingActivity: preConflict,
        },
      };
    }

    return db.runTransaction(async (tx) => {
      const [actDoc, lockDoc, reqDoc, waitDoc, convDoc] = await Promise.all([
        tx.get(activityRef),
        tx.get(lockRef),
        tx.get(requestRef),
        tx.get(waitlistRef),
        tx.get(convRef),
      ]);

      if (!actDoc.exists) {
        return { httpStatus: 404, body: { success: false, code: 'NOT_FOUND', message: 'Activity not found.' } };
      }

      const act = actDoc.data() || {};
      const elig = validateTargetActivityEligibility(act, uid, nowMs);
      if (!elig.ok) {
        return { httpStatus: elig.status, body: { success: false, code: elig.code, message: elig.message } };
      }

      if (act.requiresOnlinePayment === true && !paymentVerified && Number(act.pricePerPerson || 0) > 0) {
        return { httpStatus: 402, body: { success: false, code: 'PAYMENT_REQUIRED', message: 'Payment is required before joining this activity.' } };
      }

      // Check lockDoc committed intervals inside the transaction so concurrent requests from same user cannot race past overlap check!
      const lockIntervals = lockDoc.exists ? (lockDoc.data()?.intervals || {}) : {};
      for (const [lockedActId, iv] of Object.entries(lockIntervals)) {
        if (lockedActId === activityId || !iv) continue;
        if (iv.endMs <= nowMs) continue;
        if (doActivityIntervalsOverlap(elig.startMs, elig.endMs, iv.startMs, iv.endMs, effectiveBuffer)) {
          return {
            httpStatus: 409,
            body: {
              success: false,
              code: 'TIME_CONFLICT',
              message: 'You already have another activity scheduled during this time. Please choose a different activity.',
              conflictingActivity: { id: lockedActId, title: iv.title || 'Existing Activity', startMs: iv.startMs, endMs: iv.endMs, venueName: iv.venueName || 'Venue' },
            },
          };
        }
      }

      const totalPlayers = Number(act.totalPlayers || 4);
      const joinedPlayers = Number(act.joinedPlayers || 1);
      if (joinedPlayers >= totalPlayers) {
        if (act.allowWaitlist === true && joinWaitlist) {
          if (waitDoc.exists) {
            return { httpStatus: 409, body: { success: false, code: 'ALREADY_WAITLISTED', message: 'You are already on the waitlist for this activity.' } };
          }
          tx.set(waitlistRef, { uid, userName, userUsername, userPhotoUrl, createdAt: admin.firestore.FieldValue.serverTimestamp() });
          return { httpStatus: 200, body: { success: true, status: 'waitlisted', message: 'Activity is full. You have been added to the waitlist.' } };
        }
        return { httpStatus: 409, body: { success: false, code: 'ACTIVITY_FULL', allowWaitlist: act.allowWaitlist === true, message: 'This activity is already full.' } };
      }

      if (mode === 'request') {
        if (reqDoc.exists && reqDoc.data()?.status === 'pending') {
          return { httpStatus: 409, body: { success: false, code: 'ALREADY_PENDING', message: 'Your join request is already pending host approval.' } };
        }
        tx.set(requestRef, {
          uid,
          activityId,
          status: 'pending',
          userName,
          userUsername,
          userPhotoUrl,
          requestedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        if (ACTIVITY_SCHEDULE_POLICY.countPendingRequestsInOverlap && elig.startMs != null && elig.endMs != null) {
          lockIntervals[activityId] = { startMs: elig.startMs, endMs: elig.endMs, title: act.title || 'Activity', venueName: act.venueName || 'Venue', kind: 'pending' };
          tx.set(lockRef, { intervals: lockIntervals, updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
        }
        return { httpStatus: 200, body: { success: true, status: 'pending', hostId: act.hostId, activityTitle: act.title || 'Activity', message: 'Join request sent to host.' } };
      }

      if (act.isInviteOnly === true || viaShareLink === true) {
        return { httpStatus: 403, body: { success: false, code: 'INVITE_ONLY', message: 'Host approval is required to join via a shared link. Please submit a join request.' } };
      }

      tx.set(participantRef, {
        name: userName,
        role: 'MEMBER',
        skill: 'Intermediate',
        avatarUrl: userPhotoUrl || null,
        isHost: false,
        joinedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      tx.update(activityRef, {
        joinedPlayers: joinedPlayers + 1,
        participantIds: admin.firestore.FieldValue.arrayUnion(uid),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      if (convDoc.exists) {
        tx.update(convRef, {
          participantIds: admin.firestore.FieldValue.arrayUnion(uid),
          lastMessage: `${userName} joined the group`,
          lastMessageTime: admin.firestore.FieldValue.serverTimestamp(),
        });
      } else {
        const mergedPIds = Array.from(new Set([...(Array.isArray(act.participantIds) ? act.participantIds : []), uid]));
        tx.set(convRef, {
          id: activityId,
          activityId,
          title: `${act.title || 'Activity'} Chat`,
          type: 'activity_group',
          participantIds: mergedPIds,
          lastMessage: `${userName} joined the group`,
          lastMessageTime: admin.firestore.FieldValue.serverTimestamp(),
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          isActive: true,
        }, { merge: true });
      }
      tx.set(convRef.collection('messages').doc(), {
        senderId: uid,
        senderName: 'System',
        text: `${userName} joined the group`,
        type: 'system',
        eventType: 'user_joined',
        targetUid: uid,
        deliveredTo: [uid],
        readBy: [uid],
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      if (elig.startMs != null && elig.endMs != null) {
        lockIntervals[activityId] = { startMs: elig.startMs, endMs: elig.endMs, title: act.title || 'Activity', venueName: act.venueName || 'Venue', kind: 'joined' };
        tx.set(lockRef, { intervals: lockIntervals, updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
      }
      return { httpStatus: 200, body: { success: true, status: 'joined', hostId: act.hostId, activityTitle: act.title || 'Activity', chatSystemEventLogged: true, message: 'Successfully joined activity.' } };
    });
  });
}

app.post('/api/activities/:activityId/join', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    const { activityId } = req.params;
    const { userName = 'Player', userUsername = '', userPhotoUrl = null, joinWaitlist = false, paymentVerified = false, viaShareLink = false, travelBufferMinutes } = req.body || {};
    const result = await processActivityJoinOrRequest({
      activityId,
      uid,
      userName,
      userUsername,
      userPhotoUrl,
      mode: 'join',
      joinWaitlist: Boolean(joinWaitlist),
      paymentVerified: Boolean(paymentVerified),
      viaShareLink: Boolean(viaShareLink),
      travelBufferMinutes,
    });

    if (result.httpStatus === 200 && result.body.status === 'joined' && result.body.hostId && result.body.hostId !== uid) {
      try {
        await dispatchNotification({
          docId: `joined_${activityId}_${uid}`,
          eventKey: `joined_${activityId}_${uid}`,
          recipientId: result.body.hostId,
          type: 'activity_updated',
          title: 'New player joined!',
          body: `${userName} joined ${result.body.activityTitle || 'your activity'}.`,
          relatedActivityId: activityId,
          relatedUserId: uid,
          actionType: 'player_joined',
          senderId: uid,
          senderName: userName,
          senderPhotoUrl: userPhotoUrl,
        });
        result.body.notificationDispatched = true;
      } catch (_) {}
    }

    return res.status(result.httpStatus).json(result.body);
  } catch (err) {
    console.error('[ACTIVITY JOIN ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error joining activity.' });
  }
});

app.post('/api/activities/:activityId/request-join', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    const { activityId } = req.params;
    const { userName = 'Player', userUsername = '', userPhotoUrl = null, travelBufferMinutes } = req.body || {};
    const result = await processActivityJoinOrRequest({
      activityId,
      uid,
      userName,
      userUsername,
      userPhotoUrl,
      mode: 'request',
      travelBufferMinutes,
    });

    if (result.httpStatus === 200 && result.body.hostId && result.body.hostId !== uid) {
      try {
        await dispatchNotification({
          docId: `join_${activityId}_${uid}`,
          eventKey: `join_${activityId}_${uid}`,
          recipientId: result.body.hostId,
          type: 'join_request',
          title: 'New join request',
          body: `${userName} requested to join ${result.body.activityTitle || 'Activity'}`,
          relatedActivityId: activityId,
          relatedUserId: uid,
          actionType: 'join_request',
          senderId: uid,
          senderName: userName,
          senderPhotoUrl: userPhotoUrl,
          requestStatus: 'PENDING',
        });
        result.body.notificationDispatched = true;
      } catch (_) {}
    }

    return res.status(result.httpStatus).json(result.body);
  } catch (err) {
    console.error('[ACTIVITY REQUEST JOIN ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error requesting to join activity.' });
  }
});

app.post('/api/activities/:activityId/respond-request', requireAuthenticatedUser, async (req, res) => {
  try {
    const hostUid = req.authenticatedUid;
    const { activityId } = req.params;
    const { targetUid, accept, userName = 'Player', userPhotoUrl = null } = req.body || {};
    if (!targetUid) {
      return res.status(400).json({ success: false, message: 'Missing target user ID.' });
    }

    const result = await withUserScheduleLock(targetUid, async () => {
      if (!isFirebaseAdminInitialized) {
        const act = inMemoryActivitiesStore.get(activityId);
        if (!act) return { httpStatus: 404, body: { success: false, code: 'NOT_FOUND', message: 'Activity not found.' } };
        const isCoHost = Array.isArray(act.coHostIds) && act.coHostIds.includes(hostUid);
        if (act.hostId !== hostUid && !isCoHost) {
          return { httpStatus: 403, body: { success: false, code: 'FORBIDDEN', message: 'Only the host or co-host can approve or decline requests.' } };
        }
        let reqMap = inMemoryActivityRequests.get(activityId);
        if (!reqMap) { reqMap = new Map(); inMemoryActivityRequests.set(activityId, reqMap); }
        const reqEntry = reqMap.get(targetUid) || { status: 'pending' };
        if (!accept) {
          reqEntry.status = 'rejected';
          reqMap.set(targetUid, reqEntry);
          return { httpStatus: 200, body: { success: true, status: 'rejected', activityTitle: act.title || 'Activity', message: 'Request declined.' } };
        }
        const { startMs, endMs } = resolveActivityIntervalMs(act);
        const conflict = await evaluateUserScheduleConflict({ uid: targetUid, targetActivityId: activityId, targetStartMs: startMs, targetEndMs: endMs });
        if (conflict) {
          return {
            httpStatus: 409,
            body: { success: false, code: 'TIME_CONFLICT', message: 'Player already has an overlapping activity during this time.', conflictingActivity: conflict },
          };
        }
        const totalPlayers = Number(act.totalPlayers || 4);
        const joinedPlayers = Number(act.joinedPlayers || 1);
        if (joinedPlayers >= totalPlayers) {
          return { httpStatus: 409, body: { success: false, code: 'ACTIVITY_FULL', message: 'Activity is already full.' } };
        }
        reqEntry.status = 'accepted';
        reqMap.set(targetUid, reqEntry);
        let pMap = inMemoryActivityParticipants.get(activityId);
        if (!pMap) { pMap = new Map(); inMemoryActivityParticipants.set(activityId, pMap); }
        pMap.set(targetUid, { name: userName, role: 'MEMBER', isHost: false, joinedAt: Date.now() });
        act.participantIds = [...new Set([...(act.participantIds || []), targetUid])];
        act.joinedPlayers = joinedPlayers + 1;
        inMemoryActivitiesStore.set(activityId, act);
        return { httpStatus: 200, body: { success: true, status: 'accepted', activityTitle: act.title || 'Activity', message: 'Request approved.' } };
      }

      const db = admin.firestore();
      const activityRef = db.collection('activities').doc(activityId);
      const requestRef = activityRef.collection('requests').doc(targetUid);
      const participantRef = activityRef.collection('participants').doc(targetUid);
      const lockRef = db.collection('user_schedule_locks').doc(targetUid);
      const convRef = db.collection('conversations').doc(activityId);

      const preSnap = await activityRef.get();
      if (!preSnap.exists) return { httpStatus: 404, body: { success: false, code: 'NOT_FOUND', message: 'Activity not found.' } };
      const preAct = preSnap.data() || {};
      const isCoHostPre = Array.isArray(preAct.coHostIds) && preAct.coHostIds.includes(hostUid);
      if (preAct.hostId !== hostUid && !isCoHostPre) {
        return { httpStatus: 403, body: { success: false, code: 'FORBIDDEN', message: 'Only the host or co-host can approve or decline requests.' } };
      }

      if (accept) {
        const preIv = resolveActivityIntervalMs(preAct);
        const conflict = await evaluateUserScheduleConflict({ uid: targetUid, targetActivityId: activityId, targetStartMs: preIv.startMs, targetEndMs: preIv.endMs });
        if (conflict) {
          return {
            httpStatus: 409,
            body: { success: false, code: 'TIME_CONFLICT', message: 'Player already has an overlapping activity during this time.', conflictingActivity: conflict },
          };
        }
      }

      return db.runTransaction(async (tx) => {
        const [actDoc, lockDoc, convDoc] = await Promise.all([
          tx.get(activityRef),
          tx.get(lockRef),
          tx.get(convRef),
        ]);
        if (!actDoc.exists) return { httpStatus: 404, body: { success: false, code: 'NOT_FOUND', message: 'Activity not found.' } };
        const act = actDoc.data() || {};
        const lockIntervals = lockDoc.exists ? (lockDoc.data()?.intervals || {}) : {};

        if (!accept) {
          tx.set(requestRef, { status: 'rejected', updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
          if (lockIntervals[activityId]) {
            delete lockIntervals[activityId];
            tx.set(lockRef, { intervals: lockIntervals, updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
          }
          return { httpStatus: 200, body: { success: true, status: 'rejected', activityTitle: act.title || 'Activity', message: 'Request declined.' } };
        }

        const totalPlayers = Number(act.totalPlayers || 4);
        const joinedPlayers = Number(act.joinedPlayers || 1);
        const pIds = Array.isArray(act.participantIds) ? act.participantIds : [];
        if (pIds.includes(targetUid)) {
          tx.set(requestRef, { status: 'accepted' }, { merge: true });
          return { httpStatus: 200, body: { success: true, status: 'accepted', activityTitle: act.title || 'Activity', message: 'Already joined.' } };
        }
        if (joinedPlayers >= totalPlayers) {
          return { httpStatus: 409, body: { success: false, code: 'ACTIVITY_FULL', message: 'Activity is already full.' } };
        }

        const { startMs, endMs } = resolveActivityIntervalMs(act);
        const nowMs = Date.now();
        for (const [lockedActId, iv] of Object.entries(lockIntervals)) {
          if (lockedActId === activityId || !iv || iv.endMs <= nowMs) continue;
          if (doActivityIntervalsOverlap(startMs, endMs, iv.startMs, iv.endMs, ACTIVITY_SCHEDULE_POLICY.defaultTravelBufferMinutes)) {
            return {
              httpStatus: 409,
              body: { success: false, code: 'TIME_CONFLICT', message: 'Player already has an overlapping activity during this time.', conflictingActivity: { id: lockedActId, title: iv.title || 'Existing Activity' } },
            };
          }
        }

        tx.set(requestRef, { status: 'accepted', updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
        tx.set(participantRef, {
          name: userName,
          role: 'MEMBER',
          skill: 'Intermediate',
          avatarUrl: userPhotoUrl || null,
          isHost: false,
          joinedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        tx.update(activityRef, {
          joinedPlayers: joinedPlayers + 1,
          participantIds: admin.firestore.FieldValue.arrayUnion(targetUid),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        if (convDoc.exists) {
          tx.update(convRef, {
            participantIds: admin.firestore.FieldValue.arrayUnion(targetUid),
            lastMessage: `${userName} joined the group`,
            lastMessageTime: admin.firestore.FieldValue.serverTimestamp(),
          });
        } else {
          const mergedPIds = Array.from(new Set([...(Array.isArray(act.participantIds) ? act.participantIds : []), targetUid]));
          tx.set(convRef, {
            id: activityId,
            activityId,
            title: `${act.title || 'Activity'} Chat`,
            type: 'activity_group',
            participantIds: mergedPIds,
            lastMessage: `${userName} joined the group`,
            lastMessageTime: admin.firestore.FieldValue.serverTimestamp(),
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
            isActive: true,
          }, { merge: true });
        }
        tx.set(convRef.collection('messages').doc(), {
          senderId: hostUid,
          senderName: 'System',
          text: `${userName} joined the group`,
          type: 'system',
          eventType: 'user_joined',
          targetUid,
          deliveredTo: [hostUid],
          readBy: [hostUid],
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        if (startMs != null && endMs != null) {
          lockIntervals[activityId] = { startMs, endMs, title: act.title || 'Activity', venueName: act.venueName || 'Venue', kind: 'joined' };
          tx.set(lockRef, { intervals: lockIntervals, updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
        }
        return { httpStatus: 200, body: { success: true, status: 'accepted', chatSystemEventLogged: true, activityTitle: act.title || 'Activity', message: 'Request approved.' } };
      });
    });

    if (result.httpStatus === 200) {
      try {
        await resolveJoinRequestNotification({ activityId, targetUid });
        const actTitle = result.body.activityTitle || 'Activity';
        const outcomeKey = `resp_${activityId}_${targetUid}_${accept ? 'accepted' : 'rejected'}`;
        await dispatchNotification({
          docId: outcomeKey,
          eventKey: outcomeKey,
          recipientId: targetUid,
          type: accept ? 'request_accepted' : 'request_rejected',
          title: accept ? 'Request accepted!' : 'Request declined',
          body: accept
            ? `Your request to join ${actTitle} was accepted.`
            : `Your request to join ${actTitle} was declined.`,
          relatedActivityId: activityId,
          relatedUserId: targetUid,
          actionType: accept ? 'request_accepted' : 'request_rejected',
          senderId: hostUid,
          requestStatus: accept ? 'APPROVED' : 'DECLINED',
        });
        result.body.notificationDispatched = true;
      } catch (_) {}
    }

    return res.status(result.httpStatus).json(result.body);
  } catch (err) {
    console.error('[ACTIVITY RESPOND ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error updating join request.' });
  }
});

app.post('/api/activities/:activityId/leave', requireAuthenticatedUser, async (req, res) => {
  try {
    const callerUid = req.authenticatedUid;
    const { activityId } = req.params;
    const targetUid = (req.body && req.body.targetUid) ? String(req.body.targetUid) : callerUid;

    const result = await withUserScheduleLock(targetUid, async () => {
      if (!isFirebaseAdminInitialized) {
        const act = inMemoryActivitiesStore.get(activityId);
        if (!act) return { httpStatus: 404, body: { success: false, code: 'NOT_FOUND', message: 'Activity not found.' } };
        const isCoHostCaller = Array.isArray(act.coHostIds) && act.coHostIds.includes(callerUid);
        if (targetUid !== callerUid && act.hostId !== callerUid && !isCoHostCaller) {
          return { httpStatus: 403, body: { success: false, code: 'FORBIDDEN', message: 'Unauthorized to remove another player.' } };
        }
        if (act.hostId === targetUid) {
          return { httpStatus: 400, body: { success: false, code: 'HOST_CANNOT_LEAVE', message: 'Host cannot leave their own activity.' } };
        }
        const pMap = inMemoryActivityParticipants.get(activityId);
        if (pMap) pMap.delete(targetUid);
        const reqMap = inMemoryActivityRequests.get(activityId);
        if (reqMap && reqMap.has(targetUid)) {
          reqMap.set(targetUid, { ...reqMap.get(targetUid), status: 'withdrawn' });
        }
        const prevCount = Number(act.joinedPlayers || 1);
        const wasMember = Array.isArray(act.participantIds) && act.participantIds.includes(targetUid);
        if (wasMember) {
          act.participantIds = act.participantIds.filter((id) => id !== targetUid);
          act.joinedPlayers = Math.max(0, prevCount - 1);
          inMemoryActivitiesStore.set(activityId, act);
        }
        return { httpStatus: 200, body: { success: true, message: 'Successfully left activity.' } };
      }

      const db = admin.firestore();
      const activityRef = db.collection('activities').doc(activityId);
      const participantRef = activityRef.collection('participants').doc(targetUid);
      const requestRef = activityRef.collection('requests').doc(targetUid);
      const lockRef = db.collection('user_schedule_locks').doc(targetUid);
      const convRef = db.collection('conversations').doc(activityId);

      return db.runTransaction(async (tx) => {
        const [actDoc, lockDoc, reqDoc, convDoc, partSnap] = await Promise.all([
          tx.get(activityRef),
          tx.get(lockRef),
          tx.get(requestRef),
          tx.get(convRef),
          tx.get(participantRef),
        ]);
        if (!actDoc.exists) return { httpStatus: 404, body: { success: false, code: 'NOT_FOUND', message: 'Activity not found.' } };
        const act = actDoc.data() || {};
        const isCoHostCaller = Array.isArray(act.coHostIds) && act.coHostIds.includes(callerUid);
        if (targetUid !== callerUid && act.hostId !== callerUid && !isCoHostCaller) {
          return { httpStatus: 403, body: { success: false, code: 'FORBIDDEN', message: 'Unauthorized to remove another player.' } };
        }
        if (act.hostId === targetUid) {
          return { httpStatus: 400, body: { success: false, code: 'HOST_CANNOT_LEAVE', message: 'Host cannot leave their own activity.' } };
        }

        const pIds = Array.isArray(act.participantIds) ? act.participantIds : [];
        const wasMember = pIds.includes(targetUid);
        const currentJoined = Number(act.joinedPlayers || 1);
        const targetName = (partSnap.exists && partSnap.data()?.name) ? String(partSnap.data().name).trim() : 'A member';

        tx.delete(participantRef);
        if (reqDoc.exists) {
          tx.set(requestRef, { status: 'withdrawn', updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
        }
        if (wasMember) {
          tx.update(activityRef, {
            joinedPlayers: Math.max(0, currentJoined - 1),
            participantIds: admin.firestore.FieldValue.arrayRemove(targetUid),
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        }
        if (convDoc.exists) {
          tx.update(convRef, {
            participantIds: admin.firestore.FieldValue.arrayRemove(targetUid),
            lastMessage: `${targetName} left the group`,
            lastMessageTime: admin.firestore.FieldValue.serverTimestamp(),
          });
          tx.set(convRef.collection('messages').doc(), {
            senderId: callerUid,
            senderName: 'System',
            text: `${targetName} left the group`,
            type: 'system',
            eventType: 'user_left',
            targetUid,
            deliveredTo: [callerUid],
            readBy: [callerUid],
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        }
        if (lockDoc.exists) {
          const lockIntervals = lockDoc.data()?.intervals || {};
          if (lockIntervals[activityId]) {
            delete lockIntervals[activityId];
            tx.set(lockRef, { intervals: lockIntervals, updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
          }
        }
        return { httpStatus: 200, body: { success: true, hostId: act.hostId, activityTitle: act.title || 'Activity', targetName, chatSystemEventLogged: Boolean(convDoc.exists), message: 'Successfully left activity.' } };
      });
    });

    if (result.httpStatus === 200) {
      await resolveJoinRequestNotification({ activityId, targetUid });
    }

    return res.status(result.httpStatus).json(result.body);
  } catch (err) {
    console.error('[ACTIVITY LEAVE ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error leaving activity.' });
  }
});

// ── Activity Update & Cancellation Notification Endpoints ──
app.post('/api/activities/:activityId/notify-update', requireAuthenticatedUser, async (req, res) => {
  try {
    const callerUid = req.authenticatedUid;
    const { activityId } = req.params;
    const {
      changedFields = [],
      summary = '',
      title = '',
      updateVersion = '',
      participantIds: bodyParticipantIds = [],
    } = req.body || {};

    let act = null;
    if (!isFirebaseAdminInitialized) {
      act = inMemoryActivitiesStore.get(activityId) || null;
    } else {
      const snap = await admin.firestore().collection('activities').doc(activityId).get();
      if (snap.exists) act = snap.data() || {};
    }

    if (!act) {
      return res.status(404).json({ success: false, code: 'NOT_FOUND', message: 'Activity not found.' });
    }
    const isCoHost = Array.isArray(act.coHostIds) && act.coHostIds.includes(callerUid);
    if (act.hostId && act.hostId !== callerUid && !isCoHost) {
      return res.status(403).json({ success: false, code: 'FORBIDDEN', message: 'Only the host can notify participants of activity updates.' });
    }

    const fieldsList = Array.isArray(changedFields)
      ? changedFields.map((f) => String(f).trim()).filter(Boolean)
      : [];
    const effectiveSummary = String(summary || '').trim() ||
      (fieldsList.length > 0 ? `${fieldsList.join(', ')} updated` : 'Activity details updated');
    const actTitle = String(title || act.title || 'Activity').trim();
    const versionKey = String(updateVersion || '').trim() ||
      crypto.createHash('sha1').update(`${actTitle}:${effectiveSummary}`).digest('hex').slice(0, 12);

    const recipients = Array.from(new Set([
      ...(Array.isArray(act.participantIds) ? act.participantIds : []),
      ...(Array.isArray(bodyParticipantIds) ? bodyParticipantIds : []),
    ])).filter((uid) => typeof uid === 'string' && uid.trim() && uid !== callerUid);

    let notifiedCount = 0;
    for (const recipientId of recipients) {
      const r = await dispatchNotification({
        docId: `upd_${activityId}_${versionKey}_${recipientId}`,
        eventKey: `upd_${activityId}_${versionKey}_${recipientId}`,
        recipientId,
        type: 'activity_updated',
        title: `${actTitle} updated`,
        body: effectiveSummary,
        relatedActivityId: activityId,
        actionType: 'activity_updated',
        senderId: callerUid,
      });
      if (r.created) notifiedCount++;
    }

    return res.json({ success: true, notifiedCount, recipientCount: recipients.length });
  } catch (err) {
    console.error('[ACTIVITY NOTIFY UPDATE ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error dispatching activity update notifications.' });
  }
});

app.post('/api/activities/:activityId/cancel', requireAuthenticatedUser, async (req, res) => {
  try {
    const callerUid = req.authenticatedUid;
    const { activityId } = req.params;
    const reason = (req.body && req.body.reason) ? String(req.body.reason).trim() : '';

    let actTitle = 'Activity';
    let recipients = [];

    if (!isFirebaseAdminInitialized) {
      const act = inMemoryActivitiesStore.get(activityId);
      if (!act) {
        return res.status(404).json({ success: false, code: 'NOT_FOUND', message: 'Activity not found.' });
      }
      if (act.hostId && act.hostId !== callerUid) {
        return res.status(403).json({ success: false, code: 'FORBIDDEN', message: 'Only the host can cancel this activity.' });
      }
      act.status = 'cancelled';
      inMemoryActivitiesStore.set(activityId, act);
      actTitle = act.title || 'Activity';
      recipients = (Array.isArray(act.participantIds) ? act.participantIds : [])
        .filter((uid) => typeof uid === 'string' && uid.trim() && uid !== callerUid);
    } else {
      const db = admin.firestore();
      const activityRef = db.collection('activities').doc(activityId);
      const convRef = db.collection('conversations').doc(activityId);

      const txOutcome = await db.runTransaction(async (tx) => {
        const [actDoc, convDoc] = await Promise.all([tx.get(activityRef), tx.get(convRef)]);
        if (!actDoc.exists) {
          return { httpStatus: 404, body: { success: false, code: 'NOT_FOUND', message: 'Activity not found.' } };
        }
        const act = actDoc.data() || {};
        if (act.hostId && act.hostId !== callerUid) {
          return { httpStatus: 403, body: { success: false, code: 'FORBIDDEN', message: 'Only the host can cancel this activity.' } };
        }
        tx.update(activityRef, {
          status: 'cancelled',
          cancelledAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        if (convDoc.exists) {
          tx.update(convRef, {
            isActive: false,
            lastMessage: `${act.title || 'Activity'} was cancelled by the host`,
            lastMessageTime: admin.firestore.FieldValue.serverTimestamp(),
          });
        }
        return {
          httpStatus: 200,
          actTitle: act.title || 'Activity',
          participantIds: Array.isArray(act.participantIds) ? act.participantIds : [],
        };
      });

      if (txOutcome.httpStatus !== 200) {
        return res.status(txOutcome.httpStatus).json(txOutcome.body);
      }
      actTitle = txOutcome.actTitle;
      recipients = txOutcome.participantIds.filter((uid) => typeof uid === 'string' && uid.trim() && uid !== callerUid);
    }

    let notifiedCount = 0;
    const bodyMsg = reason
      ? `${actTitle} has been cancelled by the host: ${reason}`
      : `${actTitle} has been cancelled by the host.`;
    for (const recipientId of recipients) {
      const r = await dispatchNotification({
        docId: `cancel_${activityId}_${recipientId}`,
        eventKey: `cancel_${activityId}_${recipientId}`,
        recipientId,
        type: 'activity_cancelled',
        title: 'Activity Cancelled',
        body: bodyMsg,
        relatedActivityId: activityId,
        actionType: 'activity_cancelled',
        senderId: callerUid,
      });
      if (r.created) notifiedCount++;
    }

    return res.json({ success: true, notifiedCount, message: 'Activity cancelled and participants notified.' });
  } catch (err) {
    console.error('[ACTIVITY CANCEL ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error cancelling activity.' });
  }
});

// ── Chat Notification Dispatch (Coalesced & Sender-Excluded) ──
app.post('/api/chat/notify', requireAuthenticatedUser, async (req, res) => {
  try {
    const senderId = req.authenticatedUid;
    const {
      roomId,
      isActivityGroup = false,
      roomTitle = '',
      senderName = 'Player',
      senderPhotoUrl = null,
      messagePreview = '',
      messageType = 'text',
      messageId = '',
      recipientIds: bodyRecipientIds = [],
    } = req.body || {};

    const cleanRoomId = String(roomId || '').trim();
    if (!cleanRoomId) {
      return res.status(400).json({ success: false, code: 'INVALID_INPUT', message: 'Missing roomId.' });
    }

    const preview = String(messagePreview || '').trim() || (() => {
      switch (messageType) {
        case 'image': return '📷 Photo';
        case 'video': return '🎥 Video';
        case 'location': return '📍 Shared Location';
        case 'poll': return '📊 Created a poll';
        default: return 'Sent a message';
      }
    })();

    let resolvedTitle = String(roomTitle || '').trim();
    const candidateRecipients = new Set(
      Array.isArray(bodyRecipientIds)
        ? bodyRecipientIds.map((id) => String(id || '').trim()).filter(Boolean)
        : []
    );

    if (!isFirebaseAdminInitialized) {
      const memRoom = inMemoryChatRoomsStore.get(cleanRoomId);
      if (memRoom) {
        if (!resolvedTitle && memRoom.title) resolvedTitle = memRoom.title;
        for (const id of (memRoom.participantIds || [])) {
          if (id) candidateRecipients.add(String(id));
        }
      }
      if (isActivityGroup) {
        const act = inMemoryActivitiesStore.get(cleanRoomId);
        if (act) {
          if (!resolvedTitle && act.title) resolvedTitle = `${act.title} Chat`;
          if (act.hostId) candidateRecipients.add(String(act.hostId));
          for (const id of (act.participantIds || [])) {
            if (id) candidateRecipients.add(String(id));
          }
        }
      }
    } else {
      const db = admin.firestore();
      if (isActivityGroup) {
        const [convSnap, actSnap] = await Promise.all([
          db.collection('conversations').doc(cleanRoomId).get(),
          db.collection('activities').doc(cleanRoomId).get(),
        ]);
        if (convSnap.exists) {
          const cData = convSnap.data() || {};
          if (!resolvedTitle && cData.title) resolvedTitle = String(cData.title);
          for (const id of (Array.isArray(cData.participantIds) ? cData.participantIds : [])) {
            if (id) candidateRecipients.add(String(id));
          }
        }
        if (actSnap.exists) {
          const aData = actSnap.data() || {};
          if (!resolvedTitle && aData.title) resolvedTitle = `${aData.title} Chat`;
          if (aData.hostId) candidateRecipients.add(String(aData.hostId));
          for (const id of (Array.isArray(aData.participantIds) ? aData.participantIds : [])) {
            if (id) candidateRecipients.add(String(id));
          }
        }
      } else {
        const [commSnap, membersSnap] = await Promise.all([
          db.collection('community').doc(cleanRoomId).get(),
          db.collection('community').doc(cleanRoomId).collection('members').get(),
        ]);
        if (commSnap.exists && !resolvedTitle && commSnap.data()?.title) {
          resolvedTitle = String(commSnap.data().title);
        }
        for (const mDoc of membersSnap.docs) {
          candidateRecipients.add(mDoc.id);
        }
      }
    }

    if (!resolvedTitle) {
      resolvedTitle = isActivityGroup ? 'Activity Chat' : 'Community Chat';
    }

    // Strictly exclude senderId from recipients
    candidateRecipients.delete(senderId);

    const notifType = isActivityGroup ? 'chat_message' : 'community_chat';
    const eventKeyBase = messageId
      ? `chat_${isActivityGroup ? 'act' : 'comm'}_${cleanRoomId}_${messageId}`
      : `chat_${isActivityGroup ? 'act' : 'comm'}_${cleanRoomId}_${Date.now()}`;

    let dispatched = 0;
    let deduplicated = 0;
    for (const recipientId of candidateRecipients) {
      const r = await dispatchNotification({
        docId: `chat_${isActivityGroup ? 'act' : 'comm'}_${cleanRoomId}_${recipientId}`,
        eventKey: `${eventKeyBase}_${recipientId}`,
        recipientId,
        type: notifType,
        title: resolvedTitle,
        body: `${senderName}: ${preview}`,
        relatedActivityId: isActivityGroup ? cleanRoomId : null,
        relatedCommunityId: !isActivityGroup ? cleanRoomId : null,
        relatedChatRoomId: cleanRoomId,
        chatRoomTitle: resolvedTitle,
        isActivityGroup: Boolean(isActivityGroup),
        actionType: notifType,
        senderId,
        senderName,
        senderPhotoUrl,
        coalesceUnreadRoom: true,
      });
      if (r.created) dispatched++;
      else if (r.deduplicated) deduplicated++;
    }

    return res.json({
      success: true,
      dispatched,
      deduplicated,
      recipientCount: candidateRecipients.size,
    });
  } catch (err) {
    console.error('[CHAT NOTIFY ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error dispatching chat notifications.' });
  }
});

// ── Notifications Read / Manage API Endpoints ──
app.get('/api/notifications', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    if (!isFirebaseAdminInitialized) {
      const list = Array.from(inMemoryNotificationsStore.values())
        .filter((n) => n.recipientId === uid)
        .sort((a, b) => (b.createdAtMs || 0) - (a.createdAtMs || 0));
      const unreadCount = list.filter((n) => !n.isRead).length;
      return res.json({ success: true, notifications: list, unreadCount });
    }

    const snap = await admin.firestore()
      .collection('notifications')
      .where('recipientId', '==', uid)
      .get();
    const list = snap.docs
      .map((doc) => {
        const d = doc.data() || {};
        const createdMs = toEpochMsSafe(d.createdAt) || 0;
        return {
          id: doc.id,
          ...d,
          createdAt: createdMs ? new Date(createdMs).toISOString() : null,
          createdAtMs: createdMs,
        };
      })
      .sort((a, b) => b.createdAtMs - a.createdAtMs);
    const unreadCount = list.filter((n) => !n.isRead).length;
    return res.json({ success: true, notifications: list, unreadCount });
  } catch (err) {
    console.error('[NOTIFICATIONS LIST ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error fetching notifications.' });
  }
});

app.post('/api/notifications/read-all', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    if (!isFirebaseAdminInitialized) {
      let updated = 0;
      for (const [id, n] of inMemoryNotificationsStore.entries()) {
        if (n.recipientId === uid && !n.isRead) {
          inMemoryNotificationsStore.set(id, { ...n, isRead: true });
          updated++;
        }
      }
      return res.json({ success: true, updated });
    }

    const db = admin.firestore();
    const snap = await db.collection('notifications')
      .where('recipientId', '==', uid)
      .where('isRead', '==', false)
      .get();
    if (!snap.empty) {
      const batch = db.batch();
      for (const doc of snap.docs) {
        batch.update(doc.ref, { isRead: true });
      }
      await batch.commit();
    }
    return res.json({ success: true, updated: snap.size });
  } catch (err) {
    console.error('[NOTIFICATIONS READ ALL ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error marking notifications as read.' });
  }
});

app.post('/api/notifications/:notificationId/read', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    const { notificationId } = req.params;

    if (!isFirebaseAdminInitialized) {
      const n = inMemoryNotificationsStore.get(notificationId);
      if (!n) return res.status(404).json({ success: false, code: 'NOT_FOUND', message: 'Notification not found.' });
      if (n.recipientId !== uid) {
        return res.status(403).json({ success: false, code: 'FORBIDDEN', message: 'Cannot modify another user\'s notification.' });
      }
      inMemoryNotificationsStore.set(notificationId, { ...n, isRead: true });
      return res.json({ success: true });
    }

    const ref = admin.firestore().collection('notifications').doc(notificationId);
    const snap = await ref.get();
    if (!snap.exists) return res.status(404).json({ success: false, code: 'NOT_FOUND', message: 'Notification not found.' });
    if (snap.data()?.recipientId !== uid) {
      return res.status(403).json({ success: false, code: 'FORBIDDEN', message: 'Cannot modify another user\'s notification.' });
    }
    await ref.update({ isRead: true });
    return res.json({ success: true });
  } catch (err) {
    console.error('[NOTIFICATION READ ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error marking notification as read.' });
  }
});

app.post('/api/notifications/register-token', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    const token = (req.body && req.body.token) ? String(req.body.token).trim() : '';
    const platform = (req.body && req.body.platform) ? String(req.body.platform).trim() : 'android';
    if (!token) {
      return res.status(400).json({ success: false, message: 'Missing FCM token.' });
    }
    if (!isFirebaseAdminInitialized) {
      let set = inMemoryUserFcmTokens.get(uid);
      if (!set) { set = new Set(); inMemoryUserFcmTokens.set(uid, set); }
      set.add(token);
      return res.json({ success: true });
    }
    const db = admin.firestore();
    const userRef = db.collection('users').doc(uid);
    await userRef.set({
      uid,
      fcmTokens: admin.firestore.FieldValue.arrayUnion(token),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
    await userRef.collection('fcmTokens').doc(token).set({
      token,
      platform,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
    return res.json({ success: true });
  } catch (err) {
    console.error('[FCM TOKEN REGISTER ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error registering token.' });
  }
});

app.delete('/api/notifications/clear-all', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    if (!isFirebaseAdminInitialized) {
      let deleted = 0;
      for (const [id, n] of Array.from(inMemoryNotificationsStore.entries())) {
        if (n.recipientId === uid) {
          inMemoryNotificationsStore.delete(id);
          deleted++;
        }
      }
      return res.json({ success: true, deleted });
    }
    const db = admin.firestore();
    const snap = await db.collection('notifications').where('recipientId', '==', uid).get();
    if (!snap.empty) {
      const batch = db.batch();
      for (const doc of snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
    return res.json({ success: true, deleted: snap.size });
  } catch (err) {
    console.error('[NOTIFICATIONS CLEAR ALL ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error clearing notifications.' });
  }
});

app.delete('/api/notifications/:notificationId', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    const { notificationId } = req.params;

    if (!isFirebaseAdminInitialized) {
      const n = inMemoryNotificationsStore.get(notificationId);
      if (!n) return res.status(404).json({ success: false, code: 'NOT_FOUND', message: 'Notification not found.' });
      if (n.recipientId !== uid) {
        return res.status(403).json({ success: false, code: 'FORBIDDEN', message: 'Cannot delete another user\'s notification.' });
      }
      inMemoryNotificationsStore.delete(notificationId);
      return res.json({ success: true });
    }

    const ref = admin.firestore().collection('notifications').doc(notificationId);
    const snap = await ref.get();
    if (!snap.exists) return res.status(404).json({ success: false, code: 'NOT_FOUND', message: 'Notification not found.' });
    if (snap.data()?.recipientId !== uid) {
      return res.status(403).json({ success: false, code: 'FORBIDDEN', message: 'Cannot delete another user\'s notification.' });
    }
    await ref.delete();
    return res.json({ success: true });
  } catch (err) {
    console.error('[NOTIFICATION DELETE ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error deleting notification.' });
  }
});

// ── Chat Media Fallback Storage (Used when Firebase Storage bucket is not provisioned) ──
const inMemoryChatMedia = new Map();

app.post('/api/chat-media/upload', requireAuthenticatedUser, async (req, res) => {
  try {
    const uid = req.authenticatedUid;
    const { communityId = 'global', dataBase64, contentType = 'image/jpeg' } = req.body || {};
    if (!dataBase64 || typeof dataBase64 !== 'string') {
      return res.status(400).json({ success: false, message: 'Missing media payload.' });
    }
    const allowedTypes = new Set(['image/jpeg', 'image/png', 'image/webp', 'video/mp4']);
    const mime = allowedTypes.has(contentType) ? contentType : 'image/jpeg';
    const buffer = Buffer.from(dataBase64, 'base64');
    if (!buffer.length || buffer.length > 750 * 1024) {
      return res.status(413).json({ success: false, message: 'Media exceeds 750 KB limit.' });
    }

    const mediaId = `cm_${Date.now()}_${crypto.randomBytes(6).toString('hex')}`;
    if (!isFirebaseAdminInitialized) {
      inMemoryChatMedia.set(mediaId, {
        uid,
        communityId,
        contentType: mime,
        dataBase64,
        createdAt: Date.now(),
      });
    } else {
      await admin.firestore().collection('chat_media').doc(mediaId).set({
        uid,
        communityId,
        contentType: mime,
        dataBase64,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    }

    return res.json({
      success: true,
      mediaId,
      url: `${PUBLIC_RENDER_ORIGIN}/api/chat-media/${encodeURIComponent(mediaId)}`,
    });
  } catch (err) {
    console.error('[CHAT MEDIA UPLOAD ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Failed to store chat media.' });
  }
});

app.get('/api/chat-media/:mediaId', async (req, res) => {
  try {
    const { mediaId } = req.params;
    let docData = null;
    if (!isFirebaseAdminInitialized) {
      docData = inMemoryChatMedia.get(mediaId) || null;
    } else {
      const snap = await admin.firestore().collection('chat_media').doc(mediaId).get();
      docData = snap.exists ? snap.data() : null;
    }
    if (!docData || !docData.dataBase64) {
      return res.status(404).json({ success: false, message: 'Media not found.' });
    }
    const buf = Buffer.from(docData.dataBase64, 'base64');
    res.setHeader('Content-Type', docData.contentType || 'image/jpeg');
    res.setHeader('Cache-Control', 'public, max-age=31536000, immutable');
    return res.status(200).send(buf);
  } catch (err) {
    return res.status(500).json({ success: false, message: 'Error loading chat media.' });
  }
});

// 1. POST /api/bookings/prepare-payment: Atomically Reserve Interval & Place 10-min Hold
app.post('/api/bookings/prepare-payment', authenticateOptionalUser, async (req, res) => {
  try {
    const {
      userId,
      venueId,
      venueName,
      venueAddress,
      venueImageAsset,
      venueLatitude,
      venueLongitude,
      courtId,
      courtName,
      slotId,
      sportId,
      sportName,
      bookingDate,
      startTime,
      endTime,
      startTimestampMs,
      endTimestampMs,
      durationMinutes,
      pricePaise,
      hourlyRatePaise,
      cancellationPolicySnapshot,
      couponCode,
    } = req.body;

    if (!userId || !venueId || !courtId) {
      return res.status(400).json({ success: false, message: 'Missing required booking identifiers.' });
    }

    const now = (process.env.NODE_ENV === 'test' && typeof req.body._testNowMs === 'number')
      ? req.body._testNowMs
      : Date.now();

    const cfg = await resolveVenueAndCourtConfig(venueId, courtId);
    const tz = (process.env.NODE_ENV === 'test' && req.body._testVenueTimezone)
      ? req.body._testVenueTimezone
      : cfg.timezone;
    const venueNowParts = getZonedParts(now, tz, cfg.utcOffsetMinutes);
    const datePart = bookingDate || venueNowParts.dateStr;

    if (!/^\d{4}-\d{2}-\d{2}$/.test(String(datePart))) {
      return res.status(400).json({ success: false, message: 'Invalid bookingDate format. Expected YYYY-MM-DD.' });
    }

    // 1. Validate Holiday / Closed Date
    const memHolidayKey = `${cfg.venueId}::${datePart}`;
    if (cfg.closedDates.includes(datePart) || inMemoryHolidays.has(memHolidayKey)) {
      return res.status(400).json({
        success: false,
        message: inMemoryHolidays.get(memHolidayKey) || 'Venue is closed on this date.'
      });
    }

    // 2. Calculate requested interval start and duration
    const startMinutes = parseTimeToMinutes(startTime || '07:00 AM');
    let duration = parseInt(durationMinutes, 10);
    if (!duration || isNaN(duration) || duration <= 0) {
      if (endTime) {
        let endMinutes = parseTimeToMinutes(endTime);
        if (endMinutes === 0 && startMinutes > 0) endMinutes = 1440;
        duration = endMinutes > startMinutes ? endMinutes - startMinutes : 60;
      } else if (endTimestampMs && startTimestampMs) {
        duration = Math.round((parseInt(endTimestampMs, 10) - parseInt(startTimestampMs, 10)) / 60000);
      } else {
        duration = 60;
      }
    }

    if (duration < 30 || duration % 30 !== 0) {
      return res.status(400).json({ success: false, message: 'Booking duration must be in 30-minute increments (minimum 30 minutes).' });
    }

    const endMinutes = startMinutes + duration;

    // 3. Validate Operating Hours & Closing Time
    const opHours = parseOperatingHours(cfg.operatingHours);
    if (startMinutes < opHours.openMinutes) {
      return res.status(400).json({
        success: false,
        message: `Requested start time is before venue opening time (${cfg.operatingHours.split('-')[0].trim()}).`
      });
    }
    if (endMinutes > opHours.closeMinutes) {
      return res.status(400).json({
        success: false,
        message: `Requested booking extends beyond venue closing time (${cfg.operatingHours.split('-')[1].trim()}).`
      });
    }

    // 4. Compute Authoritative Venue-Local Timestamps (NEVER trust tampered device timezones/clocks)
    const actualStartMs = zonedWallTimeToEpochMs(datePart, startMinutes, tz, cfg.utcOffsetMinutes);
    const actualEndMs = zonedWallTimeToEpochMs(datePart, endMinutes, tz, cfg.utcOffsetMinutes);

    // 4b. Past & In-Progress Validation in Venue Local Timezone
    if (datePart < venueNowParts.dateStr || actualStartMs <= now) {
      return res.status(400).json({
        success: false,
        message: 'Cannot book a past or already-started time slot. Please choose an upcoming time.'
      });
    }

    // 5. Blocked Intervals Check
    const blockedIntervals = [
      ...cfg.blockedSlots,
      ...(inMemoryBlockedSlots.get(`${cfg.venueId}::${courtId}::${datePart}`) || []),
      ...(inMemoryBlockedSlots.get(`${cfg.venueId}::ALL::${datePart}`) || []),
    ];
    for (const blk of blockedIntervals) {
      if ((!blk.courtId || blk.courtId === courtId) && (!blk.date || blk.date === datePart)) {
        const bStart = parseTimeToMinutes(blk.startTime);
        let bEnd = parseTimeToMinutes(blk.endTime);
        if (bEnd === 0 && bStart > 0) bEnd = 1440;
        if (doIntervalsOverlap(startMinutes, endMinutes, bStart, bEnd)) {
          return res.status(409).json({
            success: false,
            message: blk.reason || 'This time slot is blocked by the venue.'
          });
        }
      }
    }

    // 6. Authoritative Server-side Price Calculation & Coupon Evaluation
    const fallbackRate = parseInt(hourlyRatePaise, 10) || parseInt(pricePaise, 10) || 60000;
    const courtPricePaise = calculateIntervalPricePaise({
      courtCfg: cfg.courtCfg,
      fallbackHourlyRatePaise: fallbackRate,
      startMinutes,
      durationMinutes: duration,
    });

    let discountPaise = 0;
    let appliedCoupon = null;

    if (couponCode && typeof couponCode === 'string' && couponCode.trim()) {
      const couponEval = await validateAndCalculateCoupon({
        couponCode,
        userId,
        venueId,
        sportId: sportId || (cfg.courtCfg ? cfg.courtCfg.sportId : null),
        courtPricePaise,
        bookingDate: datePart,
      });

      if (!couponEval.valid) {
        return res.status(400).json({
          success: false,
          message: couponEval.message || 'Invalid coupon code.'
        });
      }

      discountPaise = couponEval.discountPaise;
      appliedCoupon = couponEval;
    }

    const finalAmountPaise = Math.max(0, courtPricePaise - discountPaise);

    // 7. Critical Section: Synchronized Mutex + Atomic Firestore Transaction Distributed Lock
    const bookingId = 'bk_' + crypto.randomBytes(8).toString('hex');
    const holdDurationMs = 10 * 60 * 1000; // 10 Minutes Hold
    const holdExpiresAt = now + holdDurationMs;
    const computedSlotId = slotId || `${courtId}_${datePart}_${startMinutes}_${duration}m`;

    const bookingRecord = {
      bookingId,
      userId,
      venueId: cfg.venueId,
      venueName: venueName || (cfg.venueCfg && cfg.venueCfg.name) || 'Tolii Partner Venue',
      venueAddress: venueAddress || 'Bhavnagar',
      venueImageAsset: venueImageAsset || '',
      venueLatitude: typeof venueLatitude === 'number' ? venueLatitude : null,
      venueLongitude: typeof venueLongitude === 'number' ? venueLongitude : null,
      venueTimezone: tz,
      courtId,
      courtName: courtName || (cfg.courtCfg && cfg.courtCfg.name) || 'Court 1',
      slotId: computedSlotId,
      sportId: sportId || 'Sports',
      sportName: sportName || 'Sports',
      bookingDate: datePart,
      startTime: formatMinutesToTime(startMinutes),
      endTime: formatMinutesToTime(endMinutes),
      startTimestamp: actualStartMs,
      endTimestamp: actualEndMs,
      durationMinutes: duration,
      courtPricePaise,
      discountPaise,
      appliedCouponCode: appliedCoupon ? appliedCoupon.code : null,
      feePaise: 0,
      amountPaise: finalAmountPaise,
      finalAmountPaise,
      currency: 'INR',
      bookingStatus: 'HELD',
      paymentStatus: 'CREATED',
      razorpayOrderId: null,
      holdExpiresAt,
      cancellationPolicySnapshot: cancellationPolicySnapshot || 'Full refund 24h prior.',
      createdAt: isFirebaseAdminInitialized ? admin.firestore.FieldValue.serverTimestamp() : new Date(now),
      updatedAt: isFirebaseAdminInitialized ? admin.firestore.FieldValue.serverTimestamp() : new Date(now),
    };

    const lockResult = await withCourtDateLock(courtId, datePart, async () => {
      // 7a. When Firebase Admin is initialized, execute distributed Firestore Transaction
      if (isFirebaseAdminInitialized) {
        const db = admin.firestore();
        try {
          const txResult = await db.runTransaction(async (tx) => {
            // Read all granular 30-minute distributed lock documents
            const lockRefs = [];
            for (let m = startMinutes; m < endMinutes; m += 30) {
              const ref = db.collection('slot_locks').doc(`${courtId}_${datePart}_${m}`);
              lockRefs.push({ m, ref, snap: await tx.get(ref) });
            }

            // Also read existing bookings on this court & date inside transaction
            const bookingsQuery = db.collection('bookings')
              .where('courtId', '==', courtId)
              .where('bookingDate', '==', datePart);
            const bookingsSnap = await tx.get(bookingsQuery);

            for (const item of lockRefs) {
              if (item.snap.exists) {
                const lData = item.snap.data();
                const lst = (lData.status || '').toUpperCase();
                const sameUserRefresh = (lst === 'HELD' || lst === 'TEMPORARILY_LOCKED') &&
                  lData.userId === userId &&
                  lData.holdExpiresAt && now < lData.holdExpiresAt &&
                  lData.startTimestamp === actualStartMs && lData.endTimestamp === actualEndMs;
                if (!sameUserRefresh) {
                  if (lst === 'BOOKED' || lst === 'CONFIRMED' || lst === 'BLOCKED') {
                    return { conflict: true, reason: 'The requested time interval overlaps with an existing confirmed booking.' };
                  }
                  if ((lst === 'HELD' || lst === 'TEMPORARILY_LOCKED') && lData.holdExpiresAt && now < lData.holdExpiresAt) {
                    return { conflict: true, reason: 'The requested time interval is currently held by another user. Please try again shortly.' };
                  }
                }
              }
            }

            for (const doc of bookingsSnap.docs) {
              const b = doc.data();
              const bStatus = (b.bookingStatus || '').toUpperCase();
              if (bStatus === 'CANCELLED' || bStatus === 'REFUNDED' || bStatus === 'REFUND_PENDING' || bStatus === 'CONFLICT_REFUND_PENDING' || bStatus === 'PAYMENT_FAILED' || bStatus === 'EXPIRED') {
                continue;
              }
              if ((bStatus === 'HELD' || bStatus === 'TEMPORARILY_LOCKED') && (!b.holdExpiresAt || now >= b.holdExpiresAt)) {
                continue;
              }
              if ((bStatus === 'HELD' || bStatus === 'TEMPORARILY_LOCKED') && b.userId === userId && b.startTimestamp === actualStartMs && b.endTimestamp === actualEndMs) {
                continue;
              }
              let bStartMs = b.startTimestamp;
              let bEndMs = b.endTimestamp;
              if (!bStartMs || !bEndMs) {
                const bStartMin = parseTimeToMinutes(b.startTime);
                const bDur = b.durationMinutes || 60;
                bStartMs = zonedWallTimeToEpochMs(b.bookingDate || datePart, bStartMin, tz, cfg.utcOffsetMinutes);
                bEndMs = bStartMs + (bDur * 60 * 1000);
              }
              if (doIntervalsOverlap(actualStartMs, actualEndMs, bStartMs, bEndMs) || (slotId && b.slotId === slotId)) {
                if (bStatus === 'CONFIRMED' || bStatus === 'COMPLETED') {
                  return { conflict: true, reason: 'The requested time interval overlaps with an existing confirmed booking.' };
                }
                if (bStatus === 'BLOCKED') {
                  return { conflict: true, reason: 'The requested time slot is blocked by the venue.' };
                }
                if (bStatus === 'HELD' || bStatus === 'TEMPORARILY_LOCKED') {
                  return { conflict: true, reason: 'The requested time interval is currently held by another user. Please try again shortly.' };
                }
              }
            }

            // Write all granular locks and booking atomically
            for (const item of lockRefs) {
              tx.set(item.ref, {
                bookingId,
                courtId,
                bookingDate: datePart,
                slotStartMin: item.m,
                userId,
                status: 'HELD',
                holdExpiresAt,
                startTimestamp: actualStartMs,
                endTimestamp: actualEndMs,
                updatedAt: admin.firestore.FieldValue.serverTimestamp(),
              });
            }
            tx.set(db.collection('bookings').doc(bookingId), bookingRecord);
            return { conflict: false };
          });

          if (txResult.conflict) {
            return { conflict: true, reason: txResult.reason };
          }
        } catch (txErr) {
          console.error('[FIRESTORE TX ERROR /prepare-payment]:', txErr);
          return { conflict: true, reason: 'Concurrent booking detected. Please refresh availability and try again.' };
        }
      }

      // 7b. In-memory check (synchronized inside courtDateLockQueue)
      for (const b of inMemoryBookingsStore.values()) {
        if (b.courtId !== courtId || b.bookingDate !== datePart) continue;
        const bStatus = (b.bookingStatus || '').toUpperCase();
        if (bStatus === 'CANCELLED' || bStatus === 'REFUNDED' || bStatus === 'REFUND_PENDING' || bStatus === 'CONFLICT_REFUND_PENDING' || bStatus === 'PAYMENT_FAILED' || bStatus === 'EXPIRED') {
          continue;
        }
        if ((bStatus === 'HELD' || bStatus === 'TEMPORARILY_LOCKED') && (!b.holdExpiresAt || now >= b.holdExpiresAt)) {
          continue;
        }
        if ((bStatus === 'HELD' || bStatus === 'TEMPORARILY_LOCKED') && b.userId === userId && b.startTimestamp === actualStartMs && b.endTimestamp === actualEndMs) {
          continue;
        }

        let bStartMs = b.startTimestamp;
        let bEndMs = b.endTimestamp;
        if (!bStartMs || !bEndMs) {
          const bStartMin = parseTimeToMinutes(b.startTime);
          const bDur = b.durationMinutes || 60;
          bStartMs = zonedWallTimeToEpochMs(b.bookingDate || datePart, bStartMin, tz, cfg.utcOffsetMinutes);
          bEndMs = bStartMs + (bDur * 60 * 1000);
        }

        if (doIntervalsOverlap(actualStartMs, actualEndMs, bStartMs, bEndMs) || (slotId && b.slotId === slotId)) {
          if (bStatus === 'CONFIRMED' || bStatus === 'COMPLETED') {
            return { conflict: true, reason: 'The requested time interval overlaps with an existing confirmed booking.' };
          }
          if (bStatus === 'BLOCKED') {
            return { conflict: true, reason: 'The requested time slot is blocked by the venue.' };
          }
          if (bStatus === 'HELD' || bStatus === 'TEMPORARILY_LOCKED') {
            return { conflict: true, reason: 'The requested time interval is currently held by another user. Please try again shortly.' };
          }
        }
      }

      // Place provisional in-memory hold synchronously before releasing courtDateLock
      inMemoryBookingsStore.set(bookingId, bookingRecord);
      return { conflict: false };
    });

    if (lockResult.conflict) {
      return res.status(409).json({
        success: false,
        message: lockResult.reason,
      });
    }

    // 8. Create Razorpay Order (rollback lock if unconfigured or fails)
    if (!razorpay) {
      inMemoryBookingsStore.delete(bookingId);
      if (isFirebaseAdminInitialized) {
        await admin.firestore().collection('bookings').doc(bookingId).update({
          bookingStatus: 'CANCELLED',
          paymentStatus: 'UNCONFIGURED',
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        }).catch(() => {});
        await releaseSlotLocksForBooking({ bookingId, courtId, bookingDate: datePart, startTime: bookingRecord.startTime, durationMinutes: duration });
      }
      return res.status(500).json({
        success: false,
        message: 'Payment gateway is not configured on the server (missing RAZORPAY_KEY_ID or RAZORPAY_KEY_SECRET).'
      });
    }

    let razorpayOrderId = null;
    try {
      const orderOptions = {
        amount: finalAmountPaise,
        currency: 'INR',
        receipt: bookingId,
        notes: {
          bookingId,
          venueId: cfg.venueId,
          courtId,
          slotId: computedSlotId,
          userId,
          couponCode: appliedCoupon ? appliedCoupon.code : 'NONE',
          discountPaise: discountPaise.toString(),
        },
      };
      const order = await razorpay.orders.create(orderOptions);
      razorpayOrderId = order.id;
      console.log(`[RAZORPAY] Created order ${razorpayOrderId} for booking ${bookingId} (amount: ${finalAmountPaise} paise)`);
    } catch (rzpErr) {
      const errorMsg = rzpErr.error ? (rzpErr.error.description || rzpErr.error.code) : (rzpErr.message || JSON.stringify(rzpErr));
      console.error('[RAZORPAY ERROR] Failed to create order with Razorpay API:', errorMsg);
      if (process.env.NODE_ENV === 'test') {
        razorpayOrderId = 'order_' + crypto.randomBytes(10).toString('hex');
      } else {
        inMemoryBookingsStore.delete(bookingId);
        if (isFirebaseAdminInitialized) {
          await admin.firestore().collection('bookings').doc(bookingId).update({
            bookingStatus: 'PAYMENT_FAILED',
            paymentStatus: 'FAILED',
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          }).catch(() => {});
          await releaseSlotLocksForBooking({ bookingId, courtId, bookingDate: datePart, startTime: bookingRecord.startTime, durationMinutes: duration });
        }
        return res.status(500).json({
          success: false,
          message: `Failed to create payment order with Razorpay: ${errorMsg}`
        });
      }
    }

    bookingRecord.razorpayOrderId = razorpayOrderId;
    inMemoryBookingsStore.set(bookingId, bookingRecord);

    if (isFirebaseAdminInitialized) {
      await admin.firestore().collection('bookings').doc(bookingId).update({
        razorpayOrderId,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    }

    return res.json({
      success: true,
      message: 'Temporary hold placed on slot.',
      bookingId,
      razorpayOrderId,
      amountPaise: finalAmountPaise,
      courtPricePaise,
      discountPaise,
      appliedCouponCode: appliedCoupon ? appliedCoupon.code : null,
      currency: 'INR',
      keyId: RAZORPAY_KEY_ID,
      holdExpiresAt,
      booking: bookingRecord
    });
  } catch (err) {
    console.error('[BOOKING ERROR /prepare-payment]:', err);
    return res.status(500).json({ success: false, message: 'Server error preparing payment.' });
  }
});

// 2. POST /api/payments/verify & /api/bookings/verify-payment: Backend HMAC Verification & Atomic Confirmation
app.post(['/api/payments/verify', '/api/bookings/verify-payment'], authenticateOptionalUser, async (req, res) => {
  try {
    const { bookingId, razorpayOrderId, razorpayPaymentId, razorpaySignature, userId } = req.body;

    if (!bookingId || !razorpayOrderId || !razorpayPaymentId || !razorpaySignature) {
      return res.status(400).json({
        success: false,
        message: 'Missing required payment verification fields (bookingId, razorpayOrderId, razorpayPaymentId, razorpaySignature).'
      });
    }

    const secret = RAZORPAY_KEY_SECRET;
    if (!secret) {
      console.error('[RAZORPAY ERROR] Verification attempted without server RAZORPAY_KEY_SECRET');
      return res.status(500).json({ success: false, message: 'Server payment configuration missing secret.' });
    }

    let booking = inMemoryBookingsStore.get(bookingId);
    let bookingDocRef = null;
    if (isFirebaseAdminInitialized) {
      const db = admin.firestore();
      bookingDocRef = db.collection('bookings').doc(bookingId);
      const snap = await bookingDocRef.get();
      if (snap.exists) {
        booking = snap.data();
      }
    }

    if (!booking) {
      return res.status(404).json({ success: false, message: 'Unknown booking ID.' });
    }

    if (userId && booking.userId && booking.userId !== userId) {
      return res.status(403).json({ success: false, message: 'Unauthorized: Booking does not belong to this user.' });
    }

    const serverOrderId = booking.razorpayOrderId;
    if (serverOrderId && serverOrderId !== razorpayOrderId) {
      return res.status(400).json({ success: false, message: 'Mismatched Razorpay Order ID for this booking.' });
    }

    if (booking.bookingStatus === 'CONFIRMED') {
      if (booking.razorpayPaymentId === razorpayPaymentId) {
        return res.json({
          success: true,
          message: 'Booking is already confirmed.',
          booking,
        });
      }
      return res.status(409).json({
        success: false,
        message: 'Booking is already confirmed with a different payment ID.'
      });
    }

    if (booking.bookingStatus === 'CANCELLED' || booking.bookingStatus === 'REFUNDED') {
      return res.status(400).json({ success: false, message: 'Booking has already been cancelled.' });
    }

    // Verify HMAC-SHA256 Signature using constant-time comparison
    const expectedSignature = crypto
      .createHmac('sha256', secret)
      .update(`${serverOrderId || razorpayOrderId}|${razorpayPaymentId}`)
      .digest('hex');

    const isValidSignature = constantTimeCompare(expectedSignature, razorpaySignature);
    if (!isValidSignature) {
      console.error(`[RAZORPAY ERROR] Invalid payment signature for booking ${bookingId}`);
      return res.status(400).json({ success: false, message: 'Payment verification failed: Invalid signature.' });
    }

    // Optional server API verification if live/test credentials are active
    if (razorpay && RAZORPAY_KEY_ID && !RAZORPAY_KEY_ID.startsWith('rzp_test_TOLII_VENUE_KEY') && process.env.NODE_ENV !== 'test') {
      try {
        const paymentEntity = await razorpay.payments.fetch(razorpayPaymentId);
        if (paymentEntity.order_id && paymentEntity.order_id !== (serverOrderId || razorpayOrderId)) {
          return res.status(400).json({ success: false, message: 'Payment entity order ID does not match booking order.' });
        }
        if (paymentEntity.status !== 'captured' && paymentEntity.status !== 'authorized') {
          return res.status(400).json({ success: false, message: `Payment is in invalid state: ${paymentEntity.status}` });
        }
      } catch (apiErr) {
        console.warn('[RAZORPAY API WARN] payments.fetch check:', apiErr.message);
      }
    }

    // Synchronized Atomic Confirmation & Conflict Reconciliation
    const verifyResult = await withCourtDateLock(booking.courtId, booking.bookingDate, async () => {
      const nowTime = (process.env.NODE_ENV === 'test' && typeof req.body._testNowMs === 'number')
        ? req.body._testNowMs
        : Date.now();
      const isHoldExpired = booking.holdExpiresAt && nowTime >= booking.holdExpiresAt;

      // Check Firestore + in-memory conflicts inside lock when hold expired
      if (isHoldExpired) {
        const allForDate = await collectCandidateBookingsForCourtDate(booking.courtId, booking.bookingDate);
        let conflictFound = false;
        for (const other of allForDate) {
          if (other.bookingId === bookingId) continue;
          const ost = (other.bookingStatus || '').toUpperCase();
          if (ost === 'CONFIRMED' || ost === 'COMPLETED') {
            if (doIntervalsOverlap(booking.startTimestamp, booking.endTimestamp, other.startTimestamp, other.endTimestamp)) {
              conflictFound = true;
              break;
            }
          }
        }

        if (conflictFound) {
          booking.bookingStatus = 'CONFLICT_REFUND_PENDING';
          booking.paymentStatus = 'CAPTURED';
          booking.razorpayPaymentId = razorpayPaymentId;
          booking.conflictReason = 'Payment arrived after hold expired and slot was taken by another user.';
          inMemoryBookingsStore.set(bookingId, booking);
          if (isFirebaseAdminInitialized && bookingDocRef) {
            await bookingDocRef.update({
              bookingStatus: 'CONFLICT_REFUND_PENDING',
              paymentStatus: 'CAPTURED',
              razorpayPaymentId,
              conflictReason: booking.conflictReason,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
          }
          return { conflict: true, booking };
        }
      }

      if (isFirebaseAdminInitialized && bookingDocRef) {
        const db = admin.firestore();
        const txConfirm = await db.runTransaction(async (tx) => {
          const freshSnap = await tx.get(bookingDocRef);
          const fresh = freshSnap.exists ? freshSnap.data() : booking;
          if (fresh.bookingStatus === 'CONFIRMED') {
            return { alreadyConfirmed: true, samePayment: fresh.razorpayPaymentId === razorpayPaymentId, booking: fresh };
          }
          tx.update(bookingDocRef, {
            bookingStatus: 'CONFIRMED',
            paymentStatus: 'CAPTURED',
            razorpayPaymentId,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
          return { alreadyConfirmed: false };
        });

        if (txConfirm.alreadyConfirmed) {
          if (txConfirm.samePayment) return { alreadyConfirmed: true, booking: txConfirm.booking };
          return { paymentConflict: true };
        }

        await markSlotLocksStatus({
          bookingId,
          courtId: booking.courtId,
          bookingDate: booking.bookingDate,
          startTime: booking.startTime,
          durationMinutes: booking.durationMinutes,
          status: 'BOOKED',
          userId: booking.userId,
          holdExpiresAt: null,
        });
        const updatedSnap = await bookingDocRef.get();
        booking = updatedSnap.data();
      } else {
        booking.bookingStatus = 'CONFIRMED';
        booking.paymentStatus = 'CAPTURED';
        booking.razorpayPaymentId = razorpayPaymentId;
        booking.updatedAt = new Date(nowTime);
      }

      inMemoryBookingsStore.set(bookingId, booking);
      return { conflict: false, booking };
    });

    if (verifyResult.conflict) {
      console.error(`[BOOKING CONFLICT] Booking ${bookingId} paid after hold expired & slot taken. Marked CONFLICT_REFUND_PENDING.`);
      return res.status(409).json({
        success: false,
        message: 'The slot hold expired and this interval was confirmed by another player. A full refund has been scheduled.',
        booking: verifyResult.booking,
      });
    }
    if (verifyResult.paymentConflict) {
      return res.status(409).json({ success: false, message: 'Booking is already confirmed with a different payment ID.' });
    }
    if (verifyResult.alreadyConfirmed) {
      return res.json({ success: true, message: 'Booking is already confirmed.', booking: verifyResult.booking });
    }

    console.log(`[BOOKING SUCCESS] Confirmed booking ${bookingId} with payment ${razorpayPaymentId}`);

    return res.json({
      success: true,
      message: 'Payment verified successfully. Your booking is confirmed!',
      booking: verifyResult.booking,
    });
  } catch (err) {
    console.error('[BOOKING ERROR /verify]:', err);
    return res.status(500).json({ success: false, message: 'Server error verifying payment.' });
  }
});

// 3. POST /api/bookings/:bookingId/release-hold: Release Hold on checkout exit/failure
app.post('/api/bookings/:bookingId/release-hold', async (req, res) => {
  try {
    const { bookingId } = req.params;
    if (!bookingId) {
      return res.status(400).json({ success: false, message: 'Missing booking ID.' });
    }

    let releasedRecord = null;
    if (inMemoryBookingsStore.has(bookingId)) {
      const b = inMemoryBookingsStore.get(bookingId);
      if (b.bookingStatus === 'HELD' || b.bookingStatus === 'TEMPORARILY_LOCKED') {
        b.bookingStatus = 'CANCELLED';
        b.holdExpiresAt = 0;
        inMemoryBookingsStore.set(bookingId, b);
        releasedRecord = b;
      }
    }

    if (isFirebaseAdminInitialized) {
      const db = admin.firestore();
      const docRef = db.collection('bookings').doc(bookingId);
      const snap = await docRef.get();
      if (snap.exists) {
        const data = snap.data();
        if (data.bookingStatus === 'HELD' || data.bookingStatus === 'TEMPORARILY_LOCKED') {
          await docRef.update({
            bookingStatus: 'CANCELLED',
            holdExpiresAt: 0,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
          releasedRecord = data;
        }
      }
      if (releasedRecord) {
        await releaseSlotLocksForBooking(releasedRecord);
      }
    }

    return res.json({ success: true, message: 'Hold released successfully.' });
  } catch (err) {
    console.error('[RELEASE HOLD ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error releasing hold.' });
  }
});

// Deduplication cache for fallback non-Firebase environments
const inMemoryProcessedWebhookIds = new Set();

// 3. POST /api/webhooks/razorpay & /api/bookings/webhook: Razorpay Signed Webhook Endpoint
app.post(['/api/webhooks/razorpay', '/api/bookings/webhook'], async (req, res) => {
  try {
    const signature = req.headers['x-razorpay-signature'];
    if (!signature) {
      console.warn('[WEBHOOK WARN] Rejected webhook request without X-Razorpay-Signature header');
      return res.status(400).json({ status: 'missing_signature', message: 'Missing X-Razorpay-Signature header' });
    }

    const webhookSecret = RAZORPAY_WEBHOOK_SECRET;
    if (!webhookSecret) {
      console.error('[WEBHOOK ERROR] Webhook received but RAZORPAY_WEBHOOK_SECRET is not configured on server');
      return res.status(500).json({ status: 'unconfigured_secret', message: 'Webhook secret is not configured on server' });
    }

    const payloadToSign = req.rawBody ? req.rawBody : (typeof req.body === 'string' ? req.body : JSON.stringify(req.body));
    const expectedSignature = crypto
      .createHmac('sha256', webhookSecret)
      .update(payloadToSign)
      .digest('hex');

    if (!constantTimeCompare(expectedSignature, signature)) {
      console.warn('[WEBHOOK WARN] Invalid Razorpay webhook signature rejected');
      return res.status(400).json({ status: 'invalid_signature', message: 'Signature verification failed' });
    }

    const eventId = req.body.event_id || req.body.id || (req.body.payload && req.body.payload.payment && req.body.payload.payment.entity ? req.body.payload.payment.entity.id + '_' + req.body.event : null);

    if (eventId) {
      if (isFirebaseAdminInitialized) {
        const db = admin.firestore();
        try {
          await db.collection('processed_webhooks').doc(eventId).create({
            eventId,
            event: req.body.event || 'unknown',
            processedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        } catch (lockErr) {
          if (lockErr.code === 6 || (lockErr.message && (lockErr.message.includes('ALREADY_EXISTS') || lockErr.message.includes('already exists')))) {
            console.log(`[WEBHOOK DUP] Atomic claim lock prevented concurrent processing for Event ${eventId}`);
            return res.json({ status: 'already_processed', eventId });
          }
          const existingDoc = await db.collection('processed_webhooks').doc(eventId).get();
          if (existingDoc.exists) {
            return res.json({ status: 'already_processed', eventId });
          }
        }
      } else {
        if (inMemoryProcessedWebhookIds.has(eventId)) {
          console.log(`[WEBHOOK DUP] Event ${eventId} already processed in-memory. Skipping.`);
          return res.json({ status: 'already_processed', eventId });
        }
        inMemoryProcessedWebhookIds.add(eventId);
      }
    }

    const event = req.body.event;
    const payload = req.body.payload;

    console.log(`[WEBHOOK] Verified & processing Razorpay Event: ${event} (ID: ${eventId || 'n/a'})`);

    if (event === 'payment.captured' && payload && payload.payment) {
      const payment = payload.payment.entity;
      const orderId = payment.order_id;
      const paymentId = payment.id;

      for (const [bId, b] of inMemoryBookingsStore.entries()) {
        if (b.razorpayOrderId === orderId) {
          b.bookingStatus = 'CONFIRMED';
          b.paymentStatus = 'CAPTURED';
          b.razorpayPaymentId = paymentId;
          inMemoryBookingsStore.set(bId, b);
        }
      }

      if (isFirebaseAdminInitialized && orderId) {
        const db = admin.firestore();
        const snapshot = await db.collection('bookings').where('razorpayOrderId', '==', orderId).get();
        for (const doc of snapshot.docs) {
          const data = doc.data();
          if (data.bookingStatus !== 'CONFIRMED') {
            await doc.ref.update({
              bookingStatus: 'CONFIRMED',
              paymentStatus: 'CAPTURED',
              razorpayPaymentId: paymentId,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            await markSlotLocksStatus({
              bookingId: data.bookingId || doc.id,
              courtId: data.courtId,
              bookingDate: data.bookingDate,
              startTime: data.startTime,
              durationMinutes: data.durationMinutes,
              status: 'BOOKED',
              userId: data.userId,
            });
          }
        }
      }
    } else if (event === 'payment.failed' && payload && payload.payment) {
      const payment = payload.payment.entity;
      const orderId = payment.order_id;

      for (const [bId, b] of inMemoryBookingsStore.entries()) {
        if (b.razorpayOrderId === orderId && b.bookingStatus !== 'CONFIRMED') {
          b.bookingStatus = 'PAYMENT_FAILED';
          b.paymentStatus = 'FAILED';
          b.holdExpiresAt = 0;
          inMemoryBookingsStore.set(bId, b);
        }
      }

      if (isFirebaseAdminInitialized && orderId) {
        const db = admin.firestore();
        const snapshot = await db.collection('bookings').where('razorpayOrderId', '==', orderId).get();
        for (const doc of snapshot.docs) {
          const data = doc.data();
          if (data.bookingStatus !== 'CONFIRMED' && data.bookingStatus !== 'CANCELLED') {
            await doc.ref.update({
              bookingStatus: 'PAYMENT_FAILED',
              paymentStatus: 'FAILED',
              holdExpiresAt: 0,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            await releaseSlotLocksForBooking(data);
          }
        }
      }
    }

    if (eventId && isFirebaseAdminInitialized) {
      await admin.firestore().collection('processed_webhooks').doc(eventId).set({
        eventId,
        event: req.body.event || 'unknown',
        processedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, { merge: true });
    }

    return res.json({ status: 'ok', eventId });
  } catch (err) {
    console.error('[WEBHOOK ERROR]:', err);
    return res.status(500).json({ status: 'error', message: err.message });
  }
});

// 4. POST /api/bookings/:bookingId/cancel: Cancellation and Refund Processing
app.post('/api/bookings/:bookingId/cancel', async (req, res) => {
  try {
    const { bookingId } = req.params;
    const { userId } = req.body;

    if (!isFirebaseAdminInitialized) {
      const booking = inMemoryBookingsStore.get(bookingId);
      if (!booking) {
        return res.status(404).json({ success: false, message: 'Booking record not found.' });
      }
      if (userId && booking.userId && booking.userId !== userId) {
        return res.status(403).json({ success: false, message: 'Unauthorized to cancel this booking.' });
      }
      if (booking.bookingStatus === 'CANCELLED') {
        return res.status(400).json({ success: false, message: 'Booking is already cancelled.' });
      }
      const now = Date.now();
      const hoursRemaining = (booking.startTimestamp - now) / (1000 * 60 * 60);
      let refundRatio = 0.0;
      if (hoursRemaining >= 24) refundRatio = 1.0;
      else if (hoursRemaining >= 12) refundRatio = 0.5;
      const refundAmountPaise = Math.round((booking.finalAmountPaise || booking.amountPaise || 0) * refundRatio);
      const refundStatus = refundAmountPaise > 0 ? 'REFUNDED' : 'NO_REFUND';

      booking.bookingStatus = 'CANCELLED';
      booking.paymentStatus = refundStatus;
      booking.holdExpiresAt = 0;
      booking.refundAmountPaise = refundAmountPaise;
      inMemoryBookingsStore.set(bookingId, booking);

      return res.json({
        success: true,
        message: refundRatio > 0
          ? `Booking cancelled. Refund of ₹${refundAmountPaise / 100} processed.`
          : 'Booking cancelled according to cancellation policy.',
        refundAmountPaise,
        refundStatus,
      });
    }

    const db = admin.firestore();
    const docRef = db.collection('bookings').doc(bookingId);
    const docSnap = await docRef.get();

    if (!docSnap.exists) {
      return res.status(404).json({ success: false, message: 'Booking record not found.' });
    }

    const booking = docSnap.data();
    if (userId && booking.userId !== userId) {
      return res.status(403).json({ success: false, message: 'Unauthorized to cancel this booking.' });
    }

    if (booking.bookingStatus === 'CANCELLED') {
      return res.status(400).json({ success: false, message: 'Booking is already cancelled.' });
    }

    const now = Date.now();
    const hoursRemaining = (booking.startTimestamp - now) / (1000 * 60 * 60);

    let refundRatio = 0.0;
    if (hoursRemaining >= 24) {
      refundRatio = 1.0;
    } else if (hoursRemaining >= 12) {
      refundRatio = 0.5;
    }

    const refundAmountPaise = Math.round((booking.finalAmountPaise || 0) * refundRatio);
    let refundStatus = refundAmountPaise > 0 ? 'REFUND_PENDING' : 'NO_REFUND';

    if (refundAmountPaise > 0 && booking.razorpayPaymentId && razorpay) {
      try {
        await razorpay.payments.refund(booking.razorpayPaymentId, {
          amount: refundAmountPaise,
          notes: { reason: 'User requested cancellation', bookingId },
        });
        refundStatus = 'REFUNDED';
        console.log(`[REFUND] Initiated refund of ₹${refundAmountPaise / 100} for payment ${booking.razorpayPaymentId}`);
      } catch (rzpErr) {
        console.warn('[REFUND WARN] Razorpay refund API notice:', rzpErr.message);
        refundStatus = 'REFUND_PENDING';
      }
    }

    await docRef.update({
      bookingStatus: 'CANCELLED',
      paymentStatus: refundStatus,
      refundAmountPaise,
      holdExpiresAt: 0,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    if (inMemoryBookingsStore.has(bookingId)) {
      const memB = inMemoryBookingsStore.get(bookingId);
      memB.bookingStatus = 'CANCELLED';
      memB.paymentStatus = refundStatus;
      memB.holdExpiresAt = 0;
      inMemoryBookingsStore.set(bookingId, memB);
    }

    await releaseSlotLocksForBooking(booking);

    return res.json({
      success: true,
      message: refundRatio > 0
        ? `Booking cancelled. Refund of ₹${refundAmountPaise / 100} processed.`
        : 'Booking cancelled according to cancellation policy.',
      refundAmountPaise,
      refundStatus,
    });
  } catch (err) {
    console.error('[CANCEL ERROR]:', err);
    return res.status(500).json({ success: false, message: 'Server error processing cancellation.' });
  }
});

// Internal booking & activity engine exports for automated test suite
app._bookingEngine = {
  inMemoryBookingsStore,
  inMemoryBlockedSlots,
  inMemoryHolidays,
  TRUSTED_VENUE_CONFIGS,
  TRUSTED_COURT_CONFIGS,
  parseTimeToMinutes,
  formatMinutesToTime,
  parseOperatingHours,
  doIntervalsOverlap,
  getZonedParts,
  zonedWallTimeToEpochMs,
  calculateIntervalPricePaise,
  computeAvailabilityForCourtDate,
};

app._activityEngine = {
  inMemoryActivitiesStore,
  inMemoryActivityParticipants,
  inMemoryActivityRequests,
  inMemoryActivityWaitlist,
  inMemoryShareMetrics,
  ACTIVITY_SCHEDULE_POLICY,
  resolveActivityIntervalMs,
  doActivityIntervalsOverlap,
  buildPublicActivitySnapshot,
  evaluateUserScheduleConflict,
};

app._notificationEngine = {
  inMemoryNotificationsStore,
  inMemoryChatRoomsStore,
  inMemoryUserFcmTokens,
  dispatchNotification,
  resolveJoinRequestNotification,
};

const PORT = process.env.PORT || 3000;
let serverInstance = null;
if (require.main === module) {
  serverInstance = app.listen(PORT, () => {
    console.log(`TOLII OTP & Booking API Server running on port ${PORT}`);
  });
}

module.exports = app;

