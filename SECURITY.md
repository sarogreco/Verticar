# Security Policy

## Supported versions

Only the [latest release](https://github.com/sarogreco/Verticar/releases/latest) receives fixes.

## Reporting a vulnerability

Please **do not open a public issue** for security problems.

Report them privately with GitHub's [**Report a vulnerability**](https://github.com/sarogreco/Verticar/security/advisories/new) button, in the repository's **Security** tab. Only the maintainer can see the report.

Please include the Verticar and macOS versions, the steps to reproduce, and what an attacker could do.

Verticar is a free personal project, so there is no guaranteed response time. I will reply as soon as I can and credit you in the fix unless you prefer otherwise.

## Expected behavior, not vulnerabilities

- Verticar asks for **Screen & System Audio Recording** to draw the portrait display on the iPad, and optionally for **Accessibility**, for touch input and for moving windows off the hidden Sidecar screen.
- It uses **private Apple APIs** (SidecarCore and CGVirtualDisplay), which may change with macOS updates.
- The download is signed ad-hoc and **not notarized by Apple**. You can build it from source instead.

Verticar has no network code of its own: it doesn't send or collect any data.
