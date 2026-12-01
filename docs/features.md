# Features — local implementation registry

| Feature | Screens / routes | Analytics events | String namespace | Since |
|---|---|---|---|---|
| Interactive welcome | Welcome | onboarding_viewed, onboarding_completed | welcome.* | iOS baseline; Firebase M5 |
| 16 realistic scenes | Discover | None | discover.*, theme.*, filter.realistic | iOS baseline |
| 12 pixel scenes | Discover / Editor | None | filter.pixel, editor.scoreMode, theme.pixel-* | iOS M4 |
| Scene editor | Editor | editor_viewed, design_saved | editor.*, style.* | iOS baseline; Firebase M5 |
| Dynamic catalog overlay | Discover | None | remote titles | iOS baseline |
| JPEG, video and Live Photo | Export | export_started, export_completed, export_failed | export.*, platform.* | iOS baseline; Firebase M5 |
| Favorites and designs | Library | None | library.* | iOS baseline |
| Per-design guided installation | Export / Install | None | install.* | iOS M4 |
| 96 icons | Package | None | package.* | iOS baseline |
| Widgets | Widget extension / Package | None | widget.* | iOS baseline |
| Pro | Paywall / Settings | pro_paywall_viewed, pro_purchase_completed, pro_purchase_failed, pro_restore_completed, pro_restore_failed | pro.*, purchase.*, legal.* | iOS baseline; Firebase M5 |
| Rewarded export | Export | None | ad.* | iOS baseline |
| 20 cinematic loops (16 painted + 4 code-rendered scenes) | Discover / Editor / Export / Nightstand | export_started(kind=loop), export_completed | theme.aurora, theme.neon-rain, theme.abyss, theme.event-horizon | iOS 1.0.4 (M6) |
| Video to Live Photo (2 free, then Pro) | VideoLive | video_picker_viewed, video_converted, export_started(kind=video) | video.* | iOS 1.0.4 (M6) |
| Nightstand mode | Nightstand | nightstand_opened | nightstand.*, discover.nightstand* | iOS 1.0.4 (M6) |
| iOS 26 Spatial Scene guide | SpatialGuide | tilt_guide_viewed | spatial.* | iOS 1.0.4 (M6) |
| Tappable widget (day → dusk → night + effect) | Widget extension | None | widget.tap | iOS 1.0.4 (M6) |
| Lock Screen cards, pill filters, free featured scene | Discover | None | discover.video*, filter.* | iOS 1.0.4 (M6) |
| Paywall v2: trial timeline, per-week price, welcome offer, locked-scene offer with free preview | Paywall | pro_paywall_viewed(source), pro_paywall_closed, pro_preview_chosen | pro.* | iOS 1.0.4 (M6) |
| Rating prompt after 1st and 3rd successful save (1.0.5: only after a Yes to "Did your wallpaper move?") | Export / VideoLive | review_requested | None | iOS 1.0.4 (M6) |
| Onboarding v2: 3 value pages, interest pick, personalized offer (Skip always visible); one-time trial offer for upgraders | Welcome / Root | onboarding_step, onboarding_interests, onboarding_completed, pro_paywall_viewed(source=welcome/upgrade) | onboarding.*, welcome.* | iOS 1.0.4 (M6) |
| Paywall v3: lifetime plan, yearly savings badge, pinned CTA with trial price line, plan-aware terms, Pro loop header | Paywall | pro_plan_selected, pro_purchase_completed/cancelled(source, plan) | pro.lifetime*, pro.save, pro.trial.then, pro.terms.lifetime | iOS 1.0.4 (M6) |
| Halloween season: 3 code-rendered Pro loops, Halloween filter, season-first Discover order, `screenmotion://discover/halloween` | Discover / Onboarding | None | theme.halloween-*, filter.halloween | iOS 1.0.4 (M6) |
| Live-only saving (Live Photo; Spatial still on iOS 26), Lock Screen Live Photo metadata, Fill/Fit video framing, preview-first locked scenes, Pumpkin Patch seasonal gift | Export / VideoLive / Discover | scene_opened, video_converted(framing) | export.description, platform.short, video.framing/fill/fit | iOS 1.0.4 (M6) |
| Nightstand open-on-charge guide (Shortcuts automation) and remembered scene | Nightstand | charging_guide_viewed | nightstand.auto.* | iOS 1.0.4 (M6) |
| Paywall v4: moonlit ambient sky (seeded Canvas: stars, nebula drift, breathing moon, shooting star), three-phone Lock Screen fan with the live hero scene, translucent plan cards (no live blur; sky 24 fps, 12 in Low Power Mode), buy button armed 0.7 s after appearing | Paywall | unchanged | unchanged | iOS 1.0.5 (M7) |
| Paywall opens on Lifetime (offering metadata `default_plan` can switch it) with a Best value badge and a one-tap "Prefer to try first?" line to the Yearly trial; the price line always shows the selected plan's billed amount; trial timeline adds a reminder step, and a trial purchase schedules one local reminder 24 h before the trial ends (provisional authorization; step hidden when notifications are denied) | Paywall / TrialReminderService | trial_reminder_scheduled(trial_days) | pro.price.lifetimeNote, pro.bestValue, pro.trial.switch, pro.timeline.reminder*, trial.reminder.* | iOS 1.0.5 (M7) |
| Scene previews pause under sheets/covers/pushed screens and when the Discover hero or an onboarding page is off screen | Discover / Welcome / Paywall / Editor | None | None | iOS 1.0.5 (M7) |
| Three-step wallpaper handoff on the saved screen with Open Photos; rating follows a Yes to the motion question | Export / VideoLive / Discover | setup_photos_opened, review_requested | setup.* | iOS 1.0.5 (M7) |
| Halloween pill and onboarding interest shown only in season; Discover hero swaps its loop when the featured scene changes | Discover / Onboarding | None | None | iOS 1.0.5 (M7) |
| Android paywall shows the Play free trial (badge, Start my free trial, price line) when the yearly base plan carries one | Android Paywall | None | pro.trial.*, pro.startTrial | Android source (unreleased) |
| 22 languages | All screens and widget | None | all | iOS baseline |
| 22-locale App Store screenshots | Store listing | None | store.screenshots | iOS 1.0 |
| Native Android experience | Welcome / Discover / Editor / Library / Settings | onboarding_viewed, onboarding_completed, editor_viewed, design_saved | canonical shared keys | Android 1.0; Firebase M5 |
| Android live wallpaper | Export / system wallpaper preview | None | android_live_wallpaper_note | Android 1.0 |
| Android media export | Export | export_completed | export.*, action_export_* | Android 1.0; Firebase M5 |
| Android icon packs | Package | None | icons.*, package.* | Android 1.0 |
| Android widgets | System widget picker / Package | None | widget.* | Android 1.0 |
| Android purchases | Paywall | pro_paywall_viewed, pro_purchase_completed, pro_restore_completed, pro_restore_failed | pro.*, purchase.* | Android 1.0; Firebase M5 |
| Android and Huawei guidance | Install | None | android_install_*, huawei_theme_note | Android 1.0 |
| Android M4 parity | Discover / Editor / Export / Install / widgets | None | 196 shared keys plus platform strings | Android M4 local |
| Firebase dynamic scene catalog | Discover / Editor / Export | None | remote theme localized text, audio.* | iOS M5 |
| Remote scene recipes | Editor / export renderer | None | existing editor.* | iOS M5; touch/drag share editor scrolling |
| Rainfire cabin pixel scene | Discover / Editor / export | None | theme.pixel-rainfire | iOS M5 sample |
| Google Play Internal Testing release | Play Console | None | release metadata | Android 1.0 |
| Google Play subscriptions | Play Console / Paywall | None | pro.*, purchase.* | Android 1.0 |
| Lock Screen-ready Live Photos (camera timed metadata, HEVC, key frame = still) with three compatibility versions; "Did your wallpaper move?" on return from Photos (saved screen or Discover card): Yes remembers the recipe for this device and earns the rating on the 1st/3rd save, No shows troubleshooting and re-saves with the next version, then an honest closing note; default recipe = confirmed, else manifest `livePhotoRecipe` (`WallpaperMotionStore.setRemoteRecipe`), else standard | Export / VideoLive / Discover | wallpaper_motion_confirmed, wallpaper_motion_failed, wallpaper_motion_resaved, wallpaper_motion_exhausted (recipe, kind, ios, model) | motion.* | iOS 1.0.5 (M7) |
| 4K wallpaper library: categories, colour filter, Depth row, favourites, Lock Screen preview, one-tap Save to Photos, Today's wallpaper free for everyone; manifest from `WALLPAPER_MANIFEST_URL` (Cloudflare Workers static assets), last good copy offline, empty state with retry | Discover tile → WallpaperLibraryView → WallpaperDetailView | wallpaper_library_viewed, wallpaper_opened (source), wallpaper_saved, wallpaper_save_failed, wallpaper_shared, wallpaper_favorited, wallpaper_locked_tapped, wallpaper_filter_changed, wallpaper_manifest_failed | wall.* | iOS 1.0.5 |
| Discover entries: Today's wallpaper card (hidden until the manifest has an item for today) and a compact tile row (4K Wallpapers, AI Studio when `features.aiStudio`, Dynamic Island when the device has one and `features.island`) under the hero | Discover | wallpaper_opened (source discover_today) | discover.tile.*, wall.today* | iOS 1.0.5 |
| AI Studio (Pro only, 20 a month): guided subject/style/mood picks, no free text; Worker at `AI_STUDIO_BASE_URL` | Discover tile → AIStudioView (sheet) | ai_studio_opened, ai_generate_started, ai_generate_completed, ai_generate_failed, ai_wallpaper_saved, ai_paywall_opened | ai.* | iOS 1.0.5 |
| Dynamic Island art: code-drawn accessories around the island at the device's exact pixel size, nudge-to-fit, save the still | Discover tile (PhotosPicker) / wallpaper detail / AI Studio result → IslandComposerView (sheet) | island_opened, island_accessory_chosen, island_saved, island_save_failed, island_pro_offered | island.*, wall.island.add | iOS 1.0.5 |
| Still-photo setup steps with Open Photos after a library, AI Studio or Island Art save; a still never triggers "Did your wallpaper move?" (`WallpaperMotionStore.noteStillSaved`) | Wallpaper detail / AI Studio result / Island composer | setup_photos_opened | setup.still.*, island.howto.* | iOS 1.0.5 |
| Manifest `livePhotoRecipe` handed to `WallpaperMotionStore.setRemoteRecipe` on every successful load (disk or network) | WallpaperStore → Export / VideoLive | None | None | iOS 1.0.5 |
| One-tap icon themes: choose the apps, then one configuration profile of web clips is served from a loopback listener and installed through Safari and Settings; removal steps shown; Shortcuts guide kept as the fallback; `features.iconThemes` off switch; Pro to install | Package → Install in one tap → IconThemeInstallView | icon_theme_viewed, icon_theme_install_started, icon_theme_profile_served, icon_theme_profile_not_served, icon_theme_failed, icon_theme_fallback_opened, icon_theme_link_copied | icontheme.*, package.installOneTap | iOS 1.0.5 |
| Paywall benefits name the 4K library (new wallpapers every day) and AI Studio (20 a month), replacing the icon-pack and exports rows | Paywall | None | pro.benefit.library, pro.benefit.aiStudio | iOS 1.0.5 |

Firebase Anonymous Auth, Analytics and Crashlytics are integrated into both native apps under M5. RevenueCat remains isolated to purchases and entitlement management, with Firebase anonymous UID linked through its wrapper. Realtime event and crash receipt validation remains a device/provider gate. Android delivery evidence and remaining device/provider gates are recorded in
[`android-parity.md`](android-parity.md); iOS release evidence remains in the platform release
documents.
`app_opened` is emitted by both app roots when the main UI starts.
