# iFake reference research for Altverse Classic

Research date: November 16, 2026 (Asia/Jakarta). Scope: public official sources, descriptions, metadata, and promotional screenshots. Skills applied: product-design and search-specialist. No application was installed and no paid or signed-in account was accessed.

## Finding

Use **iFake: Fake Chat Messages by TNVApps**, Android package **com.tnvapps.fakemessages**, as the principal reference. Its official Google Play listing identifies Nguyễn Văn Tiến as the developer and shows an August 24, 2026 update. It advertises several messaging styles, group conversations, local project saving, backgrounds, dark mode, and non-chat creations. The listing explicitly says: “Save your projects on your device for later use.” [S1]

The strongest transferable pattern is a saved-conversation library, a conversation-shaped writing surface, and a separate configuration screen. This is supported by official screenshots. An exact start-to-finish sequence, sender-switch gesture, message edit gesture, reorder control, and Android image export behavior are **not established** by the public evidence reviewed.

## Product identity and platform boundaries

| Product | Verified identity | Consequence |
| --- | --- | --- |
| iFake: Fake Chat Messages | TNVApps; Android package com.tnvapps.fakemessages; official developer website tnvapps.com. [S1, S2] | Principal reference for Classic. |
| iFake - Funny Fake Messages Creator | Tien Nguyen; Apple ID 1255141711; bundle tiennvan.FakeMessages; version 1.0; release/current-version date July 17, 2017, from Apple's lookup response. [S3, S4] | Separate iOS evidence with much older published version metadata. Shared branding and developer names suggest a relationship; do not assume feature parity. |
| iFake Text Message | Dillon Hess's website links to ifaketextmessage.com and an Android package named com.ifaketextmessage.ifaketextmessage. [S5, S6] | Different product. Its web form, tutorial, and options do not prove TNVApps behavior. The linked Android listing returned HTTP 404 during this research. |

The TNVApps home page contains a support email only. Its linked privacy page identifies iFake: Funny Fake Messages and has an effective date of November 22, 2018; neither supplies a workflow manual. [S2, S7]

## Direct Android visual evidence

These are developer-supplied promotional screenshots embedded in the current Play listing, viewed at **1080 × 1920**. Their screenshot capture/publication date is unspecified; a current listing does not prove that every pictured control matches the installed 2026 build.

| Evidence | What is directly visible | What it does not establish |
| --- | --- | --- |
| A1: conversation | Chat header/avatar/name, left and right message bubbles, sender labels in a group, timestamps, a checkmark, an image/sticker and GIF; bottom image and GIF controls, text field, send arrow. | Which control chooses the sender; whether the composer is live authoring or preview-only; exact attachment picker behavior. |
| A2: settings | Horizontal app-style icon row with one selected; current-time row; editable group name and avatar pencil; chat-status text plus default checkbox; status-bar settings row; default/custom-photo wallpaper; text-size minus/plus; eye-like action at lower right. | Tap order; meaning of the eye action; how individual group members are created; which status-bar fields are supported. |
| A3: projects | iFake home with tabs, saved conversation rows, avatar/title/time, an optional note, ellipsis controls, and a plus action. The promotional caption says “Save your conversation for later.” | Whether saving is automatic; the exact new-project flow; rename, duplicate, or delete menu contents. |
| A4–A6: other modes | Lock-screen notifications, story/status output, and a tweet-like output. | Their authoring workflows; video export. |

A1–A3 demonstrate the visual division between reusable projects, the conversation, and configuration. They do not demonstrate a deterministic tap-by-tap workflow. [A1, A2, A3]

## Older iOS evidence, kept separate

Apple's official description advertises several messaging appearances, unrestricted text creation, and lock-screen notifications. It does not document message editing or reordering. [S3]

The iOS settings screenshot shows a style row, a friend name/avatar section, a top share icon, and bottom New, eye-like, and Save actions. The lock-screen settings screenshot shows wallpaper, notification name/message, app icon, relative-time choices, Add, an eye-like action, and Save. These visible icons support the existence of save/share affordances, **not** a specific export format or save destination. The conversation screenshot shows both sides and an attached image but no sender-selection or editing UI. [I1, I3, I4]

## Evidence matrix for the requested workflow

