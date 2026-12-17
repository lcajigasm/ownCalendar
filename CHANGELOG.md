# Release history

## [0.3.2](https://github.com/lcajigasm/ownCalendar/releases/tag/v0.3.2) · 2026-12-17 (build 7)

- Google and Microsoft sessions on macOS now survive a restart. Sign in once after upgrading. The local Keychain stores refresh tokens, calendar selections and visibility. Disconnect to remove the saved login.

- On macOS, use **Añadir cuenta** in Google or Microsoft to connect another account. Choose multiple calendars, hide an account from the agenda, refresh it or disconnect it independently.

## [0.3.1](https://github.com/lcajigasm/ownCalendar/releases/tag/v0.3.1) · 2026-12-17 (build 6)

- The Xcode targets for iPhone, iPad and Apple TV now match the Mac version and build. The GitHub installer is for macOS.
- Sign in to Google Calendar or Microsoft Outlook in the browser without registering a developer application. The signed Mac app includes both desktop OAuth clients and uses PKCE.
- Calendar access is read-only. Google Tasks and Microsoft To Do are optional. Reconnect after closing the app or when the session expires.
- Google verification is pending. Google may display a warning or limit new connections until approval. Microsoft room lookup can require administrator consent.
- The release build checks both clients before packaging. The updated privacy policy explains how Google data is handled.

## [0.3.0](https://github.com/lcajigasm/ownCalendar/releases/tag/v0.3.0) · 2026-12-17 (build 4)

- Mac, iPhone and iPad remember calendar access and allow creating, editing and deleting individual events through EventKit. Changes to a single occurrence leave the rest of the series in place.
- iPhone and iPad include a private local agenda, daily and weekly views, search and an editor.
- Apple TV shows a 14-day family agenda from a direct HTTPS calendar feed with titles hidden by default.
- Added App Store archive checks, simulator scenarios, privacy and support pages.

## [0.2.1](https://github.com/lcajigasm/ownCalendar/releases/tag/v0.2.1) · 2026-12-17

- The signed app now includes the MPL-2.0 license, a rights notice and a link to the exact source revision in `Contents/Resources`. The ownCalendar brand and original artwork remain reserved.
- The five-language guides and offline help now cover installation, updates, download verification and licensing.
- Release checks compare the app and extension versions before signing and verify the license and notice in the packaged app.

[Compare with 0.2.0](https://github.com/lcajigasm/ownCalendar/compare/v0.2.0...v0.2.1)

## [0.2.0](https://github.com/lcajigasm/ownCalendar/releases/tag/v0.2.0) · 2026-12-17

- Booking servers can refresh availability from CalDAV while the Mac is offline. Failed refreshes suspend bookings.
- CalDAV downloads preserve edits made while a refresh is in progress.
- The floating mini calendar reconnects after native Split View transitions.
- The inspector refreshes selected occurrences and tracks freshness separately for each source.
- The signed app and a sandboxed widget reader now exchange synthetic data during packaging checks.

[Compare with 0.1.0](https://github.com/lcajigasm/ownCalendar/compare/v0.1.0...v0.2.0)

## [0.1.0](https://github.com/lcajigasm/ownCalendar/releases/tag/v0.1.0) · 2026-12-16

First public universal DMG for macOS 14 and later. The host, Share extension and widgets are signed with Developer ID. The app and disk image carry Apple notarization tickets.
