#!/usr/bin/env node
// quick/render.mjs — prose-layer renderer for visual-explainer specs.
//
// Compatible replacement for upstream's dropped `--quick` renderer
// (nicobailon/visual-explainer: "Drop `--quick` from any saved prompts").
// Written from this repo's own contract: scripts/ve-render.bb,
// scripts/ve-check.bb, render-ve-specs!/process-ve-blocks in
// src/site/fabricate/dev/templates.clj, and tests/ve-seam.bb.
//
// Contract: node render.mjs <spec.json> <out.html> → exit 0 plus a
// non-empty self-contained HTML file (no external refs, CSP-safe).
// A spec carrying a `flow` section is REFUSED (exit 1): topology
// belongs to archify alone. Unknown section kinds are refused rather
// than degraded. Supported prose kinds: table, risks, steps, callouts.
import { readFileSync, writeFileSync } from "node:fs";

const esc = (s) =>
  String(s ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");

const fail = (msg) => {
  process.stderr.write(`render.mjs — ${msg}\n`);
  process.exit(1);
};

const [specPath, outPath] = process.argv.slice(2);
if (!specPath || !outPath) fail("usage: node render.mjs <spec.json> <out.html>");

let spec;
try {
  spec = JSON.parse(readFileSync(specPath, "utf8"));
} catch (e) {
  fail(`cannot parse ${specPath}: ${e.message}`);
}
if (!spec || typeof spec !== "object" || !Array.isArray(spec.sections)) {
  fail(`${specPath}: expected an object with title and sections[]`);
}

const META = new Set(["title", "subtitle", "tone"]);
const KINDS = new Set(["table", "risks", "steps", "callouts"]);

for (const s of spec.sections) {
  if (!s || typeof s !== "object" || Array.isArray(s)) fail("every section must be an object");
  if ("flow" in s)
    fail(`section "${s.title || "?"}": has a \`flow\` section — topology belongs to archify`);
  const kinds = Object.keys(s).filter((k) => !META.has(k));
  if (kinds.length === 0)
    fail(`section "${s.title || "?"}": no renderable content (table, risks, steps, callouts)`);
  for (const k of kinds) {
    if (!KINDS.has(k))
      fail(`section "${s.title || "?"}": unknown content "${k}" — refusing rather than degrading`);
  }
}

const table = (t) => {
  if (!t || !Array.isArray(t.columns) || !Array.isArray(t.rows)) fail("table needs columns[] and rows[][]");
  const th = t.columns.map((c) => `<th>${esc(c)}</th>`).join("");
  const tr = t.rows
    .map((r) => `<tr>${(Array.isArray(r) ? r : [r]).map((c) => `<td>${esc(c)}</td>`).join("")}</tr>`)
    .join("");
  return `${t.caption ? `<p class="caption">${esc(t.caption)}</p>` : ""}<div class="scroll"><table><thead><tr>${th}</tr></thead><tbody>${tr}</tbody></table></div>`;
};

const sevChip = (sev) =>
  sev ? ` <span class="chip sev-${esc(String(sev).toLowerCase())}">${esc(String(sev).toUpperCase())}</span>` : "";

const cards = (items, cls, chipFn) =>
  `<div class="cards">${items
    .map((it) => {
      if (!it || typeof it !== "object" || !it.title || !it.body)
        fail(`${cls}: every item needs title and body`);
      return `<article class="card ${cls}"><h3>${esc(it.title)}${chipFn ? chipFn(it) : ""}</h3><p>${esc(it.body)}</p></article>`;
    })
    .join("")}</div>`;

const sections = spec.sections
  .map((s) => {
    let body = "";
    if (s.table) body += table(s.table);
    if (s.risks) body += cards(s.risks, "risk", (it) => sevChip(it.severity));
    if (s.steps)
      body += cards(s.steps, "step", (it) =>
        it.status ? ` <span class="chip st-${esc(String(it.status).toLowerCase())}">${esc(String(it.status).toUpperCase())}</span>` : "",
      );
    if (s.callouts)
      body += `<div class="cards">${s.callouts
        .map((c) => {
          if (!c || typeof c !== "object" || !c.title || !c.body) fail("callouts: every item needs title and body");
          return `<aside class="card callout tone-${esc(String(c.tone || "info").toLowerCase())}"><h3>${esc(c.title)}</h3><p>${esc(c.body)}</p></aside>`;
        })
        .join("")}</div>`;
    return `<section><h2>${esc(s.title || "Untitled")}</h2>${
      s.subtitle ? `<p class="sub">${esc(s.subtitle)}</p>` : ""
    }${body}</section>`;
  })
  .join("\n");

const html = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, follow">
<meta name="generator" content="visual-explainer quick renderer">
<title>${esc(spec.title || "Visual explainer")}</title>
<style>
:root { --bg: #ffffff; --ink: #1c1f1e; --dim: #5f665f; --line: #d8d4c8; --panel: #f4f2ec; --ok: #2e7d54; --warn: #9a6b1a; --bad: #b23c3c; }
@media (prefers-color-scheme: dark) {
:root { --bg: #101312; --ink: #e8ece7; --dim: #9aa39c; --line: #2a302e; --panel: #171b1a; --ok: #4caf7d; --warn: #d9a441; --bad: #d05a5a; }
}
* { box-sizing: border-box; }
body { background: var(--bg); color: var(--ink); font-family: system-ui, -apple-system, "Segoe UI", sans-serif; margin: 0; padding: 24px 16px 48px; line-height: 1.5; }
main { max-width: 860px; margin: 0 auto; }
h1 { font-size: 24px; margin: 0; }
.sub { color: var(--dim); font-size: 14px; margin: 6px 0 0; }
.summary { font-size: 16px; margin: 12px 0 0; }
section { margin-top: 24px; }
h2 { font-size: 18px; margin: 0 0 4px; }
h3 { font-size: 15px; margin: 0 0 6px; }
p { margin: 6px 0; font-size: 14px; }
.caption { color: var(--dim); font-size: 13px; }
.scroll { overflow-x: auto; }
table { border-collapse: collapse; width: 100%; font-size: 14px; }
th, td { text-align: left; padding: 8px 10px; border-bottom: 1px solid var(--line); vertical-align: top; }
th { color: var(--dim); font-weight: 600; font-size: 13px; }
.cards { display: grid; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 12px; margin-top: 12px; }
.card { background: var(--panel); border: 1px solid var(--line); border-radius: 8px; padding: 12px 14px; }
.card p { color: var(--ink); }
.chip { display: inline-block; font-size: 11px; font-weight: 700; letter-spacing: 0.5px; border: 1px solid var(--line); border-radius: 20px; padding: 1px 8px; margin-left: 6px; vertical-align: 1px; }
.sev-high { color: var(--bad); border-color: var(--bad); }
.sev-medium { color: var(--warn); border-color: var(--warn); }
.sev-low { color: var(--ok); border-color: var(--ok); }
.st-done { color: var(--ok); border-color: var(--ok); }
.st-current { color: var(--warn); border-color: var(--warn); }
</style>
</head>
<body>
<main>
<header><h1>${esc(spec.title || "Visual explainer")}</h1>${
  spec.subtitle ? `<p class="sub">${esc(spec.subtitle)}</p>` : ""
}${spec.summary ? `<p class="summary">${esc(spec.summary)}</p>` : ""}</header>
${sections}
</main>
</body>
</html>
`;

writeFileSync(outPath, html);
if (html.length === 0) fail("refusing to write an empty page");
console.log(`rendered ${spec.sections.length} section(s) → ${outPath}`);
