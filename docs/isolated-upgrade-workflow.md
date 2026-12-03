# Run a PQC upgrade in an isolated workspace

This guide shows how to isolate your code, credentials, coding agent, and staging environment during a post-quantum cryptography (PQC) upgrade.

Cloning a repository isolates files on disk. Isolating credentials, network egress, and deployment permissions protects your live service.

## Prerequisites

- Git 2.30 or newer
- Docker, Podman, or a disposable VM if you run local or open-weight coding agents
- A staging environment that mirrors your production proxy, database column types, and HTTP header limits
- Separate test credentials and synthetic data for staging

## 1. Create a clean clone and one branch per wave

Never edit your primary working checkout or commit directly to `main` during a cryptographic upgrade. Create a fresh clone or a dedicated git worktree with one branch for each wave in [README.md](../README.md).

### Option A. Fresh clone in a clean directory

```bash
git clone --origin origin https://github.com/your-org/your-repo.git ~/pqc-sandbox/your-repo
cd ~/pqc-sandbox/your-repo
git checkout -b pqc/wave1-tls
```

### Option B. Dedicated git worktree

Use a worktree when your repository is large and you want to reuse the local Git object store without sharing untracked `.env` files.

```bash
cd /path/to/your-repo
git fetch origin
git worktree add -b pqc/wave1-tls ../your-repo-pqc-wave1 origin/main
cd ../your-repo-pqc-wave1
```

Confirm that no local secret files exist in the new directory before opening it in an IDE or coding agent:

```bash
find . -maxdepth 3 \( -name ".env*" -o -name "*.pem" -o -name "*.key" -o -name "*.p12" -o -name "id_ed25519*" \) -not -path "./.git/*"
```

Remove any real environment file or private key that appears in the output.

## 2. Strip credentials and restrict agent network access

Treat every coding agent session as untrusted for production access, even when you use an enterprise Zero-Data-Retention (ZDR) endpoint.

1. Keep production credentials out of the workspace. Do not copy `.env.production`, `~/.aws`, `~/.ssh`, `~/.kube`, GCP service account JSON files, or real signing keys into the sandbox.
2. Generate ephemeral test keys locally for unit tests, fuzzers, and formal checks.
3. Disable outbound network access for local or self-hosted agents. Run the agent in a container with `--network=none` so it cannot reach production APIs, cloud metadata (`169.254.169.254`), or external hosts.

```bash
docker run --rm -it \
	--network=none \
	--read-only \
	--tmpfs /tmp:rw,noexec,nosuid \
	-v "$HOME/pqc-sandbox/your-repo:/workspace:rw" \
	-w /workspace \
	your-dev-toolchain-image bash
```

4. If you use a hosted ZDR API (for example, Anthropic Enterprise, OpenAI ZDR, or Google Cloud Vertex AI), allow egress only to that API endpoint and block all other outbound traffic.
5. Never grant a coding agent direct write permissions to production cloud accounts, KMS key policies, DNS, CDN rules, or `main`.

## 3. Store audit outputs outside the repository

Audit reports map your internal key topology, library versions, and migration hazards. Store every output outside the clone so `git add .` cannot commit it.

```bash
mkdir -p "$HOME/pqc-audit-vault"
chmod 700 "$HOME/pqc-audit-vault"

/path/to/airgap-pqc-audit/scripts/pqc-prescan.sh "$HOME/pqc-sandbox/your-repo" \
	> "$HOME/pqc-audit-vault/your-repo-prescan.md"
```

If your team uses `cbash`, store the pre-scan, `airgap-pqc-attestation.json`, and encrypted `.pqcvault` snapshots inside your encrypted `cbash` vault instead of plaintext files on disk.

## 4. Guard the dependency supply chain

PQC upgrades often bump foundational cryptography packages (`openssl`, `aws-lc-rs`, `ring`, Go standard library, `jose`, `cryptography`). Verify every dependency change before it enters CI:

1. Pin exact package versions and integrity hashes in your lockfile (`package-lock.json`, `Cargo.lock`, `go.sum`, `poetry.lock`, `uv.lock`).
2. Review the lockfile diff separately from application code. Reject unexplained transitive additions or registry changes.
3. Run builds and tests offline in CI once dependencies are fetched, or use your organization's vetted package mirror.
4. Check release notes and signatures for any newly introduced PQC library against NIST FIPS 203 (ML-KEM) and FIPS 204 (ML-DSA) compliance.

## 5. Run deterministic verification before opening a pull request

Let the agent draft the migration patch and its verification tests inside the isolated clone, then run independent deterministic checks before you ask for human review:

1. Run [`prompts/pqc-migration-preflight.md`](../prompts/pqc-migration-preflight.md) on the target finding before editing code.
2. Execute your deterministic verifiers (see [`docs/verifiable-migration.md`](./verifiable-migration.md)):
	- State-machine model check (`TLA+`) for key rollover and dual-accept transitions
	- Differential fuzzing or property tests for round-trip decryption of historical ciphertexts
	- Bounded size and memory-safety checks (`Kani`, `Verus`, `CBMC`, or schema migration assertions) to prove keys and signatures fit database columns and stay under the 4 KB browser cookie limit
	- NIST ACVP Known-Answer Test (KAT) vectors for ML-KEM and ML-DSA
3. Limit each pull request to one cryptographic surface (for example, TLS ingress only, or JWT signing only).

## 6. Validate in an isolated staging environment

Deploy the wave branch to a staging environment that uses synthetic or anonymized data and separate KMS keys. Never point a migration branch at production databases or production key rings.

1. Verify staging mirrors production constraints: the same CDN or reverse proxy, HTTP header buffer limits, database column widths, and session cookie configuration.
2. Run [`scripts/check-tls-pqc.sh`](../scripts/check-tls-pqc.sh) against staging to confirm **both** hybrid `X25519MLKEM768` negotiation and classical fallback:

```bash
/path/to/airgap-pqc-audit/scripts/check-tls-pqc.sh staging.yourdomain.com
```

3. Run end-to-end tests with both updated clients and legacy clients to confirm dual-accept works without dropping active sessions.

## 7. Prepare rollback and execute production cutover through change control

Before merging to `main` and deploying to production:

1. Snapshot affected database schemas, KMS key policies, and ingress configurations.
2. Confirm old decryption and verification keys remain enabled in decrypt-only or verify-only mode until all historical ciphertexts are re-encrypted and active sessions expire.
3. Verify you can revert the configuration in under 5 minutes if handshake errors, 4xx/5xx auth failures, or latency spike.
4. Deploy through your standard reviewed CI/CD pipeline using a staged rollout: **widen schemas, deploy dual-accept, canary, cutover, then deprecate legacy**.

## 8. Re-scan, diff, and clean up the sandbox

After each wave lands in production:

1. Re-scan the repository in the [offline web scanner](https://ricfulop.github.io/airgap-pqc-audit/) or run `scripts/pqc-prescan.sh`.
2. Click **Diff vs. Previous `.pqcvault`** to confirm the target wave's findings are resolved and zero new findings were introduced.
3. Save a fresh encrypted `.pqcvault` baseline outside the repository.
4. Remove the temporary sandbox or worktree before starting the next wave:

```bash
# If you used a git worktree:
git worktree remove ../your-repo-pqc-wave1

# If you used a separate clone:
rm -rf ~/pqc-sandbox/your-repo
```

Repeat steps 1 through 8 for each remaining wave (`Wave 0` through `Wave 4`) until all layers are clear.