| Requested behavior | Confidence for TNVApps Android | Evidence and limit |
| --- | --- | --- |
| Select a chat appearance | High: capability and visible control | Listing plus A2. Creation wizard order unknown. |
| Set contact/group name and avatar | High for pictured group settings | A2 shows group name and avatar pencil; individual-contact control also appears in older I4. |
| Type into a chat-shaped composer | Medium | A1 shows a bottom composer. Whether input immediately creates a bubble is not demonstrated. |
| Author left and right messages | High for output; unverified interaction | A1 shows both sides. No public official sender-switch gesture established. |
| Group speakers | High for capability | Listing and A1 show groups and named incoming speakers; member-management flow unknown. |
| Set time and status | High for settings; partial for message metadata | A2 shows project time/status; A1 shows message times/checkmark. Per-message editing controls are not shown. |
| Attach images/GIFs | High for visible output and affordances | A1 shows image/GIF buttons and visual messages; supported file types and limits unknown. |
| Edit/delete/reorder messages | Unverified | None of the inspected official screenshots shows these actions. Do not assert support or absence. |
| Save and reopen projects | High for local-saving capability | S1 explicitly advertises local projects; A3 shows a saved-conversation library. Save trigger and persistence details unknown. |
| Screenshot/image export | Unverified for Android mechanics | The product creates shareable-looking screens, but its Android export UI, format, scope, and output size were not demonstrated. Old iOS Save/share icons cannot establish Android behavior. |
| Video/animated export | Unverified | No official evidence found. |

## Proposed complete Classic flow

The following is an **Altverse design proposal**, informed by the verified structure above and the user's requested authoring tasks. It is not a claim that iFake uses these exact interactions.

1. **Enter from projects.** Open an existing conversation or create one. Show name, chat style, thumbnail/avatar, and last-edited time so returning users recognize their work. New opens an editable conversation with sensible defaults.
2. **Choose style and participants.** A compact setup panel controls the appearance, contact/group name, avatar, and participants. Reflect changes immediately in the same conversation. Switching appearance preserves content.
3. **Choose the active speaker.** Keep an explicit speaker selector beside/above the composer. For two people show “Left · Name” and “Right · You”; for groups show the active name/avatar. Communicate direction through words and selected state, not color alone. This fills an evidence gap with a discoverable control.
4. **Write and send.** Keep the composer at the bottom. Adding a message places it immediately in the conversation with the chosen speaker and current default time/status. Keep the speaker selected for consecutive messages; let the user switch without leaving the editor. Preserve text while adjusting another setting.
5. **Add attachments.** Put image attachment beside the text input, with a preview and remove action before insertion. Support the file types Altverse actually handles. GIF/sticker support is separate scope unless already implemented.
6. **Correct existing content.** Selecting a message opens its text, speaker, time, and delivery-status controls. Provide clear edit/delete/duplicate and move-up/down actions; drag reorder may complement them. Changes update the same bubble, retain identity, and can be undone. These are proposed completeness requirements, not verified iFake parity.
7. **Adjust presentation.** Keep chat name/avatar/status, project clock, per-message time, date separators, device status bar, background, and text size conceptually separate. Offer only controls that affect the chosen appearance. Avoid forcing users through presentation settings before writing.
8. **Persist the editable project.** Show a saved/saving/error state and preserve conversation data plus local attachment data across reload/reopen. Keep editable-project saving distinct from image export. Provide a recoverable outcome if persistence fails.
9. **Preview and export.** Offer a clean preview and an explicit image-download action. State capture scope (visible frame or full conversation) and make the produced image match that scope. The output must exclude editing controls. Preserve the editable project after export and show a usable failure state if export fails.

This flow follows the product-design skill's entry → context → action → feedback → outcome → next-step model while giving each frequent operation a visible affordance.

## Prioritized implementation requirements

| Priority | Requirement | Acceptance evidence |
| --- | --- | --- |
| P0 | Conversation-first writing with explicit active speaker | A user can write both sides without navigating to a separate form; sender and side are always visible. |
| P0 | Contact identity, style, time, and status settings update the conversation | Changing each setting produces its expected visible effect without discarding messages. |
| P0 | Correct mistakes after insertion | Edit text/speaker/time/status, remove, and reorder without recreating the conversation. |
| P0 | Durable project state | Create, reload, reopen, and continue with text, settings, and attachments preserved. |
| P0 | Reliable image output | Export contains the selected conversation scope and no authoring controls; failures do not report success. |
| P1 | Attachments and participants | Pick, preview, insert, edit/remove images; group speaker selection stays understandable. |
| P1 | Fast repeat use | Duplicate project/message, clear project titles, coherent back navigation, and visible save feedback. |
| P1 | Accessible authoring | Keyboard-operable speaker and message actions, named icon controls, selected states, and practical mobile targets. |
| P2 | Additional social formats | Lock-screen, story/status, and tweet-like modes only after the core conversation workflow works. |

