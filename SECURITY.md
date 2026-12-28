# Security

Use the latest published release for security fixes. The project does not offer a security-response SLA.

Do not post secrets, hardware identifiers or exploitable private details in a public issue. Use GitHub's **Report a vulnerability** feature if available. If private reporting is unavailable, open a minimal issue requesting a private reporting channel without vulnerability details; do not attach dumps or credentials.

The app should read only supported-accessory telemetry, never input events. Raw identifiers must remain transient. Accessory monitoring must not send network requests or change system permissions. The release updater may contact GitHub for the update feed and signed downloads. Launch at Login requires an explicit choice. Report violations of these boundaries.
