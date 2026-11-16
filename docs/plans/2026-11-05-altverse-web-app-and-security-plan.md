# Altverse Web App (Reader & Author 100% Parity) + 007 Security Hardening Implementation Plan

> **For Claude / Antigravity:** REQUIRED SUB-SKILL: Use `executing-plans` + `007` + `clean-code` + `nextjs-best-practices` + `frontend-design` to implement this plan task-by-task.

**Goal:** Build a standalone, high-performance, responsive Next.js 16 web application (`web_app/` on port `3001`) with **100% feature and design parity** with the Flutter mobile app for both **Reader** and **Author** roles, consuming the shared Go backend (`127.0.0.1:8080`) and PostgreSQL/Redis database, fortified with a **007 Defense-in-Depth Security & Anti-Bot Rate-Limiting Architecture**.

**Architecture:**
- **Frontend (`web_app/`)**: Next.js 16 (App Router, TypeScript, Tailwind CSS v4, TanStack Query v5 with persistent Stale-While-Revalidate cache, Zustand state stores). Responsive Adaptive Shell: Mobile bottom-bar / Phone frame on `<768px`, Editorial Split/Sidebar layout on Desktop (`>=768px`). Supports all 3 signature themes (`Ink & Paper`, `Midnight Ink`, `Pop Panel`) + Dark/Light + 10 Accent Colors.
- **Security BFF Layer (`web_app/app/api/proxy/[...path]`)**: Zero API keys or backend URLs exposed to the browser. Auth JWTs (`access_token`, `refresh_token`) live exclusively in `HttpOnly; SameSite=Lax` cookies with automatic token refresh on `401` and CSRF Origin verification.
- **Backend Hardening (`backend_golang/middleware/`)**: Multi-bucket Redis/Memory rate limiting (`BucketAuth`, `BucketWrite`, `BucketFinancial`, `BucketPasscode`, `BucketAPI`, `BucketUpload`, `BucketImage`), automated Bot/Brute-Force Penalty Box (temporary IP quarantine), Body Size Limiter (`MaxBytesReader`), SQL Sort/Filter Whitelist Guard, and strict HTTP security headers.

**Tech Stack:** Next.js 16, React 19, TypeScript 5, Tailwind CSS 4, TanStack React Query 5, Zustand 5, Lucide React, Zod (input validation), Go 1.22+ (Gin, GORM, ulule/limiter v3, Redis).

---

## Phase 1: 007 Threat Model & Security Hardening (`backend_golang`)

### 1.1 Attack Surface & Threat Model (STRIDE)
| Threat | Vector | Mitigation |
|---|---|---|
| **Spoofing & Token Theft (XSS)** | Malicious script reading `localStorage` tokens or leaked `NEXT_PUBLIC_` API keys | Store JWTs in `HttpOnly` cookies via Next.js BFF (`/api/auth/*`, `/api/proxy/*`). Zero secrets or API keys in client bundle or headers. |
| **Tampering & Injection (SQLi / XSS)** | Malicious search queries, sort parameters, comment HTML, or JSON payloads | Parameterized GORM queries, strict column whitelist on `sort`/`order`, Zod validation + HTML escaping on comments/AU scripts, null-byte stripping middleware. |
| **Denial of Service & Bot Spam** | Credential stuffing on `/auth/login`, comment/like spam bots, passcode brute-forcing, upload flooding | Multi-tier Rate Limiting (`BucketAuth=10/m`, `BucketPasscode=5/m`, `BucketFinancial=10/m`, `BucketWrite=30/m`) + Auto-Ban Penalty Box for repeat 429/401 offenders + `ConcurrencyThrottle`. |
| **Elevation of Privilege & IDOR** | Reader calling `/author/*` or `/admin/*`, or modifying another author's series/episode | JWT Role verification (`AuthorOnly`, `AdminOnly`) + Ownership checks (`series.AuthorID == userID`) on all mutations. |

### Task 1: Backend Security Headers, Payload Cap, Bot Penalty Box & Granular Rate Limits
**Files:**
- Create: `backend_golang/middleware/security.go`
- Modify: `backend_golang/middleware/rate_limiter.go`
- Modify: `backend_golang/routes/api.go`
- Modify: `backend_golang/cmd/main.go`