## Research limits and provenance

- Search queries included exact app/developer combinations, official Play/App Store domains, and official tutorial/video variants. The required web search tool was called repeatedly but returned empty result payloads, so no web-tool citation IDs could be obtained. Primary URLs were fetched directly over HTTP and their public HTML/metadata inspected.
- No official TNVApps tutorial video was established. The two YouTube IDs embedded in the fetched Play HTML belong to **related apps**, not iFake: 3PVrG6BGv34 is attached to ChatsMock (com.applylabs.whatsmock.free); K85Ne7VGlIg is attached to Facemoji (com.simejikeyboard). They were excluded.
- All six official Android and four official iOS promotional images were visually inspected. Static promotional images show output and affordances, not actual tap behavior. App-store user reviews were not used to establish technical facts.
- Ads and in-app purchases are disclosed by the Android listing. Feature gates, quotas, watermark policy, export resolution/formats, and offline behavior were not verified. Do not infer them from third-party APK descriptions.
- No source code, application binaries, or private app/account data was inspected for this research.

## Primary sources

All sources accessed November 16, 2026. A/I image URLs are official store-hosted assets linked from the corresponding listing or Apple lookup data.

- **S1 - Android listing:** https://play.google.com/store/apps/details?hl=en_US&id=com.tnvapps.fakemessages
- **S2 - TNVApps website:** http://tnvapps.com/
- **S3 - iOS listing:** https://apps.apple.com/us/app/ifake-funny-fake-messages-creator/id1255141711
- **S4 - Apple metadata:** https://itunes.apple.com/lookup?id=1255141711&country=us
- **S5 - Separate product's developer page:** https://dillonhess.com/sites/ifake-text-message/
- **S6 - Separate product:** https://ifaketextmessage.com/
- **S7 - TNVApps linked privacy page:** http://tnvapps.com/terms/iFake.html
- **A1 - Android conversation:** https://play-lh.googleusercontent.com/SimPYwmyzv2NljVGeHooFGpFACkPcWKIbi2oZHP1WvxNbyWSaoSgk1_fqihb9xTS4Xf0fM-MNZVbE53gC_4k=s1920
- **A2 - Android settings:** https://play-lh.googleusercontent.com/1nb762YAdG8nrdiZe5eiIqZGlY20Oz49gEfktWvDQzEFpeuvgOobxXt5cMwrZHZdk_CEi4sR-XuvdhEK46ih=s1920
- **A3 - Android saved projects:** https://play-lh.googleusercontent.com/-s6Wzvi0nKtH_BHk6jfruJHyGn60AZXJWUxcy5AlpINKwxc76mGkUT5Ni7K8SoCsNqbeqvAOs7yco91rlYyBDQ=s1920
- **A4 - Android lock screen:** https://play-lh.googleusercontent.com/FrGAulmTEMCwiiYwmkNLlbyTMvYT9m9hp6ZipyhYQebSNEUxFMQImP_EiKeLsjoc_wqHcn6RlmjGO8uqh2ur4w=s1920
- **A5 - Android story/status:** https://play-lh.googleusercontent.com/WIAI2AlGoRgdayyY18b70bW3C-k7KtvyS-66-nJqI6Gi6G_E6-bMcv9woiHuyyec3FL49PW-wpxR6EwgbheG-Q=s1920
- **A6 - Android tweet:** https://play-lh.googleusercontent.com/wGwJVFDqjI2tKRVV6Np95ysE6Ga8ewBMduUNJrZhLr4SOBUH2L8rQ7QDJSFLqVGn40uGomTbLqBdmafIALV_sg=s1920
- **I1 - iOS conversation:** https://is1-ssl.mzstatic.com/image/thumb/Purple117/v4/42/32/49/423249b8-6869-6977-c9ab-d437cb119492/pr_source.png/1125x2436bb.png
- **I2 - iOS lock-screen output:** https://is1-ssl.mzstatic.com/image/thumb/Purple127/v4/95/c9/44/95c94426-045d-e001-f342-4cf5674dd453/pr_source.png/1125x2436bb.png
- **I3 - iOS lock-screen controls:** https://is1-ssl.mzstatic.com/image/thumb/Purple127/v4/70/ea/d1/70ead13b-ab73-1652-dc47-efc75a368027/pr_source.png/1125x2436bb.png
- **I4 - iOS conversation settings:** https://is1-ssl.mzstatic.com/image/thumb/Purple117/v4/8f/10/51/8f1051dd-4e37-388e-7af0-eb2696567ff5/pr_source.png/1125x2436bb.png
