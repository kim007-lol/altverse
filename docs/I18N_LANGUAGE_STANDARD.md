# AltVerse Bilingual System Standard (EN Default / ID Switch)

Status: Active Mandatory Engineering Standard (Effective 2026-11-21)
Applies To: `frontend/` (Flutter Mobile), `web_app/` (Next.js Web App), `backend_golang/` (Go User-Facing API)

---

## 1. Core Mandate

Every new feature, screen, page, modal, dialog, bottom sheet, tooltip, toast notification, validation message, legal page, and user-facing API message in AltVerse MUST support the two-language system from day one:

1. **Default Language (`en`)**:
   - **100% English (`en`)** on cold start, first visit, new app installation, or unauthenticated guest session.
   - Never guess or auto-switch based on browser/OS device locale on first boot. Every new user must see a consistent 100% English interface from the first frame.
2. **Switchable Language (`id`)**:
   - **Instant 0ms switch** between English (`en`) and Bahasa Indonesia (`id`) without app restart or manual page reload.
   - Persisted locally on the device (`SharedPreferences` key `pref_language_code` in Flutter; `localStorage` key `altverse_lang` and HTTP cookie `altverse_lang` with `SameSite=Lax; Path=/` in Next.js).
   - Synced to the authenticated user profile column `usr_users.language_preference` (`'en'` | `'id'`) via `PUT /api/v1/auth/profile` and negotiated on every HTTP request via `Accept-Language: en` or `Accept-Language: id`.
3. **Zero Hardcoded UI Text**:
   - Hardcoding raw user-facing English or Indonesian strings directly inside React components (`web_app/`) or Flutter widgets (`frontend/lib/`) is strictly forbidden.
   - All user-facing copy must live in the typed translation dictionaries (`en` and `id`) and be committed together in the same change.

---

## 2. Scope and Exclusions

### In Scope
- **Flutter Mobile (`frontend/lib/`)**: All screens, shared widgets, dialogs, bottom sheets, onboarding, auth, reader discovery, gamification, wallet/QRIS, Author Studio (Classic, Modern, AI Story Partner), settings, help center, reports, and error fallbacks.
- **Next.js Web User App (`web_app/`)**: All pages, layout shells, modals, studio workspaces, reader players, SEO metadata defaults, BFF route handlers (`/api/proxy/*`, `/api/auth/*`), error helpers, and all legal/compliance pages (`/privacy`, `/privacy-policy`, `/terms`, `/eula`, `/delete-account`).
- **Backend Go (`backend_golang/`)**: User language preference persistence (`usr_users.language_preference`), `Accept-Language` middleware, localized user-facing response/error messages via `backend_golang/pkg/l10n/catalog.go`, and dual account deletion confirmation keywords (`DELETE` and `HAPUS`).

### Out of Scope
- **Internal Admin Panel (`web_admin/`)**: Excluded by design. `web_admin/` is an internal operator console and does not participate in end-user bilingual switching.
- **User-Generated Content (UGC)**: Story titles, series synopses, episode chat/dialogue bubbles, narration written by authors, and reader comments remain in the creator's or commenter's original language and are never machine-translated by the UI dictionary layer.

---

## 3. Brand Glossary and Canonical Terminology

### 3.1 Invariant Brand and Feature Terms
The following product, format, and system terms are official brand identifiers. Do NOT translate them literally into Indonesian:

| Invariant Term | Usage Context |
| --- | --- |
| `AltVerse` | Platform and application brand name |
| `AU` | Alternate Universe story format abbreviation |
| `AU Modern` | Phone simulator interactive story format |
| `AU Classic` | Chat bubble and visual thread carousel story format |
| `Author Studio` | Creator workspace for building series and episodes |
| `Author Pro` | Premium creator subscription tier |
| `AI Story Partner` | AI co-writing and planning assistant in Author Studio |
| `Story Bible` | Persistent series memory and character/world reference in AI Studio |
| `Blueprint` | Structured episode outline proposal in AI Studio |
| `Flow Map` | Interactive scene graph in AU Modern Studio |
| `Test Rig` | Live interactive preview runner in Studio |
| `XP` | Experience points in reader/author gamification |
| `QRIS` | Quick Response Code Indonesian Standard payment method |

