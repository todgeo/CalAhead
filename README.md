# CalAhead

A native menu-bar calendar for Apple Silicon Macs. See how much time is left in your current event, check what’s next and browse your month without switching apps.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/calendar-dark.png">
  <img src="docs/calendar.png" width="320" alt="CalAhead showing two overlapping events, the month grid and today's agenda with sample data">
</picture>

CalAhead reads the calendars you already have in Apple Calendar. Choose which ones appear in the agenda and which drive the menu-bar countdown. You can shorten titles or hide them when sharing your screen.

## Build and run

This is a **source release**. You’ll need an Apple Silicon Mac, full Xcode 27 and Python 3.11 or later to build it. The app targets macOS 14 and later. Older supported versions still need hands-on testing.

1. Download and unpack the source, or clone this repository.
2. In Terminal, change to the folder containing `Package.swift` and run

   ```sh
   scripts/build_app.sh
   open ".build/distribution/development/CalAhead Dev.app"
   ```

3. Click the calendar in the menu bar. Choose **Explore a Demo Schedule** to try sample events or **Grant Calendar Access** to select your calendars. Finish setup to open the agenda.

The build uses local dependencies and ad hoc signing by default. No developer membership, account or payment is required to build the app. If Xcode is installed elsewhere, set `DEVELOPER_DIR` to its `Contents/Developer` folder. You can also run the **CalAheadApp** scheme in `CalAhead.xcodeproj`.

For regular use, quit the app and copy **CalAhead Dev.app** to Applications before enabling launch at login. To update, build again from a newer source release and replace your copy. macOS may ask for Calendar permission again after an ad hoc rebuild.

## Experimental meetings

CalAhead looks for HTTPS links to Zoom, Google Meet, Microsoft Teams and Webex in event details. Use Join or Rejoin, choose between multiple links, or assign a keyboard shortcut. The demo never opens a call.

**Link detection, joining, shortcuts and reminders are experimental.** These features have automated tests with sample events but haven’t been verified across real meeting accounts. Wrapped links such as Outlook Safe Links can be missed. Check the original invitation and keep your usual calendar alerts enabled.

Reminders are off by default. If enabled, CalAhead needs to be running. Focus and sleep can delay or silence notifications. The optional prominent panel can appear during screen sharing even with Focus on.

## Privacy

macOS requires Full Calendar Access to read events. CalAhead uses EventKit for reading only. It doesn’t create, change or delete events. Calendar data stays on your Mac within CalAhead. Your existing calendar accounts still sync through macOS, and opening a meeting link hands it to the relevant app or browser.

There’s no analytics service, activation server or automatic update check. **Settings → About** can export a diagnostic summary locally. Review it before sharing.

## Contributing

Issues and small fixes are welcome. Include your macOS version and steps to reproduce the problem using sample events. For meeting issues, mention the provider and where the link appeared. Please leave out real invitations, meeting links, attendee details and calendar screenshots containing personal information.

Run `scripts/test.sh` and `python3 scripts/test_release.py` before submitting changes. If you add or remove Swift app files, regenerate the project with `python3 scripts/generate_xcode_project.py`. See [project status](STATUS.md) for known limitations and [design notes](DESIGN.md) for native UI conventions.

## License

Copyright © 2026 todgeo. See [asset credits](ASSETS.md) for image sources and third-party notices.

CalAhead is licensed under the [GNU General Public License version 3 only](LICENSE) (GPL-3.0-only). The vendored [KeyboardShortcuts](Vendor/KeyboardShortcuts/UPSTREAM.md) library retains its [MIT license](Vendor/KeyboardShortcuts/LICENSE).