**Actions:**
1. In `backend_golang/middleware/rate_limiter.go`, add granular anti-abuse buckets:
   - `BucketWrite` (`30/M`): protects comment creation, likes, follows, bookmarks, reports.
   - `BucketFinancial` (`10/M`): protects `/wallet/tip`, `/reader/episodes/:id/unlock`, `/reader/topup/create`, `/author/withdrawals`, `/author/pro/subscribe`.
   - `BucketPasscode` (`5/M`): protects `/reader/series/:id/verify-passcode` against brute-force guessing.
   - Add an in-memory/Redis **Strike Penalty Box**: if a client IP exceeds 8 rate-limit (`429`) hits within 2 minutes, block the IP at the middleware edge for 10 minutes with `429 Retry-After: 600`.
2. In `backend_golang/middleware/security.go`, implement:
   - `SecurityHeaders()`: sets `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-XSS-Protection: 0`, `Permissions-Policy: camera=(), microphone=(), geolocation=()`.
   - `BodySizeLimit(maxBytes int64)`: wraps `c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxBytes)` (default 2 MiB for JSON routes, 16 MiB for multipart upload routes).
   - `SanitizeRequest()`: rejects requests containing null bytes (`\x00`) in path or query parameters and blocks known malicious scanner User-Agents (`sqlmap`, `nikto`, `masscan`, `nuclei`).
3. Wire `BucketWrite`, `BucketFinancial`, and `BucketPasscode` into `backend_golang/routes/api.go`, and register `SecurityHeaders()` + `SanitizeRequest()` in `backend_golang/cmd/main.go`. Ensure `http://localhost:3001` and `http://127.0.0.1:3001` are included in `AllowedOriginsList`.

---

## Phase 2: Next.js Web App Foundation, BFF Proxy & Theme Engine (`web_app`)

### Task 2: Scaffold `web_app` (Next.js 16 + Tailwind v4 + TanStack Query + Zustand)
**Files:**
- Create: `web_app/package.json`
- Create: `web_app/next.config.ts`
- Create: `web_app/tsconfig.json`
- Create: `web_app/.env.local` (server-only `BACKEND_INTERNAL_URL=http://127.0.0.1:8080`, zero `NEXT_PUBLIC_` secrets)
- Create: `web_app/middleware.ts` (Next.js Edge anti-bot, CSRF check, route protection)

### Task 3: Secure BFF Proxy & HttpOnly Auth Session Handler
**Files:**
- Create: `web_app/app/api/auth/login/route.ts`
- Create: `web_app/app/api/auth/register/route.ts`
- Create: `web_app/app/api/auth/logout/route.ts`
- Create: `web_app/app/api/auth/switch-role/route.ts`
- Create: `web_app/app/api/proxy/[...path]/route.ts`
- Create: `web_app/app/api/images/[...path]/route.ts`

**Actions:**
- Browser calls `/api/proxy/...` (same-origin).
- The Route Handler reads `altverse_access_token` from `HttpOnly` cookie, attaches `Authorization: Bearer <token>` server-side, and forwards to `BACKEND_INTERNAL_URL/api/v1/...`.
- If the backend responds `401`, the Route Handler automatically exchanges `altverse_refresh_token` (`HttpOnly` cookie) at `/api/v1/auth/refresh`, updates the cookies, and retries the request transparently.
- Supports both JSON and `multipart/form-data` (for cover, avatar, banner, episode page, top-up proof, and audio uploads).

### Task 4: Theme System (3 Signature Presets + Dark/Light + 10 Accent Colors) & Responsive Shell
**Files:**
- Create: `web_app/lib/theme-store.ts`
- Create: `web_app/lib/auth-store.ts`
- Create: `web_app/lib/api-client.ts`
- Create: `web_app/lib/query-provider.tsx`
- Create: `web_app/components/layout/app-shell.tsx`
- Create: `web_app/app/globals.css`

