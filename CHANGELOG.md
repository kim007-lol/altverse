# Changelog

All notable changes to Altverse (AU Reader) are documented here. This changelog
was reconstructed from the repository commit history; entries are grouped by
the month the work actually landed.

## 2026-11-19 to 2026-11-21

- LIVE API/Web/Admin `2026.11.21.5` (`377a118`, 21 November 17:43:40 WIB): QC-10 Studio/Reader/QRIS fixes and bounded AI truncation fallback; API 60/60 plus public smoke 15/15 passed. Existing signed Android `1.0.2+3` uses this source.
- LOCAL ONLY: mobile auth/consent/deletion fix `c9b2226`, backend/Web/Admin `working-tree 2026-11-21T20:31:00+07:00` and local migrations `000033` (moderation) plus concurrent i18n-owned `000034`. Neither migration has been deployed. Owner paused APK/AAB builds, server image builds and deployment; the existing APK does not include the new Google fix.
- Expanded the single QC guide to 111 cases, retaining all 25 QC-10 findings and the failed acceptance history.


- Added account anonymization, immediate session revocation, single-use realtime tickets, validated reports, scoped PIN attempts, public endpoint hardening, and private page proxy checks. `b57f30a`, `51dbfe8`
- Added legal/deletion routes, signup consent, App Links and Web navigation guards. Android now uses secure token storage and release transport controls, with expanded reporting, age confirmation and Author help/report shortcuts. `a4f626f`, `8a996d5`, `49531cb`
- Released API, Web and Admin `2026.11.21.2` with additive migration `000032`; 25 live checks passed. Signed Android APK/AAB are available for device QC.
- Aligned Classic and Modern Author Studio and Reader across Go, Web, and Flutter. Added Classic templates and Playground integration, Modern flow editing and reader snapshots, external episode moderation, and episode music. `77ca294`
- Reworked manual QRIS for coin top-ups and Author Pro, including proof replacement for the same transaction and WhatsApp confirmation. Added multi-category series editing and clearer Free/Pro checks. `77ca294`, `ae688cb`
- Added AI Author Studio with per-series memory, discussions, Blueprints, durable jobs, proposal review, apply and undo, and photo/link context. Improved request recovery and inline prompt compatibility. `e09f25b`, `6f3c99a`, `127471e`, `b0a19cb`, `5809042`
- Added Admin controls for AI providers and masked keys, encryption, rotation, fallback, cooldown, supported API formats, and health signals. `3000307`, `2f37fea`, `6b1af0d`
- Fixed mobile Google configuration, FCM lifecycle, Profile rendering, loading/retry, account isolation, and private Web response caching. `5809042`, `ae688cb`, `cd19014`
- Fixed Studio contrast, clipped actions, long titles, and narrow-screen preview on Flutter and Web. Released Web `2026.11.21.1` and built signed Android APK `1.0.1+2` for QC. `716e363`, `f3d29ef`

[Full change inventory, release evidence, and QC cases](docs/QC_ALTVERSE_2026-11-21.md)

## 2026-07

- Added `.env.example` and a full project backup pass so the project can be
  set up from a clean checkout.

## 2026-06

- Ported backend services to Go: core foundation, config and database
  connection, migrations and models for all domains, core API services,
  controllers and routes, plus background workers and WebSockets.
- Hardened the wallet: money flows are now atomic, idempotent and race-safe,
  and mission rewards can no longer be double-claimed or lost on update.
- Verified the Midtrans webhook signature to block forged coin credit
  callbacks.
- Issued a JWT pair on register so clients can log in automatically.
- Frontend: premium episode unlock, gamification UI, and reader updates.
- Updated the legacy Laravel components and migrations alongside the port.

## 2026-04

- Author analytics and tier system, with database integrity refinements.
- Notification system and reader UI updates.

## 2026-03

- Initial full build: Laravel 12 backend (configuration, database schemas and
  migrations, core API controllers, route registration) and the Flutter app
  (dependencies, routing, theme, network services, authentication flow,
  reader discovery and library interfaces, author dashboard and publishing
  UI, platform folders and assets).
- Project description and ignore rules.
