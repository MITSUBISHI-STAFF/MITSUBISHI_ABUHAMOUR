#!/usr/bin/env node
"use strict";

/*
 * Mechanic Scheduler — small self-contained server.
 *
 * Serves the app and stores the shared scheduler data in "Scheduler data.json"
 * on this computer. Every browser talks to /api/state, so a second computer can
 * open the site from anywhere and edit the same data.
 *
 * No dependencies: only built-in Node modules.
 */

const http = require("http");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const ROOT = __dirname;
const HTML_FILE = path.join(ROOT, "index.html");
const LEGACY_HTML_FILE = path.join(ROOT, "Mechanic Scheduler.html");
const DATA_FILE = path.join(ROOT, "Scheduler data.json");
const BACKUP_FILE = path.join(ROOT, "Scheduler data.backup.json");
const CONFIG_FILE = path.join(ROOT, "server.config.json");
const APP_NAME = "nbk-mechanic-scheduler";
const MAX_BODY = 8 * 1024 * 1024;
const COOKIE = "ms_auth";

function loadConfig() {
  let cfg = {};
  try { cfg = JSON.parse(fs.readFileSync(CONFIG_FILE, "utf8")); } catch (_) {}
  let changed = false;
  if (!cfg.accessKey) { cfg.accessKey = crypto.randomBytes(18).toString("hex"); changed = true; }
  if (!cfg.port) { cfg.port = 8787; changed = true; }
  if (changed) {
    try { fs.writeFileSync(CONFIG_FILE, JSON.stringify(cfg, null, 2) + "\n"); }
    catch (err) { console.error("Could not write server.config.json:", err.message); }
  }
  return cfg;
}

const config = loadConfig();
const ACCESS_KEY = String(config.accessKey);

function readEnvelope() {
  try {
    const raw = fs.readFileSync(DATA_FILE, "utf8");
    if (!raw.trim()) return null;
    let data = JSON.parse(raw);
    if (data && data.app === APP_NAME && data.state) {
      return {
        app: APP_NAME,
        version: Number(data.version) || 1,
        rev: Number(data.rev) || 0,
        savedAt: typeof data.savedAt === "string" ? data.savedAt : "",
        state: data.state
      };
    }
    if (data && typeof data === "object" && !Array.isArray(data)) {
      return { app: APP_NAME, version: 1, rev: 0, savedAt: "", state: data };
    }
  } catch (err) {
    if (err.code !== "ENOENT") console.error("Could not read data:", err.message);
  }
  return null;
}

function writeEnvelope(env) {
  const text = JSON.stringify(env, null, 2) + "\n";
  const tmp = DATA_FILE + ".tmp";
  try {
    if (fs.existsSync(DATA_FILE)) {
      try { fs.copyFileSync(DATA_FILE, BACKUP_FILE); } catch (_) {}
    }
    fs.writeFileSync(tmp, text);
    fs.renameSync(tmp, DATA_FILE);
  } catch (err) {
    try { fs.unlinkSync(tmp); } catch (_) {}
    throw err;
  }
}

function parseCookies(req) {
  const out = {};
  const header = req.headers.cookie || "";
  header.split(";").forEach(function (part) {
    const i = part.indexOf("=");
    if (i > -1) out[part.slice(0, i).trim()] = decodeURIComponent(part.slice(i + 1).trim());
  });
  return out;
}

function isAuthed(req, query) {
  if (query && query.get && query.get("key") === ACCESS_KEY) return true;
  return parseCookies(req)[COOKIE] === ACCESS_KEY;
}

function send(res, status, body, headers) {
  const h = Object.assign({ "Cache-Control": "no-store" }, headers || {});
  res.writeHead(status, h);
  res.end(body);
}

function sendJson(res, status, obj) {
  send(res, status, JSON.stringify(obj), { "Content-Type": "application/json; charset=utf-8" });
}

function loginPage(error) {
  return '<!doctype html><html lang="en"><head><meta charset="utf-8"/>' +
    '<meta name="viewport" content="width=device-width, initial-scale=1"/>' +
    '<title>Sign in - Mechanic Scheduler</title><style>' +
    'body{margin:0;min-height:100vh;display:grid;place-items:center;font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;background:#eef2f7;color:#0f172a}' +
    'form{background:#fff;border:1px solid #dbe3ee;border-radius:16px;padding:26px;width:min(360px,90vw);box-shadow:0 20px 50px -30px rgba(15,23,42,.5)}' +
    'h1{font-size:18px;margin:0 0 4px}p{font-size:13px;color:#64748b;margin:0 0 18px}' +
    'input{width:100%;box-sizing:border-box;padding:11px 12px;border:1px solid #cbd5e1;border-radius:10px;font-size:14px}' +
    'button{margin-top:12px;width:100%;padding:11px;border:0;border-radius:10px;background:#0f766e;color:#fff;font-size:14px;font-weight:700;cursor:pointer}' +
    '.err{color:#b91c1c;font-size:12.5px;margin-top:10px}' +
    '</style></head><body><form method="POST" action="/login">' +
    '<h1>Mechanic Scheduler</h1><p>Enter the access key for this workspace.</p>' +
    '<input name="key" type="password" placeholder="Access key" autofocus required/>' +
    '<button type="submit">Open scheduler</button>' +
    (error ? '<div class="err">' + error + '</div>' : '') +
    '</form></body></html>';
}

