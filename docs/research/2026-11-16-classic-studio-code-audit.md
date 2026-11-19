# Classic Studio code audit - 16 November 2026

Scope: actual local working tree in web_app, frontend, and the supporting Go services. This is a research and audit deliverable, not a redesign or implementation. Reviewed the AU Studio knowledge document and the 13 November Classic plan as intent, then traced actual code. Activated code-reviewer and product-design skills. Shell commands used RTK. No app code, database, production state, accounts, or secrets were changed/read as part of this audit.

## Confidence and verification boundaries

- Verified static fact: a control, call, branch, storage destination, or rendering path exists in the inspected source.
- Deterministic code-path finding: the traced inputs and branches imply the stated result; no production session was used to reproduce it.
- Runtime unverified: actual keyboard reachability, touch ergonomics, browser capture, device rendering, network recovery, backend/R2 integration, and reader visual equivalence were not exercised end to end.
- The working tree already contained many edits, including recent Classic Flutter work. This report describes that local state, not a deployed release. Existing edits were not reverted.
- Working in the matrix below means implementation is wired in source, with the stated limits. It does not mean a full production acceptance test passed.

Local checks run during this audit:

1. Web: rtk proxy node --experimental-strip-types --test lib/classic-studio-logic.test.ts lib/classic-post-fase2.test.ts lib/classic-fase3.test.ts lib/classic-fase4.test.ts lib/classic-fase5.test.ts lib/classic-fase6.test.ts lib/classic-contract.test.ts - 32/32 passed, 6 suites. Node emitted existing module-type warnings.
2. Flutter: rtk proxy flutter test --no-pub test/classic_studio_fase1_test.dart test/classic_studio_fase2_test.dart test/classic_studio_fase3_test.dart test/classic_studio_fase4_test.dart test/classic_studio_fase5_test.dart test/classic_studio_fase6_test.dart test/classic_studio_reorder_test.dart test/classic_contract_parity_test.dart - 34/34 passed.

These validate helpers, schemas, and selected widgets. They do not validate login handoff, real save failures, full-screen message controls, or exported image parity. A passing test titled reusable series templates or reorder is not evidence that the corresponding full product flow is connected.

## Principal findings

### F1. P1 product gap: the author workspace still contradicts the intended one-screen composer

The 13 November plan explicitly excludes a rigid three-zone workspace. Web still constructs lg:grid-cols-[240px_1fr_370px], with a slide rail, preview, and inspector. At smaller sizes these become sequential content. Flutter builds a scrolling ListView with slide strip, preview, a separate editable message list, cast chips, composer, mode controls, and settings. There is no fixed bottom composer in this screen.

Evidence: web_app/components/studio/classic/ClassicStudioWorkspace.tsx:1291, :1489, :1538, :1815; frontend/lib/features/author/screens/classic_studio_screen.dart:1097, :1102, :1268, :1303, :1431, :1520, :1657.

User impact: the implementation has useful authoring capabilities but does not yet deliver the promised fast, one-handed interaction. The desktop layout remains the design that the plan says to leave behind. Source alone cannot quantify the number of scrolls with an on-screen keyboard; measure that on devices before redesigning.

### F2. P1 journey gap: anonymous trial does not continue into a real episode

Web playground persists its own unscoped local draft and links to /login?next=/author/series&sync=classic-playground. The sync parameter is outside the next value. Login reads only next, so the return URL is /author/series. That page does not consume or import playground state. Authenticated Classic Studio instead reads a different key suffixed with _ep_<episodeId>. Flutter defines ClassicPlaygroundScreen with an optional onRequestCloudSave callback, but source search finds no caller/import connecting this screen to app navigation. Web source search also finds no product entry link to /classic-playground outside the playground's own file.

Evidence: web_app/app/classic-playground/page.tsx:67, :106, :239; web_app/components/shared/google-sign-in-button.tsx:134; web_app/app/login/page.tsx:218; web_app/app/author/series/page.tsx:33, :158; web_app/components/studio/classic/ClassicStudioWorkspace.tsx:349; frontend/lib/features/author/studio/classic_playground_screen.dart:8, :139. Search scope: web_app and frontend/lib for ClassicPlaygroundScreen, classic_playground_screen, and classic-playground.

User impact: an author can make a trial draft and sign in without reaching a persisted series/episode containing that work. This is more than a missing label or navigation link: the draft migration and identity mapping are not wired.

