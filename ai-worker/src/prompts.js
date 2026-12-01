// Curated id-to-prompt tables. The app sends ids only; no user text ever reaches the model.
// Keep the ids in sync with App/Features/AIStudio/AIStudioCatalog.swift (a unit test compares them).

export const SUBJECTS = Object.freeze({
  mountains: "a range of snow-capped mountain peaks above a quiet alpine valley",
  ocean: "a single rolling ocean wave with translucent water and soft spray",
  forest: "a tall old forest with light filtering through the trees",
  nebula: "a vast colorful nebula with scattered stars in deep space",
  city: "a futuristic city skyline of slender towers with glowing windows",
  desert: "sweeping sand dunes with crisp ridges under an open sky",
  aurora: "northern lights rippling over a frozen lake and pine silhouettes",
  blossoms: "branches of cherry blossoms with petals drifting in the air",
  jellyfish: "glowing jellyfish drifting through dark open water",
  crystals: "a cave of large luminous crystals with gentle reflections",
  fox: "a red fox sitting calmly in soft grass",
  planet: "a ringed planet rising over the horizon of a small rocky moon",
  waterfall: "a tall waterfall pouring into a misty green gorge",
  koi: "two koi fish circling among lily pads in clear water",
});

export const STYLES = Object.freeze({
  photo: "ultra-detailed realistic photograph, natural lens depth, fine texture",
  painting: "rich oil painting with visible brush strokes and layered color",
  watercolor: "delicate watercolor illustration with soft bleeding edges on textured paper",
  anime: "hand-drawn cel-shaded animation background art with clean line work",
  lowpoly: "faceted low-poly 3D render with smooth gradients",
  papercut: "layered paper-cut diorama with soft shadows between the layers",
  minimal: "minimal flat vector illustration with few shapes and generous empty space",
  synthwave: "retro synthwave artwork with glowing gridlines and neon rim light",
});

export const MOODS = Object.freeze({
  calm: "calm and serene atmosphere, soft even light, gentle muted palette",
  dreamy: "dreamy atmosphere, pastel haze, soft bloom and floating light",
  dramatic: "dramatic atmosphere, strong contrast, deep shadows and bright highlights",
  vibrant: "vibrant energetic atmosphere, saturated bold colors, crisp light",
  mysterious: "mysterious atmosphere, low fog, cool dark tones with one point of light",
  golden: "warm golden-hour light, long soft shadows, amber and rose tones",
  midnight: "night scene, deep blues and blacks, subtle glow, suitable for an OLED screen",
});

const LAYOUT =
  "vertical phone wallpaper composition, full-bleed, the main subject centered in the lower two thirds, " +
  "a calm uncluttered upper third so a lock screen clock stays readable";
const DEPTH_LAYOUT =
  "vertical phone wallpaper composition, full-bleed, one clearly separated main subject whose top rises " +
  "into the upper third against a simple, softly blurred background, strong foreground-background separation";
const SAFETY =
  "no text, no letters, no numbers, no logos, no watermark, no signature, no people, no faces, " +
  "family friendly, original artwork";

export const REQUEST_KEYS = Object.freeze(["subject", "style", "mood", "depth"]);

/** Validates the parsed JSON body. Returns the normalized selection or null. */
export function parseSelection(body) {
  if (body === null || typeof body !== "object" || Array.isArray(body)) return null;
  const keys = Object.keys(body);
  if (keys.some((key) => !REQUEST_KEYS.includes(key))) return null;
  const { subject, style, mood } = body;
  const depth = body.depth ?? false;
  if (typeof depth !== "boolean") return null;
  if (!Object.hasOwn(SUBJECTS, subject) || !Object.hasOwn(STYLES, style) || !Object.hasOwn(MOODS, mood)) {
    return null;
  }
  return { subject, style, mood, depth };
}

/** Builds the model prompt from table values only. */
export function assemblePrompt({ subject, style, mood, depth }) {
  const parts = [SUBJECTS[subject], STYLES[style], MOODS[mood]];
  if (parts.some((part) => typeof part !== "string")) throw new Error("unknown selection");
  return [...parts, depth ? DEPTH_LAYOUT : LAYOUT, SAFETY].join(". ") + ".";
}