function readBody(req) {
  return new Promise(function (resolve, reject) {
    let size = 0;
    const chunks = [];
    req.on("data", function (chunk) {
      size += chunk.length;
      if (size > MAX_BODY) { reject(new Error("payload too large")); req.destroy(); return; }
      chunks.push(chunk);
    });
    req.on("end", function () { resolve(Buffer.concat(chunks).toString("utf8")); });
    req.on("error", reject);
  });
}

function setAuthCookie(res, extra) {
  res.writeHead(303, Object.assign({
    "Set-Cookie": COOKIE + "=" + encodeURIComponent(ACCESS_KEY) + "; HttpOnly; SameSite=Lax; Path=/; Max-Age=31536000",
    "Location": "/"
  }, extra || {}));
  res.end();
}

const server = http.createServer(async function (req, res) {
  let parsed;
  try { parsed = new URL(req.url, "http://localhost"); }
  catch (_) { return send(res, 400, "Bad request"); }
  const pathname = parsed.pathname;

  if (pathname === "/health") return sendJson(res, 200, { ok: true });

  if (pathname === "/login" && req.method === "POST") {
    const body = await readBody(req).catch(function () { return ""; });
    const params = new URLSearchParams(body);
    if (params.get("key") === ACCESS_KEY) return setAuthCookie(res);
    return send(res, 401, loginPage("That key is not correct."), { "Content-Type": "text/html; charset=utf-8" });
  }

  if (pathname === "/" || pathname === "/index.html") {
    if (parsed.searchParams.get("key") === ACCESS_KEY) return setAuthCookie(res);
    if (!isAuthed(req, parsed.searchParams)) {
      return send(res, 401, loginPage(""), { "Content-Type": "text/html; charset=utf-8" });
    }
    try {
      const file = fs.existsSync(HTML_FILE) ? HTML_FILE : LEGACY_HTML_FILE;
      const html = fs.readFileSync(file);
      return send(res, 200, html, { "Content-Type": "text/html; charset=utf-8" });
    } catch (err) {
      return send(res, 500, "Could not load the scheduler page.");
    }
  }

  if (pathname === "/api/state") {
    if (!isAuthed(req, parsed.searchParams)) return sendJson(res, 401, { error: "not signed in" });

    if (req.method === "GET") {
      const env = readEnvelope();
      if (!env) return sendJson(res, 200, { app: APP_NAME, rev: 0, savedAt: "", state: null });
      return sendJson(res, 200, env);
    }

    if (req.method === "PUT" || req.method === "POST") {
      let body;
      try { body = JSON.parse(await readBody(req)); }
      catch (_) { return sendJson(res, 400, { error: "invalid json" }); }
      if (!body || typeof body !== "object" || !body.state || typeof body.state !== "object") {
        return sendJson(res, 400, { error: "missing state" });
      }
      const current = readEnvelope();
      const currentRev = current ? current.rev : 0;
      const baseRev = Number(body.baseRev);
      const hasData = !!(current && current.state);
      if (hasData && isFinite(baseRev) && baseRev !== currentRev) {
        return sendJson(res, 409, current);
      }
      const next = {
        app: APP_NAME,
        version: Number(body.state.version) || 1,
        rev: Math.max(currentRev, isFinite(baseRev) ? baseRev : 0) + 1,
        savedAt: new Date().toISOString(),
        state: body.state
      };
      try { writeEnvelope(next); }
      catch (err) { return sendJson(res, 500, { error: "could not save: " + err.message }); }
      return sendJson(res, 200, { rev: next.rev, savedAt: next.savedAt });
    }

    return sendJson(res, 405, { error: "method not allowed" });
  }

  return send(res, 404, "Not found");
});

server.listen(config.port, "0.0.0.0", function () {
  console.log("");
  console.log("  Mechanic Scheduler server is running");
  console.log("  Local:   http://localhost:" + config.port + "/?key=" + ACCESS_KEY);
  console.log("");
});
