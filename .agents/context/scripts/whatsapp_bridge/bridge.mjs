#!/usr/bin/env node
/**
 * Local WhatsApp linked-device bridge for RealizeAlpha (Option 3).
 *
 * ADR-002 compliance:
 * - Runs completely OUTSIDE the autonomous software factory runtime.
 * - Stores linked-device auth state OUTSIDE the git repository by default:
 *   ~/.config/realizealpha/whatsapp-bridge/auth
 * - Enforces an explicit `@g.us` group JID allowlist (ignores DMs & other chats).
 * - Anonymizes senders in memory before writing a temporary export buffer.
 * - Deletes the temporary buffer immediately after running
 *   collect_whatsapp_digest.py (never persisting raw transcripts in git).
 *
 * Note: Unofficial WhatsApp Web linked-device clients carry a non-zero Meta
 * account-restriction risk and may periodically require QR re-linking.
 *
 * Usage:
 *   node bridge.mjs pair
 *   node bridge.mjs list-groups
 *   node bridge.mjs listen --group-jid "120363...@g.us" \
 *     --summarizer-cmd "gemini-api generate -m gemini-helium --stdin" \
 *     --flush-interval-min 60
 */

import { spawn, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  addSeenId,
  formatMessageForExport,
  hasImageAttachment,
  hasSupportedDocumentAttachment,
  hashMessageId,
  isAllowedMessage,
  isTransientBaileysError,
  parseGroupChannelMap,
  requeueBatch,
} from "./helpers.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const COLLECTOR_PY = path.resolve(__dirname, "..", "collect_whatsapp_digest.py");
const OCR_BIN = path.join(__dirname, "ocr_image");
const OCR_SWIFT = path.join(__dirname, "ocr_image.swift");
const DEFAULT_AUTH_DIR = path.join(
  os.homedir(),
  ".config",
  "realizealpha",
  "whatsapp-bridge",
  "auth"
);

function parseArgs(argv) {
  const opts = {
    command: argv[0] && !argv[0].startsWith("--") ? argv[0] : "listen",
    authDir: process.env.WHATSAPP_AUTH_DIR || DEFAULT_AUTH_DIR,
    groupJids: process.env.WHATSAPP_GROUP_JID || "",
    summarizerCmd: process.env.WHATSAPP_SUMMARIZER_CMD || "",
    channel: process.env.WHATSAPP_CHANNEL_LABEL || "whatsapp-engineering",
    team: process.env.WHATSAPP_TEAM_LABEL || "Core Trading & Architecture",
    flushIntervalMin: Number(process.env.WHATSAPP_FLUSH_INTERVAL_MIN || "60"),
    minMessages: Number(process.env.WHATSAPP_MIN_MESSAGES || "1"),
    maxBatchSize: Number(process.env.WHATSAPP_MAX_BATCH_SIZE || "200"),
    maxBufferSize: Number(process.env.WHATSAPP_MAX_BUFFER_SIZE || "500"),
    maxRetries: Number(process.env.WHATSAPP_MAX_RETRIES || "2"),
    sinceDays: Number(process.env.WHATSAPP_SINCE_DAYS || "7"),
    enableImageOcr: process.env.WHATSAPP_ENABLE_IMAGE_OCR === "1",
    ocrCmd: process.env.WHATSAPP_OCR_CMD || "",
    maxImageBytes: Number(process.env.WHATSAPP_MAX_IMAGE_BYTES || String(10 * 1024 * 1024)),
    enableDocExtract: process.env.WHATSAPP_ENABLE_DOC_EXTRACT === "1",
    maxDocBytes: Number(process.env.WHATSAPP_MAX_DOC_BYTES || String(2 * 1024 * 1024)),
    promptOut: "",
    dryRun: false,
    merge: true,
  };

  const start = argv[0] && !argv[0].startsWith("--") ? 1 : 0;
  for (let i = start; i < argv.length; i++) {
    const arg = argv[i];
    const next = argv[i + 1];
    switch (arg) {
      case "--auth-dir":
        opts.authDir = next;
        i++;
        break;
      case "--group-jid":
        opts.groupJids = next;
        i++;
        break;
      case "--summarizer-cmd":
        opts.summarizerCmd = next;
        i++;
        break;
      case "--channel":
        opts.channel = next;
        i++;
        break;
      case "--team":
        opts.team = next;
        i++;
        break;
      case "--flush-interval-min":
        opts.flushIntervalMin = Number(next);
        i++;
        break;
      case "--min-messages":
        opts.minMessages = Number(next);
        i++;
        break;
      case "--max-batch-size":
        opts.maxBatchSize = Number(next);
        i++;
        break;
      case "--max-buffer-size":
        opts.maxBufferSize = Number(next);
        i++;
        break;
      case "--max-retries":
        opts.maxRetries = Number(next);
        i++;
        break;
      case "--dry-run":
        opts.dryRun = true;
        break;
      case "--enable-image-ocr":
        opts.enableImageOcr = true;
        break;
      case "--ocr-cmd":
        opts.ocrCmd = next;
        i++;
        break;
      case "--max-image-bytes":
        opts.maxImageBytes = Number(next);
        i++;
        break;
      case "--enable-doc-extract":
        opts.enableDocExtract = true;
        break;
      case "--max-doc-bytes":
        opts.maxDocBytes = Number(next);
        i++;
        break;
      case "--since-days":
        opts.sinceDays = Number(next);
        i++;
        break;
      case "--prompt-out":
        opts.promptOut = next;
        i++;
        break;
      case "--no-merge":
        opts.merge = false;
        break;
      case "--help":
      case "-h":
        printHelp();
        process.exit(0);
      default:
        throw new Error(`Unknown flag: ${arg}`);
    }
  }
  return opts;
}

