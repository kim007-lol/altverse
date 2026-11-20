# Hot AI provider routing and secret management

Date: 20 November 2026, WIB.
Branch: `kim007-lol/feat/author-studio-cross-platform`.

## Requested result

Admin can add providers and several keys, replace/revoke keys, and inspect
evidence-based health. New configuration is consumed on the next routing
decision without restarting Go, Web, Flutter, or PostgreSQL. An initial code
release adds the supporting schema once; adding another provider/key requires
no manual migration. Author and reader APIs never return a provider secret.

## Execution plan

1. Inspect current provider, job/idempotency boundaries, Admin auth/audit, and
   secret storage. Reproduce any secret-capture defect before fixing it.
2. Add encrypted credential storage, additive bootstrap/migration, live Admin
   CRUD with revision guards, and shared selection leases.
3. Add capability-aware round robin, bounded failover/cooldown, native protocol
   adapters, and safe public-HTTPS outbound transport.
4. Build the Admin provider/key panel with write-only secret fields, health,
   replacement/revocation, and explicit errors. Keep author APIs stable.
5. Integrate Go bootstrap/routes/worker. Run unit, contract, static, real local
   HTTP, and browser tests. Review privacy under failures and concurrency.
6. Record verified results and limitations, create selected commits as
   `kim007-lol`, and stop only owned QC helpers. No production deployment.

## Boundaries and invariants

- Provider API keys are write-only Admin input. They are sent through HTTPS,
  encrypted with randomized authenticated encryption, and never retrieved in
  plaintext by either Admin or author endpoints.
- Cipher key material stays in server configuration. Derivation is separate
  from private story-object encryption; credentials are bound to their record.
- Admin credential requests bypass body audit capture entirely, even when JSON
  is malformed or too long. Other audit JSON redacts sensitive fields; truncated
  or non-JSON bodies are omitted rather than persisted verbatim.
- Provider/query responses, user errors, logs, query/mutation caches, browser
  storage, and URLs must not contain plaintext credentials or encrypted blobs.
- Global Admin auth and role checks remain mandatory. Secret endpoints are
  uncached; writes and probes have bounded request sizes and rate limits.
- A sticky managed-pool setting prevents disabled/deleted Admin keys from
  unexpectedly falling back to an old environment key.
- Selection and short leases are shared in PostgreSQL, not isolated per Go
  process. Revision checks prevent a late error from an old key/configuration
  from marking its replacement invalid.
- A single author job retains its identity and single quota reservation while
  choosing among keys. Provider fallbacks never write the canvas directly.
- Explicit authentication, permission, and rate-limit rejections can choose
  another eligible key. An ambiguous network timeout must not blindly repeat
  a potentially billable generation on another provider.
- Retry hints from providers are respected. Cooldown is different from invalid
  credentials or exhausted quota. Remaining monetary balance is not fabricated.
- Only compatible routes are used for vision and structured-output requests.
  Custom endpoints cannot reach local/private/metadata addresses or redirect a
  credential, including DNS changes between validation and connection.

## Focused threat model

| Boundary | Threat | Required control and verification |
| --- | --- | --- |
| Admin form to API | Plaintext leaks into audit/error caches | No body capture on credential routes; safe error translation; canary leak tests |
| API to database | Plaintext storage or swapped ciphertext | AES-GCM, random nonce, domain-separated key, record-bound AAD, public DTO whitelist |
| Admin API to author | Role bypass or accidental DTO expansion | Auth/AdminOnly, explicit safe DTO, foreign-role and response-body tests |
| Provider endpoint | SSRF, DNS rebinding, redirect credential theft | HTTPS, connection-time public-address checks, no redirects/proxy, localhost only explicit nonproduction QC |
| Concurrent workers | Key overload, stale failure poisons replacement | Atomic claims, bounded leases, per-key concurrency, revision guards |
| Routing retries | Double quota reservation or repeated ambiguous charge | Same durable job/request, bounded distinct attempts, no timeout replay |
| Provider error | Secret echoed by remote or invalid JSON | Parse only known classifications/headers; never expose raw remote bodies |
| Key removal/config update | Stale cached key remains selectable | Read committed live configuration per selection, soft revocation, managed-mode guard |

## Verification evidence to collect

- Unit tests for selection, filtering, concurrency, key replacement, disabled
  pools, malformed provider output, rate-limit/billing/auth classification,
  timeout cancellation, encryption, no secret serialization, and SSRF.
- HTTP on isolated Go/PostgreSQL/Redis with local controlled providers: hot
  add/replace/remove, round robin, rate-limit failover, invalid-key exclusion,
  health updates, author-role denial, and plaintext absence from DB/audit/API.
- Admin desktop/mobile browser CRUD with canary keys, polling, validation,
  revision conflicts, and secret-field clearing. No actual paid keys are used.
- Final Go tests/vet, Web/Admin tests/types/lint/build, and Flutter compatibility
  checks as affected. Report existing warnings and untested provider quality.

## Initial source findings

The original `AdminAudit` middleware copied up to 1,024 bytes of every Admin
mutation into `adm_audit_logs`. Credential CRUD cannot use that behavior.
Three new tests reproduced raw capture, nested secret leakage, and storage of
unparseable/truncated input before the focused middleware fix.

Current implementation work is split among provider engine, data/control plane,
and Admin UI agents; root owns integration, audit hardening, QC, and documentation.

## Completion

All six phases are complete locally. The final evidence and operational limits
are recorded in [the routing handoff](../AI_PROVIDER_ROUTING_HANDOFF_2026-11-20.md).
Observed results: 1,152 Go tests including owned PostgreSQL concurrency/deadlock
coverage; Go vet; 15 Admin tests/types/build/scoped lint; 313 Web tests; 351
Flutter tests/analyzer; nine routing HTTP cases; 13 author HTTP regression cases;
and actual Admin desktop/mobile CRUD without full key echoes.