**Design System (DFII Score: 14/15 - High-Craft Editorial & Pop Comic System):**
- **3 Presets matching Mobile App 100%**:
  1. `Ink & Paper` (Warm cream `#F4EDDF` / dark `#14110D`, burnt orange accent `#C2410C`, serif `Fraunces` display headers).
  2. `Midnight Ink` (Deep cinema black `#07070A` / light `#F6F6FB`, neon violet `#A78BFA` & cyan `#67E8F9`, `Space Grotesk` display headers).
  3. `Pop Panel` (Crisp comic panel `#FAF9F6` / dark `#0F0E14`, bold violet `#8B5CF6` & comic yellow `#FBBF24`, hard comic borders, `Bricolage Grotesque` display headers).
- **Responsive Layout**:
  - **Desktop (`>=1024px`)**: Left collapsible navigation rail (Reader / Author Studio mode switcher, navigation items, quick wallet/XP pill, theme toggle) + centered high-density main stage + right contextual panel where applicable.
  - **Mobile/Tablet (`<1024px`)**: Sticky top bar + bottom navigation bar identical to mobile app ergonomics.
- **Instant Navigation Caching**: TanStack Query configured with `staleTime: 45_000`, `gcTime: 1_800_000`, `refetchOnWindowFocus: false` so every visited page renders in **0ms** when revisited and only fetches data for the active tab/sub-tab.

---

## Phase 3: Auth, Onboarding & Role Switching (100% Parity)

### Task 5: Login, Register, Onboarding & Role Switcher
**Files:**
- Create: `web_app/app/login/page.tsx`
- Create: `web_app/app/register/page.tsx`
- Create: `web_app/app/onboarding/page.tsx`

**Features:**
- Email/password login & registration with honeypot anti-bot field and Zod validation.
- Google Sign-In integration (queries `/auth/google/config` and hides button if disabled on backend, matching mobile).
- Instant Role Switch (`Reader` <-> `Author`) via `POST /api/auth/switch-role` with Author Onboarding flow when switching to Author for the first time.

---

## Phase 4: Reader Experience (100% Feature Parity)

### Task 6: Reader Home (FYP), Daily Login Reward & Search/Discover
**Files:**
- Create: `web_app/app/(reader)/page.tsx` (Home / FYP)
- Create: `web_app/app/(reader)/search/page.tsx` (Discover & Search)
- Create: `web_app/components/reader/daily-reward-modal.tsx`

**Features:**
- **Home FYP**: Featured/Trending banner carousel, Continue Reading card (jumps directly to last read episode & page), Genre pills, Recommended/Popular/Latest series grids, Daily Login XP & Coin claim modal, Unread notification badge.
- **Search / Discover**: Debounced search bar (`350ms`), real-time search suggestions (`/reader/search/suggestions`), search history (`/reader/search/history` with delete), Genre filter chips, Sort selector (`popular`, `latest`, `views`), Series & Author results.

### Task 7: Series Detail, Bookmarks, Collections & Public Profiles
**Files:**
- Create: `web_app/app/(reader)/series/[id]/page.tsx`
- Create: `web_app/app/(reader)/author-profile/[id]/page.tsx`
- Create: `web_app/app/(reader)/u/[userId]/page.tsx`

**Features:**
- **Series Detail**: Cover & banner header, Author badge & link, Like toggle (`POST /reader/series/:id/like`), Bookmark toggle (`POST /reader/bookmarks/:id/toggle`), Save to Collection modal (`GET/POST /reader/collections`), Send Tip to Author modal (`POST /wallet/tip`), Report Series modal (`POST /reports`), full Episode list with locked/unlocked state, coin cost, and read progress indicator.
- **Public Author Profile**: Banner, avatar, Author Tier badge, Follower/Series/Views stats, Follow/Unfollow toggle, Top Supporters podium, Published Series grid.
- **Public Reader Profile**: Avatar, Pinned Badges, XP/Tier, Following/Followers count, Public Collections.

### Task 8: Full Reading Engine (Comic Pages + Classic AU + Modern Interactive Phone Simulator + Music + Comments + Paywall)
**Files:**
- Create: `web_app/app/(reader)/read/[seriesId]/[episodeId]/page.tsx`
- Create: `web_app/components/reader/classic-au-renderer.tsx`
- Create: `web_app/components/reader/modern-phone-player.tsx`
- Create: `web_app/components/reader/comment-drawer.tsx`
- Create: `web_app/components/reader/music-player-bar.tsx`

