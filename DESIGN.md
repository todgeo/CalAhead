# CalAhead design

CalAhead uses native macOS controls for the menu bar, popover, settings window and reminder panel. Update this document alongside the UI.

The app is in feature freeze (see `CLAUDE.md`). This file guides bug fixes and polish. It does not authorize redesigns.

## Product & audience

CalAhead is a free, open-source menu-bar calendar for Apple Silicon Macs. It reads events without editing them. Meeting links, Join shortcuts and reminders are experimental. Explain this during setup and in Settings. Reminders are opt-in.

## Personality

- **Native.** It should look like Apple shipped it: system fonts, semantic colors, standard controls, SF Symbols. Nothing should look like a web view.
- **Calm.** Quiet surfaces, secondary text in `.secondary`, color used only for meaning (calendar dots, overlap warning, errors).
- **Glanceable.** The menu-bar title and the Now/Next block can be read in under a second. The countdown is never cut off.
- **Compact and precise.** A small, dense popover with tight, consistent spacing. Nothing decorative.
- **Trustworthy.** Privacy-first wording, no surprises, nothing turned on silently.

## Tokens — native app

Use system semantics. Do not hard-code colors in the app except event and calendar colors, which come from EventKit (`Color(hex:)` / `Color(cgColor:)`).

| Role | Value |
|---|---|
| Primary text | `.primary` |
| Secondary text | `.secondary` (most-used style in the app) |
| Out-of-month days | `.tertiary` |
| Accent / selection | `Color.accentColor` (the user's system accent), today/selected fill at `opacity(0.18)`, 2 pt stroke |
| Tinted icon tile | `.tint` on `.tint.opacity(0.1)` |
| Card / grouped surface | `.primary.opacity(0.04)` |
| Warning (overlap, install location) | `.orange` |
| Error | `.red` |
| Calendar identity | the calendar's own EventKit color, as dots or bars only |

Light and dark mode come free from these semantics. Check both whenever you touch a view.

**Type** (system font, SF Pro):

| Use | Style |
|---|---|
| Window/onboarding title | `.title3.bold()` |
| Section heading | `.headline` |
| Empty-state title | `.system(size: 16, weight: .semibold)` |
| Event title, emphasis | `.system(size: 13, weight: .semibold)` |
| Body in popover | `.system(size: 13)` / `.system(size: 12)` |
| Metadata, times, hints | `.caption` |
| Countdown / month cells | `.system(size: 12, weight: .medium/.bold)`, monospaced digits where numbers change |

**Spacing:** stack spacing from 2 / 4 / 8 / 10 / 12 / 14 / 20. Content padding is 14 in the popover, 20 in sheets and empty states, and 24 in the reminder panel.

**Radii:** 6 (month-day cells and small chips, `.continuous`), 12 (cards, icon tiles).

**Shadows:** none in the app; the system provides popover and window chrome.

**Motion:** `.easeInOut(duration: 0.18)` for in-popover changes (agenda scroll, expand). No bouncy springs or decorative animation. Respect Reduce Motion.

**Fixed sizes:** popover 320 × 560 (`PopoverLayout`); the meeting-link chooser fills the popover; reminder panel 420 wide, as tall as its content; settings window 560 wide, as tall as each tab; menu-bar widths Narrow / Compact (160 pt, default) / Medium / Wide, which also set the title's character cap (16 / 28 / 36 / 44).

## Components

- **App:** plain SwiftUI with AppKit hosting (`NSStatusItem`, `NSPopover`, `NSPanel`). Use standard controls: `.bordered` / `.borderedProminent` buttons, `.controlSize(.small)` in the popover, `Toggle`, `Form`-style settings groups, `Divider`, SF Symbols.
- **Reuse existing components before creating new ones:** `EmptyStateView`, `AccessStateView`, `MeetingActionsView`, `CalendarHeaderView`, `CalendarMonthView`, `AgendaListView`, `EventDetailView`, `ToolbarView`.
- Put logic in `CalAheadCore`, not in views.

## Layout patterns

- **Popover:** a vertical stack. Header row (today's date in `.headline`, Open Calendar and Settings icons) → Now/Next summary with overlap warning, or "Nothing coming up" → `Divider` → month header and compact month → `Divider` → agenda. On today the agenda opens at the first meeting that hasn't ended; ended meetings show their title in `.secondary`. Within the hour, Next leads with the wait ("in 10 min · 10:30"). Event detail pushes in place, with a back control, and lines its calendar dot, time, Join and location up on one 18 pt icon column. One primary action is visible at a time: the first joinable Now/Next meeting gets `.borderedProminent` Join/Rejoin, and every other Join stays `.bordered`.
- **Agenda rows:** calendar dot, title, and a time line that also names the call provider ("10:00 – 10:35 · Google Meet"). Join sits at the row's trailing edge, in line with Join in Now/Next. With meeting titles hidden, event detail also leaves out the location and event link. Muting a reminder lives in event detail, as a bell toggle that can turn the reminder back on.
- **Demo:** a "Demo schedule" banner with Exit Demo. Controls look and behave as in real use; Join explains that the meeting is a sample instead of being disabled.
- **Menu-bar title:** `[calendar dot] title… countdown`. If space runs out, shorten the title first and keep the countdown.
- **Settings:** a standard Mac settings window with toolbar tabs (`NSTabViewController`, `.toolbar` style, `.preference` toolbar): **General** (menu bar, startup, keyboard shortcuts), **Calendars** ("Agenda and Sync" first, then one section per account), **Meetings** (countdown and Now/Next), **Reminders** (options appear once reminders are on), **About** (version, diagnostics and links to releases, issues and source on GitHub). The window title follows the tab, and the window resizes to each tab, 560 pt wide. Every tab fits its content and scrolls only past its limit (Calendars 600 pt, others the screen height). The app keeps a hidden main menu (Edit, Close, Quit) so paste and ⌘W work. Each tab is one `Form` with `.formStyle(.grouped)`. Captions go in the control's label as a second `Text`; actions sit in `LabeledContent` rows. Calendar lists use checkboxes with the calendar's color dot, grouped by account (iCloud first, Subscribed and Other last); repeated names in one account get a number. The countdown's own calendars are picked in a sheet grouped the same way. Blocked states (Calendar access off, notifications blocked) offer the way out in place. No in-window back button and no tabs-within-tabs.
- **Onboarding:** leading-aligned cards (`.primary.opacity(0.04)`, radius 12). Preferences are switches, not buttons. Once access is granted, the one prominent button (Finish Setup) is pinned in a `.bar` footer so it never scrolls away.
- **States:** every view handles no calendar access, access denied, no events, loading, and error. Use `EmptyStateView`, with a title and one sentence that says what to do. Error titles use `.red`.
- **Banners** (demo, reminders paused): full-width `.caption` strips, 14 pt side padding, `.primary.opacity(0.04)` background, `.small` controls.
- **Capitalization:** push buttons and menu items use title case ("Finish Setup", "Check Again"). Headings, toggles, captions and messages use sentence case.

## References

- **Apple's own menu-bar extras and Calendar.app.** Take control styles, density and semantic color. The app should sit naturally beside them.
- **Native screenshots in `docs/`.** These are rendered from the real views by `VisualSmokeTests` and show the current look.

## Never

- Custom color palettes, gradients or brand-green inside the native app. The app follows the system accent.
- Web-style UI in the app: custom-drawn buttons, oversized padding, card shadows, hover-heavy effects.
- Emoji as icons. Use SF Symbols in the app.
- Truncating the countdown, or hiding the Join action behind extra clicks.
- Non-HTTPS meeting links, or any UI that implies CalAhead edits calendars.
- Turning anything on silently (launch at login, reminders).
