# Dynamic Island geometry

*Read this when: changing `App/Features/Island/IslandGeometry.swift` or checking Island Art on a new iPhone.*

Island Art saves a still at the screen's exact pixel size, so the art only lines up when the island frame
is right. Apple publishes screen sizes but not the island's frame, so the table below combines Apple's
screen specs with commonly cited developer measurements. The composer's fine nudge (±8 pt, 90–110 %
size, remembered per screen class) covers the point or two these sources disagree by.

The app keys the table on `UIScreen.nativeBounds` (portrait pixels), which Display Zoom does not change,
and treats a top safe area under 44 pt as "no island". Any screen not in the table hides the feature.

| Screen (px, @3x) | Points | Models | Island (pt) | Top (pt) | Basis |
|---|---|---|---|---|---|
| 1179 × 2556 | 393 × 852 | 14 Pro, 15, 15 Pro, 16 | 126 × 37.33 | 11.33 | Developer measurement |
| 1290 × 2796 | 430 × 932 | 14 Pro Max, 15 Plus, 15 Pro Max, 16 Plus | 126 × 37.33 | 11.33 | Developer measurement |
| 1206 × 2622 | 402 × 874 | 16 Pro, 17, 17 Pro | 125 × 37 | 14 | Developer measurement |
| 1320 × 2868 | 440 × 956 | 16 Pro Max, 17 Pro Max | 125 × 37 | 14 | Developer measurement |
| 1260 × 2736 | 420 × 912 | iPhone Air | 125 × 37 | 17 | **Estimate** from the 68 pt safe area |

The island is horizontally centred and fully rounded (radius = height / 2).

Not covered: notch phones (X to 14/14 Plus, 16e, 17e: 1170 × 2532 and similar), which have no island,
and screens this table does not know, such as the iPhone Duo. Xcode 27 lists iPhone 18 Pro / Pro Max
simulators at 1206 × 2622 and 1320 × 2868; they resolve to the 16 Pro rows, but a smaller 18 Pro island
has been reported and is unverified, so the nudge matters there.

## Lock Screen keep-out

Accessories must not draw where the Lock Screen puts the date and clock (`IslandDevice.lockScreenKeepOut`).
Apple does not publish that frame. The rule derives it from the top safe-area inset in the screen-size
sources below (59 pt for 393/430-wide, 62 pt for 402/440-wide, 68 pt for the Air): the status bar fills
the safe area and the date line starts just below it. So the area runs the full width from the inset plus
8 pt, for 170 pt, which covers the date and a standard clock. The 8 pt margin is an estimate; check it on
a phone. `IslandKeepOutTests` renders every accessory in every colour on every screen in the table and
fails if a pixel inside the area is more than 10 % opaque. Glow tails below that level are allowed.

## Sources

- Screen points, pixels and safe areas: Use Your Loaf, "iPhone 17 Screen Sizes"
  (https://useyourloaf.com/blog/iphone-17-screen-sizes/), "iPhone 16 Screen Sizes"
  (https://useyourloaf.com/blog/iphone-16-screen-sizes/) and "iPhone 14 Screen Sizes"
  (https://useyourloaf.com/blog/iphone-14-screen-sizes/); Apple iPhone 16 Pro tech specs
  (https://support.apple.com/en-gb/121031).
- Which models have an island: Apple, "Models with a Dynamic Island"
  (https://support.apple.com/en-il/guide/iphone/aside/iphc36491887/26/ios/26).
- 16 Pro class island (125 × 37 pt, 14 pt from the top, centred), flagged there as commonly cited rather
  than measured: https://github.com/wishym1shy/opentitlecard/pull/63.
- 14 Pro class island (126 × 37.33 pt at 11.33 pt): the widely used community figure from Apple Design
  Resources-based templates; no Apple document states it.
- Screen pixel sizes were cross-checked against the simulator profiles in
  `/Library/Developer/CoreSimulator/Profiles/DeviceTypes/*/capabilities.plist`. Their framebuffer masks
  do not include the island (the simulator draws it at run time), so they could not confirm its frame.

## Check on a real iPhone

1. Open Island Art, pick Halo on True black, tap "Line it up on this iPhone" and confirm the ring sits
   evenly around the real island; note any nudge needed.
2. Save, set it as the Lock Screen wallpaper without zooming or moving it, and confirm the ring still
   sits evenly (the system editor can rescale the image).
3. Record the device, the nudge used and the iOS version here, and correct the table when a class is off.
