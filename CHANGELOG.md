# 0.9.11 — 23 December 2026

- A snoozed reminder now alerts once. It used to come back on every refresh until you joined, dismissed it or the meeting ended.
- **Show in Calendar** opens the event in Apple Calendar. The old button only opened the app.
- The public app uses Apple’s hardened runtime, so other programs can’t load code into it and use its Calendar access.
- **Open event link** appears only for HTTPS links without embedded credentials.
- **Hide meeting titles** also leaves the location and event link out of event details.
- The Join shortcut explains when there’s no meeting or no call link, instead of doing nothing.
- **Settings → About** links to the latest release, issue forms and source code.
- Paging back through months reads only the missing days, and refreshes that find no changes no longer redraw the popover.
- VoiceOver announces the selected day and the month and agenda headings.
- Releases are built by GitHub Actions from the tagged source, with an attestation you can verify.
- Correction to the 0.9.10 notes: Calendar access may not carry over between versions. If macOS asks, allow it again.

# 0.9.10 — 22 December 2026

- Opening the menu-bar calendar no longer reloads events that were read in the last minute. Paging forward through months reuses events already loaded.
- Meeting links are found once per invitation instead of on every refresh, which cuts load time on busy calendars.
- Display settings such as title width and Hide meeting titles apply without rereading your calendars.
- A muted reminder can be turned back on from the event’s bell button.
- Reminder state for meetings that ended over a week ago is cleaned up automatically.
- Added contributing and security guides, issue forms and a pull request template.

# 0.9.9 — 21 December 2026

- Removed the legacy settings importer and standardized development identifiers. The public app keeps its existing settings and Calendar permission identity.
- Added copyright and asset credits. The 0.9.7 source and 0.9.8 app archives were replaced with privacy-cleaned builds. Use 0.9.9 for new installations.

# 0.9.8 — 20 December 2026

- Install CalAhead on an Apple Silicon Mac from a ZIP or the project’s Homebrew tap, without Xcode.
- Keep the public app separate from CalAhead Dev and earlier personal builds.
- Preview the agenda and settings in the README. Meetings remain experimental.

# 0.9.7 — 20 December 2026

First open-source candidate for Apple Silicon Macs, distributed as source.

- Use the calendar, menu-bar countdown and agenda without a trial, license key or account.
- Meeting links, Join/Rejoin, shortcuts for joining and opt-in reminders remain available as experimental features.
- Find version information and diagnostic export in Settings → About.
- Build with local dependencies. Updates are manual.

# 0.9.6 — 28 November 2026

- Moved Now and Next above the month, added overlap warnings and placed Join beside agenda items.
- Grouped calendars by account and made each Settings tab fit its content.
- Improved access recovery, the demo schedule and keyboard navigation.
