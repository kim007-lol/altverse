# Live Altverse Modern author QC - 16 November 2026

Scope: fresh authorized author account, isolated Chromium context, visible production UI at altverse.web.id. Created only QC account-owned draft series 50 and episode 44. Nothing published, paid, deleted, or sent externally. Test account credentials are stored in a temporary JSON file outside the repository; no password or session token is included here. This report records observed live behavior, not assumptions from local source.

## Created draft and tested path

- Series: [QC DRAFT] Arsip Hujan 23:17 a2f0, format Modern, Mystery/Drama, status Draft.
- Episode 44: [QC] 01 Lampu di Dalam Lemari, free, status Draft.
- Registered Author -> three onboarding steps -> Dashboard -> AU Builder -> Karya -> create series -> create episode -> Modern Studio. No email verification or payment gate blocked this path.
- Set owner Laras QC, city Kota Nara, time 23:17, date Senin, 16 November 2026, PIN 2317, clue Empat angka pada kaset terakhir.
- Added Raka, Naya, Bima, Mira. Existing default Ares/Laras remained. Added two original chat scenes, a two-option reply choice, one X post, and one Notes entry.
- Saved through Simpan Studio and observed success toast. Reopened in a new browser context with a fresh login, waited for completed loading, and inspected persisted fields.
- Opened Try as Reader; PIN correctly opened home. WhatsApp displayed original messages and both options. Tested viewport 390x844.

## Findings reproduced in live UI

| ID | Finding | Reproduction and observed result | Priority |
| --- | --- | --- | --- |
| LIVE-01 | Saved clock/date lost on reopen | Set23:17/Senin16Nov2026, Save, fresh login/reopen. Owner/city/PIN/clue and3 scenes persisted, but clock/date reverted23:15/Sabtu4November. Waited beyond the initial loading phase before concluding. | P1 |
| LIVE-02 | Saved app content absent after reopen | Added X post (count1) and Note (count1), Save success. Fresh login/reopen shows both counts0. Cast/scenes persisted in same save operation. | P1 |
| LIVE-03 | No unsaved recovery visible | Changed city to Nara UNSAVED QC, reloaded. City returned Kota Nara; no recovery prompt. This test did not wait for a future autosave policy; current page exposes manual Save only. | P1 |
| LIVE-04 | Empty draft preview is fictional sample content | New episode initially has0 authored scenes but preview notification says Abang dimanaaaAAAA. Cast has Ares/Laras without explicit template opt-in. After network loading, real scene state replaces initial defaults. | P2 |
| LIVE-05 | Branching UI has labels only | Story type Pilihan Balasan Pembaca exposes one textarea, one option per line. No destinations, point effects, responses, or ending routing controls were visible. | P1 capability gap |
| LIVE-06 | App inventory exceeds editable inventory | Header says24 apps; Aplikasi HP editor exposes only Instagram, X, Notes, Gallery. Home settings list10 apps, states active/locked/hidden. No visible layout placement, mail/calendar/maps/browser/music content editor. | P2 |
| LIVE-07 | Hub and episode entry are ambiguous | Empty Builder shows overview plus empty choose-work region; create-work link is available. Modern episode card offers Classic, Modern, Upload/BGM together. Episode creation returns to listing instead of opening its writer. | P2 |
| LIVE-08 | Branch runtime outcome not demonstrated | Reader rendered both labels. Clicking first option did not visibly replace options or show a response/destination in immediate observation. With no configured targets and final choice scene, this cannot establish correct graph execution. Requires explicit connected fixture and further test. | Unverified outcome |
| LIVE-09 | Terminology mismatch | Onboarding calls Modern4-tab, live editor has5 tabs; labels say iOS26 and technical schema/checkpoint terms. | P3 |

## Screenshots

Images capture main content only to exclude account sidebar.

