# Pre-Flight "Don't Brick Your App" Migration Check Prompt

Run this **read-only** prompt on a specific finding from your audit **before** making any cryptographic change. Its job is to surface every way changing that algorithm could break production, lock out users, or corrupt encrypted data.

> **Before editing any code:** Work in a clean, credential-free clone or git worktree with one branch per wave per [`docs/isolated-upgrade-workflow.md`](../docs/isolated-upgrade-workflow.md), and gate merges with deterministic verifiers per [`docs/verifiable-migration.md`](../docs/verifiable-migration.md).

Replace `<PASTE FINDING HERE>` with one row from your audit table.

---

```text
Read-only. Do not modify files or run migrations. Output Markdown in chat only.

I am planning to migrate the following cryptographic finding:
<PASTE FINDING HERE>

Before any code or config is changed, perform a blast-radius and bricking-risk check across this repository (explain findings in plain English and cite exact `file:line`):

1. Workspace & Credential Isolation Check:
   - Confirm the target branch is isolated (not `main`) and flag any local `.env.production`, cloud credentials, or live KMS/DB endpoints that must stay disconnected during development and testing.

2. Callers & Counterparties:
   - List every producer, consumer, verifier, client, server, mobile/IoT device, or external integration in this repo that touches this key, cert, token, or ciphertext (with exact `file:line`).
   - Identify whether both sides can be updated together or if older clients/data must keep working during a transition window.

3. Size & Format Breakage Check:
   - Compare current key/signature/ciphertext byte sizes against the proposed replacement (e.g., ML-KEM-768/1024, ML-DSA-65/87, P-384, RSA-3072).
   - Check every database schema/migration (`VARCHAR`, `BYTEA`, `TEXT`), HTTP header/cookie (4 KB browser cookie limit, proxy header buffers), JWT/session store, protobuf/JSON validator, and UDP/MTU path that handles this value. Flag anything that will truncate or reject the larger payload.

4. Existing Data & Active Sessions:
   - Will changing this invalidate active user sessions, refresh tokens, webhook verifications, SSH deploy access, or stored encrypted blobs (KMS/SOPS/age/DB columns)?
   - Specify the exact dual-key / dual-accept / re-encryption sequence needed so zero active sessions or stored records are bricked.

5. Rollback Plan & Zero-Trust Verification Harness:
   - Give the exact step-by-step staged rollout order (Widen schemas -> Dual-accept / hybrid -> Staging -> Canary -> Cutover -> Remove legacy).
   - State how to roll back cleanly in <5 minutes if error rates spike.
   - Specify the independent deterministic verification check to run before merge:
     * State-machine invariants (`TLA+`) for dual-accept key rollover / session continuity on critical auth or KMS paths,
     * Differential fuzzing or property tests proving historical ciphertexts decrypt identically with zero truncation,
     * Bounded size and memory-safety proofs (`Kani` / `Verus` for Rust, `CBMC` for C/C++, or compile-time/migration schema assertions) proving keys/signatures fit DB columns and stay under 4 KB cookies,
     * NIST ACVP Known-Answer Test (KAT) vectors for ML-KEM / ML-DSA and `scripts/check-tls-pqc.sh --strict` against staging for TLS endpoints.

6. Go / No-Go Verdict & Re-Scan Loop:
   - End with one clear verdict: `SAFE TO STAGE`, `NEEDS DUAL-ACCEPT FIRST`, or `DO NOT SWAP YET — BLOCKED ON <reason>`.
   - After the fix is tested in staging and merged, remind the user to return to `https://ricfulop.github.io/airgap-pqc-audit/` and click **Re-Scan & Verify Fix** (or re-run `scripts/pqc-prescan.sh` / diff a saved `.pqcvault` under Advanced) to compare detected patterns and check scan coverage. Confirm the fix through staging and representative client tests before moving to the next wave (`Wave 0 Keys -> Wave 1 P0 -> Wave 2 P1 -> Wave 3 P2 -> Wave 4 P3`).
```