function printHelp() {
  console.log(`Usage: node bridge.mjs <pair|list-groups|listen> [options]

Options:
  --auth-dir <path>            Session auth dir (default: ~/.config/realizealpha/whatsapp-bridge/auth)
  --group-jid <jids>           Comma-separated @g.us JIDs (supports jid=channel-label; required for listen)
  --summarizer-cmd <cmd>       CLI summarizer command passed to collect_whatsapp_digest.py
  --prompt-out <path>          Write compaction prompt here if --summarizer-cmd is not set
  --channel <label>            Channel label for developer_brief.json (default: whatsapp-engineering)
  --team <label>               Team label for developer_brief.json
  --flush-interval-min <num>   Minutes between digest flushes (default: 60)
  --min-messages <num>         Minimum buffered messages to trigger a flush (default: 1)
  --max-batch-size <num>       Max messages sent per flush batch (default: 200)
  --max-buffer-size <num>      Max messages retained in memory on retry (default: 500)
  --max-retries <num>          Consecutive flush retries before dropping a batch (default: 2)
  --since-days <num>           Lookback window passed to collector (default: 7)
  --enable-image-ocr           Download images temporarily, run local OCR, delete immediately
  --ocr-cmd <cmd>              Custom OCR command (defaults to compiled ocr_image / ocr_image.swift)
  --max-image-bytes <num>      Max image size downloaded for OCR (default: 10485760)
  --enable-doc-extract         Extract bounded text from .txt/.md/.log/.json/.csv/.pdf attachments
  --max-doc-bytes <num>        Max document size downloaded for extraction (default: 2097152)
  --dry-run                    Print anonymized buffered lines without running collector
  --no-merge                   Replace topics instead of merging into existing developer_brief.json
`);
}

function ensurePrivateDir(dirPath) {
  fs.mkdirSync(dirPath, { recursive: true, mode: 0o700 });
}

function getStatePath(authDir) {
  return path.join(path.dirname(authDir), "state.json");
}

function loadState(statePath) {
  const empty = {
    seen_ids: [],
    last_flush_at: null,
    last_flush_count: 0,
    total_flushed: 0,
    consecutive_failures: 0,
  };
  try {
    if (!fs.existsSync(statePath)) return empty;
    const raw = JSON.parse(fs.readFileSync(statePath, "utf8"));
    return {
      seen_ids: Array.isArray(raw.seen_ids) ? raw.seen_ids : [],
      last_flush_at: raw.last_flush_at || null,
      last_flush_count: Number(raw.last_flush_count || 0),
      total_flushed: Number(raw.total_flushed || 0),
      consecutive_failures: Number(raw.consecutive_failures || 0),
    };
  } catch {
    return empty;
  }
}

