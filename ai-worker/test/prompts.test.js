import assert from "node:assert/strict";
import { test } from "node:test";
import { MOODS, STYLES, SUBJECTS, assemblePrompt, parseSelection } from "../src/prompts.js";

test("catalogue sizes meet the product floor", () => {
  assert.ok(Object.keys(SUBJECTS).length >= 10);
  assert.ok(Object.keys(STYLES).length >= 6);
  assert.ok(Object.keys(MOODS).length >= 6);
  for (const id of [...Object.keys(SUBJECTS), ...Object.keys(STYLES), ...Object.keys(MOODS)]) {
    assert.match(id, /^[a-z]+$/);
  }
});

test("accepts known ids and defaults depth to false", () => {
  assert.deepEqual(parseSelection({ subject: "fox", style: "watercolor", mood: "calm" }), {
    subject: "fox", style: "watercolor", mood: "calm", depth: false,
  });
  assert.equal(parseSelection({ subject: "fox", style: "watercolor", mood: "calm", depth: true }).depth, true);
});

test("rejects unknown ids, free text and extra fields", () => {
  assert.equal(parseSelection({ subject: "a dragon", style: "photo", mood: "calm" }), null);
  assert.equal(parseSelection({ subject: "fox", style: "photo", mood: "calm", prompt: "anything" }), null);
  assert.equal(parseSelection({ subject: "toString", style: "photo", mood: "calm" }), null);
  assert.equal(parseSelection({ subject: "__proto__", style: "photo", mood: "calm" }), null);
  assert.equal(parseSelection({ subject: "fox", style: "photo", mood: "calm", depth: "yes" }), null);
  assert.equal(parseSelection({ subject: "fox", style: "photo" }), null);
  assert.equal(parseSelection(["fox", "photo", "calm"]), null);
  assert.equal(parseSelection(null), null);
  assert.equal(parseSelection("fox"), null);
});

test("assembles the prompt from table text with the safety clause", () => {
  const prompt = assemblePrompt({ subject: "nebula", style: "painting", mood: "dramatic", depth: false });
  assert.ok(prompt.startsWith(SUBJECTS.nebula));
  assert.ok(prompt.includes(STYLES.painting));
  assert.ok(prompt.includes(MOODS.dramatic));
  assert.ok(prompt.includes("no text"));
  assert.ok(prompt.includes("no people"));
  assert.ok(prompt.includes("the upper third calm and uncluttered"));
});

// Live runs on 2026-12-01 drew a fake clock, status icons and a home-indicator bar whenever the prompt
// named the device ("phone wallpaper", "lock screen clock", "OLED screen"). Describe the picture, never the phone.
test("no prompt names the device it will be shown on", () => {
  const deviceWords = /\b(phone|wallpaper|lock ?screen|screen|clock|status bar|home indicator)\b/i;
  for (const subject of Object.keys(SUBJECTS)) for (const style of Object.keys(STYLES)) for (const mood of Object.keys(MOODS)) {
    for (const depth of [false, true]) assert.doesNotMatch(assemblePrompt({ subject, style, mood, depth }), deviceWords);
  }
});

test("depth composition changes only the layout clause", () => {
  const flat = assemblePrompt({ subject: "fox", style: "photo", mood: "golden", depth: false });
  const depth = assemblePrompt({ subject: "fox", style: "photo", mood: "golden", depth: true });
  assert.notEqual(flat, depth);
  assert.ok(depth.includes("foreground-background separation"));
  assert.ok(!flat.includes("foreground-background separation"));
});

test("every combination assembles and stays well under model prompt limits", () => {
  for (const subject of Object.keys(SUBJECTS)) for (const style of Object.keys(STYLES)) for (const mood of Object.keys(MOODS)) {
    for (const depth of [false, true]) assert.ok(assemblePrompt({ subject, style, mood, depth }).length < 900);
  }
});

test("assembly refuses ids outside the tables", () => {
  assert.throws(() => assemblePrompt({ subject: "x", style: "photo", mood: "calm", depth: false }));
});
