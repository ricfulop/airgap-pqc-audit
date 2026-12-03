# Verifiable PQC Migration & Encrypted Vault Workflows

How engineering teams and coding agents can move from a read-only `airgap-pqc-audit` inventory to **provably safe, zero-downtime PQC migrations**—and store audit history securely in an encrypted vault.

---

## 1. Using Coding Agents Safely for PQC Migration

A coding agent (e.g., Claude Fable 5.2 / Opus 5.5, GPT-6.2 Astra, Gemini 4 Neon under ZDR terms) can consume the structured **CycloneDX CBOM / JSON attestation** exported by `airgap-pqc-audit` to execute migrations—provided it follows a strict **audit → pre-flight → verifiable patch → human review** loop:

1. **Feed structured findings, not raw guesses:** Export `airgap-pqc-attestation.json` (or run `scripts/pqc-prescan.sh`) so the agent works from exact `file:line` and tier (`P0`–`P3`) records.
2. **Run [`prompts/pqc-migration-preflight.md`](../prompts/pqc-migration-preflight.md) per finding:** Require the agent to prove callers, DB column widths, cookie/header budgets, and dual-accept rollout order before editing code.
3. **Restrict changes to one surface per PR:** Never mix TLS config, JWT rotation, and KMS key changes in a single PR.

---

## 2. Verifiable Code Execution & Formal Proofs (Beyond Unit Tests)

Standard unit tests only check the few paths a developer remembered to write. For high-stakes cryptographic migrations (where an edge case can brick active sessions or permanently corrupt encrypted records), pair AI-drafted patches with **independent formal verification and differential equivalence checks**:

| Verification Layer | What It Proves Before Merge | Practical Tools |
| --- | --- | --- |
| **State-Machine / Rotation Invariants** | Key rollover and dual-accept transitions can never enter a bricked state (e.g., *no legacy ciphertext is orphaned before re-encryption completes*; *no active session is rejected mid-rollout*). | **TLA+** (TLC model checker) |
| **Functional & Round-Trip Equivalence** | Old and new crypto/serialization paths produce identical decrypted plaintexts across historical ciphertexts and edge-case inputs; no silent truncation. | Differential fuzzing (`cargo-fuzz`, Go `testing.F`), property tests (`proptest`, `Hypothesis`) |
| **Bounded Size & Memory-Safety Proofs** | Proves `encoded_size(ML-KEM / ML-DSA) <= db_column_max` and `<= cookie_limit` (or statically rejects cookie placement), with zero buffer overflows in native wrappers. | **Kani** / **Verus** (Rust), **CBMC** (C/C++), compile-time schema assertions |
| **Standard Test Vectors** | Confirms ML-KEM (FIPS 203) and ML-DSA (FIPS 204) implementations match official NIST test vectors. | **NIST ACVP** Known-Answer Test (KAT) vectors |
| **Live Protocol Fallback Verification** | Proves staging/prod negotiates `X25519MLKEM768` **and** still accepts classical fallback for older clients. | [`scripts/check-tls-pqc.sh`](../scripts/check-tls-pqc.sh), `testssl.sh` |

**Key principle:** Let the AI draft both the migration diff *and* the verification harness, then let an **independent deterministic verifier** (compiler, SMT/model checker, differential fuzzer, KAT suite) gate the merge.

---

## 3. Encrypted Vault Storage & Baseline Diffing

Audit reports are sensitive security artifacts—**never commit them to Git**. Instead, track remediation history in an encrypted vault outside your repository:

### Option A — Built-In Offline `.pqcvault` (Web Scanner)
- Inside the [offline web scanner](https://ricfulop.github.io/airgap-pqc-audit/), click **Save Encrypted Vault (`.pqcvault`)** to encrypt your redacted scan locally using browser WebCrypto **AES-256-GCM + PBKDF2-SHA256 (600,000 iterations)**.
- On future scans, click **Compare with Previous `.pqcvault`** to decrypt your baseline locally and view exact **Resolved / New / Unchanged** burn-down counts.

### Option B — `cbash` Vault Integration (CLI & Team Workflows)
- If your team uses **`cbash`** with its built-in encrypted vault, store `scripts/pqc-prescan.sh` outputs, `airgap-pqc-attestation.json` files, and remediation baselines directly inside your **`cbash` vault** instead of plaintext files on disk.
- **PQC check on the vault itself:** Verify that your vault encrypts at rest with **AES-256-GCM** (or XChaCha20-Poly1305) and a strong memory-hard KDF (Argon2id) or hybrid ML-KEM key wrapping, rather than classical-only 256-bit ECC wrapping.

---

## 4. Machine-Readable CycloneDX CBOM & Readiness Attestations

The web scanner exports `airgap-pqc-attestation.json`, containing:
- Standard **CycloneDX 1.6** metadata and cryptographic component inventory (redacted of secrets, account IDs, ARNs, and private IPs)
- Tier counts (`P0`–`P3`, committed private keys) and scan timestamp
- Ready for **coding agents**, **CI regression gates**, **multi-repo fleet rollups**, and **SOC 2 / EO 14412 / NIST IR 8547** vendor questionnaires.