function saveState(statePath, state) {
  try {
    ensurePrivateDir(path.dirname(statePath));
    const tmp = `${statePath}.tmp`;
    fs.writeFileSync(tmp, `${JSON.stringify(state, null, 2)}\n`, { mode: 0o600 });
    fs.renameSync(tmp, statePath);
  } catch {
    // Non-fatal: bridge continues even if state persistence fails.
  }
}

function notifyMac(title, message) {
  if (process.platform !== "darwin") return;
  try {
    const safeTitle = String(title).replace(/"/g, '\\"');
    const safeMsg = String(message).replace(/"/g, '\\"');
    const child = spawn(
      "osascript",
      ["-e", `display notification "${safeMsg}" with title "${safeTitle}"`],
      { stdio: "ignore", detached: true }
    );
    child.unref();
  } catch {
    // Best-effort local alert.
  }
}

function preflightSummarizer(summarizerCmd) {
  if (!summarizerCmd) return;
  const bin = summarizerCmd.trim().split(/\s+/)[0];
  if (!bin) return;
  const check = spawnSync("which", [bin], { stdio: "ignore" });
  if (check.status !== 0) {
    console.warn(
      `[bridge] Warning: summarizer binary '${bin}' was not found on PATH (${process.env.PATH}). ` +
      "Flushes will fail until it is available."
    );
  }
}

function runCollector(lines, opts, channelOverride) {
  return new Promise((resolve, reject) => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "ra-wa-bridge-"));
    const tmpFile = path.join(tmpDir, "buffer.txt");
    fs.writeFileSync(tmpFile, `${lines.join("\n")}\n`, { mode: 0o600 });

    const args = [
      COLLECTOR_PY,
      "--input",
      tmpFile,
      "--channel",
      channelOverride || opts.channel,
      "--team",
      opts.team,
      "--since-days",
      String(opts.sinceDays),
    ];

    if (opts.summarizerCmd) {
      args.push("--mode", "command", "--summarizer-cmd", opts.summarizerCmd);
      if (opts.merge) args.push("--merge");
    } else {
      args.push("--mode", "prompt");
    }

    const child = spawn("python3", args, { stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => { stdout += chunk.toString(); });
    child.stderr.on("data", (chunk) => { stderr += chunk.toString(); });
    child.on("error", (err) => {
      cleanupTmp(tmpDir);
      reject(err);
    });
    child.on("close", (code) => {
      cleanupTmp(tmpDir);
      if (code !== 0) {
        reject(new Error(`collect_whatsapp_digest.py exited ${code}: ${stderr || stdout}`));
        return;
      }
      if (!opts.summarizerCmd) {
        if (opts.promptOut) {
          fs.writeFileSync(opts.promptOut, stdout, { mode: 0o600 });
          console.log(`[bridge] Wrote compaction prompt to ${opts.promptOut}`);
        } else {
          console.log(stdout.trim());
        }
      } else {
        console.log(`[bridge] ${stdout.trim()}`);
      }
      resolve();
    });
  });
}

function cleanupTmp(tmpDir) {
  try {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  } catch {
    // Best-effort cleanup of temporary raw buffer.
  }
}