### 3.2 Localized Navigation and System Terms (`en` vs `id`)
Use these exact translations across `web_app/` and `frontend/` so navigation and controls match 1:1 across platforms:

| Concept / Area | English Default (`en`) | Indonesian Switch (`id`) |
| --- | --- | --- |
| Reader Primary Nav | `Home`, `Explore`, `Library`, `Leaderboard`, `Profile` | `Beranda`, `Eksplor`, `Pustaka`, `Peringkat`, `Profil` |
| Author Primary Nav | `Dashboard`, `My Series`, `Author Studio`, `Analytics`, `Profile` | `Dasbor`, `Karya Saya`, `Author Studio`, `Analitik`, `Profil` |
| Format Filter Pills | `All Formats`, `AU Modern (Phone Sim)`, `AU Classic (Chat & Thread)` | `Semua Format`, `AU Modern (Simulasi HP)`, `AU Classic (Chat & Thread)` |
| Home Discovery Sections | `Continue Reading`, `Trending Now`, `Popular Creators`, `For You`, `New Releases`, `Latest Updates` | `Lanjut Membaca`, `Sedang Tren`, `Kreator Populer`, `Untukmu`, `Rilis Baru`, `Pembaruan Terbaru` |
| Secondary Navigation | `Wallet & Coins`, `Missions & XP`, `Badges`, `Activity`, `Notifications`, `Settings`, `Withdrawals` | `Dompet & Koin`, `Misi & XP`, `Koleksi Badge`, `Aktivitas`, `Notifikasi`, `Pengaturan`, `Penarikan Dana` |
| Account & Controls | `System Language`, `Color Theme`, `Switch to Author Studio`, `Switch to Reader`, `Delete Account`, `Sign In`, `Sign Up`, `Sign Out` | `Bahasa Sistem`, `Tema Warna`, `Beralih ke Author Studio`, `Beralih ke Pembaca`, `Hapus Akun`, `Masuk`, `Daftar`, `Keluar` |
| Account Deletion Keyword | `DELETE` | `HAPUS` |

---

## 4. Separation of Logic Enums vs Display Labels

1. **Never compare translated labels in business logic**:
   - Conditional checks, state machines, filters, and API payloads MUST use canonical ASCII enum keys (`status === "pending"`, `au_type === "modern"`, `role === "author"`, `tier === "pro"`).
   - Never write logic such as `if (label === "Menunggu Review")` or `if (tab === "Karya Saya")`.
2. **Map enums to labels only at the presentation boundary**:
   - Store and pass the raw enum key in state, URLs, and DTOs, then resolve the localized label via `t.*` (Web) or `context.strings.*` (Flutter) when rendering.

---

## 5. Implementation Rules per Stack

### 5.1 Next.js Web App (`web_app/`)

- **Dictionary Architecture**:
  - `web_app/lib/i18n/types.ts`: Defines `Locale = "en" | "id"`, `DEFAULT_LOCALE = "en"`, and the compile-time `TranslationSchema` contract.
  - `web_app/lib/i18n/en.ts`: Master English dictionary (source of truth for default UI).
  - `web_app/lib/i18n/id.ts`: Indonesian dictionary typed against `TranslationSchema` so missing or mismatched keys fail `npx tsc --noEmit`.
  - `web_app/lib/i18n/legal-en.ts` and `web_app/lib/i18n/legal-id.ts`: Full bilingual legal copy for `/privacy`, `/terms`, `/eula`, and `/delete-account`.
  - `web_app/lib/i18n/index.ts`: Exports `getDictionary(locale)` and locale-aware formatters.
- **State and Hook Usage**:
  - `useLanguageStore` (`web_app/lib/language-store.ts`): Holds `locale` (default `"en"`), persists to `localStorage` (`altverse_lang`) and HTTP cookie (`altverse_lang`), updates `document.documentElement.lang`, and syncs `{ language_preference }` to `PUT /api/proxy/auth/profile` when signed in.
  - `useTranslation()` (`web_app/lib/use-translation.ts`): Standard hook for Client Components returning `{ t, locale, setLocale }`.
  - Server Components (such as `web_app/app/layout.tsx` and legal page wrappers) read the `altverse_lang` cookie on the server (defaulting to `"en"`) and pass `initialLocale` to `AppProviders` for zero hydration mismatch.
