# Runtime, TLS & Infrastructure PQC Readiness Cheat Sheet

Use this quick reference alongside Section 1 of your audit report (`Runtime & TLS baseline`) to see where **hybrid ML-KEM (`X25519MLKEM768`)** is available out of the box, behind a flag, or requires an upgrade.

> **Always verify** your exact deployed version and OS crypto backend (`openssl version`, `go version`, `node -p process.versions.openssl`, etc.) before assuming PQC is active.

---

## Languages & TLS Libraries

| Stack / Library | Hybrid ML-KEM (`X25519MLKEM768`) | Notes & Safe Upgrade Path |
| --- | --- | --- |
| **Go (`crypto/tls`)** | **Go 1.24+** (enabled by default in TLS 1.3) | Upgrading Go is often the highest-leverage P0 fix—hybrid ML-KEM activates automatically unless `CurvePreferences` is hardcoded. Check for custom `CurvePreferences` overrides! |
| **OpenSSL** | **OpenSSL 3.5+** (native ML-KEM & ML-DSA) | OpenSSL 3.0–3.4 require the external `oqsprovider` (not recommended for most prod apps). Upgrade base container images (Debian/Ubuntu/Alpine) to a release shipping OpenSSL 3.5+. |
| **BoringSSL** | **Supported** (enabled by default in modern builds) | Used by Chrome, Cloudflare, Envoy, and modern gRPC/Node/Android builds. Verify your exact build date. |
| **Rust (`rustls`)** | **`rustls` 0.23.22+** with `aws-lc-rs` crypto provider | Switching from `ring` to `aws-lc-rs` enables `X25519MLKEM768` in TLS 1.3 without changing application logic. |
| **Node.js** | Follows bundled OpenSSL version | Check `node -p process.versions.openssl`. Upgrade to a current LTS built against OpenSSL 3.5+ (or terminate TLS at CDN/Envoy/Caddy in front of Node). |
| **Python (`ssl` / `cryptography`)** | Follows linked OpenSSL version | Check `python3 -c "import ssl; print(ssl.OPENSSL_VERSION)"`. Upgrading the OS/container OpenSSL library updates Python TLS automatically. |
| **Java / JVM** | **JDK 24+** (`ML-KEM` / `ML-DSA` JCA APIs) & BouncyCastle 1.79+ | Verify JSSE TLS named-group configuration (`jdk.tls.namedGroups`). |

---

## Reverse Proxies, CDNs & Cloud Edge

| Surface | Hybrid ML-KEM Status | How to Enable Safely |
| --- | --- | --- |
| **Cloudflare** | **Enabled by default** on modern edge TLS 1.3 | Verify both **edge-to-browser** and **edge-to-origin** TLS. Keep origin TLS 1.3 + hybrid enabled too. |
| **AWS (CloudFront / ALB / KMS)** | **Supported** (hybrid ML-KEM on CloudFront, KMS, Secrets Manager, ACM/ALB TLS policies) | Check your ALB/CloudFront TLS security policy—older pinned policies (e.g., `ELBSecurityPolicy-2016-08`) do **not** negotiate hybrid PQC. |
| **Google Cloud (Cloud Load Balancing / KMS)** | **Supported** (hybrid ML-KEM on global LBs & Cloud KMS PQC keys) | Verify SSL policy is `MODERN` or `RESTRICTED` with TLS 1.3 enabled. |
| **Nginx** | Follows linked OpenSSL (3.5+ needed) | Check `nginx -V` for OpenSSL version. Do **not** hardcode `ssl_ecdh_curve prime256v1;`—that blocks hybrid groups. |
| **Caddy** | Follows Go version (Go 1.24+ = default on) | Upgrading the Caddy binary to a Go 1.24+ build enables hybrid ML-KEM automatically. |
| **Envoy** | Follows BoringSSL build | Modern Envoy releases negotiate `X25519MLKEM768` when TLS 1.3 is enabled and `ecdh_curves` isn't hardcoded to classical-only. |

---

## Common Footguns That Silently Disable PQC

Even on an upgraded runtime, these config lines **silently turn off hybrid ML-KEM**:
- Go: hardcoding `tls.Config{CurvePreferences: []tls.CurveID{tls.CurveP256}}`
- Nginx: `ssl_ecdh_curve prime256v1;` or `ssl_protocols TLSv1.2;`
- Terraform / AWS ALB: legacy `ssl_policy = "ELBSecurityPolicy-2016-08"`
- SSH: `sshd_config` pinning `KexAlgorithms curve25519-sha256` instead of allowing `mlkem768x25519-sha256` (OpenSSH 9.9+)
