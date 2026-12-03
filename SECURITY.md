# Security Policy

## Do Not Post Real Audit Reports in Public Issues
`airgap-pqc-audit` generates cryptographic inventories that can serve as a targeting map for your infrastructure. **Never paste real audit outputs, private keys, internal hostnames, or cloud ARNs into GitHub issues or pull requests.**

## Reporting a Security Issue in `airgap-pqc-audit`
If you discover a bug in `scripts/pqc-prescan.sh`, `scripts/check-tls-pqc.sh`, or any prompt that could:
- accidentally print private key material or secrets,
- write files inside a target repository,
- trigger unintended outbound network requests from `pqc-prescan.sh`, or
- cause a migration recommendation to brick production systems,

please report it privately via **GitHub Security Advisories** ("Report a vulnerability" under the Security tab of this repository).