**Features (100% Parity with `reading_screen.dart` & `modern_phone_player.dart`):**
1. **Paywall & Unlock Flow**: If episode is locked (`is_locked: true`), displays coin price, user wallet balance, and 1-click Unlock button (`POST /reader/episodes/:id/unlock`).
2. **Mode A - Image Comic Reader**: Vertical webtoon scroll or Paged horizontal mode, automatic window prefetching of next 2 pages, local reader brightness toggle (Dark/Light), reading progress sync (`POST /reader/series/:id/episodes/:epId/progress` + `/track/read` debounced).
3. **Mode B - Classic AU Script Renderer (`ClassicAuRenderer`)**: Renders `chat` (WhatsApp/iMessage left/right bubbles with character avatars & timestamps), `tweet` (X/Twitter post card with handle, verified badge, retweets/likes), `narasi` (editorial narrative block), and `image` blocks.
4. **Mode C - Modern Interactive Phone Simulator (`ModernPhonePlayer` FSM)**:
   - Interactive phone bezel with `Lockscreen` (story clock, story date, custom wallpaper) -> `Passcode` screen (PIN keypad, clue banner, server verification via `/verify-passcode`) -> `Homescreen` with app icons (`Messages`, `Instagram`, `Notes`, `Photos`, `Safari` Checkpoint switcher).
   - Interactive Checkpoint Scene Player (`chat` bubbles, `IncomingCall` overlay with Accept/Decline, `EndingBlackout` cinema screen, `narasi` overlay).
5. **Background Music Player (`MusicPlayerBar`)**: Floating HTML5 audio player when episode has `music_url`, with play/pause, progress scrubber, and mute.
6. **Engagement Toolbar & Comment Drawer**: Episode Like toggle, Prev/Next episode navigation, slide-over Comment Drawer (nested/paginated comments, like comment, delete own comment, report comment).

### Task 9: Reader Library, Leaderboard, Wallet/Top-Up, Missions, Badges, Notifications & Settings
**Files:**
- Create: `web_app/app/(reader)/library/page.tsx`
- Create: `web_app/app/(reader)/leaderboard/page.tsx`
- Create: `web_app/app/(reader)/profile/page.tsx`
- Create: `web_app/app/(reader)/wallet/page.tsx`
- Create: `web_app/app/(reader)/missions/page.tsx`
- Create: `web_app/app/(reader)/badges/page.tsx`
- Create: `web_app/app/(reader)/notifications/page.tsx`
- Create: `web_app/app/(reader)/settings/page.tsx`

**Features:**
- **Library (`/library`)**: On-demand lazy sub-tabs: `Riwayat Baca`, `Tersimpan (Bookmark)`, `Episode Terbuka (Unlocked)`, `Koleksi` (create/delete collection, manage series inside collection).
- **Leaderboard (`/leaderboard`)**: On-demand lazy sub-tabs: `Top XP`, `Top Supporter`, `Top Author` + My Rank card + Active Season countdown + Ranking Guide modal.
- **Wallet & Top-Up (`/wallet`)**: Coin & XP overview, Tier Progress bar & benefits, Daily Reward claim, Top-Up Packages grid, Create Top-Up Order & upload payment proof (`POST /topup/:orderId/proof`), Transaction & Top-Up History.
- **Missions (`/missions`) & Badges (`/badges`)**: Progress bars, Claim single mission, Claim All missions, Badge showcase with Pin/Unpin badge to profile.
- **Notifications (`/notifications`) & Settings (`/settings`)**: Mark read, Mark all read, Clear notifications, Notification Preferences toggles, Profile Editor (avatar upload, name, bio), Theme Preset & Accent Color picker, My Comments history, My Reports history, Help Center.

---

## Phase 5: Author Studio Experience (100% Feature Parity)

### Task 10: Author Dashboard, Series CRUD & Episode Management
**Files:**
- Create: `web_app/app/author/dashboard/page.tsx`
- Create: `web_app/app/author/series/page.tsx`
- Create: `web_app/app/author/series/[id]/episodes/page.tsx`

