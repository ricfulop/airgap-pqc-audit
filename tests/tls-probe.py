"""Exercise strict probe decisions using controlled OpenSSL transcripts."""

import os
from pathlib import Path
import subprocess
import tempfile


with tempfile.TemporaryDirectory() as tmp:
    openssl = Path(tmp) / "openssl"
    openssl.write_text("""#!/usr/bin/env bash
case "$*" in
  version) echo 'OpenSSL 3.6.0' ;;
  *'-groups X25519MLKEM768') echo 'Negotiated TLS1.3 group: X25519MLKEM768' ;;
  *-brief*)
    printf 'Protocol version: TLSv1.3\nCiphersuite: %s\n' "$TEST_CIPHER"
    exit "$TEST_EXIT"
    ;;
  *) exit 1 ;;
esac
""")
    openssl.chmod(0o755)
    for cipher, status, expected in (
        ("TLS_AES_256_GCM_SHA384", "0", 0),
        ("NONE", "0", 2),
        ("TLS_AES_256_GCM_SHA384", "1", 2),
    ):
        env = {**os.environ, "OPENSSL_BIN": str(openssl), "TEST_CIPHER": cipher, "TEST_EXIT": status}
        result = subprocess.run(
            ["scripts/check-tls-pqc.sh", "--strict", "localhost"],
            env=env,
            text=True,
            capture_output=True,
            timeout=5,
        )
        assert result.returncode == expected, result
        assert ("Classical fallback negotiated" in result.stdout) == (expected == 0), result
print("Strict TLS regression checks passed.")
