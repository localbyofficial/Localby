const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");
const {
  randomInt,
  randomBytes,
  createHmac,
  createHash,
  timingSafeEqual,
} = require("node:crypto");
const nodemailer = require("nodemailer");
const sender = defineSecret("OTP_GMAIL_ADDRESS"),
  password = defineSecret("OTP_GMAIL_APP_PASSWORD"),
  key = defineSecret("OTP_HASH_SECRET");
const hash = (s) => createHash("sha256").update(s).digest("hex");
const digest = (email, code) =>
  createHmac("sha256", key.value())
    .update(JSON.stringify(["reset", email, code]))
    .digest("hex");
exports.passwordResetOtp = onRequest(
  {
    region: "us-central1",
    maxInstances: 1,
    timeoutSeconds: 30,
    secrets: [sender, password, key],
  },
  async (req, res) => {
    const fail = (s, message) => res.status(s).json({ message });
    res.set("Cache-Control", "no-store");
    if (req.method !== "POST") return fail(405, "Method not allowed");
    const b = req.body || {},
      email = typeof b.email === "string" ? b.email.trim().toLowerCase() : "";
    if (email.length > 254 || !/^\S+@\S+\.\S+$/.test(email))
      return fail(400, "Enter a valid email.");
    const db = getFirestore(),
      auth = getAuth(),
      now = Date.now(),
      ref = db.collection("localby_email_otp").doc("reset_" + hash(email)),
      daily = db
        .collection("localby_email_otp")
        .doc("daily_" + new Date(now).toISOString().slice(0, 10));
    try {
      if (b.action === "send") {
        const code = String(randomInt(0, 1000000)).padStart(6, "0");
        let user;
        try {
          user = await auth.getUserByEmail(email);
        } catch (e) {
          if (e.code !== "auth/user-not-found") throw e;
        }
        const eligible =
          user &&
          !user.disabled &&
          user.emailVerified &&
          user.providerData.some((p) => p.providerId === "password");
        const allowed = await db.runTransaction(async (t) => {
          const [s, d] = await Promise.all([t.get(ref), t.get(daily)]);
          const v = s.data() || {},
            count = d.data()?.count || 0,
            requests = d.data()?.resetRequests || 0;
          // Bound writes for all requests while reserving the mail quota for eligible users.
          if (now - (v.sentAt || 0) < 60000 || count >= 50 || requests >= 100)
            return false;
          t.set(daily, {
            count: count + (eligible ? 1 : 0),
            resetRequests: requests + 1,
          });
          t.set(ref, {
            uid: eligible ? user.uid : null,
            sentAt: now,
            expires: now + 300000,
            attempts: 0,
            digest: digest(email, code),
          });
          return true;
        });
        if (!allowed)
          return fail(429, "Please wait before requesting another code.");
        if (eligible) {
          const address = (sender.value() || "").trim();
          const pass = (password.value() || "").replace(/\s/g, "");
          try {
            const receipt = await nodemailer
              .createTransport({
                service: "gmail",
                auth: { user: address, pass },
                connectionTimeout: 10000,
                socketTimeout: 15000,
              })
              .sendMail({
                from: `Localby <${address}>`,
                to: email,
                subject: "Localby password reset code",
                html: `<!doctype html><html><body style="margin:0;background:#f1f3f5;font-family:Arial,sans-serif;color:#082D49"><table role="presentation" width="100%" cellspacing="0" cellpadding="0"><tr><td align="center" style="padding:24px 12px"><table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:520px;background:#fff;border:1px solid #e2e8f0;border-radius:12px;overflow:hidden"><tr><td align="center" bgcolor="#082D49" style="padding:28px 16px;border-bottom:3px solid #FFC329;color:white"><div style="font-size:32px;font-weight:bold">Local<span style="color:#FFC329">by</span></div><div style="font-size:13px;margin-top:8px">Where people help people.</div></td></tr><tr><td align="center" style="padding:30px 20px"><h1 style="font-size:24px;margin:0 0 16px">Reset your password</h1><p style="font-size:15px;line-height:1.6;color:#475569">Use the verification code below to reset your Localby account password.</p><table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background:#FFF8E7;border:1px solid #EAC66A;border-radius:10px"><tr><td align="center" style="padding:22px 8px"><div style="font-size:12px;font-weight:bold;color:#82621F">YOUR VERIFICATION CODE (OTP)</div><div style="font-size:48px;line-height:1.4;font-weight:700;letter-spacing:5px;color:#082D49;white-space:nowrap">${code}</div></td></tr></table><p style="font-size:14px;color:#475569">This code expires in <strong>5 minutes.</strong></p><hr style="border:0;border-top:1px solid #e2e8f0;margin:24px 0"><p style="font-size:13px;line-height:1.6;color:#64748B">Never share this code with anyone. If you did not request it, you can safely ignore this email.</p><p style="font-weight:bold">Team Localby</p></td></tr><tr><td align="center" bgcolor="#082D49" style="padding:16px;color:#fff;font-size:12px">Localby &middot; Where people help people.</td></tr></table></td></tr></table></body></html>`,
                text: `Your password reset code is ${code}. It expires in 5 minutes. Never share it. Ignore this email if you did not request it.`,
              });
            if (!receipt.accepted?.length)
              throw Object.assign(new Error("Rejected"), {
                code: "ERECIPIENT",
              });
            console.info("Reset SMTP accepted");
          } catch (e) {
            console.error("Reset delivery failed", {
              code: e.code || "UNKNOWN",
              status: Number(e.responseCode) || 0,
            });
          }
        }
        return res.json({ sent: true });
      }
      if (b.action === "verify") {
        if (typeof b.code !== "string" || !/^\d{6}$/.test(b.code))
          return fail(400, "Enter the six-digit code.");
        const token = randomBytes(32).toString("hex");
        const ok = await db.runTransaction(async (t) => {
          const v = (await t.get(ref)).data();
          if (!v || !v.digest || v.expires <= now || v.attempts >= 5)
            return false;
          const valid = timingSafeEqual(
            Buffer.from(v.digest, "hex"),
            Buffer.from(digest(email, b.code), "hex"),
          );
          if (!valid || !v.uid) {
            t.update(ref, { attempts: v.attempts + 1 });
            return false;
          }
          t.update(ref, {
            digest: null,
            grant: hash(token),
            grantExpires: now + 300000,
          });
          return true;
        });
        return ok
          ? res.json({ token })
          : fail(400, "Incorrect or expired code.");
      }
      if (b.action === "reset") {
        if (
          typeof b.token !== "string" ||
          !/^[a-f0-9]{64}$/.test(b.token) ||
          typeof b.password !== "string" ||
          b.password.length < 8 ||
          b.password.length > 128
        )
          return fail(
            400,
            "Use a valid reset session and password of 8–128 characters.",
          );
        const uid = await db.runTransaction(async (t) => {
          const v = (await t.get(ref)).data();
          if (!v?.uid || v.grantExpires <= now || v.grant !== hash(b.token))
            return null;
          t.update(ref, { grant: null, grantExpires: 0 });
          return v.uid;
        });
        if (!uid)
          return fail(400, "Reset session expired. Request a new code.");
        const u = await auth.getUser(uid);
        if (u.disabled || !u.emailVerified || u.email?.toLowerCase() !== email)
          return fail(400, "Reset unavailable.");
        await auth.updateUser(uid, { password: b.password });
        await auth.revokeRefreshTokens(uid);
        return res.json({ reset: true });
      }
      return fail(400, "Invalid action.");
    } catch (e) {
      console.error("Reset operation failed", e.code);
      return fail(503, "Unable to complete request. Please try again.");
    }
  },
);