**Features:**
- **Author Dashboard**: KPI cards (Series, Episodes, Views, Likes), Author Tier progress & requirements card, Author Pro status banner, Custom Banner upload/delete, Recent Series list.
- **Series Management**: Filter tabs (`Semua`, `Published`, `Draft`), Create/Edit Series modal/drawer (Cover upload, Title, Synopsis, Genres multi-select, Age Rating, AU Type `classic` vs `modern`, Characters list), Publish & Delete Series.
- **Episode Management**: Create/Edit Episode (Title, Episode Number, Coin Price, Early Access, Background Music upload), Publish/Delete Episode, direct launch buttons into **Page Editor**, **Classic AU Studio**, or **Modern AU Studio**.

### Task 11: AU Builder Hub, Page Editor, Classic AU Studio & Modern AU Studio
**Files:**
- Create: `web_app/app/author/builder/page.tsx`
- Create: `web_app/app/author/episodes/[id]/pages/page.tsx`
- Create: `web_app/app/author/episodes/[id]/classic-studio/page.tsx`
- Create: `web_app/app/author/episodes/[id]/modern-studio/page.tsx`

**Features:**
- **AU Builder Hub (`/author/builder`)**: Quick studio launcher across all author series + Author Guide.
- **Comic Page Editor (`/author/episodes/[id]/pages`)**: Upload limits badge (`/author/uploads/limits`), multi-file image upload (`POST /author/uploads/media` -> `POST /author/episodes/:id/pages`), drag/button page reorder (`PATCH /author/episodes/:id/reorder`), delete page, attach episode background music.
- **Classic AU Studio (`/author/episodes/[id]/classic-studio`)**:
  - Split-screen desktop / tabbed mobile editor: Left panel for Character Manager (`name`, `handle`, `avatar` upload) & Block Sequence Editor (`chat`, `tweet`, `narasi`, `image` with media upload, move up/down, duplicate, delete); Right panel for **Live Real-Time Preview** (`ClassicAuRenderer`).
  - Save Draft (`PATCH /author/episodes/:id`) & Publish (`POST /author/episodes/:id/publish`).
- **Modern AU Studio (`/author/episodes/[id]/modern-studio`)**:
  - 4-Tab Studio matching `modern_studio_screen.dart` 100%:
    1. **Phone Lockscreen & Passcode**: `story_clock`, `story_date`, `wallpaper_url` (with upload), `passcode`, `passcode_clue`, app active/locked toggles (`messages`, `instagram`, `notes`, `photos`, `safari`).
    2. **Phone Apps Content**: Instagram Posts editor (image upload, caption, likes), Notes editor (title, body), Photos gallery manager.
    3. **Checkpoints & Scenes**: Multi-checkpoint manager with linear scene blocks (`chat`, `call` incoming call simulation, `blackout` ending, `narasi`).
    4. **Interactive Live Phone Test Rig**: Full `ModernPhonePlayer` interactive simulator right inside the studio.
  - Save Draft (`phone_config` + `au_script`) & Publish Episode.

### Task 12: Author Analytics, Author Pro Subscription & Withdrawals
**Files:**
- Create: `web_app/app/author/analytics/page.tsx`
- Create: `web_app/app/author/pro/page.tsx`
- Create: `web_app/app/author/withdrawals/page.tsx`

**Features:**
- **Author Analytics**: Overview stats, 7d/30d Views & Reads SVG trend chart, Top Series ranking, Top Episodes ranking, CSV/JSON Export download (`/author/analytics/export`).
- **Author Pro (`/author/pro`)**: Eligibility checklist, Pro perks showcase (Modern Studio unlock, revenue share boost, badge), 1-click Subscribe (`POST /author/pro/subscribe`).
- **Withdrawals (`/author/withdrawals`)**: Withdrawable balance, Bank/E-Wallet withdrawal request form (`POST /author/withdrawals`), Withdrawal history table with status badges.

---

## Phase 6: Verification, Build & Local Deployment

### Task 13: End-to-End Verification & Local Server Launch
**Actions:**
1. Run `go test ./middleware/...` and rebuild `aureader.exe` in `backend_golang`, restarting the backend on `127.0.0.1:8080`.
2. Run `npm run build` in `web_app` to verify zero TypeScript or Next.js build errors.
3. Start `web_app` on `http://localhost:3001` alongside `web_admin` (`http://localhost:3000`) and Go backend (`http://127.0.0.1:8080`).
4. Verify security headers, rate-limit buckets, HttpOnly cookie BFF flow, and responsive UI across Reader and Author flows.

