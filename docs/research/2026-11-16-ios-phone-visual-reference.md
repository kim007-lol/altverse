# Current iOS visual reference for the Altverse virtual phone

Research date: **November 16, 2026**, Asia/Jakarta. Skills applied: hig-foundations and hig-platforms, including materials, motion, layout, accessibility, and designing-for-ios references. Primary Apple sources were checked live; no signed-in account or device installation was needed. The project has no .claude/apple-design-context.md.

## Baseline and scope

**Latest stable release verified: iOS 27.2.1, released November 9, 2026. Visual design baseline: iOS 27.** Apple Support identifies the latest version and release date, and Apple's developer release entry independently identifies build 24B156. Do not describe iOS 26 as the latest release. Keep the software appearance version separate from the selected hardware/frame profile. [R1, R2]

Apple's current iOS 27 page says its Liquid Glass refinements improve readability through more uniform refraction and stronger contrast, sharpen icon detail, and allow the material's appearance to vary from very clear to tinted. This is refinement of a layered interface, not a requirement for a fully rotating 3D device scene. [R3]

The proposed Altverse deliverable is an interactive **visual simulation** of a phone and its supported app/content states. It is not an iOS emulator and cannot imply real telephony, device settings, native app execution, biometric authentication, or OS notifications. Any simulated controls should affect the modeled phone state or clearly communicate their supported scope.

## Durable official visual evidence

Three unmodified Apple source images are saved locally with source page, original asset URL, access date, byte count, and SHA-256 in [provenance.json](reference-images/apple/provenance.json).

| Local reference | What was visually verified | Use and limitation |
| --- | --- | --- |
| [Home Screen and active Dynamic Island](reference-images/apple/ios27-home-screen-dynamic-island.png) | Thin silver device edge and black inner bezel; large-radius screen corners; black activity capsule; four-column app grid; two widgets; small centered labels; Search pill; translucent rounded dock with four icons. | Best composition reference. It is an explanatory Apple guide image, including an annotation line, not an app-ready wallpaper or a pixel-measurement specification. [V1] |
| [Liquid Glass controls](reference-images/apple/ios27-liquid-glass-controls.jpg) | A single rounded floating control group over a detailed background; high-contrast dark glyphs; pale translucent body; fine edge highlight; subtle local refraction. | Best material reference. It does not establish universal blur, radius, shadow, or opacity constants. [V2] |
| [Device frame and Home Screen](reference-images/apple/ios27-iphone-frame.jpg) | Restrained metallic rim, inner black bezel, side details, continuous rounded silhouette, wallpaper behind icons/widgets/dock, and a floating system presentation. | Demonstrates coherent depth. It is a marketing composition with an active overlay, not a clean template or evidence for every interaction. [V3] |

Additional official images were visually inspected directly: Lock Screen editing with stretched clock and foreground subject overlap [V4], editable Control Center with grouped rounded controls and vertical sliders [V5], and a close-up of current app icons [V6]. Their URLs appear below. No claim about a screen was derived only from an image filename or alt text.

## Concrete visual and interaction checklist

The source column distinguishes observed/documented Apple behavior from Altverse recommendations. Numeric rendering constants not explicitly sourced below must be treated as project tuning values.

