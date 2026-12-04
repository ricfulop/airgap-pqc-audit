#!/usr/bin/env bash
# pqc-prescan.sh — Read-only, offline deterministic cryptographic pre-scanner.
#
# Usage:
#   ./scripts/pqc-prescan.sh /path/to/repo
#
# Guarantees:
#   - Strictly read-only (modifies nothing in the target repo)
#   - Zero outbound network calls
#   - Never prints private key material
#   - Outputs Markdown to stdout so you can review or pipe into a restricted file

set -euo pipefail

TARGET="${1:-.}"
if [ ! -d "$TARGET" ]; then
  echo "Error: directory not found: $TARGET" >&2
  exit 1
fi

TARGET="$(cd "$TARGET" && pwd)"
HAS_RG=0
command -v rg >/dev/null 2>&1 && HAS_RG=1
HAS_OPENSSL=0
command -v openssl >/dev/null 2>&1 && HAS_OPENSSL=1
HAS_SSH_KEYGEN=0
command -v ssh-keygen >/dev/null 2>&1 && HAS_SSH_KEYGEN=1

progress() {
  if [ -t 2 ]; then
    printf '[pqc-prescan] %s\n' "$1" >&2
  fi
}

search_code() (
  local pattern="$1"
  local max_lines="${2:-120}"
  cd "$TARGET"
  if [ "$HAS_RG" -eq 1 ]; then
    rg --no-config --hidden --no-ignore -n -o --with-filename --no-heading --color=never \
      --glob '!.git/**' \
      --glob '!node_modules/**' \
      --glob '!vendor/**' \
      --glob '!dist/**' \
      --glob '!build/**' \
      --glob '!.next/**' \
      --glob '!target/**' \
      --glob '!.venv*/**' \
      --glob '!venv*/**' \
      --glob '!.claude/worktrees/**' \
      --glob '!.t3/worktrees/**' \
      --glob '!.worktrees/**' \
      --glob '!*.min.js' \
      --glob '!*.map' \
      --glob '!*lock*' \
      --glob '!*.lock' \
      --glob '!*.md' \
      --glob '!*.txt' \
      --glob '!*.rst' \
      -e "$pattern" . 2>/dev/null | sed -E 's/:[^:]*$//; s|^\./||' | awk '!seen[$0]++' | head -n "$max_lines" || true
  else
    grep -rHnoIE \
      --exclude-dir=.git \
      --exclude-dir=node_modules \
      --exclude-dir=vendor \
      --exclude-dir=dist \
      --exclude-dir=build \
      --exclude-dir=.next \
      --exclude-dir=target \
      --exclude-dir='.venv*' \
      --exclude-dir='venv*' \
      --exclude-dir='worktrees' \
      --exclude-dir='.worktrees' \
      --exclude='*.min.js' \
      --exclude='*.map' \
      --exclude='*lock*' \
      --exclude='*.lock' \
      --exclude='*.md' \
      --exclude='*.txt' \
      --exclude='*.rst' \
      -e "$pattern" . 2>/dev/null | sed -E 's/:[^:]*$//; s|^\./||' | awk '!seen[$0]++' | head -n "$max_lines" || true
  fi
)

redact_lines() {
  sed -E \
    -e 's/arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]{12}:[^[:space:]"'"'"'`]*([A-Za-z0-9._-]{4})/arn:aws:...:****\1/g' \
    -e 's/(^|[^0-9])[0-9]{12}([^0-9]|$)/\1********0000\2/g' \
    -e 's/(^|[^0-9])(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3})([^0-9]|$)/\1[redacted-ip]\4/g'
}

relpath() {
  local p="$1"
  printf '%s\n' "${p#"$TARGET"/}"
}

echo "# PQC Deterministic Pre-Scan"
echo
echo "- **Target:** \`$TARGET\`"
echo "- **Scanned (UTC):** \`$(date -u '+%Y-%m-%dT%H:%M:%SZ')\`"
echo "- **Mode:** Read-only, offline (no private key contents printed)"
echo
echo "> **Security reminder:** Do not commit this output to a repository. Store it in a restricted security workspace."
echo

progress "Step 1/5: Inventorying runtimes, containers, and lockfiles..."
echo "## 1. Runtime, Container & Lockfile Inventory"
find "$TARGET" \
  \( -name .git -o -name node_modules -o -name vendor -o -name dist -o -name build -o -name target -o -name '.venv*' -o -name 'venv*' -o -name '.worktrees' -o -path '*/.claude/worktrees' -o -path '*/.t3/worktrees' \) -prune -o \
  -type f \( \
    -name 'Dockerfile*' -o -name 'docker-compose*.yml' -o -name 'docker-compose*.yaml' -o \
    -name 'go.mod' -o -name 'go.sum' -o \
    -name 'package.json' -o -name 'package-lock.json' -o -name 'pnpm-lock.yaml' -o -name 'yarn.lock' -o \
    -name 'Cargo.toml' -o -name 'Cargo.lock' -o \
    -name 'pyproject.toml' -o -name 'requirements*.txt' -o -name 'poetry.lock' -o -name 'uv.lock' -o \
    -name 'pom.xml' -o -name 'build.gradle*' -o -name 'Gemfile.lock' -o -name '.tool-versions' -o -name '.nvmrc' \
  \) -print 2>/dev/null | sort | while IFS= read -r f; do
    echo "- \`$(relpath "$f")\`"
  done
echo