### F3. P1 data recovery: both studios ignore newer local edits once server panels exist

Web loads a nonempty server panel list and returns before examining the local episode draft. Flutter does the same. Their local autosave mechanisms therefore do not recover unsaved edits to an already saved episode on normal reopen. Web later autosaves the server-loaded state again. Flutter local draft contains ratio/watermark, but its loader returns only panels, so even fallback recovery does not restore all local settings.

Evidence: web_app/components/studio/classic/ClassicStudioWorkspace.tsx:309-319, :349-376, :386-412; frontend/lib/features/author/screens/classic_studio_screen.dart:156-188, :235-251, :271-278.

User impact: after editing an existing episode and closing/reloading before cloud save, the app presents older server content even though local autosave captured the newer content. The UI promise that reload never loses edits is not supported by this control flow.

Acceptance: save an episode once, change three bubbles without saving, wait for local autosave, restart, and confirm recovery is offered before any automatic write replaces the local snapshot.

### F4. P1 save integrity: newly imported panels and retryable failures can create duplicates

Both studios distinguish known server panel UIDs from new local panels. A UID not in the known set is treated as a create. Quick Upload already creates panels on the server, then appends the returned panel records to the local list without extending that known set. The next Save can therefore POST a second copy. A successful create followed by a later metadata-save failure exits before updating the known-UID set or local panel state; retry can leave an extra server record. A later render failure occurs after the known-UID set updates but before local panel state commits: retry can recreate panels with new UIDs and then delete the previous known records, so that case is identity churn rather than guaranteed permanent count growth. Backend CreatePanel allocates a new UID and there is no client UID/idempotency key in the create request body.

Evidence: web_app/components/studio/classic/ClassicFase4Inspector.tsx:155-163; web_app/components/studio/classic/ClassicStudioWorkspace.tsx:1791-1797, :1003-1019, :1038, :1080; web_app/lib/classic-studio-api.ts:172-197; frontend/lib/features/author/screens/classic_studio_screen.dart:1494-1505, :594-635, :646, :717; backend_golang/repositories/classic_studio_repository.go:277-305.

User impact: a normal imported-photo workflow can accumulate extra slides; a failed first save is unsafe to retry confidently. This is a deterministic source-path finding; no live writes were used to reproduce it.

Acceptance: start from a known baseline of N panels, Quick Upload two images, then Save twice. Server panel count must remain N+2 with stable UIDs. Separately fail the second create and first render upload, retry, and confirm one record per local panel.

### F5. P1 save truthfulness: important failures do not block success feedback

Both save pipelines await settings/delete/reorder requests without inspecting their success result. The API helpers return response objects rather than automatically throwing on every failed response. Web eventually reports all slides synchronized; Flutter does likewise. Flutter cast creation/update also replaces local cast state without checking the response. There is no final server read-back verifying the persisted panel set and order before success feedback.

Evidence: web_app/components/studio/classic/ClassicStudioWorkspace.tsx:994, :1033-1043, :1080-1096; web_app/lib/classic-studio-api.ts:143-160, :210-221; frontend/lib/features/author/screens/classic_studio_screen.dart:522-555, :586-592, :641-657, :717-731.

User impact: failed order/settings changes can appear saved, or a cast member can appear locally while the server rejected it. A subsequent reopen can differ from what the author approved. The code does correctly reject explicit panel-metadata failures and render-upload errors; this finding concerns the other mutations.

Acceptance: independently reject settings, cast update, delete, and reorder requests. The UI must retain pending work, expose the failed action, and avoid success feedback until read-back confirms the result.

### F6. P1 parity/data preservation: Flutter mode changes can discard authored content

Changing skins within the same family is implemented as a skin-only patch on both platforms and preserves doc_json. However, Flutter switching into a Fase 6 mode (profile, story, story_notes, live, inbox, corpo) constructs a starter panel and replaces doc_json. Existing bubbles, contact overrides, status settings, and prior authored fields are no longer in the current document. Web merges the starter document with the old document in this path.

Evidence: frontend/lib/features/author/screens/classic_studio_screen.dart:1686-1707, :1740-1742; web_app/components/studio/classic/ClassicStudioWorkspace.tsx:1995-2018, :2043-2044. Ordinary Flutter mode helper preservation: frontend/lib/features/author/studio/classic_studio_logic.dart:1231-1288.

User impact: trying another mode can replace work on Flutter, and returning to Chat is not equivalent to a harmless skin preview. Undo may recover the previous state during the same session, but preservation should not depend on discovering Undo.

