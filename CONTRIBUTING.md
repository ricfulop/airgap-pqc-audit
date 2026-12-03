# Contributing to `airgap-pqc-audit`

Contributions from engineers, security teams, and MIT labs are welcome!

## High-Impact Ways to Contribute
1. **Stack & runtime guides** (`docs/stack-readiness.md`) — add verified minimum versions, hybrid ML-KEM defaults, and footguns for languages, proxies, and cloud services.
2. **Pre-scanner improvements** (`scripts/pqc-prescan.sh` & `scripts/check-tls-pqc.sh`) — keep scripts strictly **read-only**, **zero-dependency** (POSIX/bash + optional `rg`/`openssl`/`ssh-keygen`), and passing `shellcheck`.
3. **Anti-bricking lessons** (`docs/safe-migration-playbook.md`) — share real-world migration gotchas (with sensitive details redacted) so other teams avoid outages.
4. **Prompt refinements** (`prompts/`) — tighten precision, reduce false positives, and keep prompts concise.

## Safety Rules for PRs & Issues
- **Never** commit real audit reports, private keys, certificates, KMS ARNs, or internal hostnames.
- **Never** add outbound network calls to `scripts/pqc-prescan.sh`.
- Run `bash -n scripts/*.sh` (and `shellcheck scripts/*.sh` if installed) before opening a PR.

---

Written with ♡ by **Ric Fulop** at MIT Center for Bits and Atoms and General Flash from Cambridge, MA 🇺🇸. Stay frosty.