| Area | Apple evidence | Altverse checklist |
| --- | --- | --- |
| Frame and screen | The inspected hardware imagery shows thin edge highlights, rounded black bezels, and screen corners consistent with the body. HIG requires layout to respect camera/Island and safe-area context. [V1, V3, H3] | Choose one named hardware profile. Centralize its logical viewport, screen radius, bezel, top obstruction, bottom safe area, and side-button geometry. Clip wallpaper, app content, overlays, and effects to the same inner screen path. Use one restrained rim highlight and a grounded shadow. Keep decorative glare away from readable content. Scale the whole preview uniformly without stretching its aspect ratio. |
| Dynamic Island and status | HIG defines compact, minimal, and expanded Live Activity presentations. Apple's guide documents long press to expand, swipe up to collapse, and model-dependent activity behavior. iPhone 18 Pro models can show up to three activities; this is not universal to all hardware. [H6, G1] | Use a black pill for the chosen profile, aligned with the clock and battery/signal area. Preserve the camera obstruction and text clearance. Show an activity only when there is modeled activity data. Transition between named states without moving unrelated screen content. Do not make the inactive camera cutout open unrelated settings. |
| Lock Screen | Apple's iOS 27 guide supports wallpaper, adjustable time styling/height, widgets, swappable bottom controls, depth effects, and compatible spatial photos. [G2, V4] | Make wallpaper, date, clock, widgets, notifications, and bottom controls separate layers. Prioritize time legibility. A subject foreground mask may overlap the clock only when actual layered artwork is available. Keep flashlight/camera controls above the bottom safe area. Unlock should reveal the same Home Screen state. A mock lock state should not pretend to perform Face ID. |
| Home Screen | Official imagery has a four-column app grid, widgets, labels, Search, and a four-icon dock. Current customization supports default, dark, clear, and tinted appearances; large icons hide app labels. [V1, G3, H5] | Use regular icon cells and consistent optical sizing. Default to recognizable saturated icons, not a universal milky overlay. Keep icon labels aligned and readable over wallpaper. Put dock icons in one softly translucent capsule. Ensure app taps open the expected nested screen and returning home preserves the prior app state. Treat clear/tinted icon appearance as an explicit preset. |
| Widgets | HIG describes glanceable information and focused interactions. Widgets appear on Home and Lock Screens in supported sizes. [H7, G3] | Use a small coherent set such as clock/calendar/weather/photo. Match typography, padding, and corner geometry to the grid. Render data from the same scenario state as the phone clock and content. Do not add decorative miniature dashboards with unreadable labels. |
| Notifications | Apple's guide documents bottom-arriving Lock Screen notifications, count/stack/list layouts, grouping by app/thread, tap to open, long press for quick actions, and swipe-left clear/options. Notification Center opens from top left on other screens. [G4] | Model app identity, sender/title, preview, timestamp, unread state, and route target. Stack/list should reflect actual items. Tapping navigates to the correct conversation or detail; clearing updates the collection. Use readable material surfaces over wallpaper and avoid collisions with the clock or bottom controls. The notification styling should be visually compared during implementation; no current notification screenshot was independently inspected for this report. |
| Control Center | The current guide documents top-right swipe access for Face ID devices, grouped controls, long-press options, rearrangement, and resizing. The inspected image shows translucent groups, round toggles, and tall brightness/volume sliders. [G5, V5] | Use a dimmed/blurred screen backdrop with a consistent grid of groups. Keep brightness and volume visibly interactive. Toggles should update simulated state. Top-right gesture access must coexist with a visible accessible trigger; close returns to the underlying app. Resize/reorder editing is additional scope, not required to reproduce a static default panel. |
| Nested apps | iOS HIG emphasizes primary content, reachable controls, familiar navigation, appearance adaptation, and limited chrome. Liquid Glass belongs primarily to navigation/control layers. [H1, H8] | Use coherent navigation stacks: list to conversation/detail, back to previous screen, home to launcher. Keep the status region and safe areas consistent. Apply glass to a toolbar, tab bar, floating composer controls, or sheet where useful; keep chat bubbles, text rows, and most content opaque enough to read. Third-party app identity requires its own references; Apple HIG alone cannot prove WhatsApp or Instagram layout details. |
| Motion and lighting | HIG calls for brief purposeful, cancelable motion that follows the originating gesture. Glass may respond more strongly to touch than pointer input. [H2] | Animate app launch from its icon, home return back toward that icon, sheet movement from its edge, and panel dismissal in the reverse direction. Keep interactions responsive during transitions. Use subtle pressed-state scale/highlight feedback. Avoid continuous phone rotation, traveling glare, repeated bounce, or pointer tilt while the user writes. |
| Accessibility | HIG recommends large-text support, distinct state cues, usable contrast, named controls, and comfortable targets. Its current iOS default target size is 44 by 44 points, with smaller minimums documented for some cases. [H4] | Aim for 44-point equivalent targets in the interactive phone. Support text enlargement, keyboard/focus navigation, named buttons, and screen-reader order. Provide reduced-motion and reduced-transparency/high-contrast variants. Keep state distinguishable without color. A downscaled preview must not become the only way to operate controls that are too small. |