Acceptance: populate a chat and a story with distinct fields, switch among modes and back, then save/reopen. Define explicit conversion behavior and preserve recoverable content consistently across clients.

### F7. P1 output consistency: panel ratio and episode ratio are different sources of truth

Story/Live builders default to 9:16. Web explicitly preserves that ratio when adding a Story/Live slide into an existing episode and captures each panel using its panel ratio. Backend render-upload validates the bitmap against the episode ratio. Thus a Story created inside the default 4:5 episode can be captured at 1080x1920 and rejected because the server requires 1080x1350. Flutter avoids that particular rejection by overwriting the save document ratio and capture dimensions with the episode ratio, but its preview and promo export use the per-panel ratio. Its unsaved preview/export can therefore differ from the published slide shape. After a fully successful Flutter save, the normalized server panel replaces local panel state, so the editor then converges to the episode ratio. Both clients offer an explicit episode-ratio selector that normalizes existing panels, but neither applies it automatically when a new Story/Live slide is created.

Evidence: web_app/lib/classic-fase6-logic.ts:60-68, :477-487; web_app/components/studio/classic/ClassicStudioWorkspace.tsx:637-641; web_app/lib/classic-studio-api.ts:232; backend_golang/services/classic_studio_service.go:540-565; frontend/lib/features/author/studio/classic_fase6_logic.dart:104-110, :430-432; frontend/lib/features/author/screens/classic_studio_screen.dart:598-604, :667-679, :927-941, :1291-1292.

User impact: a normal mixed-mode episode can fail on web or change dimensions between Flutter preview and cloud rendering. Decide whether episode-uniform ratio or per-panel ratio is the actual product rule and apply it at creation, preview, export, and upload validation.

### F8. P2 parity: Flutter renderer capabilities exceed its author controls

Web exposes reply targeting, reactions, unsent bubbles, voice duration, sender selection during edit, and per-panel contact nickname overrides. Flutter chat renderer understands reply, reaction, voiceDuration, unsent, and message status, but its active editor provides text/separator/voice/typing/call-pills and a message edit sheet limited to text/time/color. It has no comparable reply/reaction/unsent/voice-duration controls, no sender change in that sheet, and no writer for participantNameOverrides in the screen. Both platforms initialize new messages to read; selectable sending/sent/delivered/read status is not exposed by these composers.

Evidence: web_app/components/studio/classic/ClassicStudioWorkspace.tsx:488-512, :533-545, :1596-1624, :1741-1759, :1838-1843, :1886-1892; frontend/lib/features/author/screens/classic_studio_screen.dart:363-374, :456-484, :1312-1316, :1529-1535; frontend/lib/features/author/studio/classic_chat_slide_canvas.dart:548-560, :596-614, :649-678.

User impact: the same saved document may render on both platforms, while authors cannot create or modify the same details on both. Describe this as schema/render support with partial editor parity, not full functional parity.

### F9. P2 editing flow: reorder and insert are incomplete at the user interface

Web provides message and slide up/down buttons. Flutter provides message up/down buttons, but the slide strip is a selector plus append-new controls. No slide reorder handler/control is wired into ClassicStudioScreen; only split and duplicate insert a slide beside the current one. Neither studio implements drag-and-drop message/slide ordering in these screens. Neither composer exposes an insert-at-message-position action; adding then repeatedly moving is the available workaround. In Flutter edit mode, tapping the nonempty chat preview invokes the enclosing canvas handler and opens message zero, rather than resolving the tapped bubble. Preview mode disables that handler, and the separate message list correctly opens its own message index. The chat canvas and its wrapper expose no child message tap handlers to override this behavior.

Evidence: web_app/components/studio/classic/ClassicStudioWorkspace.tsx:515-518, :548-558, :678-685, :1429-1448, :1567-1586; frontend/lib/features/author/screens/classic_studio_screen.dart:363, :386-391, :1109-1224, :1228-1235, :1272-1283, :1366-1397. Search of the Flutter screen for movePanel, moveSlide, reorder, removeAt, insert, and arrow navigation confirms no slide reorder interaction. frontend/test/classic_studio_reorder_test.dart tests shared helpers, not this complete screen interaction.

User impact: correcting a long conversation is slower than the desired direct-to-bubble model, and an author cannot rearrange whole slides in the Flutter studio UI.

### F10. P2 continuity: split preserves context, but new-slide and clone behavior differ

