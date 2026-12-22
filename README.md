<p align="center"><img src="docs/icon.png" width="88" alt=""></p>
<h1 align="center">CalAhead</h1>
<p align="center">A calendar for your Mac’s menu bar. See what’s happening now and how long until the next event.</p>
<p align="center">
  <strong><a href="https://github.com/todgeo/CalAhead/releases/download/v0.9.11/CalAhead-0.9.11-arm64.zip">Download CalAhead for Apple Silicon ↓</a></strong>
  &nbsp; · &nbsp; <a href="#homebrew">Homebrew</a>
  &nbsp; · &nbsp; <a href="https://github.com/todgeo/CalAhead/releases">Release notes</a>
</p>
<p align="center">macOS 14+ &nbsp; · &nbsp; Free and open source &nbsp; · &nbsp; No account required</p>

![The CalAhead countdown in the menu bar, above a popover with a meeting overlap, a month calendar and today's agenda beside the dark mode settings window](docs/preview.png)

<p align="center"><a href="docs/calendar.png">Light mode</a> &nbsp; · &nbsp; <a href="docs/calendar-dark.png">Dark mode</a></p>

## Install

Choose one method. Both install the same app and work without Xcode.

**Download** the [Apple Silicon ZIP](https://github.com/todgeo/CalAhead/releases/download/v0.9.11/CalAhead-0.9.11-arm64.zip), unzip it and drag **CalAhead.app** to **Applications**. To update, quit CalAhead and replace the old copy. Your settings stay. macOS may ask you to allow Calendar access again, because an ad hoc signature changes with every build.

### Homebrew

Install from the [project’s Homebrew tap](https://github.com/todgeo/homebrew-tap) with

```sh
brew install --cask todgeo/tap/calahead
```

To update later, run `brew upgrade --cask todgeo/tap/calahead`.

### First launch

> [!IMPORTANT]
> CalAhead is ad hoc signed and **has not been notarized by Apple**. macOS may block the first launch, including after a Homebrew install. If you trust the source and have verified the download, follow [Apple’s instructions](https://support.apple.com/en-us/102445) for **System Settings → Privacy & Security → Open Anyway**. Stop if macOS reports malware or a damaged app.

To confirm that GitHub built the ZIP from this source, run `gh attestation verify CalAhead-0.9.11-arm64.zip --repo todgeo/CalAhead` with the [GitHub CLI](https://cli.github.com).

Open CalAhead from Applications and click its menu-bar item. Choose **Explore a Demo Schedule** to try sample events or **Grant Calendar Access** to pick your calendars. CalAhead runs in the menu bar without a Dock icon.

## Make it yours

- **Plan your day.** Browse the month, see today’s agenda and spot overlapping events.
- **Keep the countdown focused.** Show work events in the menu bar while keeping personal events in the agenda.
- **Share your screen.** Hide event titles or show only the countdown.
- **Stay on the keyboard.** Assign a shortcut to open the calendar from any app.

### Meetings · Experimental

CalAhead looks for Zoom, Google Meet, Microsoft Teams and Webex links in your events. You can join or rejoin calls, pick between multiple links, and set a keyboard shortcut. The demo never opens a call.

Joining and reminders have automated tests with sample events. They still need real-world testing. Wrapped links such as Outlook Safe Links can be missed. **Keep your usual calendar alerts enabled.** Reminders are off by default. Focus and sleep can delay notifications, and the optional meeting panel can appear during screen sharing.

## Privacy

CalAhead uses Apple Calendar accounts already configured on your Mac. macOS requires Full Calendar Access to read events. CalAhead only reads events and never uploads your calendar. Your accounts still sync through macOS. Opening a meeting link hands it to the relevant app or browser.

There’s no analytics service, activation server or automatic update check. **Settings → About** links to the releases page, so you can compare versions yourself. It can also export a diagnostic summary locally. Review it before sharing.

## Build from source

Use an Apple Silicon Mac with full Xcode 27 and Python 3.11 or later. From the repository root, run

```sh
scripts/build_app.sh
open ".build/distribution/development/CalAhead Dev.app"
```

The development build uses a separate identity and preferences. Run `scripts/package_app.sh` to build the public ZIP in `.build/distribution/public/`. Both builds use local dependencies. If Xcode is installed elsewhere, set `DEVELOPER_DIR` to its `Contents/Developer` folder.

## Contributing

[Report an issue](https://github.com/todgeo/CalAhead/issues/new/choose) with your macOS version and reproduction steps using sample events. Omit real meeting links, attendee details and calendar screenshots containing personal information. Report security problems privately as described in the [security policy](SECURITY.md).

Read the [contributing guide](CONTRIBUTING.md) before opening a pull request. See [project status](STATUS.md) for known limitations and [design notes](DESIGN.md) for native UI conventions.

## License

Copyright © 2026 todgeo. See [asset credits](ASSETS.md) for image sources and third-party notices.

CalAhead uses the [GNU General Public License version 3 only](LICENSE) (GPL-3.0-only). The vendored [KeyboardShortcuts](Vendor/KeyboardShortcuts/UPSTREAM.md) library retains its [MIT license](Vendor/KeyboardShortcuts/LICENSE).
