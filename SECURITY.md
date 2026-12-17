# Security and privacy

## Report a vulnerability

Please keep vulnerability details out of public issues and pull requests. Use [private vulnerability reporting](https://github.com/anaba5is/hp-scan-mac/security/advisories/new).

Include the affected version, impact, and minimal reproduction steps using fictional data. Keep scans, credentials, printer identifiers, network addresses, raw logs, and configuration files private.

## Protect your scans

- Pair on a trusted network. Confirm the printer address on its display and check the model during setup. Investigate unexpected identity changes before pairing again.
- Share source code only. Keep the configured app, local setup files, and scan output out of Git.
- Check who can access or sync **Documents → HP Scans**. Interrupted transfers may leave hidden `.part` files there.
- Stop continuous scanning before anyone loads documents for copying or faxing.