Both split helpers deep-clone the document, preserving contact/group/custom fields and optionally duplicating the preceding context message. Web exposes the carry-context choice; Flutter hardcodes carryLastContext true. Neither split helper advances the clock by one minute. Web's add-next-slide carries contact, group, status bar, skin, and theme for chat; Flutter's add-chat action appends a fresh starter using default settings. Clone Previous copies skin/theme/ratio/status; it does not copy contacts, group, nickname overrides, or a chat wallpaper. No custom chat wallpaper authoring path was found in these chat canvases/screens. The broader lockscreen wallpaper feature is separate.

Evidence: web_app/lib/classic-studio-logic.ts:240-289, :538-551; web_app/components/studio/classic/ClassicStudioWorkspace.tsx:569-581, :637-659, :688-704; frontend/lib/features/author/studio/classic_studio_logic.dart:322-369; frontend/lib/features/author/screens/classic_studio_screen.dart:487-498, :1109-1117, :1778-1800.

Status-bar editors on both platforms expose time, carrier, battery, signal, network, percentage, airplane mode, Bluetooth, presets, and apply-to-all. DND and Dynamic Island/Notch controls from the 13 November target are not exposed in these screen editors. Nor is there a workflow to clone defaults from the previous episode; Clone Previous means the previous slide.

Evidence: web_app/components/studio/classic/ClassicStudioWorkspace.tsx:2131-2249; frontend/lib/features/author/screens/classic_studio_screen.dart:1810-1853, :1929-2053.

### F11. P2 reuse: templates labeled series-wide are stored per episode

Both template UIs save panel_templates through the episode classic-settings endpoint. The repository stores classic_settings on cnt_episodes. Opening another episode loads its own settings. The Flutter success message says the template is saved for the series, which overstates the actual scope.

Evidence: web_app/components/studio/classic/ClassicStudioWorkspace.tsx:860-879; frontend/lib/features/author/screens/classic_studio_screen.dart:828-868; backend_golang/repositories/classic_studio_repository.go:226-237.

User impact: an author expects to reuse a saved style in the next episode and does not find it there. The actual series asset bank and series cast are stored separately and are not affected by this template-scoping observation.

### F12. P2 QC and reader edge case: live previews do not verify the final artifact

Web QC is a ClassicSlideCanvas modal navigated by Prev/Next state, not the Embla reader consuming saved page images. Flutter QC uses PageView with live ClassicSlideCanvas widgets, also not rendered uploads. Neither QC screen provides the planned mark-typo / insert-at-this-slide affordance. Both have useful reading previews, but they cannot prove capture completeness, remote-image readiness, font fidelity, compression quality, or the ratio mismatch in F7. Flutter offscreen capture uses a default 30 ms delay; slow external image readiness requires runtime testing.

Evidence: web_app/components/studio/classic/ClassicStudioWorkspace.tsx:2552-2595; frontend/lib/features/author/studio/classic_qc_carousel_sheet.dart:111-138; frontend/lib/features/author/studio/classic_capture_engine.dart:89-122.

Reader integration itself is implemented: web uses Embla over pages with keyboard navigation, adjacent-image preload, panel UID social actions, and progress; Flutter uses PageView with panel UID bookmarks/comments/share. A specific Flutter deep-link gap remains: _restoreLocalClassicState returns if saved state is null before it checks initialPanelUid. A new reader/device with no local or remote progress can therefore ignore a target panel. Progress helper tests do not exercise this surrounding branch.

Evidence: web_app/components/reader/reading-view.tsx:933-958, :344-364; web_app/components/reader/ClassicCarouselReader.tsx:97-101, :121-190, :238-267; frontend/lib/features/reader/screens/reading_screen.dart:169-240, :346-385, :886-895. The only initialPanelUid resolution in that screen occurs after the early return at line 368.

## Platform capability matrix