function runLocalOcr(imagePath, ocrCmd) {
  return new Promise((resolve) => {
    let bin;
    let args;
    if (ocrCmd) {
      const parts = ocrCmd.trim().split(/\s+/);
      bin = parts[0];
      const rest = parts.slice(1);
      args = rest.some((p) => p.includes("{file}"))
        ? rest.map((p) => p.replaceAll("{file}", imagePath))
        : [...rest, imagePath];
    } else if (process.platform === "darwin" && fs.existsSync(OCR_BIN)) {
      bin = OCR_BIN;
      args = [imagePath];
    } else if (process.platform === "darwin" && fs.existsSync(OCR_SWIFT)) {
      bin = "swift";
      args = [OCR_SWIFT, imagePath];
    } else {
      bin = "tesseract";
      args = [imagePath, "stdout"];
    }

    const child = spawn(bin, args, { stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    const timer = setTimeout(() => {
      try { child.kill("SIGKILL"); } catch { /* ignore */ }
    }, 30000);
    child.stdout.on("data", (chunk) => { stdout += chunk.toString(); });
    child.on("error", () => {
      clearTimeout(timer);
      resolve("");
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      resolve(code === 0 ? stdout.trim() : "");
    });
  });
}

async function extractOcrForMessage(msg, downloadMediaMessage, sock, opts) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "ra-wa-ocr-"));
  try {
    const buffer = await downloadMediaMessage(
      msg,
      "buffer",
      {},
      { reuploadRequest: sock.updateMediaMessage }
    );
    if (!buffer || buffer.length === 0) return "";
    if (buffer.length > Math.max(1024, opts.maxImageBytes)) {
      console.warn(`[bridge] Skipping image OCR (${buffer.length} bytes > max ${opts.maxImageBytes}).`);
      return "";
    }
    const mimetype = msg?.message?.imageMessage?.mimetype || "image/jpeg";
    const ext = mimetype.includes("png") ? ".png" : mimetype.includes("webp") ? ".webp" : ".jpg";
    const imgPath = path.join(tmpDir, `image${ext}`);
    fs.writeFileSync(imgPath, buffer, { mode: 0o600 });
    return await runLocalOcr(imgPath, opts.ocrCmd);
  } catch (err) {
    console.warn(`[bridge] Image OCR skipped: ${err.message}`);
    return "";
  } finally {
    cleanupTmp(tmpDir);
  }
}

function runPdfToText(pdfPath) {
  return new Promise((resolve) => {
    const child = spawn("pdftotext", ["-nopgbrk", pdfPath, "-"], {
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stdout = "";
    const timer = setTimeout(() => {
      try { child.kill("SIGKILL"); } catch { /* ignore */ }
    }, 15000);
    child.stdout.on("data", (chunk) => { stdout += chunk.toString(); });
    child.on("error", () => {
      clearTimeout(timer);
      resolve("");
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      resolve(code === 0 ? stdout.trim() : "");
    });
  });
}

async function extractTextForDocument(msg, downloadMediaMessage, sock, opts) {
  const doc = msg?.message?.documentMessage;
  if (!doc) return "";
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "ra-wa-doc-"));
  try {
    const buffer = await downloadMediaMessage(
      msg,
      "buffer",
      {},
      { reuploadRequest: sock.updateMediaMessage }
    );
    if (!buffer || buffer.length === 0) return "";
    if (buffer.length > Math.max(1024, opts.maxDocBytes)) {
      console.warn(`[bridge] Skipping document extract (${buffer.length} bytes > max ${opts.maxDocBytes}).`);
      return "";
    }
    const fileName = String(doc.fileName || doc.title || "").toLowerCase();
    const mimetype = String(doc.mimetype || "").toLowerCase();
    if (fileName.endsWith(".pdf") || mimetype === "application/pdf") {
      const pdfPath = path.join(tmpDir, "doc.pdf");
      fs.writeFileSync(pdfPath, buffer, { mode: 0o600 });
      return await runPdfToText(pdfPath);
    }
    return buffer.toString("utf8");
  } catch (err) {
    console.warn(`[bridge] Document extract skipped: ${err.message}`);
    return "";
  } finally {
    cleanupTmp(tmpDir);
  }
}

async function createSocket(authDir, allowlist = new Set(), isListen = false) {
  const baileys = await import("@whiskeysockets/baileys");
  const { default: pino } = await import("pino");
  const { default: qrcode } = await import("qrcode-terminal");

  const makeWASocket = baileys.default || baileys.makeWASocket;
  const {
    useMultiFileAuthState,
    fetchLatestBaileysVersion,
    DisconnectReason,
    downloadMediaMessage,
  } = baileys;

  ensurePrivateDir(authDir);
  const { state, saveCreds } = await useMultiFileAuthState(authDir);
  const { version } = await fetchLatestBaileysVersion();
  const sock = makeWASocket({
    version,
    auth: state,
    logger: pino({ level: "silent" }),
    printQRInTerminal: false,
    syncFullHistory: false,
    markOnlineOnConnect: false,
    shouldIgnoreJid: isListen && allowlist.size > 0
      ? (jid) => !allowlist.has(jid)
      : undefined,
  });

  sock.ev.on("creds.update", saveCreds);

  return { sock, qrcode, DisconnectReason, downloadMediaMessage };
}

