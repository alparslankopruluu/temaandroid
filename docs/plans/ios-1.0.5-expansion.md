# iOS 1.0.5 expansion: shared contract

*Lead decisions for every worker on the expanded 1.0.5. Read before writing code.*

## Owner decision (2026-12-01)

"onay verdim hepsini bu sürümle gönder yap": ship in iOS 1.0.5 a static 4K wallpaper library with daily
drops, Depth and Dynamic Island collections, one-tap icon themes and AI generation (server and running cost
approved). This brings user AI generation and a Cloudflare Workers backend into scope; the lead records
that in the Scope Fence.

## Module rules

- Base commit `0edce1a`. Write new code only in your module's folders. Do not edit existing source files:
  another worker has uncommitted changes in most screens. Entry points (Discover, Package, Settings) are
  wired later by an integration worker, so each module exposes one root SwiftUI view that works when
  presented in a sheet or pushed on a navigation stack.
- Services sit behind protocols with fakes for tests. Pure rules (gating, scheduling, parsing, geometry)
  live in pure functions with unit tests in `Tests/<Module>Tests.swift`. No UI tests in feature branches.
- Analytics: your own `enum <Module>Event: String` plus an `AppTelemetry.log` overload in an extension inside
  your folder. Do not edit `App/Services/AppTelemetry.swift`.
- Strings: every user-visible string through `scripts/add-<module>-strings.py` (22 locales, pattern of
  `scripts/add-m7-strings.py`), then `python3 scripts/build-localizations.py`. Build a `String` before
  `LocalizedStringKey` (interpolating inside it looks up `a.%lld`).
- Pro gating reads `PurchasesService.isPro` only. To sell Pro, present `ProPaywallView(source: .discover)`.
- Look: `Design` tokens and `PrimaryButton` from `App/Core/DesignTokens.swift`, the dark style of Discover,
  Dynamic Type, VoiceOver labels, Reduce Motion. Stack bans in `docs/stack.md` apply.
- No new third-party dependencies.

## Wallpaper manifest v1

Served by a Cloudflare Workers static-assets site (`content-worker/`), not Firebase Hosting:
`https://screenmotion-content.kprl884.workers.dev/wallpapers/v1/manifest.json`, read from the
`WALLPAPER_MANIFEST_URL` build setting (Info.plist `WallpaperManifestURL`), the same for Debug and Release.
Relative paths resolve against the manifest URL.

```json
{
  "version": 1,
  "generatedAt": "2026-12-01T00:00:00Z",
  "features": { "aiStudio": true, "iconThemes": true, "island": true },
  "livePhotoRecipe": "default",
  "categories": [ { "id": "space", "titleKey": "wall.category.space" } ],
  "items": [ {
    "id": "w0001",
    "category": "space",
    "tags": ["dark", "amoled"],
    "collections": ["depth"],
    "color": "#101828",
    "thumb": "t/w0001.jpg",
    "full": "f/w0001.heic",
    "pro": true,
    "date": "2026-12-01"
  } ]
}
```

- `thumb` is a 540×1170 JPEG, `full` a 1788×3876 HEIC (9:19.5). Screens assume no fixed pixel size: the
  grid and detail fill a 9:19.5 frame and decode to the size on screen, Island Art scales any base image
  to the device's own pixel size. `color` is the dominant colour (placeholder and
  colour filter). `collections` is optional; the only known value is `depth` (subject composed so the Lock
  Screen clock can sit behind it).
- `date` is the first local day the item is visible. Items dated in the future stay hidden: that is how
  daily drops work without a daily job. The item dated today is "Today's wallpaper" and is free for
  everyone on that day, whatever its `pro` flag.
- Category ids for 1.0.5: `space`, `nature`, `ocean`, `city`, `cars`, `animals`, `abstract`, `minimal`,
  `neon`, `anime`. Unknown categories fall under "All". Unknown keys are ignored and a malformed item is
  skipped, never the whole manifest.
- `features` switches a whole feature off remotely; a missing key means on. `livePhotoRecipe` names the
  Live Photo export recipe the app should use; a missing or unknown value means the built-in default.
- The app keeps the last good manifest on disk and shows it offline; with none it shows an empty state
  with retry. Thumbnails and opened full images are cached on disk with a size cap.

## Feature decisions

- **Library**: browse by category and colour, a Today card, a Depth collection, favourites, a full-screen
  preview under a Lock Screen clock, Save to Photos in one tap. Roughly a quarter of items are free.
- **Island**: on device, draw an accessory around the Dynamic Island onto a chosen wallpaper at the
  device's exact pixel size (island frame from a per-device table), then save the still. At least eight
  original code-drawn accessories. Devices without an island do not see the feature.
- **Icon themes**: install one of the four existing icon packs in one flow through a configuration profile
  of web clips (label, icon, `TargetApplicationBundleIdentifier` so the icon opens the app directly),
  served by a loopback listener built on Network.framework and opened in Safari. A plain explanation
  before leaving the app, removal instructions, and the existing Shortcuts guide kept as the fallback.
- **AI Studio** (superseded 2026-12-01: Pro only, no free images): guided generation only: the user picks
  subject, style and mood from curated lists and the app composes the prompt. No free text, so the 4+
  rating and the no-objectionable-content promise hold. Backend: a Cloudflare Worker in `ai-worker/` at
  `https://screenmotion-ai.kprl884.workers.dev` (`AI_STUDIO_BASE_URL`, Debug and Release). It verifies the
  Firebase ID token, allows Pro users only (20 per calendar month, Pro verified through RevenueCat), keeps
  a global daily cap and serializes charges in a Durable Object. Users without Pro can browse the picks;
  Generate offers Pro.
- **Live Photo**: export recipes are an enum in `ExportService`; the integration worker adds a "Did your
  wallpaper move?" check-in after the user returns from Photos, a compatibility re-save with the next
  recipe, a short troubleshooting note, and analytics per recipe.