## Depth: visual layers first

The recommended depth model uses ordered compositing: outer frame and grounded shadow; inner screen clip; wallpaper; app content; navigation/control materials; transient overlays; device chrome. Slightly different shadows, blur, edge highlights, and overlap create dimensionality while retaining a stable, usable front-facing screen. This is an implementation recommendation based on the inspected material/hardware references, not an Apple-mandated rendering architecture.

Use glass sparingly. HIG explicitly separates Liquid Glass navigation/control surfaces from the content layer and distinguishes regular glass, which adapts background blur/luminosity for readability, from clear glass over rich media. Large blanket blur over every icon and message weakens the reference appearance. Offer an opaque fallback instead of letting contrast depend on a favorable wallpaper. [H1]

A 3D mesh/WebGL scene is not necessary to satisfy this visual reference. Consider one only if the user separately wants to rotate the physical device or inspect its sides. Similarly, a spatial Lock Screen can be approximated with prepared foreground/background artwork; this does not imply arbitrary-photo segmentation or real depth capture.

## Flutter and Next.js adaptation

| Concern | Flutter recommendation | Next.js recommendation | Shared acceptance criterion |
| --- | --- | --- | --- |
| Geometry | One phone-profile model drives clipping, insets, and the simulated viewport. | One profile object drives CSS variables, aspect ratio, clipping, and layout. | Identical fixture content aligns to the same logical viewport in both clients. |
| Materials | Compose bounded translucent surfaces and selective background blur; isolate expensive repainting. | Compose DOM/CSS surfaces with bounded backdrop blur, edge highlights, and a usable opaque fallback. | Glass remains legible over bright, dark, and busy backgrounds. |
| Navigation | Keep modeled app stack, selected app, lock state, and overlays explicit. | Keep equivalent app/overlay state separate from outer editor routing. | Back/home/overlay close restore the expected screen and content. |
| Rendering | Use readable logical sizes; scale the external preview rather than altering internal proportions. | Separate internal simulation coordinates from responsive outer layout. | No distorted icons, clipped text, double safe-area padding, or mismatched hit targets. |
| Accessibility | Use platform semantics and reduced-motion/contrast settings where exposed; retain app controls outside tiny previews. | Use native button/input semantics, keyboard focus, and user preference media queries/settings. | The same modeled actions work without a precision gesture or animation. |
| Export | Capture the intended content/phone layer, explicitly deciding whether the hardware frame is included. | Apply the same output-scope decision to screenshot rendering. | Preview and exported image show the same scenario and intentional chrome. |

These are design/architecture recommendations, not new dependency requirements. Keep tokens and scenario fixtures synchronized between clients; neither client should claim to provide Apple's native materials automatically.

## Existing asset reuse and update strategy

A targeted repository inventory found **26 ios18_*.png** files and **22 ios26_lg_*.png** files under frontend/assets/icons/ios. Representative images are 192 by 192 pixels. The existing modern_phone_player.dart chooses between those prefixes through assetPathFor; no web_admin source referenced either prefix in the targeted search.

The ios26_lg_ set lacks calculator, compass, health, and telegram equivalents. The inspected Messages and Safari LG assets have pale fills and pronounced baked-in double rims. The inspected ios18 Messages asset is more saturated. Apple's default current Home Screen uses colored icons; clear is a separate appearance. A filename alone does not establish that an asset is an authentic current Apple export. [V1, G3]

Recommended sequence:

1. Preserve both packs and introduce an explicit semantic appearance mapping such as default, dark, and clear. Keep source-generation names out of product-facing version claims.
2. Compare each default icon against V1/V6 at its actual display size. Select or refine individual assets for recognizable shape, saturation, crispness, and consistent padding. Do not relabel the entire older pack as verified iOS 27.
3. Reserve the frosted pack for an optional clear-style preset, then reduce excessive rim/white haze where visual comparison warrants it. Avoid stacking another strong gloss effect over an image with baked-in highlights.
4. Add deliberate fallbacks for the four missing LG keys so appearance switching cannot produce missing assets. Keep third-party app marks recognizable rather than recoloring every symbol blindly.
5. Share a reviewed manifest between Flutter and Next.js. Reuse 192-pixel sources only at suitable rendered sizes; assess larger/export sizes before upscaling. Dynamic clock/calendar content should agree with scenario time.

