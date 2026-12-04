#!/usr/bin/env bash
# check-tls-pqc.sh — Read-only live TLS PQC & fallback verification tool.
#
# Tests a staging or production hostname for:
#   1. TLS 1.3 + hybrid ML-KEM (X25519MLKEM768) support
#   2. Classical fallback (X25519 / P-384) to confirm older clients are not bricked
#   3. Leaf certificate public key algorithm & curve/size
#
# Usage:
#   ./scripts/check-tls-pqc.sh [--strict] <hostname> [port]
#
# Options:
#   --strict  Exit non-zero if hybrid X25519MLKEM768 is not enabled or classical fallback fails.
#
# Requires OpenSSL 3.5+ for hybrid X25519MLKEM768 probing (auto-detects Homebrew
# openssl@3 on macOS; falls back to cert & classical checks if unavailable).

set -euo pipefail

STRICT=0
ARGS=()
for arg in "$@"; do
  if [ "$arg" = "--strict" ]; then
    STRICT=1
  else
    ARGS+=("$arg")
  fi
done

HOST="${ARGS[0]:-}"
PORT="${ARGS[1]:-443}"

if [ -z "$HOST" ]; then
  echo "Usage: $0 [--strict] <hostname> [port]" >&2
  exit 1
fi

# Prefer user-supplied OPENSSL_BIN, then Homebrew OpenSSL 3 on macOS if system openssl is LibreSSL
OPENSSL_BIN="${OPENSSL_BIN:-}"
if [ -z "$OPENSSL_BIN" ]; then
  SYS_VER="$(openssl version 2>/dev/null || true)"
  if printf '%s' "$SYS_VER" | grep -qi 'LibreSSL' || ! printf '%s' "$SYS_VER" | grep -qE '^OpenSSL (3\.[5-9]|[4-9]\.)'; then
    for candidate in /opt/homebrew/opt/openssl@3/bin/openssl /usr/local/opt/openssl@3/bin/openssl; do
      if [ -x "$candidate" ]; then
        OPENSSL_BIN="$candidate"
        break
      fi
    done
  fi
fi
OPENSSL_BIN="${OPENSSL_BIN:-openssl}"

if ! command -v "$OPENSSL_BIN" >/dev/null 2>&1 && [ ! -x "$OPENSSL_BIN" ]; then
  echo "Error: openssl is required." >&2
  exit 1
fi

OPENSSL_VER="$("$OPENSSL_BIN" version 2>/dev/null || echo 'unknown')"
FAILED=0

echo "# Live TLS PQC & Fallback Check"
echo
echo "- **Target:** \`${HOST}:${PORT}\`"
echo "- **Checked (UTC):** \`$(date -u '+%Y-%m-%dT%H:%M:%SZ')\`"
echo "- **Scope:** Negotiation with this client; use separate certificate identity and client compatibility checks."
echo "- **Local OpenSSL:** \`${OPENSSL_VER}\` (\`${OPENSSL_BIN}\`)"
echo

# 1. Probe hybrid X25519MLKEM768
echo "## 1. Hybrid Post-Quantum Key Exchange (X25519MLKEM768)"
HYBRID_RC=0
HYBRID_OUT="$("$OPENSSL_BIN" s_client -connect "${HOST}:${PORT}" -servername "$HOST" -tls1_3 -groups X25519MLKEM768 </dev/null 2>&1)" || HYBRID_RC=$?
if printf '%s\n' "$HYBRID_OUT" | grep -qiE 'unknown group|invalid group|Error setting groups'; then
  echo "- **Status:** \`UNVERIFIED (local OpenSSL lacks X25519MLKEM768)\`"
  echo "- **How to test:** Upgrade to OpenSSL 3.5+ (e.g., \`brew install openssl@3\` on macOS or \`docker run --rm alpine:edge sh -c 'apk add -q openssl && openssl s_client -connect ${HOST}:${PORT} -servername ${HOST} -tls1_3 -groups X25519MLKEM768'\`)."
  FAILED=1
elif [ "$HYBRID_RC" -eq 0 ] && printf '%s\n' "$HYBRID_OUT" | grep -qiE '(Peer Temp Key:|Server Temp Key:|Negotiated TLS1\.3 group:)[[:space:]]*X25519MLKEM768([,[:space:]]|$)'; then
  GROUP_LINE="$(printf '%s\n' "$HYBRID_OUT" | grep -iE 'Temp Key:|Negotiated TLS1\.3 group:' | head -n 1 | sed 's/^[[:space:]]*//')"
  echo "- **Status:** \`PASS\` — Hybrid PQC negotiated (\`${GROUP_LINE}\`)"
else
  echo "- **Status:** \`NOT ENABLED\` — Probe did not verify \`X25519MLKEM768\`."
  FAILED=1
fi
echo

# 2. Probe classical fallback (don't brick older clients)
echo "## 2. Classical Fallback Check (Anti-Bricking)"
FALLBACK_RC=0
FALLBACK_OUT="$("$OPENSSL_BIN" s_client -brief -connect "${HOST}:${PORT}" -servername "$HOST" -groups X25519:P-384:P-256 </dev/null 2>&1)" || FALLBACK_RC=$?
PROTO="$(printf '%s\n' "$FALLBACK_OUT" | awk '/^Protocol version: TLSv/ {print $3; exit}')"
CIPHER="$(printf '%s\n' "$FALLBACK_OUT" | awk '/^Ciphersuite: [[:alnum:]]/ && $2 != "NONE" && $2 != "0000" {print $2; exit}')"
if [ "$FALLBACK_RC" -eq 0 ] && [ -n "$PROTO" ] && [ -n "$CIPHER" ]; then
  printf -- "- **Status:** \`PASS\` — Classical fallback negotiated (\`%s\`, \`%s\`).\n" "$PROTO" "$CIPHER"
else
  echo "- **Status:** \`WARN\` — Classical fallback handshake failed; verify older clients are not bricked."
  FAILED=1
fi
echo

# 3. Inspect leaf certificate
echo "## 3. Leaf Certificate Metadata"
CERT_INFO="$(printf '' | "$OPENSSL_BIN" s_client -connect "${HOST}:${PORT}" -servername "$HOST" 2>/dev/null | "$OPENSSL_BIN" x509 -noout -text 2>/dev/null | grep -E 'Public Key Algorithm|Public-Key:|ASN1 OID:|Signature Algorithm:|Not After :' | sed 's/^[[:space:]]*//' || true)"
if [ -n "$CERT_INFO" ]; then
  echo '```text'
  printf '%s\n' "$CERT_INFO"
  echo '```'
  if printf '%s\n' "$CERT_INFO" | grep -qiE 'prime256v1|P-256'; then
    echo "> **Note:** Leaf certificate uses 256-bit ECC (\`P-256\`). Track for interim move to \`P-384\` / \`RSA-3072\` or \`ML-DSA\` as CA/browser support rolls out."
  fi
else
  echo "_Could not read leaf certificate._"
fi

if [ "$STRICT" -eq 1 ] && [ "$FAILED" -ne 0 ]; then
  exit 2
fi
