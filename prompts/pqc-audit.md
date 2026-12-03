# Read-Only Post-Quantum Cryptography (PQC) Audit Prompt

Copy and paste the prompt below into a **trusted, Zero-Data-Retention (ZDR) / Enterprise** coding agent session pointed at your repository.

> **Before you run this:**
> - Read the [Model Security Warning](../README.md#model-security-warning) in `README.md`.
> - Work in a **clean, credential-free clone or git worktree** per [docs/isolated-upgrade-workflow.md](../docs/isolated-upgrade-workflow.md).
> - **Never** commit the generated report into a repository. Store it in a restricted security workspace.
> - **Do not** immediately edit code from the audit output—run the [Pre-Flight Bricking Check](./pqc-migration-preflight.md) and read the [Safe Migration Playbook](../docs/safe-migration-playbook.md) first.

---

```text
Read-only. Do not modify files, create files inside the repository, run migrations, or open PRs. Output Markdown in chat only (no preamble).

Audit every place this repository relies on asymmetric cryptography (RSA, ECC/ECDSA/ECDH/EdDSA/X25519/secp256k1, Diffie-Hellman) across:
- application code, including cloud KMS/HSM calls (e.g., AWS KMS KeySpec/SigningAlgorithm, GCP/Azure key algorithms)
- TLS and mTLS configs: Terraform, Kubernetes, Helm, Nginx, Envoy, service mesh, CI/CD
- secrets-at-rest & encryption tools: SOPS, age, SealedSecrets, Vault transit, PGP/GPG encrypted files
- SSH: known_hosts, authorized_keys, deploy keys, SSH CA configs
- signing: JWT/JOSE, Sigstore/cosign, GPG commit/package signing, code-signing and firmware-signing certs
- key and cert files (.pem, .crt, .key, .p12, .jks, .pub)
- direct and transitive crypto/JWT/TLS/SSH dependencies in lockfiles and Dockerfiles

Verification, redaction & hygiene rules:
- Exact citations only: Every finding must cite the exact `file:line` or `lockfile:package@version` you actually read. Never guess line numbers, versions, or defaults.
- No outbound network: Do not fetch external URLs or send repository details to external services during this audit. If you cannot confirm something from local repo files alone—including a library version's default TLS groups or hybrid ML-KEM support—place it in "Unverified – needs check" rather than guessing.
- Redaction: Mask cloud account IDs, full KMS/HSM ARNs (keep only the last 4 characters), and internal bastion IPs/hostnames. Never output private key material, raw tokens, or certificate bodies.
- Safe key/cert inspection: Inspect actual `.pem`/`.crt`/`.pub` files with read-only metadata commands (e.g., `openssl x509 -noout -text`, `ssh-keygen -lf`) to confirm exact curve/key size and expiry without printing private keys.
- Test/docs/vendor filtering: Exclude test/mock/example keys, certs, documentation prose (`.md`, `.txt`, `.rst`), and vendored/`node_modules` source (except lockfiles) from the main table. Summarize excluded test fixtures briefly at the end, and flag immediately at the top if any non-test private key appears committed.

Priority tiers (use these exact labels throughout):
- P0: Long-lived encrypted data / key exchange (harvest-now-decrypt-later) and internet-facing TLS without hybrid PQC
- P1: 256-bit ECC (`P-256`, `X25519`, `Ed25519`, `secp256k1`) in production auth, signing, SSH, KMS, secrets-at-rest, or roots of trust
- P2: Larger ECC (`P-384+`) / RSA (`2048+`) signatures and ecosystem-blocked interop
- P3: Legacy symmetric/hash cleanup (`SHA-1`, `MD5`, `AES-128`, `3DES`, `RC4`, ECB mode)

0. Summary (top of report):
- Any committed non-test private keys (or state "None found")
- Top 5 highest-priority actions (ordered P0 -> P1 -> P2)
- Count of production findings by tier (`P0`, `P1`, `P2`, `P3`) and count of `Unverified` items

1. Runtime & TLS baseline:
List the exact language runtime, OpenSSL/BoringSSL/TLS library, and JWT/SSH/signing library versions found. For each, note any TLS groups, signature algorithms, or hybrid ML-KEM settings explicitly configured in the repo; mark default-group or ML-KEM support as `Unverified` unless directly confirmed in local files/vendored headers.

2. Asymmetric crypto inventory table (ordered P0 -> P1 -> P2), with columns:
- Tier (`P0` / `P1` / `P2`)
- Location (`file:line` or `lockfile:package@version`)
- Primitive & exact curve/key size (e.g., `ECDSA P-256 / ES256`, `X25519`, `Ed25519`, `RSA-2048`, `DH-2048`, or `runtime default: <resolved value>`)
- Role (`key-exchange/encryption` vs. `signature/auth` vs. `root/firmware/code-signing`)
- What it protects & how long that data must stay confidential or trusted
- Target replacement (`hybrid ML-KEM`, `ML-DSA`, `SLH-DSA / hash-based` for firmware/roots, or `interim P-384 / RSA-3072+`)
- Action (`upgrade runtime/TLS`, `enable hybrid PQC`, `interim move to P-384 or RSA-3072+`, `swap now`, `wait for library/protocol support`, or `blocked on external party`)
- Migration hazards (e.g., DB column lengths, JWT cookie/header size limits, hardcoded alg allowlists, external interop)

3. Legacy symmetric/hash cleanup (P3 — separate table):
Flag `SHA-1` and `MD5` (marking security uses vs. benign checksums/cache keys), `AES-128` that should move to `AES-256`, and any `3DES`/`RC4`/ECB mode if present.

4. Out-of-repo dependencies:
List everything referenced in config, env, or code that lives outside this repo and must be audited separately (CDN/WAF/load-balancer TLS, KMS/HSM, IdP/OIDC/JWT issuers, managed DB TLS, third-party webhook signers, container/artifact registries, SSH bastions), with account IDs/ARNs/IPs redacted.

5. Unverified – needs check & Test fixtures:
- Bullet list of anything that could not be verified from local repo files alone (including runtime/library ML-KEM support to check offline).
- Brief note summarizing excluded test/mock/example keys and certs.

6. Wave-by-Wave Remediation Plan & Re-Scan Loop:
- Group fixes into strict waves: Wave 0 (committed private keys, if any) -> Wave 1 (P0) -> Wave 2 (P1) -> Wave 3 (P2) -> Wave 4 (P3), stating the item count per wave.
- Remind me to work on a clean, credential-free git branch per wave (one surface per PR), verify in staging first, then return to `https://ricfulop.github.io/airgap-pqc-audit/` and click **Re-Scan & Verify Fix** (or re-run `scripts/pqc-prescan.sh` / diff a saved `.pqcvault`) to confirm each wave reaches 0 with zero regressions before moving to the next.
```
