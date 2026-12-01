# Icon themes through a configuration profile: research and risks

*Research for the 1.0.5 "Icon themes" module (`App/Features/IconThemes/`). Read before shipping or
before answering App Review. Researched 2026-12-01 from public pages; nothing here was tested on a
physical iPhone yet.*

## How shipping theme apps do it

- Launch Center Pro (2020) generates a downloadable profile that "just contains links to web clips that
  launch each customized app"; the icons open instantly, without the Shortcuts hop.
  [9to5Mac](https://9to5mac.com/2020/10/19/launch-center-pro-now-lets-you-change-ios-app-icons-without-using-shortcuts/),
  [MacRumors](https://www.macrumors.com/2020/10/20/launch-center-pro-customize-app-icons/)
- iSkin builds a profile for the user to install the same way.
  [Gadget Hacks](https://ios.gadgethacks.com/how-to/theme-home-screen-app-icons-your-iphone-without-jailbreaking-0184184/)
- The web clip `URL` is the target app's **URL scheme** (`spotify://`, `instagram://`, ...). That is what
  actually opens the app on a manually installed profile. Community reports from the iOS 14 era say some
  Apple apps (Calculator, Camera, Clock, Contacts, Phone, Voice Memos, Weather) have no usable scheme and
  still need Shortcuts. [r/shortcuts thread](https://lr.ggtyler.dev/r/shortcuts/comments/j2xtnl/fancy_icon_maker_custom_home_screen_icons_that)
- Shortcuts-made icons show a banner on every launch, except where the Dynamic Island absorbs it
  (iPhone 14 Pro and later). [9to5Mac](https://9to5mac.com/2022/09/26/custom-app-icons-seamless-iphone-14-pro-dynamic-island/)

## Web clip payload (`com.apple.webClip.managed`)

Source: [Apple, WebClip](https://developer.apple.com/documentation/devicemanagement/webclip) (example plist,
"Allow manual install: iOS, macOS"), per-key detail mirrored by
[Apple Device Policy Explorer](https://appledevicepolicy.tools/policy-explorer/detail?type=com.apple.webClip.managed&branch=release).

| Key | Manual install | Notes |
|---|---|---|
| `URL` | yes | Required. |
| `Label` | yes | Required on iOS. |
| `Icon` | yes | PNG data; "no larger than 400 x 400 pixels"; without it iOS shows a white square. |
| `Precomposed` | yes | No gloss. |
| `IgnoreManifestScope` | yes | iOS 14+, only with `FullScreen`. |
| `IsRemovable` | **no** | Default `true`. |
| `FullScreen` | **no** | Default `false`. |
| `TargetApplicationBundleIdentifier` | **no** | iOS 14+. "The application bundle identifier of the application that opens the URL." "To use this property, install the profile through MDM." |

### `TargetApplicationBundleIdentifier` (the contract's key)

- **It is documented as MDM-only.** A profile the user downloads in Safari and installs in Settings is a
  manual install, so iOS is expected to ignore the key there. MDM admins use it to force a browser
  (Chrome, Edge) for a clip; one forum report says forcing Safari's own ID did nothing.
  [Medium / Intune](https://medium.com/learning-mem/how-to-make-ios-web-clips-open-in-edge-or-chrome-a49bd9307976),
  [Apple forums 666471](https://developer.apple.com/forums/thread/666471),
  [Jamf community](https://community.jamf.com/general-discussions-2/webclip-target-app-identifier-28927)
- **Missing target app:** no public source describes it. Expected: under MDM the clip falls back to the
  default handler of `URL`; on a manual install the key is ignored anyway and a scheme URL whose app is
  gone shows Safari's "address is invalid" error, i.e. a dead icon. Unverified; needs a device.
- **What the module does:** follows the contract (writes the key, behind one builder flag
  `includeTargetBundleIdentifier`), and sets `URL` to the app's scheme so the icon still opens the app
  when iOS ignores the key. Apps without a known scheme are listed but cannot be selected ("needs the
  Shortcuts guide"). Apps are probed with `canOpenURL`; apps reported missing are excluded, so no dead
  icon is generated where public API can know it. **`canOpenURL` only answers for schemes listed in
  `LSApplicationQueriesSchemes` (max 50) in `App/Info.plist`**; the module exposes the list
  (`IconThemeAppTable.querySchemes`) but does not edit `Info.plist`. Without that entry every third-party
  app reads as "unknown" and starts unselected.
- Unknown risk to test on a device: whether a manually installed profile carrying the MDM-only key
  installs at all, installs with the key ignored, or is rejected. If it is rejected, build with
  `includeTargetBundleIdentifier: false`.

## Delivery: Safari, then Settings

Source: [Apple, Install a configuration profile](https://support.apple.com/HT209435).

1. The profile must be opened in **Safari** (served as `application/x-apple-aspen-config`). Safari asks
   "This website is trying to download a configuration profile. Do you want to allow this?" Other browsers
   cannot install profiles: if the user's default browser is not Safari, `UIApplication.open(http://...)`
   lands in that browser and the flow fails. The view tells users to copy the link into Safari then.
2. iOS 12.2+: the downloaded profile is not installed directly; the user opens Settings, taps
   **Profile Downloaded**, then **Install**, enters the passcode, and taps Install again.
3. A downloaded profile that is **not installed within 8 minutes is deleted**.
4. iOS 17.3+ with **Stolen Device Protection**: away from a familiar location, the user must turn it off
   before installing a profile (then back on).
5. Removal: Settings > General > **VPN & Device Management** > the profile > Remove Profile. Removing the
   profile removes its web clips.
6. An unsigned profile is labelled **Not Verified** in red. Signing needs a certificate trusted by iOS;
   the module ships unsigned and the view says so in plain words.
7. iOS 26: Apple's page still documents the same flow; forum threads report VPN/ASAM profile oddities on
   26 betas and 26.5.1 that do not concern web clips.
   [Apple forums 837387](https://developer.apple.com/forums/thread/837387)

Loopback serving: the app listens on `127.0.0.1` with a random port and a random path, serves the file
once, then stops (or after two minutes). It holds a `beginBackgroundTask` while Safari downloads, which
iOS grants for roughly 30 seconds; the download starts within a second of Safari opening.

Reinstall: every profile uses `PayloadIdentifier` `com.screenmotion.studio.icontheme` and deterministic
payload UUIDs, so installing again (even another pack) **replaces** the previous ScreenMotion icon profile
instead of adding a second set.

## App Review risk (plain)

**High.** The approach has a direct rejection precedent and a guideline sentence aimed at it.

- Guideline **5.5**: "Apps offering configuration profiles must also adhere to these requirements" (the MDM
  rules: only commercial enterprises, educational institutions, government agencies, or limited parental
  control/device security cases). [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- Guideline **2.5.1** rejection, Oct 2023, for an icon app after a year on the store: "your app requires
  the user to install a configuration profile to install icons which is not appropriate." No resolution
  posted. [Apple forums 740163](https://developer.apple.com/forums/thread/740163)
- Guideline **2.5.2**: apps may not "install ... code which introduces or changes features or
  functionality of the app, including other apps." A profile of web clips is not code, but reviewers may
  read it broadly.
- **4.1(c)**: no other developer's "icon, brand, or product name" without approval. The icons are our own
  art; the labels use app names (Spotify, Instagram, ...) only as the web clip title the user picked.
  Keep third-party names out of screenshots and metadata.
- Launch Center Pro and iSkin shipped this in 2020, so it has passed review before, but precedent is old.

Mitigations already in the module: the feature can be switched off remotely (`features.iconThemes` in the
wallpaper manifest, integration worker), the Shortcuts guide remains the fallback, the view explains the
profile before leaving the app, and Review Notes should state it contains web clips only.

Recommendation for the lead: ship behind the remote flag, mention it in Review Notes, and be ready to turn
it off and resubmit without it if Review cites 5.5 or 2.5.1.

## What a person with an iPhone must check

1. Profile with `TargetApplicationBundleIdentifier` installs manually (iOS 17, 18, 26). If not, rebuild
   with the flag off.
2. Tapping an icon opens the app directly with no Safari flash and no banner, for an Apple app (Music,
   Notes) and a third-party app (Spotify, Instagram).
3. Uninstall a target app, then tap its icon: what appears.
4. Install pack A, then pack B: icons are replaced, not duplicated.
5. With Chrome as default browser: what happens when the app opens the link.
6. Backgrounding during the download: file still arrives; the listener stops afterwards.
7. Remove Profile removes all icons.

## Simulator evidence (iOS 27.0 simulator, 2026-12-01)

- All four packs build into profiles of about 2 MB that pass `plutil -lint` (24 web clips, 256 px icons).
- Unit tests run the real `LoopbackProfileServer` inside the app process on the simulator: a wrong path gets
  404, the secret path returns the file with `application/x-apple-aspen-config`, and the listener closes after
  one download or after its lifetime. Setting `NWParameters.acceptLocalOnly` made every connection reset on
  iOS (it worked on macOS), so the listener only binds to `127.0.0.1`.
- Mobile Safari in the simulator, opened with `simctl openurl` on a loopback URL, downloaded the whole profile
  (the server logged the full delivery), but the simulator showed no "Allow" prompt and Settings showed no
  "Profile Downloaded" row. Installing, the Settings steps, the icons on the Home Screen, and what tapping
  them opens could not be tested in the simulator. They need an iPhone (checklist above).