| Capability | Web | Flutter | Evidence / limit |
| --- | --- | --- | --- |
| Existing series -> episode -> correct editor | Working in source | Working in source | Web author/series/[id]/episodes/page.tsx:79-103 selects format after creation; Flutter episode_management_screen.dart:112-140 loads metadata; hub passes context. |
| Hub resumes authoring | Partial | Partial | Web builder/page.tsx:201-223 offers both Classic and Modern for every episode; Flutter hub:133-136 sets autoCreateNextEpisode true when selecting a series. Existing episode continuation is not the only/default path. |
| Anonymous trial and login migration | Partial trial, missing handoff | Screen exists, missing navigation/handoff | F2. |
| Cast name/handle/avatar/verified tier | Working in source | Working, failure handling partial | Web ClassicStudioWorkspace.tsx:708-750; Flutter classic_studio_sheets.dart:28-44 and screen:522-555. |
| Live-linked cast and per-contact nickname | Working; nickname input exists | Live cast works; nickname editing missing | F8. Server marks all referencing panels stale on cast update: classic_studio_repository.go:190-201. Other episode bitmaps need rerender before reader images change. |
| Sender switch and quick dialog | Working | Working | Web:481-523 and cast bar:1697-1709; Flutter:347-384 and chips:1431-1450. Mobile ergonomics remain unverified. |
| Edit/delete/reply/reactions/rich chat | Working with limits | Partial | F8, F9. Text editing/deleting exists on both. |
| Reorder, insert, split, duplicate, undo | Partial | Partial | F9, F10. Both use 25-step panel histories; undo scope is panels, not a transaction covering cast/settings and remote writes. |
| Same-family skin switching | Working in source | Working in source | Skin-only patches preserve doc_json; cross-mode caveat F6. |
| Status bar and carry context | Partial target coverage | Partial target coverage | F10. |
| Narration, post, image/collage, call/lockscreen and Fase6 modes | Renderers and inspectors wired | Renderers and panels wired | ClassicSlideCanvas dispatches by mode on both; tests cover representative skins/widgets, not a visual comparison between platforms. |
| Series asset bank and image crop | Working in image mode | Working in image mode | Web ClassicFase4Inspector.tsx:68-104, :172-199; Flutter classic_fase4_editor_panel.dart:93-104, :211-247, :389-434. Crop uses sliders/live preview, not an immediate upload crop dialog. Bank is not integrated into chat-photo/cast pickers. |
| Save / reopen | Partial, reliability gaps | Partial, reliability gaps | F3-F5. |
| Single image / whole episode promo ZIP | Working in source | Working in source | Web:814-850, :925-987; Flutter:742-784, :915-967. Buttons labeled PNG can produce JPEG/WebP; Flutter promo caption uses generic AU Classic series title at :950. No selected-subset exporter was found. |
| Reusable series templates | Partial: episode scoped | Partial: episode scoped | F11. |
| QC before publish | Partial | Partial | F12. |
| Publish and reader pages | Working pipeline with gaps above | Working pipeline with gaps above | Save then publish: Web:1107-1116; Flutter:787-806. Backend content guard rejects unrendered Classic panels and empty page sets in services/episode_content_guard.go:45-58 when the checker succeeds. |
| Horizontal reader and panel engagement | Working in source | Working in source, fresh deep-link gap | F12. |

## Acceptance scenarios before claiming iFake-grade parity

These are acceptance criteria for later implementation and testing, not claims of runtime results from this audit.