No application files were edited for this research.

## Review gates for a convincing virtual phone

- Verify one end-to-end fixture: lock screen, unlock, launcher, app list, app detail/conversation, back, and home. Add a notification and Control Center while an app is open; dismiss each back to that app.
- Compare the same fixture at the selected logical device size, a narrow host viewport, and a larger desktop preview in both clients.
- Compare bright and dark wallpaper, default and clear icon appearance, normal and enlarged text, reduced motion, and reduced transparency.
- Check bezel/Island/safe-area alignment first, then icon grid and typography, then material strength, then motion. Correct interactions and readable content should remain the principal acceptance criteria.
- Do not label the result a pixel-perfect iOS implementation until a controlled comparison supports that claim. The sources here establish a current design direction and selected documented interactions, not every OS screen.

## Sources and access record

All URLs accessed **November 16, 2026**. User-guide URLs are pinned to iOS 27. Current HIG Markdown was retrieved live as well as consulting local skill references. Official screenshots do not publish an individual capture date.

- R1: Apple security releases, latest stable version and November 9 release row: https://support.apple.com/en-us/100100
- R2: Apple developer release entry, iOS 27.2.1 build 24B156: https://developer.apple.com/news/releases/?id=11092026b
- R3: Current iOS 27 overview and design-refinement section: https://www.apple.com/os/ios/
- H1: HIG Materials, Liquid Glass and Standard materials: https://developer.apple.com/design/human-interface-guidelines/materials.md
- H2: HIG Motion, best practices and feedback: https://developer.apple.com/design/human-interface-guidelines/motion.md
- H3: HIG Layout, adaptability and safe areas: https://developer.apple.com/design/human-interface-guidelines/layout.md
- H4: HIG Accessibility, vision, interaction, and motion: https://developer.apple.com/design/human-interface-guidelines/accessibility.md
- H5: HIG App icons, layer design and appearance variants: https://developer.apple.com/design/human-interface-guidelines/app-icons.md
- H6: HIG Live Activities, compact/minimal/expanded presentations: https://developer.apple.com/design/human-interface-guidelines/live-activities.md
- H7: HIG Widgets, anatomy and focused interactions: https://developer.apple.com/design/human-interface-guidelines/widgets.md
- H8: HIG Designing for iOS, best practices: https://developer.apple.com/design/human-interface-guidelines/designing-for-ios.md
- G1: Dynamic Island: https://support.apple.com/guide/iphone/iph28f50d10d/27/ios/27
- G2: Custom Lock Screen: https://support.apple.com/guide/iphone/iph4d0e6c351/27/ios/27
- G3: Home Screen appearance: https://support.apple.com/guide/iphone/iph385473442/27/ios/27
- G4: Notifications: https://support.apple.com/guide/iphone/iph6534c01bc/27/ios/27
- G5: Control Center: https://support.apple.com/guide/iphone/iph59095ec58/27/ios/27
- V1: Home Screen/Island screenshot: https://ipcdn-web.apple.com/assets/v2/web/a4020aad-5dd1-4aeb-8c99-3c94fe8b823a
- V2: Material screenshot: https://www.apple.com/v/os/g/images/shared/improvements/design__b82s0uhegkmu_large_2x.jpg
- V3: Frame screenshot: https://www.apple.com/v/os/g/images/shared/welcome/hero_iphone__f896dhkmo86e_large_2x.jpg
- V4: Lock Screen editing screenshot: https://ipcdn-web.apple.com/assets/v2/web/4f61ef52-fd79-49d9-b4b8-352a85ae7600
- V5: Control Center editing screenshot: https://ipcdn-web.apple.com/assets/v2/web/bb0afc06-5c94-4c8a-96a6-8182d1a25766
- V6: Current icon detail screenshot: https://www.apple.com/v/os/g/images/shared/improvements/performance__dzd4tapk2suq_large_2x.jpg
