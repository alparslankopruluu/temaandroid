# Live Photo wallpaper motion ("Motion Not Available")

*Read this when: changing `App/Services/ExportService.swift`, the wallpaper guide, or triaging a "motion not available" report. Researched 2026-12-01 for iOS 1.0.5.*

## The defect

A tester on 1.0.4 saved a scene, chose it as a Lock Screen wallpaper and iOS refused motion. The English system text is **"Motion Not Available"** with the body **"Motion from this Live Photo is not supported as a wallpaper."** (Turkish: "Live Photo'daki hareket duvar kağıdı olarak desteklenmiyor"). Sources: [2livewallpaper guide](https://www.2livewallpaper.app/en/guides/motion-not-available-live-photo-wallpaper), [MacRumors thread](https://forums.macrumors.com/threads/ios-17-live-photos-motion-not-available-lock-screen.2403161/). The same tester's camera Live Photo was also refused, so device-side causes (below) are possible too.

Apple DTS: wallpaper eligibility has **undocumented requirements**; reverse engineering is "fragile and not supported" ([forum 798044](https://developer.apple.com/forums/thread/798044), Aug 2025). That poster's files had only the content identifier, still-image-time and MakerApple 17, and failed, which is exactly the 1.0.4 layout.

## Claims, with evidence level

**Confirmed** = a public project reports a device test where this change alone (or this full recipe) made motion work. **Reported** = a working recipe includes it but it was not isolated. **Speculation** = no test.

| # | Claim | Level | Source |
|---|---|---|---|
| 1 | Content id + still-image-time + MakerApple 17 alone (1.0.4) is refused | Confirmed | Apple forum 798044; FaceLift's old output ("only UUID and still-image-time … not available") |
| 2 | Adding the camera's timed metadata (`live-photo-info` one sample per frame, `still-image-time` = -1 with `live-photo-still-image-transform`) makes synthetic Live Photos move | Confirmed (whole recipe) | [Glitter Live README + LivePhotoMetadata.swift](https://github.com/BuddhaNag12/glitter-live) (iPhone 17 Pro); [FaceLift docs](https://github.com/deluxebear/FaceLift/blob/main/docs/video-wallpaper.md) (iPhone 16 Pro, iOS 27.0); [Video2LivePhoto](https://github.com/TouSC/Video2LivePhoto) (copies those tracks from a camera file; users confirm in [LimitPoint issue 10](https://github.com/LimitPoint/LivePhoto/issues/10)); [livewall](https://github.com/dsablic/livewall) ("metadata tracks have to come from a real capture") |
| 3 | The still marker must not be at 0 s: a key frame up to ~0.33 s in is refused, 0.5 s works | Confirmed (one device) | Glitter Live commit "keep the cover frame at least 0.5 s in" (iPhone 17 Pro) |
| 4 | Write the still sample in the 1/600 timescale; in the video's timescale AVAssetWriter can drop the empty edit and the marker lands at 0 s | Reported | Glitter Live, Bayer comments. Our 1.0.4 file kept the edit (marker at 1.5 s), so this was not our bug |
| 5 | The key photo must show the movie frame at the marker (same picture, same aspect) | Confirmed | [live-photo-batch RULES.md](https://github.com/pudding0503/live-photo-batch/blob/main/RULES.md): only replacing a mismatched cover with the decoded frame fixed it |
| 6 | Long side at most 1920 px; 1080×2340 refused, 720×1560 worked; device log "High Quality Mode does not support resolution >= 4K", settling-effect analysis failed | Confirmed (one device) | FaceLift docs; Glitter Live caps at 1920. Video2LivePhoto users: only 1080×1920 worked, 2560×1440 refused |
| 7 | H.264 is refused; HEVC needed | Reported (conflicting) | Glitter Live code comment says so; Video2LivePhoto writes H.264 and works. Unresolved |
| 8 | 8-bit HEVC Main, not 10-bit (Photos treats Main 10 as HDR) | Reported | Glitter Live; live-photo-batch (8-bit yuv420p) |
| 9 | 60 fps required | Conflicting | live-photo-batch: 30 fps failed, 60 fps worked on its device; Glitter Live works at 30 fps. Camera is ~30 fps. MacRumors user suspected doubled frame rates break it |
| 10 | Duration: 0.92 s to 3 s work; under ~1 s risky; 5 s cap in Glitter Live | Reported | Video2LivePhoto (0.917 s), FaceLift (1 s), Glitter Live (1.5–3 s), livewall (2.94 s) |
| 11 | Photo stored sideways, a camera-format audio track, camera's own (2026) metadata needed on iOS 27 | Single report, contradicted | livewall (iOS 27.0.1); FaceLift and Glitter Live work upright, silent, with older metadata |
| 12 | Top-level `live-photo.auto` / `vitality-score` / `vitality-scoring-version` matter | Speculation | Camera writes them (livewall copies them). AVMetadataIdentifiers.h: auto is UInt8, score Float32 0…1, version UInt32; apps should show an auto Live Photo only with score ≥ 0.5. Glitter Live works without them |
| 13 | MakerApple keys beyond 17 | Speculation | No working project writes more than 17 |
| 14 | Content gating: low motion, occluded subject, shake, flash, non-standard aspect, edits (Loop/Bounce/Long Exposure), shared albums, re-imported copies | Reported (camera photos) | MacRumors thread; 2livewallpaper guide; intoLive help (via FaceLift docs) |
| 15 | iOS does not play the saved Live Photo: PosterBoard renders its own `portrait-layer_settling-video.MOV` and a `Contents.json` with `settlingEffectEnabled` when the wallpaper is created, so the check runs then | Confirmed (iOS 17.0 source) | [Blossom](https://github.com/inyourwalls/Blossom) `Wallpaper.m`, `WallpaperContents.swift`; the wallpaper still is the settling video's last frame |
| 16 | The Lock Screen plays the motion once on wake and settles on the key photo; it never loops | Confirmed | Apple support 120734; livewall; FaceLift |

### Device-side conditions (any Live Photo, camera ones included)

| Condition | Effect | Source / level |
|---|---|---|
| Play button off in the wallpaper editor | Motion never plays | Apple: "make sure the play button is on" (support 120734). Confirmed |
| Low Power Mode | Motion does not play | Several guides; Apple does not document it. Reported |
| Reduce Motion (Settings › Accessibility › Motion) | Motion may not play | Apple Community answers, guides. Reported |
| iOS 16 and earlier | No Live Photo wallpapers; iOS 17+ only | Apple support 120734. Confirmed |
| iPad | Reported not to play Lock Screen Live Photo motion | Prism docs citing a forum report. Speculation |
| Photo content: flash, almost no motion, whole-frame motion or shake, subject occluded, odd aspect (1:1) | "Motion Not Available" | MacRumors thread (camera photos). Reported |
| Edited or effect Live Photos (Loop, Bounce, Long Exposure, trims) | Refused | 2livewallpaper guide, MacRumors. Reported |
| Transfer: shared albums, re-imported .pvt copies, iCloud-only original not downloaded | Refused | MacRumors; 2livewallpaper. Reported |
| iOS 26 | No change to Live Photo wallpapers found; Spatial Scenes need iPhone 12+ and also stop in Low Power Mode | Community guides. Reported |
| Model | No model cut-off found for Live Photo wallpapers (reports on iPhone 15–17 Pro) | — |

**Draft troubleshooting text for the wallpaper steps (English, for the 22-locale script):**
"If iOS says Motion Not Available, turn off Low Power Mode and Reduce Motion (Settings › Accessibility › Motion), then pick the Live Photo again. In the wallpaper editor, make sure the Live Photo play button is on. Use the saved photo as it is: edited copies, Loop or Bounce effects and copies from shared albums lose motion. If it still will not move, save the scene again with the compatibility version."

## What the app wrote (1.0.4) and writes now (1.0.5)

Dumped from real exports of `midnight` (loop), `pixel-koi` (pixel) and a 3 s clip conversion (`neon-rain` loop as the user's video, Fit framing); all three share the writer, so the layout is identical.

| Property | 1.0.4 (`.original`) | 1.0.5 default (`.standard`) |
|---|---|---|
| Still | JPEG 1080×1920 sRGB, MakerApple {17} | HEIC 1080×1920 (JPEG fallback), MakerApple {17}, exactly movie frame 45 |
| Video | H.264 High, full-range, untagged colour, 1080×1920, 30 fps, 90 frames, 3.0 s | HEVC **Main 8-bit, video range, BT.709 tagged**, same size/fps/frames |
| Top-level keys | content.identifier, live-photo.auto (u8 1), vitality-score (f32 1.0), vitality-scoring-version (**s64** 4) | same, scoring version now **u32** per the SDK header |
| Timed metadata | 1 track: still-image-time (int8 **0**) at 1.5 s (edit list 900/600 empty + sample) | track 1: `live-photo-info` ×90, one per frame (camera payload, setup `cfgv`+`dims` 1920×1440); track 2: still-image-time (**-1**) + still transform (identity) at 1.5 s in 1/600; both `tref cdsc` → video |
| Audio | none | none |

Gaps closed: claims 2, 5 (now enforced by construction and test), 8, colour range. Open: 7, 9, 11, 12 (left to the compatibility versions and real devices).

## Recipes (`LivePhotoCompatibility` in ExportService.swift)

| Case | Changes vs `.standard` | Confidence |
|---|---|---|
| `.standard` (default) | Glitter Live / LivePaper camera layout (claims 2–6, 8), 3 s, 30 fps, key at 1.5 s, camera top-level keys | Medium-high: this layout is device-confirmed by two independent projects; our extra top-level keys and 1.5 s key frame are camera-like but untested in that exact combination |
| `.short` | Video2LivePhoto-style: H.264, 28 frames (0.93 s), key at 0.5 s, only the content identifier at top level; same timed metadata | Medium: timing and codec as in the most-reported working tool, but with code-built rather than copied metadata |
| `.original` | Exactly 1.0.4 | Low (known refused); control only |

Optional: `LivePhotoRecipe.donor` copies every timed metadata track from a camera movie (`LivePhotoDonor`, bundle resource `LivePhotoDonor.mov`, not shipped) and adopts its frame rate, length and key frame (`matching`). Needs from the owner: one Live Photo shot with the iPhone camera in portrait, Live on, no effect, not edited, about 3 s, that **is accepted with motion as a Lock Screen wallpaper on that phone**; exported unmodified (Photos › Export Unmodified Original, or Image Capture on a Mac), giving the `.HEIC` and `.MOV`. Only its metadata tracks are used; strip picture, audio and GPS before bundling.

## Bench: can the simulator tell?

No. `UITests/LivePhotoWallpaperBenchTests` (runs with `TEST_RUNNER_LIVEPHOTO_BENCH=<folder>`) drives Photos › Share › Use as Wallpaper on iOS 26.5. The PosterBoard editor opens, shows "Preparing", then renders a black wallpaper with no Live Photo play control and only "Extend Wallpaper" in More, for both the 1.0.4 output and the new one. With no known-good sample the simulator proves nothing; motion must be judged on an iPhone.

## What a person with an iPhone must check

On iOS 17+ with Low Power Mode and Reduce Motion off: save `midnight`, `neon-rain` and `pixel-koi` (and one own video) with `.standard`; Settings › Wallpaper › Add New › Photos › pick it; note whether the play button is offered or "Motion Not Available" appears; set it, lock, wake, see it play once. Repeat with `.short` for any that fail. Record model, iOS version and which case worked.