progress "Step 2/5: Inspecting key, certificate, and SSH files (metadata only)..."
echo "## 2. Key, Certificate & SSH Files (Metadata Only)"
KEY_FILES="$(find "$TARGET" \
  \( -name .git -o -name node_modules -o -name vendor -o -name dist -o -name build -o -name target -o -name '.venv*' -o -name 'venv*' -o -name '.worktrees' -o -path '*/.claude/worktrees' -o -path '*/.t3/worktrees' \) -prune -o \
  -type f \( \
    -name '*.pem' -o -name '*.crt' -o -name '*.cer' -o -name '*.key' -o \
    -name '*.p12' -o -name '*.pfx' -o -name '*.jks' -o -name '*.pub' -o \
    -name 'known_hosts' -o -name 'authorized_keys' -o -name 'id_rsa*' -o -name 'id_ed25519*' -o -name 'id_ecdsa*' \
  \) -print 2>/dev/null | sort || true)"

if [ -z "$KEY_FILES" ]; then
  echo "_No key, certificate, or SSH files found._"
else
  printf '%s\n' "$KEY_FILES" | while IFS= read -r f; do
    rp="$(relpath "$f")"
    if grep -qE 'BEGIN [A-Z0-9 ]*PRIVATE KEY' "$f" 2>/dev/null; then
      echo "- \`$rp\` — **PRIVATE KEY HEADER DETECTED** (contents not printed; verify whether test fixture or leaked secret)"
    elif [ "$HAS_OPENSSL" -eq 1 ] && grep -q 'BEGIN CERTIFICATE' "$f" 2>/dev/null; then
      info="$(openssl x509 -in "$f" -noout -text 2>/dev/null | grep -E 'Public Key Algorithm|Public-Key:|ASN1 OID:|Signature Algorithm:|Not After :' | tr '\n' ';' | sed 's/  */ /g' || true)"
      echo "- \`$rp\` — cert: \`${info:-unreadable}\`"
    elif [ "$HAS_SSH_KEYGEN" -eq 1 ] && printf '%s\n' "$rp" | grep -qE '\.pub$|authorized_keys$'; then
      info="$(ssh-keygen -lf "$f" 2>/dev/null | awk '$1 ~ /^[0-9]+$/ && $2 ~ /^(SHA256|MD5):[A-Za-z0-9+\/:=]+$/ {print $1, $2}' | tr '\n' ';' || true)"
      echo "- \`$rp\` — ssh: \`${info:-unreadable}\`"
    else
      echo "- \`$rp\`"
    fi
  done
fi
echo

progress "Step 3/5: Checking SOPS / age / GPG / SealedSecrets configs..."
echo "## 3. Secrets-at-Rest & Encryption Configs (SOPS / age / SealedSecrets / Vault / GPG)"
SECRETS_FILES="$(find "$TARGET" \
  \( -name .git -o -name node_modules -o -name vendor -o -name dist -o -name build -o -name target -o -name '.venv*' -o -name 'venv*' -o -name '.worktrees' -o -path '*/.claude/worktrees' -o -path '*/.t3/worktrees' \) -prune -o \
  -type f \( \
    -name '.sops.yaml' -o -name '.sops.yml' -o -name '*.age' -o -name '*.gpg' -o -name '*.asc' -o \
    -name '*sealed-secret*' -o -name '*sealedsecret*' \
  \) -print 2>/dev/null | sort || true)"

if [ -z "$SECRETS_FILES" ]; then
  echo "_No SOPS/age/GPG/SealedSecrets files detected by filename._"
else
  printf '%s\n' "$SECRETS_FILES" | while IFS= read -r f; do
    echo "- \`$(relpath "$f")\`"
  done
fi
echo

progress "Step 4/5: Scanning source & configs for asymmetric crypto / 256-bit ECC / TLS / KMS..."
echo "## 4. High-Signal Asymmetric Crypto, 256-bit ECC, TLS, JWT & KMS Matches (locations only, docs excluded, capped at 120 matches)"
echo '```text'
MATCHES="$(search_code 'P-256|prime256v1|secp256r1|secp256k1|X25519|Ed25519|(SigningMethod)?(ES256|ES384|ES512|EdDSA|RS256|RS384|RS512|PS256|PS384|PS512)|RSA_2048|RSA_3072|RSA_4096|ECC_NIST_P256|ECC_NIST_P384|ECDSA|ECDH|Diffie-Hellman|ssl_ciphers|ssl_ecdh_curve|CurvePreferences|CipherSuites|TLSv1\.2|TLS_1_2|ML-KEM|ML-DSA|X25519MLKEM768|cosign|sigstore|age1[a-z0-9]{10,}' 120)"
if [ -n "$MATCHES" ]; then
  printf '%s\n' "$MATCHES" | redact_lines
else
  echo "(No direct matches found in non-lockfile source/config)"
fi
echo '```'
echo

progress "Step 5/5: Scanning for legacy hashes & ciphers (SHA-1 / MD5 / AES-128)..."
echo "## 5. Legacy Symmetric & Hash Matches (locations only, capped at 80 matches)"
echo '```text'
LEGACY="$(search_code 'SHA-?1|sha1|MD5|md5|AES[-_]?128|aes-128|3DES|DES-EDE|RC4|AES/.*ECB' 80)"
if [ -n "$LEGACY" ]; then
  printf '%s\n' "$LEGACY" | redact_lines
else
  echo "(No direct legacy matches found)"
fi
echo '```'
echo

echo "## Next Steps"
echo "1. Review matches above and verify whether any private key files are non-test."
echo "2. Run \`prompts/pqc-audit.md\` with a trusted ZDR/Enterprise model to map exact risk, runtime defaults, and migration hazards."
echo "3. Before editing code, run \`prompts/pqc-migration-preflight.md\` and check \`docs/safe-migration-playbook.md\` so you don't brick production."
progress "Done."
