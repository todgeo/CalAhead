# KeyboardShortcuts

Source: https://github.com/sindresorhus/KeyboardShortcuts
Version: 2.3.0, commit 045cf174010beb335fa1d2567d18c057b8787165
License: MIT, retained in LICENSE.

The three upstream design-time #Preview declarations in Recorder.swift were
restored on 10 October 2026 after switching to complete Xcode 27.0 with matching
macro plugins. The previous Command Line Tools workaround is no longer needed.
The packaged-resource lookup below remains the runtime patch; preserve it when
refreshing this pinned dependency. Do not edit generated caches.
# Packaged resource lookup (9 October 2026)

`Utilities.swift` checks the main app's resource directory for the shortcut bundle before using `Bundle.module`. SwiftPM's generated accessor searches the app root and an absolute build path; Settings crashed after the checkout moved because neither existed. Resources remain in `Contents/Resources`, preserving the signed macOS bundle layout. `ShortcutResourceTests` verifies lookup after relocation without a build-directory fallback.

