# Security Policy

## Reporting a Vulnerability
Please report suspected security issues privately rather than opening a public issue.

- **Contact:** `mailto:security@dsaialap.banglarvoice24news.com`
- **Canonical security.txt:** `https://dsaialap.banglarvoice24news.com/.well-known/security.txt`
- **Response target:** Initial acknowledgment within 72 hours; triage update within 7 days.

Please include:
- Affected URL, endpoint, or mobile build version
- Steps to reproduce or minimal proof of concept
- Potential impact assessment

## Scope
In scope:
- API & Socket.io signaling backend (`backend/`)
- Static web & developer documentation (`frontend/`)
- Official Android release APK built from `.github/workflows/build-apk.yml`

Out of scope:
- Automated volumetric DoS/DDoS against live endpoints
- Social engineering, phishing, or attacks against third-party infrastructure

## Disclosure Posture
We report measured findings from automated tools and tests only. We never claim a system is "unhackable." An independent external penetration test is recommended prior to handling high-risk or regulated traffic.