- **Locale-Aware Formatting**:
  - Always use `formatNumber(value, locale)`, `formatCurrencyIDR(value, locale)`, `formatDate(value, locale)`, `formatDateTime(value, locale)`, and `formatRelativeTime(value, locale)` from `web_app/lib/i18n/index.ts`.
  - Never call `.toLocaleString("id-ID")`, `.toLocaleDateString("id-ID")`, or `new Intl.NumberFormat("id-ID")` with a hardcoded locale in UI components.
- **API and BFF Propagation**:
  - `web_app/lib/api-client.ts` and BFF endpoints (`/api/proxy/[...path]/route.ts`, `/api/auth/*`) must send `Accept-Language: en` or `Accept-Language: id` based on the active store/cookie locale.
- **Test Harness Registration**:
  - Register new i18n unit or parity tests (`web_app/lib/i18n/i18n-parity.test.ts` or `*.test.cjs`) in the Node test runner command defined in `CLAUDE.md`.

### 5.2 Flutter Mobile (`frontend/`)

- **Dictionary Architecture**:
  - `frontend/lib/core/l10n/app_strings.dart`: Defines the abstract `AppStrings` contract, `BuildContext` extension (`context.strings`, `context.localeCode`), and `AppStrings.forCode(String code)` static lookup.
  - `frontend/lib/core/l10n/app_strings_en.dart`: `class AppStringsEn implements AppStrings` (100% English default).
  - `frontend/lib/core/l10n/app_strings_id.dart`: `class AppStringsId implements AppStrings` (100% Indonesian translation).
  - Because both classes implement `AppStrings`, the Dart analyzer (`flutter analyze`) enforces 100% member and signature parity at compile time.
- **State and Lifecycle**:
  - `AuthProvider.locale` and `AuthProvider.languageCode` (`frontend/lib/core/services/auth_provider.dart`) default to `const Locale('en')` (`'en'`).
  - `AuthProvider.setLanguage(String code)` validates `'en'` or `'id'`, updates `_locale`, saves `pref_language_code` in `SharedPreferences`, calls `ApiService.setLanguageCode(code)` and `timeago.setDefaultLocale(code)`, calls `notifyListeners()`, and syncs `{'language_preference': code}` to `PUT auth/profile` when authenticated.
  - `MaterialApp.router` (`frontend/lib/main.dart`) binds `locale: auth.locale`, `supportedLocales: const [Locale('en'), Locale('id')]`, and `GlobalMaterialLocalizations.delegates`.
- **MasterScreen Tab Cache Invalidation**:
  - `MasterScreen` (`frontend/lib/shared/widgets/master_screen.dart`) tracks `_currentLocale` alongside `_currentRole` and `_currentUserId`. Whenever `_currentLocale != authProvider.languageCode`, it clears `_cachedReaderWidgets` and `_cachedAuthorWidgets` and keys the `IndexedStack` with `ValueKey('$_currentRole:$_currentUserId:$_currentLocale')` so all bottom navigation tabs rebuild immediately upon switching language.
- **Date, Time, and Number Formatting**:
  - Use `intl` (`DateFormat` / `NumberFormat` with `context.localeCode`) and `timeago.format(dateTime, locale: context.localeCode)`.
  - Never hardcode Indonesian month names (`['Mei', 'Agu', 'Okt', 'Des']`) or static relative time strings in widgets.
  - For pure logic/model classes without `BuildContext`, accept an optional `AppStrings? strings` parameter defaulting to `const AppStringsEn()`.
- **Zero Emoji and Zero Em-Dash Rules**:
  - Obey `CLAUDE.md` Section 3: ZERO emojis in `frontend/lib/` (including language switcher sheets/pills, which must use clean text badges like `EN` and `ID` rather than flag emojis) and ZERO em-dashes (`U+2014`) anywhere.

