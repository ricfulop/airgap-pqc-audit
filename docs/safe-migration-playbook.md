# Safe PQC Migration Playbook ("Don't Brick Your App")

Rushing a cryptographic swap without a rollout plan causes outages faster than any adversary. **Read this before changing a single algorithm in production.**

---

## The Golden Rule: Never Do a Flag-Day Swap

Every cryptographic change that crosses a network, database, or client boundary must follow this sequence:

```text
1. Inventory (read-only)
   -> 2. Widen storage / headers / parsers (backward-compatible)
      -> 3. Deploy dual-accept / hybrid negotiation (verifiers & servers accept BOTH old and new)
         -> 4. Roll out new keys/algorithms in staging -> canary -> prod
            -> 5. Monitor handshake, auth, and decryption errors
               -> 6. Re-encrypt long-lived data at rest (if applicable)
                  -> 7. Deprecate & remove legacy algorithm only after 0 legacy traffic
```

---

## Why PQC Breaks Apps: Key & Signature Size Explosion

Post-quantum keys, ciphertexts, and signatures are **10× to 70× larger** than classical ECC:

| Primitive | Public Key | Signature / Ciphertext | Typical Breakage |
| --- | ---: | ---: | --- |
| **X25519** (classical KEX) | 32 B | 32 B | Baseline |
| **ECDSA P-256 / Ed25519** (classical sig) | 32–65 B | 64 B | Baseline |
| **P-384** (interim ECC) | 97 B | 96 B | Usually safe; check strict regex/length checks |
| **RSA-3072** (interim RSA) | ~384 B | 384 B | Slower signing; check small DB columns |
| **ML-KEM-768** (FIPS 203 KEX) | 1,184 B | 1,088 B | TLS ClientHello > 1 TCP MSS (middlebox/firewall drops) |
| **ML-KEM-1024** (CNSA 2.0 KEX) | 1,568 B | 1,568 B | Same as above + larger handshake buffers |
| **ML-DSA-65** (FIPS 204 sig) | 1,952 B | 3,309 B | **Breaks 4 KB browser cookies**, `VARCHAR(255)`/`VARCHAR(1024)`, JWT headers |
| **ML-DSA-87** (CNSA 2.0 sig) | 2,592 B | 4,627 B | **Guaranteed to exceed 4 KB cookie limit** once base64url-encoded (~6.2 KB) |
| **SLH-DSA** (hash-based sig) | 32–64 B | 7,856–49,856 B | Firmware/boot partitions only—never use for high-frequency tokens |

---

## Bricking Danger Matrix (Warn Yourself Before Touching Prod)

| Surface | How Teams Brick It | How to Migrate Safely |
| --- | --- | --- |
| **Internet TLS / CDN / Load Balancers** | Enabling pure ML-KEM (no fallback) or breaking buggy corporate middleboxes that drop multi-packet TLS ClientHellos. | Use **TLS 1.3 + Hybrid ML-KEM** (`X25519MLKEM768`) with classical fallback enabled. Test with `curl` / browser matrix + staging traffic before enabling globally. |
| **JWTs & Session Cookies** | Switching `ES256`/`RS256` to `ML-DSA` pushes JWTs past the **4 KB browser cookie limit** or Nginx `large_client_header_buffers` (8 KB), silently logging out every user. | Keep opaque session IDs in cookies (store claims server-side) or keep `RS256`/`ES384` interim for JWTs until JOSE PQC specs stabilize. Always support **multiple JWKS `kid`s** during key rotation. |
| **Database Columns & Schemas** | Storing public keys, certs, or signatures in `VARCHAR(255)` or fixed-width columns—writes fail or silently truncate. | Run a backward-compatible schema migration (`TEXT` / `BYTEA` / `VARBINARY`) **and** add an `algorithm` / `key_version` column before rotating keys. |
| **Encrypted Data at Rest (KMS / SOPS / `age` / DB)** | Rotating or deleting the old key before re-encrypting existing blobs makes historical data **permanently unreadable**. | Keep old decryption keys active (decrypt-only). Encrypt new writes with the new key, run a background re-encryption job with checksum verification, and only disable the old key after verifying zero remaining legacy ciphertexts. |
| **SSH & CI/CD Deploy Keys** | Disabling `ssh-ed25519` or `ecdsa-sha2-nistp256` in `sshd_config` before updating every bastion, CI runner, and GitHub deploy key locks everyone out. | Add new keys (`authorized_keys` / SSH CA) first, verify login from a second terminal **without closing your active session**, update all CI/automation, then remove old keys. |
| **mTLS / Service Mesh / Internal gRPC** | Changing cipher/group policy on servers before older sidecars/clients support it breaks internal RPCs. | Upgrade runtimes/sidecars first (e.g., Go 1.24+, OpenSSL 3.5+, modern Envoy/rustls), enable hybrid groups as preferred (not required), verify metrics, then tighten policy. |
| **Mobile Apps, IoT & Embedded Firmware** | Shipping a new server cert/signing key when old mobile builds or hardware devices have **pinned public keys / root certs** or cannot verify PQC signatures. | Check for cert/key pinning in mobile/IoT code first. Never revoke a pinned root until a dual-pinned app/firmware update has reached >99% of active devices. |
| **Third-Party Webhooks & OIDC/SSO** | Changing your signature/TLS expectations unilaterally breaks inbound webhooks (Stripe, GitHub, etc.) or SSO login (Okta, Entra, MIT Touchstone). | Track external counterparties in Section 4 of your audit. Do not enforce PQC on external integrations until the vendor publishes support and a migration window. |

---

## Pre-Change Checklist (Every Single Migration PR)

Before merging any crypto migration PR, verify all five:

- [ ] **Ran `prompts/pqc-migration-preflight.md`** on this exact finding and got `SAFE TO STAGE` or completed the required `DUAL-ACCEPT` prerequisite.
- [ ] **Dual-accept verified:** Consumers/verifiers accept both old and new algorithms simultaneously during rollout.
- [ ] **Size budget checked:** DB columns, HTTP headers, cookies, proxies, and validators handle the new key/signature/ciphertext size with headroom.
- [ ] **Tested in staging with real clients:** Verified both upgraded and legacy clients (including mobile/CLI/older browsers if applicable).
- [ ] **5-minute rollback documented:** You know the exact config toggle or revert commit to restore service if error rates climb.
