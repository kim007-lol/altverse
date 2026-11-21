# Changelog

All notable changes to Altverse (AU Reader) are documented here. This changelog
was reconstructed from the repository commit history; entries are grouped by
the month the work actually landed.

## 2026-11-19 to 2026-11-21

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