- reference-images/altverse-live/01-empty-builder-hub.png
- reference-images/altverse-live/02-new-episode-prefilled-studio.png
- reference-images/altverse-live/03-dialogue-and-choices.png
- reference-images/altverse-live/04-app-content-editor.png
- reference-images/altverse-live/05-reopened-phone-preview-mismatch.png
- reference-images/altverse-live/06-reader-choice-ui.png
- reference-images/altverse-live/07-mobile-story-editor.png

## Limits and runtime errors

No app JavaScript page errors were captured. One Google sign-in iframe request returned403 during password login; password login itself succeeded. No Altverse failed HTTP status was captured in tested create/save path. No real media was uploaded because all story media remain pending production. No public reader publish test or second episode was performed.

A Playwright locator timeout reset the automation kernel and closed its own incognito context; the separate Jeanverseis context was untouched. A fresh isolated context was then used to log back into the same QC account, which supplied the fresh-session reopen evidence.

Recommended first fixes: canonical document loading/saving with field preservation, explicit empty states, stable scene graph with typed choice outcomes, connected app/layout editors, durable local recovery, and one reader/TestRig adapter. Preserve draft-only state throughout regression testing.

## Local implementation verification after the live audit

The following results concern the changed local Next.js code with an isolated mocked API, not a production deployment. The production draft remains unmodified after the live session described above.

- Replaced the disconnected Modern author screen with five connected steps: Detail, Karakter, Tulis cerita, Coba baca, Terbitkan.
- Canonical document adapter preserves clock/date, app content, unknown fields, contacts, rich message fields, and graph destinations. New revision-aware endpoint is used with local recovery, read-back, and conflict handling.
- Canonical reader/TestRig share one player; legacy flat documents keep the earlier player path. Reading-view prefers the canonical episode document.
- Added multiple messages, message edit/insert/reorder, choice responses/points/destinations, linked continuation creation, a zoomable graph, and explicit endings with defined range/threshold behavior.
- Added dedicated app views and matching content fields for Calendar, Mail, Safari, Weather, Music, Phone, Notes, Photos, social feeds, Camera, Voice Memo, and Journal.
- Repeatable Playwright script outside the repo: C:/Users/zoan/AppData/Local/Temp/playwright-test-altverse-modern-local.js. It mocks only localhost API calls, uses its own context, and leaves the shared browser open.
- Browser assertions passed: clock/date/apps survive save-reopen; unsaved recovery restores data; HTTP409 blocks overwrite; chat messages reveal separately; choice response/points/ending work; mobile390px has no horizontal document overflow; zero page errors.
- Calendar event authored through the new form appeared on day17 in the new month-grid reader.
- Source verification: all202 web unit/source regression tests passed. TypeScript passed. Production build passed31 routes before final small styling/catalog refinements; final checks are reported separately to the parent agent.
- Screenshots08-local-modern-ending.png,09-local-modern-mobile-editor.png,10-local-modern-calendar.png are local-fixture evidence, distinct from production screenshots01-07.

Limits: no deployed Go/Next integration, public publication, real uploaded media playback, Safari device run, or cross-device persistence test occurred in this local mock verification.

Additional isolated local Playwright scene-gate verification passed: empty note submission blocked; typed note preserved in Notes; X post completes only on send; mail send/receive gates; incorrect/correct note unlock; incorrect/correct photo selection; declined-call transcript; incoming-call accept/end; Instagram content continuation; video-call accept/end; terminal ending. Zero page errors. Script: C:/Users/zoan/AppData/Local/Temp/playwright-test-altverse-modern-gates.js. Audio/video files were deliberately absent, so this validates the explicit unavailable-media/transcript path and call controls, not real playback. Final local production build and TypeScript check passed; scoped lint had no errors.

Guided choice interaction alignment: the local reader now presents a selected reply as a composer draft, offers an on-screen key grid and editable input, and advances the graph only after explicit Kirim balasan. Flow playback=manual retains the controlled next-message behavior used by unit fixtures. Real media and live uploaded content remain outside this local test.