async function listGroups(sock) {
  const groups = await sock.groupFetchAllParticipating();
  const entries = Object.values(groups).sort((a, b) =>
    (a.subject || "").localeCompare(b.subject || "")
  );
  if (entries.length === 0) {
    console.log("No joined WhatsApp groups found.");
    return;
  }
  console.log("Joined WhatsApp groups (name -> JID):");
  for (const g of entries) {
    console.log(`  ${g.subject || "(unnamed)"}\t${g.id}`);
  }
}

async function run() {
  const opts = parseArgs(process.argv.slice(2));
  const groupChannelMap = parseGroupChannelMap(opts.groupJids);
  const allowlist = new Set(groupChannelMap.keys());

  if (opts.command === "listen" && allowlist.size === 0) {
    console.error(
      "Error: --group-jid (or WHATSAPP_GROUP_JID) with at least one @g.us group JID is required for 'listen'.\n" +
      "Run 'node bridge.mjs pair' or 'node bridge.mjs list-groups' first to find your engineering group JID."
    );
    process.exit(1);
  }

  if (opts.command === "listen" && opts.summarizerCmd && !opts.dryRun) {
    preflightSummarizer(opts.summarizerCmd);
  }

  // Per-process random salt so sender aliases don't correlate across runs.
  const sessionSalt = crypto.randomBytes(16).toString("hex");
  const statePath = getStatePath(opts.authDir);
  const state = loadState(statePath);
  const buffersByChannel = new Map();
  let batchRetries = 0;
  let flushing = false;

  function totalBuffered() {
    let total = 0;
    for (const arr of buffersByChannel.values()) total += arr.length;
    return total;
  }

  async function flushBuffer(reason) {
    if (flushing || totalBuffered() < opts.minMessages) return;
    flushing = true;
    const maxBatch = Math.max(1, opts.maxBatchSize);
    const maxBuf = Math.max(1, opts.maxBufferSize);
    let flushedAny = 0;
    try {
      for (const [channel, pending] of buffersByChannel.entries()) {
        if (pending.length === 0) continue;
        const batch = pending.splice(0, maxBatch);
        console.log(`[bridge] Flushing ${batch.length} message(s) for #${channel} (${reason})...`);
        try {
          if (opts.dryRun) {
            console.log("[bridge] --dry-run enabled; anonymized lines:");
            for (const line of batch) console.log(`  ${line}`);
          } else {
            await runCollector(batch, opts, channel);
          }
          flushedAny += batch.length;
        } catch (err) {
          batchRetries += 1;
          state.consecutive_failures += 1;
          saveState(statePath, state);
          if (batchRetries <= opts.maxRetries && reason !== "shutdown") {
            buffersByChannel.set(channel, requeueBatch(batch, pending, maxBuf));
            console.error(
              `[bridge] Flush failed for #${channel} (retry ${batchRetries}/${opts.maxRetries} queued): ${err.message}`
            );
          } else {
            batchRetries = 0;
            console.error(
              `[bridge] Flush failed for #${channel} (batch discarded after max retries): ${err.message}`
            );
          }
          if (state.consecutive_failures >= 2) {
            notifyMac(
              "RealizeAlpha WhatsApp Bridge",
              `Flush failed ${state.consecutive_failures} times in a row. Check bridge.err.log.`
            );
          }
          return;
        }
      }
      if (flushedAny > 0) {
        batchRetries = 0;
        state.last_flush_at = new Date().toISOString();
        state.last_flush_count = flushedAny;
        state.total_flushed += flushedAny;
        state.consecutive_failures = 0;
        saveState(statePath, state);
      }
    } finally {
      flushing = false;
    }
  }

  async function connect() {
    const { sock, qrcode, DisconnectReason, downloadMediaMessage } = await createSocket(
      opts.authDir,
      allowlist,
      opts.command === "listen"
    );

    sock.ev.on("connection.update", async (update) => {
      const { connection, lastDisconnect, qr } = update;
      if (qr) {
        console.log("\nScan this QR code in WhatsApp -> Linked Devices -> Link a Device:");
        qrcode.generate(qr, { small: true });
      }
      if (connection === "open") {
        console.log("[bridge] Connected to WhatsApp.");
        if (opts.command === "pair" || opts.command === "list-groups") {
          try {
            await listGroups(sock);
          } finally {
            sock.end(undefined);
            process.exit(0);
          }
        } else {
          console.log(`[bridge] Listening on allowlisted group(s): ${[...allowlist].join(", ")}`);
        }
      }
      if (connection === "close") {
        const statusCode = lastDisconnect?.error?.output?.statusCode;
        const loggedOut = statusCode === DisconnectReason.loggedOut;
        if (loggedOut) {
          console.error(
            `[bridge] Logged out by WhatsApp. Remove ${opts.authDir} and re-run 'node bridge.mjs pair'.`
          );
          notifyMac(
            "RealizeAlpha WhatsApp Bridge",
            "Logged out by WhatsApp. Run 'factory.sh context whatsapp pair' to re-link."
          );
          process.exit(1);
        }
        if (opts.command === "listen") {
          console.log("[bridge] Connection closed; reconnecting in 5s...");
          setTimeout(() => { connect().catch((e) => console.error(e)); }, 5000);
        }
      }
    });

    if (opts.command === "listen") {
      sock.ev.on("messages.upsert", async ({ messages, type }) => {
        if (type !== "notify" && type !== "append") return;
        let sawNew = false;
        const maxBuf = Math.max(1, opts.maxBufferSize);
        for (const msg of messages || []) {
          if (!isAllowedMessage(msg, allowlist)) continue;
          const idHash = hashMessageId(msg);
          if (idHash && state.seen_ids.includes(idHash)) continue;
          let ocrText = "";
          let docText = "";
          if (opts.enableImageOcr && hasImageAttachment(msg)) {
            ocrText = await extractOcrForMessage(msg, downloadMediaMessage, sock, opts);
          } else if (opts.enableDocExtract && hasSupportedDocumentAttachment(msg)) {
            docText = await extractTextForDocument(msg, downloadMediaMessage, sock, opts);
          }
          const line = formatMessageForExport(msg, allowlist, sessionSalt, ocrText, docText);
          if (!line) continue;
          const dedup = addSeenId(state.seen_ids, idHash);
          if (dedup.duplicate) continue;
          state.seen_ids = dedup.seenList;
          sawNew = true;
          const channel = groupChannelMap.get(msg.key.remoteJid) || opts.channel;
          const pending = buffersByChannel.get(channel) || [];
          pending.push(line);
          if (pending.length > maxBuf) {
            pending.splice(0, pending.length - maxBuf);
          }
          buffersByChannel.set(channel, pending);
        }
        if (sawNew) {
          saveState(statePath, state);
        }
      });
    }
  }

  if (opts.command === "listen") {
    process.on("unhandledRejection", (reason) => {
      if (isTransientBaileysError(reason)) {
        const msg = reason?.message || String(reason);
        console.warn(`[bridge] Ignored transient Baileys/Signal error: ${msg}`);
        return;
      }
      console.error(`[bridge] Fatal unhandled rejection: ${reason?.stack || reason}`);
      process.exit(1);
    });
  }

  await connect();

  if (opts.command === "listen") {
    const intervalMs = Math.max(1, opts.flushIntervalMin) * 60 * 1000;
    const timer = setInterval(() => {
      flushBuffer("scheduled interval").catch((e) => console.error(e));
    }, intervalMs);

    const shutdown = async () => {
      clearInterval(timer);
      await flushBuffer("shutdown");
      process.exit(0);
    };
    process.on("SIGUSR1", () => {
      flushBuffer("manual SIGUSR1").catch((e) => console.error(e));
    });
    process.on("SIGINT", shutdown);
    process.on("SIGTERM", shutdown);
  }
}

run().catch((err) => {
  console.error(`[bridge] Fatal: ${err.message}`);
  process.exit(1);
});
