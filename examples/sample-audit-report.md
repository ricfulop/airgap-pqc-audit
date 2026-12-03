# Sample PQC Audit Report (Fictional Repo: `acme-research-portal`)

> This is a **fictional, redacted example** showing what a clean, ticket-ready output from [`prompts/pqc-audit.md`](../prompts/pqc-audit.md) looks like. **Never commit real reports to a repository.**

---

## 0. Summary
- **Committed non-test private keys:** None found.
- **Top 5 highest-priority actions:**
  1. **[P0]** Upgrade `Dockerfile:1` (`golang:1.22` -> `golang:1.24+`) and remove hardcoded `CurvePreferences` in `internal/server/tls.go:42` so TLS 1.3 negotiates hybrid `X25519MLKEM768`.
  2. **[P0]** Update `infra/terraform/alb.tf:19` from `ELBSecurityPolicy-2016-08` to a TLS 1.3 hybrid-PQC policy.
  3. **[P0]** Plan re-encryption of long-lived clinical dataset secrets in `.sops.yaml:4` (currently wrapped with `age` `X25519` only; 20-year IRB retention).
  4. **[P1]** Rotate deploy SSH key in `.github/workflows/deploy.yml:31` and enable OpenSSH 9.9+ `mlkem768x25519-sha256` on bastion.
  5. **[P1]** Widen `users.public_key` column (`VARCHAR(255)` -> `TEXT`) and add `key_algorithm` column in `db/migrations/` before migrating `ES256` auth tokens.
- **Counts:** `P0: 3` | `P1: 2` | `P2: 1` | `P3: 2` | `Unverified: 2`

## 1. Runtime & TLS Baseline
- **Go:** `1.22.5` (`go.mod:3`, `Dockerfile:1`) — explicit `CurvePreferences: []tls.CurveID{tls.CurveP256}` in `internal/server/tls.go:42` restricts TLS to `P-256` only.
- **JWT library:** `go.mod:github.com/golang-jwt/jwt/v5@v5.2.1` — configured with `ES256` (`internal/auth/jwt.go:28`). Hybrid/ML-DSA support: `Unverified`.
- **Container OpenSSL:** Base image `debian:bookworm-slim` (`Dockerfile:12`) — exact OpenSSL version `Unverified` from local files.

## 2. Asymmetric Crypto Inventory

| Tier | Location | Primitive & Curve/Size | Role | Protects & Lifetime | Target Replacement | Action | Migration Hazards |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **P0** | `infra/terraform/alb.tf:19` | TLS 1.2 default (`ELBSecurityPolicy-2016-08`, `P-256`/`RSA-2048`) | key-exchange / transport | Patient upload API traffic (20-year confidentiality) | Hybrid ML-KEM (`X25519MLKEM768`) | enable hybrid PQC | Verify legacy hospital clients support TLS 1.3 fallback |
| **P0** | `internal/server/tls.go:42` | `ECDH P-256` (hardcoded `CurvePreferences`) | key-exchange / mTLS | Internal API-to-worker traffic (long-lived research data) | Hybrid ML-KEM (`X25519MLKEM768`) | upgrade runtime/TLS | Bump Go to 1.24+ and remove `CurvePreferences` override |
| **P0** | `.sops.yaml:4` | `age` (`X25519`) | secrets-at-rest | Encrypted study configs & DB credentials (10+ yrs) | Hybrid PQC / KMS envelope | interim move to P-384 or RSA-3072+ / KMS | Keep old key decrypt-only until all files re-encrypted |
| **P1** | `internal/auth/jwt.go:28` | `ECDSA P-256 / ES256` | signature/auth | User session JWTs (stored in `HttpOnly` cookie, 24 h) | `ML-DSA` (or `ES384` interim) | interim move to P-384 | **4 KB browser cookie limit** — ML-DSA JWT will overflow cookie; switch to opaque session ID first |
| **P1** | `infra/terraform/kms.tf:14` | `ECC_NIST_P256` (KMS key `...a9f2`) | signature/auth | Audit log signing (7-year retention) | `ML-DSA` or `ECC_NIST_P384` interim | interim move to P-384 | Dual-verify old `kid` for historical audit logs |
| **P2** | `internal/webhooks/stripe.go:19` | External HMAC / TLS (`RS256` OIDC) | signature/auth | Inbound billing webhooks | External vendor roadmap | blocked on external party | Do not enforce PQC unilaterally |

## 3. Legacy Symmetric / Hash Cleanup (P3)
- `internal/cache/etag.go:15` — `MD5` used for HTTP ETag cache key (**benign non-security use**; low priority).
- `internal/crypto/legacy.go:63` — `AES-128-GCM` used for local export archive encryption (**security use** -> migrate to `AES-256-GCM` with versioned header).

## 4. Out-of-Repo Dependencies
- **CDN / Edge TLS:** Cloudflare zone for `portal.example.org` (verify TLS 1.3 + hybrid ML-KEM on both edge and origin).
- **KMS:** AWS KMS in account `****4821` (key ARN ending `...a9f2`).
- **IdP / SSO:** Institutional OIDC provider (`idp.example.edu`).
- **Managed DB:** AWS RDS PostgreSQL TLS policy (`rds-ca-rsa2048-g1`).
- **Bastion:** Internal SSH bastion `10.x.x.***` (verify OpenSSH 9.9+ `mlkem768x25519-sha256`).

## 5. Unverified – Needs Check & Test Fixtures
- **Unverified:**
  - Exact OpenSSL version inside `debian:bookworm-slim` (`Dockerfile:12`).
  - Whether `golang-jwt/jwt/v5@v5.2.1` has ML-DSA support planned.
- **Test fixtures (excluded from main table):** `test/fixtures/localhost.crt` and `test/fixtures/localhost.key` (self-signed `RSA-2048` used only in `server_test.go`).