### 5.3 Backend Go (`backend_golang/`)

- **Schema and Privacy**:
  - `usr_users.language_preference` (`VARCHAR(10) NOT NULL DEFAULT 'en'`, additive migration `000034`) stores the user's preferred language (`"en"` or `"id"`).
  - `language_preference` is private account state: it is returned in `/api/v1/auth/profile` (`models.User`) and updated via `PUT /api/v1/auth/profile` (`dto.UpdateProfileRequest` with `binding:"omitempty,oneof=en id"`), and MUST remain in `forbiddenUserKeys` in `backend_golang/dto/public_user_test.go` so it never leaks in public user projections (`dto/public_user.go`).
- **Locale Middleware and Catalog**:
  - `backend_golang/middleware/locale.go` (`middleware.Locale()`) parses `Accept-Language` via `l10n.ParseAcceptLanguage` and sets `"request_locale"` (`"en"`, `"id"`, or `""`) in the Gin context on `/api/v1`.
  - `backend_golang/pkg/l10n/catalog.go` (`l10n.TranslateMessage(locale, msg)`) translates user-facing messages and dynamic patterns when `locale` is `"en"` or `"id"`.
  - When `locale == ""` (no `Accept-Language` header sent, such as existing internal Go unit tests), `TranslateMessage` returns `msg` unchanged to preserve backward compatibility.
  - Whenever you add a new user-facing message or error string in `controllers/` or `services/`, register its English and Indonesian counterparts in `backend_golang/pkg/l10n/catalog.go` and cover it in `backend_golang/pkg/l10n/catalog_test.go`.

---

## 6. Mandatory Definition of Done (DoD) Checklist for Every Future PR / Feature

Before marking any feature, screen, page, component, bug fix, or API change as complete, the author (human or AI agent) MUST verify every item below:

- [ ] **1. Default is 100% English (`en`)**: Cold start or unauthenticated render shows 100% English copy with zero untranslated Indonesian words.
- [ ] **2. Instant Switch to Indonesian (`id`)**: Switching to `id` updates every visible title, label, placeholder, button, tab, empty state, modal, and toast immediately without restart or reload.
- [ ] **3. Web Dictionary Parity (`web_app/`)**: Every new Web string is added to both `web_app/lib/i18n/en.ts` and `web_app/lib/i18n/id.ts` (and `legal-en.ts` / `legal-id.ts` for legal copy) and consumed via `useTranslation()`.
- [ ] **4. Flutter Contract Parity (`frontend/`)**: Every new Flutter string is declared on `AppStrings` (`frontend/lib/core/l10n/app_strings.dart`) and implemented in both `AppStringsEn` (`app_strings_en.dart`) and `AppStringsId` (`app_strings_id.dart`), consumed via `context.strings`.
- [ ] **5. Backend Catalog Coverage (`backend_golang/`)**: Any new user-facing API message or validation error has both `en` and `id` entries in `backend_golang/pkg/l10n/catalog.go`.
- [ ] **6. Logic Uses ASCII Enums Only**: No condition, switch, filter, or test compares translated UI labels instead of canonical enum keys.
- [ ] **7. Locale-Aware Dates and Numbers**: No hardcoded `"id-ID"` formatters or hardcoded Indonesian month/day arrays are introduced.
- [ ] **8. Hygiene Rules (`CLAUDE.md`)**: Zero emojis in `frontend/lib/` and `docs/*.md`, and zero em-dashes (`\u2014`, `U+2014`) in any code, comment, dictionary, test, or document.
- [ ] **9. Automated Compliance Guard & Test Suites Pass**:
  - `node scripts/check-i18n-compliance.mjs`
  - `go -C backend_golang test -count=1 ./dto/... ./pkg/... ./helper/... ./middleware/... ./repositories/... ./controllers/... ./services/... ./routes/...`
  - `cd web_app && npx tsc --noEmit && node --experimental-strip-types --test lib/*.test.ts lib/*.test.cjs components/reader/modern-phone-player.test.cjs && npm run lint && npm run build`
  - `cd frontend && flutter analyze && flutter test`
