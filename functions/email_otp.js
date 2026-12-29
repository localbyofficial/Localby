const { resolveMx } = require("node:dns/promises");
const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");
const {
  randomUUID,
  randomInt,
  createHmac,
  createHash,
  timingSafeEqual,
} = require("node:crypto");
const nodemailer = require("nodemailer");
const sender = defineSecret("OTP_GMAIL_ADDRESS"),
  password = defineSecret("OTP_GMAIL_APP_PASSWORD"),
  key = defineSecret("OTP_HASH_SECRET");
const hash = (s) => createHash("sha256").update(s).digest("hex");
const digest = (uid, email, code) =>
  createHmac("sha256", key.value())
    .update(JSON.stringify([uid, email, code]))
    .digest("hex");
exports.emailOtp = onRequest(
  {
    region: "us-central1",
    maxInstances: 1,
    timeoutSeconds: 30,
    secrets: [sender, password, key],
  },
  async (req, res) => {
    const fail = (status, message) => res.status(status).json({ message });
    if (req.method !== "POST") return fail(405, "Method not allowed");
    let user;
    try {
      const token = await getAuth().verifyIdToken(
        (req.headers.authorization || "").replace(/^Bearer /, ""),
        true,
      );
      user = await getAuth().getUser(token.uid);
    } catch {
      return fail(401, "Please sign in again.");
    }
    if (!user.email || user.disabled) return fail(403, "Email unavailable.");
    if (user.emailVerified) return res.json({ verified: true });
    const db = getFirestore(),
      email = user.email.toLowerCase(),
      uid = user.uid,
      now = Date.now();
    const ref = db.collection("localby_email_otp").doc(hash(email));
    const daily = db
      .collection("localby_email_otp")
      .doc("daily_" + new Date(now).toISOString().slice(0, 10));
    try {
      if (req.body?.action === "send") {
        const domain = email.split("@").pop();
        const typos = new Set([
          "gail.com",
          "gail.coi",
          "gmial.com",
          "gmal.com",
          "gmai.com",
          "gmail.co",
          "gmail.coi",
          "gmail.con",
          "gmail.comm",
          "gmail.cm",
          "gmail.om",
          "gmail.cmo",
          "gmaill.com",
          "gnail.com",
          "yaho.com",
          "outlok.com",
          "hotmal.com",
        ]);
        if (
          !/^[^\s@]+@[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,63}$/.test(
            email,
          ) ||
          typos.has(domain) ||
          /\.(coi|con)$/.test(domain)
        )
          return fail(400, "Incorrect email ID. Please enter a valid email.");
        let dnsTimer;
        try {
          const mx = await Promise.race([
            resolveMx(domain),
            new Promise((_, reject) => {
              dnsTimer = setTimeout(
                () =>
                  reject(
                    Object.assign(new Error("DNS timeout"), {
                      code: "ETIMEOUT",
                    }),
                  ),
                3000,
              );
            }),
          ]);
          if (!mx.some((record) => record.exchange && record.exchange !== "."))
            return fail(400, "Incorrect email ID. Please enter a valid email.");
        } catch (e) {
          if (["ENOTFOUND", "ENODATA"].includes(e.code))
            return fail(400, "Incorrect email ID. Please enter a valid email.");
          return fail(
            503,
            "Email domain check unavailable. Please retry later.",
          );
        } finally {
          clearTimeout(dnsTimer);
        }

        const address = (sender.value() || "").trim();
        const pass = (password.value() || "").replace(/\s/g, "");
        if (!address || !pass || !address.includes("@")) {
          console.error("OTP delivery failed", {
            stage: "configuration",
            code: "MISSING_GMAIL_CONFIG",
          });
          return fail(
            503,
            "Email delivery is unavailable. Please retry later.",
          );
        }
        const requestId = randomUUID();
        const code = String(randomInt(0, 1000000)).padStart(6, "0");
        const result = await db.runTransaction(async (t) => {
          const [s, d] = await Promise.all([t.get(ref), t.get(daily)]);
          const old = s.data() || {},
            count = d.data()?.count || 0;
          if (old.sentAt && now - old.sentAt < 60000)
            return "Please wait 60 seconds before resending.";
          if (count >= 50)
            return "Daily verification limit reached. Try tomorrow.";
          t.set(daily, { count: count + 1 }, { merge: true });
          t.set(ref, {
            requestId,
            uid,
            email,
            sentAt: now,
            expires: now + 300000,
            attempts: 0,
            digest: digest(uid, email, code),
            approved: false,
          });
          return null;
        });
        if (result) {
          console.warn("OTP send limited", {
            reason: result.startsWith("Daily") ? "DAILY_LIMIT" : "COOLDOWN",
          });
          return fail(429, result);
        }
        try {
          const transport = nodemailer.createTransport({
            service: "gmail",
            auth: { user: address, pass },
            connectionTimeout: 8000,
            greetingTimeout: 6000,
            socketTimeout: 12000,
          });
          const info = await transport.sendMail({
            from: `Localby <${address}>`,
            to: user.email,
            subject: "Your Localby verification code",
            html: `<!doctype html><html><body style="margin:0;background:#f1f3f5;font-family:Arial,sans-serif;color:#082D49"><table role="presentation" width="100%" cellspacing="0" cellpadding="0"><tr><td align="center" style="padding:24px 12px"><table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:520px;background:#fff;border:1px solid #e2e8f0;border-radius:12px;overflow:hidden"><tr><td align="center" bgcolor="#082D49" style="padding:28px 16px;border-bottom:3px solid #FFC329;color:white"><div style="font-size:32px;font-weight:bold">Local<span style="color:#FFC329">by</span></div><div style="font-size:13px;margin-top:8px">Where people help people.</div></td></tr><tr><td align="center" style="padding:30px 20px"><h1 style="font-size:24px;margin:0 0 16px">Verify your email address</h1><p style="font-size:15px;line-height:1.6;color:#475569">Use the verification code below to verify your Localby email address.</p><table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background:#FFF8E7;border:1px solid #EAC66A;border-radius:10px"><tr><td align="center" style="padding:22px 8px"><div style="font-size:12px;font-weight:bold;color:#82621F">YOUR VERIFICATION CODE (OTP)</div><div style="font-size:48px;line-height:1.4;font-weight:700;letter-spacing:5px;color:#082D49;white-space:nowrap">${code}</div></td></tr></table><p style="font-size:14px;color:#475569">This code expires in <strong>5 minutes.</strong></p><hr style="border:0;border-top:1px solid #e2e8f0;margin:24px 0"><p style="font-size:13px;line-height:1.6;color:#64748B">Never share this code with anyone. If you did not request it, you can safely ignore this email.</p><p style="font-weight:bold">Team Localby</p></td></tr><tr><td align="center" bgcolor="#082D49" style="padding:16px;color:#fff;font-size:12px">Localby &middot; Where people help people.</td></tr></table></td></tr></table></body></html>`,
            text: `Your Localby verification code is ${code}. It expires in 5 minutes. Never share this code. If you did not request it, ignore this email.`,
          });
          if (!info.accepted?.length)
            throw Object.assign(new Error("Rejected"), { code: "ERECIPIENT" });
          console.info("OTP SMTP accepted", { requestId });
        } catch (e) {
          // No raw SMTP responses, addresses, credentials or codes in logs.
          const code = String(e?.code || "UNKNOWN");
          const smtpStatus = Number(e?.responseCode) || 0;
          const stage =
            code === "EAUTH" || smtpStatus === 535
              ? "gmail_auth"
              : ["ETIMEDOUT", "ECONNECTION", "ESOCKET", "EDNS"].includes(code)
                ? "smtp_connection"
                : "smtp_delivery";
          console.error("OTP delivery failed", {
            requestId,
            stage,
            code: /^[A-Z_]{2,30}$/.test(code) ? code : "UNKNOWN",
            smtpStatus,
          });
          // Keep the per-address cooldown. Never overwrite a more recent request.
          // Ambiguous disconnects after DATA may have sent mail; retain their quota.
          const rejected =
            stage === "gmail_auth" ||
            smtpStatus >= 400 ||
            ["ERECIPIENT", "EENVELOPE", "EDNS", "ECONNECTION"].includes(code);
          if (rejected) {
            try {
              await db.runTransaction(async (t) => {
                const [current, total] = await Promise.all([
                  t.get(ref),
                  t.get(daily),
                ]);
                const value = current.data();
                if (
                  value?.requestId !== requestId ||
                  value.failed ||
                  value.approved
                )
                  return;
                t.set(ref, { requestId, sentAt: now, failed: true });
                const count = total.data()?.count;
                if (count > 0) t.update(daily, { count: count - 1 });
              });
            } catch {
              console.error("OTP quota rollback failed", { requestId });
            }
          }
          if (
            code === "EENVELOPE" &&
            smtpStatus === 550 &&
            /5\.1\.1/.test(String(e?.response || ""))
          )
            return fail(400, "Incorrect email ID. Please enter a valid email.");
          return fail(503, "Email could not be sent. Try again in one minute.");
        }
        return res.json({ sent: true });
      }
      if (
        req.body?.action !== "verify" ||
        typeof req.body.code !== "string" ||
        !/^\d{6}$/.test(req.body.code)
      )
        return fail(400, "Enter a six-digit code.");
      const result = await db.runTransaction(async (t) => {
        const s = await t.get(ref),
          v = s.data();
        if (
          !v ||
          v.uid !== uid ||
          v.email !== email ||
          v.expires <= now ||
          v.attempts >= 5
        )
          return "Code expired or attempts exhausted. Request a new code.";
        const valid = timingSafeEqual(
          Buffer.from(v.digest, "hex"),
          Buffer.from(digest(uid, email, req.body.code), "hex"),
        );
        if (!valid) {
          t.update(ref, { attempts: v.attempts + 1 });
          return "Incorrect code.";
        }
        t.update(ref, { approved: true });
        return null;
      });
      if (result) return fail(400, result);
      const fresh = await getAuth().getUser(uid);
      if (fresh.email?.toLowerCase() !== email)
        return fail(409, "Email changed. Sign in again.");
      await getAuth().updateUser(uid, { emailVerified: true });
      return res.json({ verified: true });
    } catch (e) {
      console.error("OTP operation failed", e.code);
      return fail(500, "Verification unavailable. Please retry.");
    }
  },
);
