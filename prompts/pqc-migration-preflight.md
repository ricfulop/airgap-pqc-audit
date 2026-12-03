# Pre-Flight "Don't Brick Your App" Migration Check Prompt

Run this **read-only** prompt on a specific finding from your audit **before** making any cryptographic change. Its job is to surface every way changing that algorithm could break production, lock out users, or corrupt encrypted data.

Replace `<PASTE FINDING HERE>` with one row from your audit table.

---

```text
Read-only. Do not modify files or run migrations. Output Markdown in chat only.

I am planning to migrate the following cryptographic finding:
<PASTE FINDING HERE>

Before any code or config is changed, perform a blast-radius and bricking-risk check across this repository:

1. Callers & Counterparties:
   - List every producer, consumer, verifier, client, server, mobile/IoT device, or external integration in this repo that touches this key, cert, token, or ciphertext (with exact `file:line`).
   - Identify whether both sides can be updated together or if older clients/data must keep working during a transition window.

2. Size & Format Breakage Check:
   - Compare current key/signature/ciphertext byte sizes against the proposed replacement (e.g., ML-KEM-768/1024, ML-DSA-65/87, P-384, RSA-3072).
   - Check every database schema/migration (`VARCHAR`, `BYTEA`, `TEXT`), HTTP header/cookie (4 KB browser cookie limit, proxy header buffers), JWT/session store, protobuf/JSON validator, and UDP/MTU path that handles this value. Flag anything that will truncate or reject the larger payload.

3. Existing Data & Active Sessions:
   - Will changing this invalidate active user sessions, refresh tokens, webhook verifications, SSH deploy access, or stored encrypted blobs (KMS/SOPS/age/DB columns)?
   - Specify the exact dual-key / dual-accept / re-encryption sequence needed so zero active sessions or stored records are bricked.

4. Rollback Plan & Verification Test:
   - Give the exact step-by-step staged rollout order (Staging -> Canary -> Dual-accept -> Cutover -> Remove legacy).
   - State how to roll back cleanly in <5 minutes if error rates spike.
   - Name the concrete test or check that proves compatibility with both new and legacy peers before touching production.

5. Go / No-Go Verdict & Next-Step Loop:
   - End with one clear verdict: `SAFE TO STAGE`, `NEEDS DUAL-ACCEPT FIRST`, or `DO NOT SWAP YET — BLOCKED ON <reason>`.
   - After the fix is tested in staging and merged, remind the user to return to `https://ricfulop.github.io/airgap-pqc-audit/` (or re-run `scripts/pqc-prescan.sh`), click **Diff vs. Previous `.pqcvault`** to verify this finding is resolved with zero regressions, save a fresh `.pqcvault` baseline, and move to the next remediation wave (`P0 -> P1 -> P2 -> P3`) until all layers are clear.
```
