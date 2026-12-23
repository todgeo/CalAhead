# CalAhead status

**0.9.11 (build 18) · Apple Silicon**

The [README](README.md) covers the ready-to-run ZIP, Homebrew and source builds. The public app is ad hoc signed without Apple notarization. Public, development and earlier personal builds have separate preferences and Calendar permissions. Updates are manual, and macOS may ask for Calendar access again after each one. Pushing a version tag starts a GitHub Actions build that attests the ZIP. No build machine was available for 0.9.11, so it was built on the maintainer’s Mac from a clean copy of its tag and has no attestation.

## Validation

- Automated tests cover synthetic calendar data, permission changes, onboarding, filtering, countdowns, meeting links, reminders and local packaging. Native UI renders use sample events.
- The deployment target is macOS 14. Live use on macOS 14, 15 and 26 remains unverified. On macOS 27, a crowded menu bar can move the app into overflow.
- Meeting links, Join/Rejoin, the Join shortcut and reminders are experimental. Reminders are opt-in. Keep the original calendar alerts enabled.
- Outlook Safe Links and Zoom for Government links are not recognized. Real provider behavior, edits, cancellations, sleep/wake and notification delivery need independent verification.

## Useful reports

Try a fresh setup, permission revocation and relaunch with a sample calendar. Check the month and agenda after midnight and after waking the Mac. For meeting reports use invented event names and redact URLs, account identifiers and attendee details.
