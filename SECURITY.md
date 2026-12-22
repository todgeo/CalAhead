# Security policy

CalAhead has full read access to your calendars and opens meeting links, so security reports matter.

## Supported versions

Only the [latest release](https://github.com/todgeo/CalAhead/releases/latest) receives fixes.

## Report a vulnerability

Please report privately via **[Report a vulnerability](https://github.com/todgeo/CalAhead/security/advisories/new)** on the repository’s Security tab. Don’t open a public issue for a security problem.

Include:

- The CalAhead version (**Settings → About**) and macOS version
- What an attacker could do and what they need, for example a crafted calendar invitation
- Steps to reproduce with invented events

Leave out real calendar data, meeting links and account details.

CalAhead is maintained by one person. You’ll get an acknowledgement as soon as possible, and fixes are released on a best-effort basis. Please allow time for a fix before disclosing publicly.

## Examples of what to report

- A calendar event that makes CalAhead open a non-HTTPS URL, a URL with embedded credentials, or a link that isn’t the meeting it claims to be
- Calendar data leaving the Mac, or appearing in the diagnostic export
- Event titles shown while **Hide meeting titles** is on
- A way to make CalAhead write to a calendar

## Known limitations

CalAhead is ad hoc signed and isn’t notarized by Apple. The public build uses the hardened runtime with only the calendar entitlement. macOS warns about this on first launch. The [README](README.md#first-launch) explains it. This on its own isn’t a vulnerability.
