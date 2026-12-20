# CalAhead — instructions for contributors and coding assistants

Read [STATUS.md](STATUS.md) for the current phase and [DESIGN.md](DESIGN.md) for UI conventions. Keep this release focused on reliability. Ask the owner before expanding scope. Update existing documentation instead of writing dated handoffs.

## Architecture

- Native SwiftUI and AppKit menu-bar app for Apple Silicon, macOS 14+. Swift 6 with Xcode 27. See `Config/toolchain.json`.
- `Sources/CalAheadCore` contains pure logic. Keep EventKit reads in the app service off the main actor. Preserve generation checks that reject stale results. Never write calendar data.
- Meeting tools are experimental. Keep links HTTPS-only, demo joins inert and reminders off by default.
- Keep the public and development bundle identifiers. Changing them can reset access and settings.
- Use one statement per line in new code. Read `Vendor/KeyboardShortcuts/UPSTREAM.md` before touching vendored code.

## Checks

- Run `scripts/test.sh`, `python3 scripts/test_release.py` and `scripts/build_app.sh`. The app build regenerates the Xcode project through `scripts/generate_xcode_project.py`. Never edit it by hand.
- For UI changes set `CALAHEAD_RENDER_DIR` to an existing absolute output directory before running the Swift tests. Review native light and dark captures. Fixtures are synthetic and do not establish live-calendar reliability.
- The staged app is separate from the installed copy. Only run `scripts/install_dev.sh` when installation is requested.
- Never commit local signing files, credentials, personal calendars or diagnostics. Work on a feature branch and ask before pushing or publishing.
