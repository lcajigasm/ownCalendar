# ownCalendar for Mac

[![macOS checks](https://github.com/lcajigasm/ownCalendar/actions/workflows/mac.yml/badge.svg)](https://github.com/lcajigasm/ownCalendar/actions/workflows/mac.yml)
[![macOS preview](https://github.com/lcajigasm/ownCalendar/actions/workflows/preview.yml/badge.svg)](https://github.com/lcajigasm/ownCalendar/actions/workflows/preview.yml)
[![Documentation](https://github.com/lcajigasm/ownCalendar/actions/workflows/pages.yml/badge.svg)](https://lcajigasm.github.io/ownCalendar/en/)

Plan a week, turn a sentence into an event and find time for a meeting without creating an account. ownCalendar stores your local agenda in SQLite on your Mac. You can bring in calendars from macOS, subscribe to an ICS feed or run your own sync and booking services.

**0.1 preview · Apple silicon · macOS 14+ deployment target.** The app interface is in Spanish. Choosing en_US or en_GB under **Archivo → Vista y aspecto** switches dates and the chronological list’s accessibility labels to English. Use sample data while evaluating it. Keep a separate backup of your calendar before importing anything.

[English](https://lcajigasm.github.io/ownCalendar/en/) · [Español](https://lcajigasm.github.io/ownCalendar/es/) · [Français](https://lcajigasm.github.io/ownCalendar/fr/) · [Deutsch](https://lcajigasm.github.io/ownCalendar/de/) · [Italiano](https://lcajigasm.github.io/ownCalendar/it/)

<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/images/week-light.png">
  <img alt="A week in ownCalendar with a design review, train journeys and personal plans" src="docs/images/week.png">
</picture>

[Download the illustrated offline guide in all five languages](https://lcajigasm.github.io/ownCalendar/ownCalendar-help.zip). Extract the ZIP and open `index.html`. Select any screenshot to browse the gallery. Use the arrow keys to move between images, choose **Actual size** to inspect a detail and press Escape to return to the guide. Search and the gallery work offline.

## Install

Install with Homebrew from the [ownCalendar cask](https://github.com/lcajigasm/homebrew-tap/blob/main/Casks/owncalendar.rb).

```sh
brew install --cask lcajigasm/tap/owncalendar
```

Or download `ownCalendar-<version>-universal.dmg` from the [latest release](https://github.com/lcajigasm/ownCalendar/releases/latest), open it, drag **OwnCalendar** to **Applications** and launch it from there. Releases run on Apple silicon and Intel Macs with macOS 14 or later. They are signed with Developer ID and notarized by Apple. The app and both extensions share the `group.dev.owncalendar.mac` App Group, so widgets and the Share extension work with your agenda. Updates are manual.

A push to `main` that changes app code or packaging also builds a signed and notarized disk image. To try it, sign in to GitHub, open [macOS preview builds](https://github.com/lcajigasm/ownCalendar/actions/workflows/preview.yml), choose a successful run and download the **ownCalendar-universal** artifact. In the extracted folder, run `shasum -a 256 -c *.dmg.sha256` and compare the digest with the one on the run’s **Summary** page.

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
| See existing accounts | [Read calendars and dated reminders through EventKit](https://lcajigasm.github.io/ownCalendar/en/sources.html). Local edits stay separate from those accounts |
| Subscribe to a CalDAV calendar | [Discover events and tasks](https://lcajigasm.github.io/ownCalendar/en/sources.html#part-3) on an HTTPS server. Read-only access has been tested with local Radicale and Xandikos servers |
| Read Google Calendar and Tasks | [Connect a desktop OAuth client](https://lcajigasm.github.io/ownCalendar/en/sources.html#part-5) to view a personal or shared calendar, Meet links, task lists and subtasks. Live Google account verification is pending |
| Read Outlook and Microsoft To Do | [Use a Microsoft Entra desktop client](https://lcajigasm.github.io/ownCalendar/en/sources.html#part-6) to view a primary or delegated calendar, Teams links and room capacity. Live Microsoft account verification is pending |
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

### Releases

With `MACOS_SIGN_IDENTITY`, `APPLE_TEAM_ID`, `APPLE_API_KEY_PATH`, `APPLE_API_KEY_ID` and `APPLE_API_ISSUER_ID` set, `scripts/package.sh` signs both extensions and then the app with Developer ID. Each bundle gets its profile from [Extensions/Profiles](Extensions/Profiles) and the permissions in [Host.entitlements](Extensions/Host.entitlements) or [Extensions.entitlements](Extensions/Extensions.entitlements), plus its application identifier and team. Then the script checks them with `scripts/verify_bundle.py --distribution`. Apple notarizes the app and the image, and the script staples both tickets. Gatekeeper must accept the copy taken from the image.

The [macOS preview](.github/workflows/preview.yml) workflow does this for the paths listed in its push filter on `main`. It takes the certificate and the App Store Connect key from the repository secrets `MACOS_CERT_P12`, `MACOS_CERT_PASSWORD`, `APPLE_API_KEY_P8`, `APPLE_API_KEY_ID` and `APPLE_API_ISSUER_ID`. To publish a release, set `CFBundleShortVersionString` in [Info.plist](Info.plist) and push the matching tag, such as `v0.1.0`. The workflow attaches the disk image and `SHA256SUMS` to a GitHub release. The Developer ID profiles name the signing certificate, so they have to be generated again when the certificate is renewed.

### Check a development build with shared data

Register the app, Widgets and Share identifiers for the same team and enable `group.dev.owncalendar.mac` for all three. Use [Provisioned.xcconfig](Extensions/Provisioned.xcconfig) when building in Xcode. With the development team ID in `TEAM_ID` and the path to the built app in `APP_PATH`, run

```sh
python3 scripts/verify_bundle.py --provisioned "$TEAM_ID" "$APP_PATH"
```

This local check compares each signed identifier, team, signing certificate and shared group with its embedded [provisioning profile](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles). The ad hoc build fails this check by design. On the provisioned Mac, share a sample selection, open the resulting draft, and check that a private appointment appears as busy in the widget. Releases are checked the same way with `--distribution`.

## Verify a change

Open a [macOS run](https://github.com/lcajigasm/ownCalendar/actions/workflows/mac.yml) and read **Summary** for the commit, runner, architecture and outcome of each check. Compilation, simulated contracts and local execution have separate rows. A skipped check provides no evidence. The provider tests below use synthetic Calendar and Reminders records and simulated responses from Zoom, Teams, Webex, Google Meet, Google Calendar, Tasks, Microsoft Graph and Todoist. Google and Microsoft OAuth callbacks run on temporary loopback ports with simulated token exchanges. The tests require no account tokens.

```sh
scripts/build.sh
"$(swift build --show-bin-path)/SyncChecks" --provider-contracts
.build/ownCalendar.app/Contents/MacOS/OwnCalendar --smoke-test
python3 -m unittest discover -s Services -v
"$(swift build --show-bin-path)/SyncChecks" --local-discovery
python3 -m scripts.verify_sync
python3 scripts/check_secrets.py
```

The card test combines two themes, five colors, selection, increased contrast and differentiation without color. In each of 80 images, the title and time must each have more than 20 stroke pixels with at least 4.5 to 1 contrast against the background. The test also checks that Reduce Motion disables window animations. The measurement covers these text samples only. Run it with `.build/ownCalendar.app/Contents/MacOS/OwnCalendar --smoke-test --dense-week --audit-accessibility --audit-cards`.

The Bonjour test publishes a temporary service visible only on this Mac, discovers it and checks its removal. The sync test disconnects the client after the server commits a write, restores the queue and verifies that retrying creates no duplicate. See [local network setup](https://lcajigasm.github.io/ownCalendar/en/sync.html#part-1) for the optional HTTPS proxy announcement.

The [two-Mac profile test](https://github.com/lcajigasm/ownCalendar/actions/workflows/profile.yml) sends an encrypted profile from Apple silicon to Intel and back. Each Mac downloads the same public UK bank holiday feed. The test transfers a disposable account's calendar history between loopback servers, rotates credentials and checks that private edits never reach the shared calendar. Only synthetic data uses the publicly reproducible test key. The test does not connect to your accounts or iCloud Drive. The [first successful round trip](https://github.com/lcajigasm/ownCalendar/actions/runs/49898013624) used macOS 26.7.3 on arm64 and macOS 15.8.3 on x86_64. The Intel runner also exercised all six views and the Spanish and English accessibility checks.

To repeat all three phases on one Mac with separate temporary stores and an internet connection, run

```sh
swift build --product ProfileChecks
python3 scripts/verify_profile.py
```

To run the CalDAV integration tests, use Python 3.12 and temporary local servers. On Radicale and Xandikos, two clients with independent caches read the same test collection. One skips updates while a series is edited and a task is deleted. After refreshing, both match a full download, including the rescheduled occurrence. The test verifies that the remote file stays unchanged. If the server rejects the requested revision or returns a different ETag, the previous copy is retained. Tests with iCloud, Fruux and separate physical devices are still pending.

```sh
python3.12 -m venv .build/dav-env
.build/dav-env/bin/python -m pip install -r scripts/dav-requirements.txt
.build/dav-env/bin/python scripts/verify_dav.py
```

On an interactive Mac, run `.build/ownCalendar.app/Contents/MacOS/OwnCalendar --smoke-test --audit-windows` to move test windows between connected displays, restore their geometry, switch in and out of full screen with the mini calendar open and test the app’s Dock icon.

The [VoiceOver check](.github/workflows/accessibility.yml) reads the last announced phrase after keyboard navigation on a disposable Mac. The [signed update check](.github/workflows/signed-update.yml) installs two signed previews in sequence and restores the earlier build, checking both windows after each change.

After `scripts/build.sh`, run `python3 scripts/verify_windows.py` to test a full quit and relaunch. It signs a separate test copy and enables macOS window restoration for those processes only. Two windows must recover their individual dates, views, inspector settings, toolbar IDs, sizes and positions. The test uses synthetic data and leaves your app preferences unchanged.

For an interactive check, run `python3 scripts/verify_windows.py --split` with room for two 900-point windows. After the relaunch check, use the green window button to [pair the two test windows in Split View](https://support.apple.com/guide/mac-help/mchl4fbe2921/mac). Keep the mini calendar visible. The check allows two minutes and requires both full-screen windows to be visible side by side on one display in the active Space.

The [Native Split View workflow](.github/workflows/split-view.yml) uses a disposable GitHub Mac. Choose Apple silicon or Intel and leave the preview ID empty to build from source. To test a signed image, supply the run ID of a successful preview push on `main`. The [Apple silicon run](https://github.com/lcajigasm/ownCalendar/actions/runs/49922274851) verified full-screen transitions, Dock visibility and window restoration before pairing both calendars. It checked the mini calendar was still visible after the switch to the new Space.

The [monthly review](https://github.com/lcajigasm/ownCalendar/actions/workflows/review.yml) checks the public manuals and six public calendars. To repeat the live feed check after building, run `"$(swift build --show-bin-path)/SyncChecks" --public-feeds`. It uses the app’s download and import code with the built-in catalog and no personal accounts.

Before publishing a tagged release, GitHub compares both manuals with the reviewed baseline and generates a temporary test worksheet. A change to a chapter, heading hierarchy or section anchor stops publication. Run macOS preview manually on main to rehearse this check. Testing the workflows in both apps requires test accounts.

For the [upgrade and rollback drill](https://lcajigasm.github.io/ownCalendar/en/development.html#part-5), run `python3 scripts/verify_upgrade.py` from a full Git checkout. It builds the data modules at `14de6ce` and from your working tree. A temporary database holds the test agenda, draft, attachment and pending sync operation. The test forces two failures. It mounts a private 64 MiB disk image and fills it until SQLite reports a full disk. It also limits the size of files written by one child process. Each time it verifies the last revision, pending operation and draft before testing recovery.

See the [performance measurements](https://lcajigasm.github.io/ownCalendar/en/performance.html), [feature coverage](https://lcajigasm.github.io/ownCalendar/en/coverage.html) and [implementation checklist](TODO.md) for what has been tested and what remains open. The deployment target still needs validation on a physical Mac running macOS 14.

### Compare calendar workflows

The [comparison worksheet](https://lcajigasm.github.io/ownCalendar/en/coverage.html) includes 76 checks for weekly planning, invitation changes, overdue tasks, bookings, macOS widgets, delegation and attachments. Select **Record test** to log the app version, account plan, actions, errors and outcome. Online and offline runs are independent. Export the JSON before closing the tab. Import it to resume in any of the five languages. The worksheet runs locally and sends no test results to GitHub.

For a local CSV covering each chapter and nested heading, install the [website dependencies](website/requirements.txt) and run `python3 -m scripts.check_parity --worksheet .build/paridad.csv`. The command verifies both live manuals against the reviewed baseline before creating a new file. The Spanish worksheet starts with untested rows for both network conditions. Keep it local and use synthetic accounts.

The [Spanish guide](GUIDE.es.md) and [reference documents](docs/) feed the multilingual website. Follow the [documentation build instructions](website/CONTRIBUTING.txt) to check links, translations and screenshots. Choose **Archivo → Diagnóstico y soporte** to preview a local text report. You can opt into aggregate counts before saving. When [reporting an issue](https://github.com/lcajigasm/ownCalendar/issues/new?template=preview.yml), include your macOS version, build commit and steps using sample events. Remove personal data and account keys from attachments.
