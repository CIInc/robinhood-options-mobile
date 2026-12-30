import assert from "node:assert/strict";
import { describe, it } from "node:test";
import {
  anonymizeSender,
  extractMessageText,
  formatIosTimestamp,
  formatMessageForExport,
  isAllowedMessage,
  parseGroupAllowlist,
} from "./helpers.mjs";

const ENG_GROUP = "120363012345678901@g.us";
const OTHER_GROUP = "120363099999999999@g.us";

describe("parseGroupAllowlist", () => {
  it("keeps only valid @g.us group JIDs", () => {
    const list = parseGroupAllowlist(` ${ENG_GROUP}, 15551234567@s.whatsapp.net, ${OTHER_GROUP}, status@broadcast `);
    assert.equal(list.size, 2);
    assert.ok(list.has(ENG_GROUP));
    assert.ok(list.has(OTHER_GROUP));
  });

  it("returns empty set for blank input", () => {
    assert.equal(parseGroupAllowlist("").size, 0);
    assert.equal(parseGroupAllowlist(undefined).size, 0);
  });
});

describe("isAllowedMessage", () => {
  const allowlist = new Set([ENG_GROUP]);

  it("allows only messages from allowlisted group JIDs", () => {
    assert.equal(isAllowedMessage({ key: { remoteJid: ENG_GROUP } }, allowlist), true);
    assert.equal(isAllowedMessage({ key: { remoteJid: OTHER_GROUP } }, allowlist), false);
    assert.equal(isAllowedMessage({ key: { remoteJid: "15551234567@s.whatsapp.net" } }, allowlist), false);
    assert.equal(isAllowedMessage({ key: { remoteJid: "status@broadcast" } }, allowlist), false);
    assert.equal(isAllowedMessage({}, allowlist), false);
  });
});

describe("extractMessageText", () => {
  it("extracts conversation, extendedTextMessage, and media captions", () => {
    assert.equal(extractMessageText({ message: { conversation: "hello\nworld" } }), "hello world");
    assert.equal(extractMessageText({ message: { extendedTextMessage: { text: "  fix backoff  " } } }), "fix backoff");
    assert.equal(extractMessageText({ message: { imageMessage: { caption: "stack trace" } } }), "stack trace");
    assert.equal(extractMessageText({ message: { videoMessage: { caption: "demo clip" } } }), "demo clip");
    assert.equal(extractMessageText({ message: { documentMessage: { caption: "spec pdf" } } }), "spec pdf");
  });

  it("returns empty string for non-text protocol or reaction messages", () => {
    assert.equal(extractMessageText({ message: { reactionMessage: { text: "👍" } } }), "");
    assert.equal(extractMessageText({ message: { protocolMessage: {} } }), "");
    assert.equal(extractMessageText({}), "");
  });
});

describe("anonymizeSender", () => {
  it("produces deterministic opaque aliases without phone numbers", () => {
    const a1 = anonymizeSender("15551234567@s.whatsapp.net", "salt-1");
    const a2 = anonymizeSender("15551234567@s.whatsapp.net", "salt-1");
    const b = anonymizeSender("15559876543@s.whatsapp.net", "salt-1");
    assert.equal(a1, a2);
    assert.notEqual(a1, b);
    assert.match(a1, /^Member-[0-9a-f]{6}$/);
    assert.ok(!a1.includes("555"));
  });

  it("changes alias when salt changes", () => {
    const s1 = anonymizeSender("15551234567@s.whatsapp.net", "salt-1");
    const s2 = anonymizeSender("15551234567@s.whatsapp.net", "salt-2");
    assert.notEqual(s1, s2);
  });
});

describe("formatMessageForExport", () => {
  const allowlist = new Set([ENG_GROUP]);
  const iosLineRe = /^\[\d{1,2}\/\d{1,2}\/\d{2,4},\s*\d{1,2}:\d{2}(?::\d{2})?(?:\s*[APMapm]{2})?\]\s+([^:]+?):\s*(.*)$/;

  it("formats allowlisted text message to match collect_whatsapp_digest.py IOS_LINE_RE", () => {
    const ts = Math.floor(Date.UTC(2026, 11, 29, 15, 4, 5) / 1000);
    const line = formatMessageForExport(
      {
        key: { remoteJid: ENG_GROUP, participant: "15551234567@s.whatsapp.net" },
        message: { conversation: "Use exponential backoff in SchwabStreamerService" },
        messageTimestamp: ts,
      },
      allowlist,
      "test-salt"
    );
    assert.ok(line);
    assert.match(line, iosLineRe);
    assert.ok(line.startsWith("[12/29/26, 03:04:05 PM] Member-"));
    assert.ok(!line.includes("15551234567"));
    assert.ok(line.endsWith(": Use exponential backoff in SchwabStreamerService"));
  });

  it("drops messages from disallowed groups or without text", () => {
    assert.equal(
      formatMessageForExport(
        { key: { remoteJid: OTHER_GROUP }, message: { conversation: "secret" } },
        allowlist,
        "test-salt"
      ),
      null
    );
    assert.equal(
      formatMessageForExport(
        { key: { remoteJid: ENG_GROUP }, message: { reactionMessage: { text: "👍" } } },
        allowlist,
        "test-salt"
      ),
      null
    );
  });

  it("formats midnight UTC as 12 AM and noon UTC as 12 PM", () => {
    assert.equal(formatIosTimestamp(new Date(Date.UTC(2026, 0, 5, 0, 1, 2))), "[01/05/26, 12:01:02 AM]");
    assert.equal(formatIosTimestamp(new Date(Date.UTC(2026, 0, 5, 12, 0, 0))), "[01/05/26, 12:00:00 PM]");
  });
});
