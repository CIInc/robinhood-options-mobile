import assert from "node:assert/strict";
import { describe, it } from "node:test";
import {
  addSeenId,
  anonymizeSender,
  extractMessageText,
  formatDocumentAttachmentText,
  formatImageAttachmentText,
  formatIosTimestamp,
  formatMessageForExport,
  hasImageAttachment,
  hasSupportedDocumentAttachment,
  hashMessageId,
  isAllowedMessage,
  isLowSignalText,
  isTransientBaileysError,
  parseGroupAllowlist,
  parseGroupChannelMap,
  requeueBatch,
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

describe("parseGroupChannelMap", () => {
  it("parses optional per-group channel labels and ignores non-group JIDs", () => {
    const map = parseGroupChannelMap(
      `${ENG_GROUP}=trading-ops, 15551234567@s.whatsapp.net=dm, ${OTHER_GROUP}`
    );
    assert.equal(map.size, 2);
    assert.equal(map.get(ENG_GROUP), "trading-ops");
    assert.equal(map.get(OTHER_GROUP), null);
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

  it("drops low-signal filler messages unless they are quoted replies", () => {
    assert.equal(
      formatMessageForExport(
        { key: { remoteJid: ENG_GROUP }, message: { conversation: "ok" } },
        allowlist,
        "test-salt"
      ),
      null
    );
    const replyLine = formatMessageForExport(
      {
        key: { remoteJid: ENG_GROUP, participant: "15551234567@s.whatsapp.net" },
        message: {
          extendedTextMessage: {
            text: "yes",
            contextInfo: {
              quotedMessage: { conversation: "Should we add exponential backoff to SchwabStreamerService?" },
            },
          },
        },
        messageTimestamp: Math.floor(Date.UTC(2026, 11, 29, 15, 4, 5) / 1000),
      },
      allowlist,
      "test-salt"
    );
    assert.ok(replyLine);
    assert.ok(replyLine.includes('[re: "Should we add exponential backoff to SchwabStreamerService?"] yes'));
  });
});

describe("extractMessageText quoted replies", () => {
  it("truncates long quoted replies to 100 chars", () => {
    const longQuote = "a".repeat(130);
    const out = extractMessageText({
      message: {
        extendedTextMessage: {
          text: "agreed",
          contextInfo: { quotedMessage: { conversation: longQuote } },
        },
      },
    });
    assert.equal(out, `[re: "${"a".repeat(97)}..."] agreed`);
  });
});

describe("isLowSignalText", () => {
  it("identifies filler acknowledgements and emoji-only messages", () => {
    assert.equal(isLowSignalText(""), true);
    assert.equal(isLowSignalText("ok"), true);
    assert.equal(isLowSignalText("thanks!"), true);
    assert.equal(isLowSignalText("👍👍"), true);
    assert.equal(isLowSignalText("Fix reconnect backoff in SchwabStreamerService"), false);
    assert.equal(isLowSignalText('[re: "Ship hotfix?"] yes'), false);
  });
});

describe("hashMessageId and addSeenId", () => {
  it("hashes message IDs deterministically and detects duplicates with FIFO cap", () => {
    const h1 = hashMessageId({ key: { remoteJid: ENG_GROUP, id: "ABC123" } });
    const h2 = hashMessageId({ key: { remoteJid: ENG_GROUP, id: "ABC123" } });
    const h3 = hashMessageId({ key: { remoteJid: ENG_GROUP, id: "DEF456" } });
    assert.equal(h1, h2);
    assert.notEqual(h1, h3);
    assert.match(h1, /^[0-9a-f]{16}$/);

    const r1 = addSeenId([], h1, 2);
    assert.equal(r1.duplicate, false);
    const r2 = addSeenId(r1.seenList, h1, 2);
    assert.equal(r2.duplicate, true);
    const r3 = addSeenId(r2.seenList, h3, 2);
    const r4 = addSeenId(r3.seenList, "deadbeef01234567", 2);
    assert.deepEqual(r4.seenList, [h3, "deadbeef01234567"]);
  });
});

describe("requeueBatch", () => {
  it("prepends failed batch and drops oldest entries past maxBuffer", () => {
    assert.deepEqual(requeueBatch(["a", "b"], ["c"], 5), ["a", "b", "c"]);
    assert.deepEqual(requeueBatch(["a", "b"], ["c", "d"], 3), ["b", "c", "d"]);
  });
});

describe("image attachment OCR helpers", () => {
  const allowlist = new Set([ENG_GROUP]);

  it("detects image attachments and formats caption + OCR text", () => {
    assert.equal(hasImageAttachment({ message: { imageMessage: {} } }), true);
    assert.equal(hasImageAttachment({ message: { conversation: "hi" } }), false);

    assert.equal(
      formatImageAttachmentText("Crash screenshot", "Null check operator\nused on null"),
      'Crash screenshot [image: "Null check operator used on null"]'
    );
    assert.equal(
      formatImageAttachmentText("", "TypeError: undefined is not a function"),
      '[image: "TypeError: undefined is not a function"]'
    );
    const longOcr = "x".repeat(650);
    assert.equal(
      formatImageAttachmentText("", longOcr, 50),
      `[image: "${"x".repeat(47)}..."]`
    );
  });

  it("preserves caption-less screenshots when OCR text is provided", () => {
    const line = formatMessageForExport(
      {
        key: { remoteJid: ENG_GROUP, participant: "15551234567@s.whatsapp.net" },
        message: { imageMessage: { mimetype: "image/png" } },
        messageTimestamp: Math.floor(Date.UTC(2026, 11, 29, 15, 4, 5) / 1000),
      },
      allowlist,
      "test-salt",
      "RenderFlex overflowed by 42 pixels"
    );
    assert.ok(line);
    assert.ok(line.includes('[image: "RenderFlex overflowed by 42 pixels"]'));
  });
});

describe("isTransientBaileysError", () => {
  it("matches transient Signal decrypt and Baileys retry-receipt errors only", () => {
    assert.equal(
      isTransientBaileysError(new Error("MessageCounterError: Key used already or never filled")),
      true
    );
    const boomRetry = Object.assign(new Error("bad-request"), {
      isBoom: true,
      data: 400,
      stack: "Error: bad-request\n    at sendRetryRequest (messages-recv.js:100:27)",
    });
    assert.equal(isTransientBaileysError(boomRetry), true);
    assert.equal(isTransientBaileysError(new Error("disk full")), false);
    assert.equal(
      isTransientBaileysError(Object.assign(new Error("bad-request"), { isBoom: true, data: 400, stack: "Error: unrelated" })),
      false
    );
  });
});

describe("document attachment extraction helpers", () => {
  const allowlist = new Set([ENG_GROUP]);

  it("detects supported text and PDF documents and skips unsupported binaries", () => {
    assert.equal(
      hasSupportedDocumentAttachment({ message: { documentMessage: { fileName: "crash.log" } } }),
      true
    );
    assert.equal(
      hasSupportedDocumentAttachment({ message: { documentMessage: { fileName: "spec.pdf" } } }),
      true
    );
    assert.equal(
      hasSupportedDocumentAttachment({ message: { documentMessage: { mimetype: "text/plain" } } }),
      true
    );
    assert.equal(
      hasSupportedDocumentAttachment({ message: { documentMessage: { fileName: "archive.zip" } } }),
      false
    );
  });

  it("formats caption and extracted document text with filename tag", () => {
    assert.equal(
      formatDocumentAttachmentText("Error log", "Exception in thread\nmain", "app.log"),
      'Error log [doc app.log: "Exception in thread main"]'
    );
    const line = formatMessageForExport(
      {
        key: { remoteJid: ENG_GROUP, participant: "15551234567@s.whatsapp.net" },
        message: { documentMessage: { fileName: "notes.md", mimetype: "text/markdown" } },
        messageTimestamp: Math.floor(Date.UTC(2026, 11, 29, 15, 4, 5) / 1000),
      },
      allowlist,
      "test-salt",
      "",
      "Decision: switch to Firestore transactions"
    );
    assert.ok(line);
    assert.ok(line.includes('[doc notes.md: "Decision: switch to Firestore transactions"]'));
  });
});
