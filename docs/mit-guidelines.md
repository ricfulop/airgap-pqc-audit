# Guidance for MIT Labs, Research Groups & Campus Projects

This guide adapts `airgap-pqc-audit` for MIT engineering teams, research labs, student projects, and spinouts.

---

## 1. Prioritize Long-Lived Research & Regulated Data First (P0)

Unlike commercial web apps whose session tokens expire in hours, MIT projects often handle data that must remain confidential for **10–30+ years**:
- **IRB / clinical / human-subjects / HIPAA / genomic data**
- **Sponsored research, export-controlled (ITAR/EAR), or defense-funded datasets**
- **Unpublished IP, patent disclosures, and proprietary model weights**

**Why this matters:** Anything transmitted over non-PQC TLS or encrypted at rest with classical asymmetric keys (`age`/X25519, PGP/RSA, P-256 KMS wrapping) is exposed to **harvest-now, decrypt-later** collection today. Audit those data paths first.

---

## 2. Know What MIT IS&T Owns vs. What Your Lab Owns

Do not waste time trying to replace campus-managed infrastructure in your app repo—log it in Section 4 (`Out-of-repo dependencies`) and coordinate with IS&T or your DLC sysadmins:

| Usually Managed Centrally (Track in Section 4) | Usually Managed by Your Lab / Repo (Audit & Fix) |
| --- | --- |
| MIT Touchstone / Shibboleth / Kerberos / campus OIDC IdP | App-level JWT signing (`ES256`/`RS256`), session cookies, API keys |
| Campus network / central CDN / central cert issuance | Lab-run Nginx/Caddy/Traefik/Envoy reverse proxies & TLS configs |
| Shared institutional clusters (e.g., SuperCloud / Engaging login infra) | Lab SSH keys, `authorized_keys`, deploy keys, `age`/`SOPS`/GPG secrets |
| Enterprise cloud org roots | Lab AWS/GCP/Azure KMS keys, Terraform/K8s manifests, Docker base images |

---

## 3. Keep Audit Reports Out of Lab GitHub Orgs

Many MIT lab repositories are public or become public upon paper publication.
- **Never commit** `pqc-prescan.sh` outputs or AI audit reports to GitHub (even in private repos—they often get flipped to public at publication time).
- Store completed audit reports in a **restricted lab folder** (e.g., private MIT Dropbox/SharePoint/Drive restricted to PI + leads) and create minimal, redacted issues for individual fixes.
- If the pre-scanner flags a **committed private key** (`.pem`, `.key`, `id_ed25519`), rotate the key immediately—removing it from a later commit does not erase it from Git history.

---

## 4. Safe Defaults for New MIT Projects (Starting Today)

If you are spinning up a new lab service or spinout codebase:
1. **Use current runtimes** that ship hybrid ML-KEM TLS 1.3 out of the box (e.g., Go 1.24+, OpenSSL 3.5+, up-to-date BoringSSL/rustls).
2. **Put Cloudflare / AWS CloudFront / modern LB in front** with TLS 1.3 + hybrid ML-KEM enabled.
3. **Avoid hardcoding 256-bit ECC** (`P-256`, `X25519`, `Ed25519`) in new long-lived key hierarchies; where PQC isn't yet available in your library, prefer **P-384** or **RSA-3072+** as an interim stopgap and store an explicit `algorithm` / `key_version` field alongside every key/signature for crypto-agility.
4. **Never store raw signatures in tiny fixed-width DB columns** (`VARCHAR(255)`) or large signed tokens inside browser cookies.
