# ownCalendar

[![Code license: MPL-2.0](https://img.shields.io/badge/code-MPL--2.0-1769aa)](LICENSE)
[![Latest release](https://img.shields.io/github/v/release/lcajigasm/ownCalendar)](https://github.com/lcajigasm/ownCalendar/releases/latest)
[![macOS checks](https://github.com/lcajigasm/ownCalendar/actions/workflows/mac.yml/badge.svg)](https://github.com/lcajigasm/ownCalendar/actions/workflows/mac.yml)
[![macOS preview](https://github.com/lcajigasm/ownCalendar/actions/workflows/preview.yml/badge.svg)](https://github.com/lcajigasm/ownCalendar/actions/workflows/preview.yml)
[![Documentation](https://github.com/lcajigasm/ownCalendar/actions/workflows/pages.yml/badge.svg)](https://lcajigasm.github.io/ownCalendar/en/)

[![Download on the App Store](website/assets/app-store/en.svg)](https://apps.apple.com/app/id6848560723)

Choose your device · [iPhone](https://apps.apple.com/app/id6848560723?platform=iphone) · [iPad](https://apps.apple.com/app/id6848560723?platform=ipad) · [Apple TV](https://apps.apple.com/app/id6848560723?platform=tv) · [Mac (universal DMG)](https://github.com/lcajigasm/ownCalendar/releases/latest)

Requires iOS 17+, iPadOS 17+, tvOS 17+ or macOS 14+.

Use the same calendar account on Mac, iPhone and iPad to sync events. Device-only events stay separate. Apple TV displays a read-only family ICS feed. [Build and review checklist](AppStore/README.md).

[Download the iPhone demo (MP4, 46 seconds, 2.8 MB)](https://github.com/lcajigasm/ownCalendar/releases/download/v0.3.0/ownCalendar-iOS-0.3.0-4.mp4) to see how to create a device-only event, add a location and navigate between days. The demo uses the Spanish interface.

## Mac

Plan a week, turn a sentence into an event and find time for a meeting without creating an account. ownCalendar stores your local agenda in SQLite on your Mac. You can bring in calendars from macOS, subscribe to an ICS feed or run your own sync and booking services.

**macOS 14+ · Apple silicon and Intel · Signed with Developer ID and notarized by Apple**

[Download the Mac DMG](https://github.com/lcajigasm/ownCalendar/releases/latest) · [Install or update](#install) · [Quick start](#try-it-in-five-minutes) · [Privacy](#data-and-privacy) · [Release notes](CHANGELOG.md) · [Contribute](CONTRIBUTING.md)

 The app interface is in Spanish. Choosing en_US or en_GB under **Archivo → Vista y aspecto** switches dates and the chronological list’s accessibility labels to English. Use sample data while evaluating it. Keep a separate backup of your calendar before importing anything.

[English](https://lcajigasm.github.io/ownCalendar/en/) · [Español](https://lcajigasm.github.io/ownCalendar/es/) · [Français](https://lcajigasm.github.io/ownCalendar/fr/) · [Deutsch](https://lcajigasm.github.io/ownCalendar/de/) · [Italiano](https://lcajigasm.github.io/ownCalendar/it/)

<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/images/week-light.png">
  <img alt="A week in ownCalendar with a design review, train journeys and personal plans" src="docs/images/week.png">
</picture>

[Download the illustrated offline guide in all five languages](https://lcajigasm.github.io/ownCalendar/ownCalendar-help.zip). Extract the ZIP and open `index.html`. Select any screenshot to browse the gallery. Use the arrow keys to move between images, choose **Actual size** to inspect a detail and press Escape to return to the guide. Search and the gallery work offline.

## Install

### Homebrew

Install from the [ownCalendar cask](https://github.com/lcajigasm/homebrew-tap/blob/main/Casks/owncalendar.rb).

```sh
brew install --cask lcajigasm/tap/owncalendar
```

To update an existing Homebrew installation, run `brew update && brew upgrade --cask lcajigasm/tap/owncalendar`.

### Disk image

Download `ownCalendar-<version>-universal.dmg` from the [latest release](https://github.com/lcajigasm/ownCalendar/releases/latest), open it, drag **OwnCalendar** to **Applications** and launch it from there.

For a manual update, save a JSON backup from **Archivo**, quit the app and replace the old copy in **Applications**. The app, widgets and Share extension use the same App Group.

<details>
<summary>Verify the download or try a development build</summary>

Download the DMG and `SHA256SUMS` from the same release into an empty folder. In that folder run the following command and check that the DMG reports `OK`. If it fails, discard the download and fetch both files again.

```sh
shasum -a 256 -c SHA256SUMS
```

A push to `main` that changes app code or packaging also builds a signed and notarized disk image. To try it, sign in to GitHub, open [macOS preview builds](https://github.com/lcajigasm/ownCalendar/actions/workflows/preview.yml), choose a successful run and download the **ownCalendar-universal** artifact. In the extracted folder, run `shasum -a 256 -c *.dmg.sha256` and compare the digest with the one on the run’s **Summary** page.

</details>

## Try it in five minutes

1. Choose **Empezar sin conectar cuentas** to start with a local calendar.
2. Type `Dentista el próximo martes de 9 a 10 en Madrid` and press Return. Check the date, time and location in the editor before saving.
3. Add `Tarea: Llamar a Ana cada dos viernes #Casa !30m`. Open **Panel de tareas** to complete or reopen it.
4. Switch to **Semana**, drag an event to a different day and press **⌘Z** to undo. Press **⇧⌘L** for a chronological list of the current day or week. Use **⌘T** to return to today or **⌘J** to jump to a date.
5. Open **Huecos** to see available times. Hidden calendars still count toward availability.

| Review an event before saving | Find a meeting time |
| --- | --- |
| ![Event editor with calendar, time zone and recurrence controls](docs/images/editor.png) | ![Available times and booking options](docs/images/availability.png) |

| Check pending tasks across lists | Plan a quarter |
| --- | --- |
| ![Local tasks with dated and undated entries](docs/images/tasks.png) | ![Quarter view spanning three months](docs/images/quarter.png) |

## Working with your calendar

| Goal | Where to start |
| --- | --- |
| Plan across calendars | [Day, week, month, quarter, year and agenda views](https://lcajigasm.github.io/ownCalendar/en/calendar.html), saved calendar sets and independent windows |
| Move from Calendar, BusyCal or Fantastical | [Preview an ICS import](https://lcajigasm.github.io/ownCalendar/en/migration.html) and check matching entries before applying changes |
| See existing accounts | [Connect once and create, edit or delete events in writable macOS calendars through EventKit](https://lcajigasm.github.io/ownCalendar/en/sources.html). Local edits stay separate from those accounts |
| Subscribe to a CalDAV calendar | [Discover events and tasks](https://lcajigasm.github.io/ownCalendar/en/sources.html#part-3) on an HTTPS server. Read-only access has been tested with local Radicale and Xandikos servers |
| Read Google Calendar and Tasks | [Sign in with Google](https://lcajigasm.github.io/ownCalendar/en/sources.html#part-5) to view personal and shared calendars, Meet links, task lists and subtasks. Desktop OAuth, primary calendar sync, incremental refresh and task lists were verified with one Google account |
| Read Outlook and Microsoft To Do | [Sign in with Microsoft](https://lcajigasm.github.io/ownCalendar/en/sources.html#part-6) to view multiple calendars or a delegated mailbox, Teams links and room capacity. Desktop OAuth, primary calendar reads and delta refresh were verified with one personal Microsoft account. Delegated mailboxes, rooms and To Do still need live testing |
| Manage Todoist tasks | [Connect a test account](https://lcajigasm.github.io/ownCalendar/en/sources.html#part-4) to create, rename and complete tasks. Live account verification is pending |
| Coordinate with others | [Review invitations](https://lcajigasm.github.io/ownCalendar/en/meetings.html) and [host booking pages, polls and RSVPs](https://lcajigasm.github.io/ownCalendar/en/booking.html) |
| Connect your tools | [Shortcuts, Spotlight, AppleScript, Raycast and keyboard commands](https://lcajigasm.github.io/ownCalendar/en/shortcuts.html) |
| Run your own infrastructure | [Sync or share a local calendar](https://lcajigasm.github.io/ownCalendar/en/sync.html) or [configure automation](https://lcajigasm.github.io/ownCalendar/en/automation.html) |

![Month view with color-coded calendars and a December sample agenda](docs/images/month.png)

### Read a busy week

In **Vista y aspecto**, choose a first weekday, text size and 12-hour or 24-hour clock. Press **⇧⌘L** in the day or week view to list events in order. Move with the arrow keys and press Return or Space to open the inspector.

The inspector follows changes to external events on refresh and clears the details when you disconnect the source. Open **Gestionar calendarios** to check when each external collection was last read.

When VoiceOver is active in a new window, Day and Week open in chronological order. Press ⇧⌘L to switch views. Your manual choice lasts until you close that window. Task labels include pending or completed status. With Differentiate Without Color, timed cards show the calendar name and tasks have a dashed outline.

![Chronological list in English with a 12-hour clock and sample events](docs/images/chronological-en.png)

### Menu bar calendar

Choose **Separar** to keep a floating agenda visible across Spaces. You can hide the Dock icon with **Ocultar icono del Dock** and bring it back from the same menu. Close the floating window before sharing your screen if it shows personal events.

![Detached menu bar calendar showing quick entry, upcoming events and the Dock option](docs/images/mini.png)

### Widgets

The [widget guide](https://lcajigasm.github.io/ownCalendar/en/extensions.html#part-2) explains calendar sets and quick actions. Run `swift run WidgetChecks --preview` to render these SwiftUI views with a sample agenda. Live updates use the App Group that releases provision for the app and its extensions. A local ad hoc build has none.

![SwiftUI preview of Date, Month, Next Meeting, Agenda and Tasks widgets](docs/images/widgets.png)

### Video meetings

Open a saved, nonrecurring local event and select **Videollamadas**. The [meeting guide](https://lcajigasm.github.io/ownCalendar/en/meetings.html#part-3) covers Zoom, Teams, Webex and Google Meet. Set **Título de la sala** to keep a private event title out of the request to the meeting provider. The preview shows the name the provider will receive. Save the event before creating the room. Templates keep the account, public name and fixed links, and omit the original managed room link.

This preview requires manually supplied OAuth tokens. Tests use simulated provider responses. Cancel a remote meeting before deleting its local event.

![Video meeting account setup with provider and default account selectors](docs/images/video.png)

### Booking availability

A separate booking server can refresh free/busy intervals from a dedicated CalDAV collection while the Mac is disconnected. Follow the [booking guide](https://lcajigasm.github.io/ownCalendar/en/booking.html) to bind the resource and schedule the query. A failed refresh suspends bookings. Local calendar snapshots expire after an hour by default.

The [publisher exit test](.github/workflows/availability.yml) uses a short-lived synthetic publication from Swift. Once the macOS job ends, a Linux job restores the booking database, checks that a stale form cannot book a slot and tests independent CalDAV resources against Radicale and Xandikos.

![Booking page with time slots and time zone selection](docs/images/booking.png)

## Data and privacy

Check the [provider matrix](https://lcajigasm.github.io/ownCalendar/en/coverage.html#part-2) before connecting an account. It distinguishes direct connections from macOS access and lists what happens to private events, attendees, attachments, alerts and unsupported fields.

The app works offline with a local agenda. Calendar access, contacts, location and notifications are optional. Review [permissions and network connections](https://lcajigasm.github.io/ownCalendar/en/privacy.html) before connecting services. There is no built-in telemetry.

You can transfer preferences, templates, filters and private annotations between Macs with a [separate encrypted profile](https://lcajigasm.github.io/ownCalendar/en/sync.html). Keep its key outside the synchronized folder.

Use **Archivo** to save a JSON backup before importing. JSON preserves the local agenda, including tasks and recurrence exceptions. ICS is useful for exchange and covers a subset of the data. Keep exports in a protected location. The app does not independently encrypt its database or exported files.

| Check matches before import | Choose what system services can access |
| --- | --- |
| ![ICS preview showing five matches](docs/images/migration.png) | ![Calendar permissions for Siri, Shortcuts and Spotlight](docs/images/permissions.png) |

## Build from source

Use a Mac with Apple silicon, Xcode with its license accepted and an active graphical session. The Swift package has no external package dependencies. The optional Python services require Python 3.11 or later.

```sh
git clone https://github.com/lcajigasm/ownCalendar.git
cd ownCalendar
scripts/build.sh
open .build/ownCalendar.app
```

For the app with extensions, open [ownCalendar.xcodeproj](ownCalendar.xcodeproj) and choose the **OwnCalendar** scheme and **My Mac** destination. To build both configurations and create a disk image, run the following command.

```sh
scripts/package.sh
```

The script builds in a fresh directory. It checks the signed permissions of the app and both extensions, requires Hardened Runtime and rejects Release builds that allow debugger attachment. It mounts the DMG, copies the app to a temporary directory, ejects the image and runs the copy with a temporary agenda. The DMG and SHA-256 file are in `.build/dist/`. Without signing variables the image has an ad hoc signature and no App Group.

See [development and verification](CONTRIBUTING.md) for shared containers, tests and release signing.

## Support

- [Report a bug](https://github.com/lcajigasm/ownCalendar/issues/new?template=preview.yml) with fictional data or [suggest a feature](https://github.com/lcajigasm/ownCalendar/issues/new?template=feature.yml).
- [Report a security vulnerability privately](SECURITY.md). Never post calendar exports, tokens or private links in an issue.
- Review [implementation status](TODO.md) and the [provider matrix](docs/paridad.md) before relying on an integration.

## License and brand

All original code, including the Mac app, extensions, self-hosted services, scripts and website code, is licensed under the [Mozilla Public License 2.0](LICENSE). When distributing modified versions, make the source of the covered files available under the MPL and tell recipients where to find it.

**The ownCalendar name, logo and original graphic assets are reserved.** The code license does not grant permission to reuse the artwork or imply endorsement. See [NOTICE.txt](NOTICE.txt) for the scope, third-party rights and contact information.

For the source matching an official build, select its version on the [releases page](https://github.com/lcajigasm/ownCalendar/releases) and download the source archive.

[Configure desktop OAuth for macOS builds](docs/developer/oauth.md)