1. First value and continuation: from public navigation, open Classic trial, add two characters and six messages, reload, sign in, choose/create a series and episode, and find every field intact exactly once. Repeating login or returning after cancellation must not duplicate anything.
2. Continue an existing work: choose a series containing several episodes. The main flow must clearly distinguish opening the latest draft, opening a different episode, and creating the next episode. Classic and Modern entry actions must follow the series format.
3. One-handed composition: at 360-430 logical px with the software keyboard open, switch sender, type/send, inspect the newest bubble, reply/react, and advance to the next slide without repeatedly scrolling through settings. Record taps and scroll travel on real iOS/Android and mobile web.
4. Message edits: create a 20-message group chat, insert at position 7, move message 18 to position 3, switch its speaker, set sent/read state, add reply/reaction/unsent/voice duration/photos, and edit the exact bubble tapped. Both clients must preserve equivalent documents.
5. Slide edits: create 12 slides, move slide 10 to position 2, duplicate, split at a chosen bubble with and without context, undo/redo 20 actions, save, and reopen. Panel UIDs must remain stable for existing slides and new for copies.
6. Carry settings: configure group/contact nicknames, skin, wallpaper if supported, and 23:59 status time. New continuation, split, clone, and duplicate must have explicitly defined behavior, including the planned one-minute rollover. Start a new episode and test previous-episode defaults separately.
7. Recovery: on an already saved episode, make unsaved edits, kill the app/reload, and recover them. Repeat with different local/server update times and a second device. No automatic overwrite before resolving conflicts.
8. Retry safety: force settings failure, cast failure, partial panel create failure, render failure, and reorder failure. Retry without duplication, UID churn, or false success. From a baseline of N panels, Quick Upload two photos then Save twice must preserve exactly N+2 panels.
9. Safe mode exploration: change every supported skin within its family and switch between families, then return. Preserve authored content or clearly request an explicit conversion. Flutter Fase6 switching must not silently replace the document.
10. Ratio contract: mix chat, story, image, and live modes within each supported episode ratio. Editor preview, single export, promo ZIP, saved bitmap, and reader must agree, or the UI must make a ratio conversion explicit before editing.
11. Live cast and assets: change cast name/avatar once, verify all referencing previews update, save affected episodes, and confirm reader bitmaps match. Reuse the same series asset in chat, profile, image, and another episode. A saved series template must appear in the next episode.
12. Artifact QC: compare rendered/uploaded images with live canvases on Chrome, Safari, and Flutter for each mode, including long text, 6 photos, slow-loading avatar, dark/light themes, and all ratios. Check missing fonts/media, clipping, watermark, and byte budget. QC must allow returning directly to the affected slide.
13. Publication and reader: render/publish, open the reader as a separate test account, swipe and navigate by keys, bookmark/comment/share a panel, reorder/insert an earlier slide, and verify the same panel UID target still resolves. A fresh device without progress must honor a panel deep link. Locked content must obey the existing preview policy.
14. Resume and finish: reach slide 7, close/reopen, move to another device, and resume according to an explicit local-vs-remote rule. Complete the episode and verify the product's restart/resume behavior intentionally, including one-slide episodes.

## Recommended sequencing for the later work

First make draft recovery, save acknowledgements/idempotency, and ratio semantics reliable. Then connect trial -> authentication -> series/episode migration and make the default hub action unambiguous. Next specify a shared composer interaction model and complete the small but consequential editor parity gaps. Finally test rendered artifacts and the real reader path on devices. Preserve the existing schema, rendering modules, cast, assets, and reader integrations that already work; the audit does not justify rebuilding them wholesale.

The current knowledge document should not describe full Classic Flutter parity or the one-screen iFake interaction as completed until the acceptance scenarios above pass. The present evidence supports broad feature coverage, passing helper/widget tests, and multiple disconnected or inconsistent workflow paths.

## Narrow self-review before synthesis

Rechecked F4, F7, and F9 through their surrounding call paths. F4 remains high-confidence static evidence: both from-server mappers preserve the returned panel UID, but neither onPanelsAdded callback nor commit helper updates the known-UID set. Quick Upload creates real database panel rows before returning. The save loop then routes unrecognized UIDs to POST. Metadata-failure duplicates and render-failure UID churn are now distinguished above. Additional references: web_app/lib/classic-studio-logic.ts:502-513; web_app/components/studio/classic/ClassicStudioWorkspace.tsx:259-266, :1790-1797; frontend/lib/features/author/studio/classic_studio_logic.dart:495-508; frontend/lib/features/author/screens/classic_studio_screen.dart:194-202, :1494-1505; backend_golang/repositories/classic_studio_repository.go:688-710.

F7 remains high-confidence static evidence, qualified to the unsaved Flutter preview/export. Web metadata save does not normalize to the episode ratio; the create/update service passes doc_json through validation without supplying any episode ratio. The mapper favors doc_json.aspectRatio over its fallback, and offscreen capture receives captureTarget.aspect_ratio. Manual episode-ratio normalization is a workaround, not an automatic path on Story/Live creation. Additional references: backend_golang/services/classic_studio_service.go:382-405, :428-445; web_app/lib/classic-studio-logic.ts:503-507; web_app/components/studio/classic/ClassicStudioWorkspace.tsx:2089-2100, :2606-2611; frontend/lib/features/author/screens/classic_studio_screen.dart:630-634, :717, :1879-1886.

F9 remains high-confidence for nonempty chat preview in edit mode. The enclosing GestureDetector calls _openEditMessageSheet(0); ClassicSlideCanvas forwards the document into a noninteractive ClassicChatSlideCanvas without a tap callback. Individual rows below the preview correctly call _openEditMessageSheet(mIdx). Additional references: frontend/lib/features/author/screens/classic_studio_screen.dart:1272-1298, :1355-1359; frontend/lib/features/author/studio/classic_slide_canvas.dart:133-140. No runtime or live-backend reproduction was added in this self-review.
