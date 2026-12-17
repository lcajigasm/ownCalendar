# Contributing to ownCalendar

Start with the [local build](README.md#build-from-source). Use fictional events and disposable accounts. A local build needs no distribution credentials.

- **App or extension** — describe the affected view, keyboard and accessibility behavior, and macOS version. Include a regression check when fixing a bug.
- **Sync or booking** — cover offline behavior, retries, time zones and the effect on existing records. Keep tokens and calendar data out of fixtures.
- **Documentation** — edit the Spanish sources and all four translation dictionaries together. See [the publishing guide](website/CONTRIBUTING.txt).

Open a focused pull request describing the user-visible change. List commands run and anything left untested. Report security issues [privately](SECURITY.md).

## Check a development build with shared data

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

## Releases

With `MACOS_SIGN_IDENTITY`, `APPLE_TEAM_ID`, `APPLE_API_KEY_PATH`, `APPLE_API_KEY_ID` and `APPLE_API_ISSUER_ID` set, `scripts/package.sh` signs both extensions and then the app with Developer ID. Each bundle gets its profile from [Extensions/Profiles](Extensions/Profiles) and the permissions in [Host.entitlements](Extensions/Host.entitlements) or [Extensions.entitlements](Extensions/Extensions.entitlements), plus its application identifier and team. Then the script checks them with `scripts/verify_bundle.py --distribution`. Apple notarizes the app and the image, and the script staples both tickets. Gatekeeper must accept the copy taken from the image.

The [macOS preview](.github/workflows/preview.yml) workflow does this for the paths listed in its push filter on `main`. It takes the certificate and the App Store Connect key from the repository secrets `MACOS_CERT_P12`, `MACOS_CERT_PASSWORD`, `APPLE_API_KEY_P8`, `APPLE_API_KEY_ID` and `APPLE_API_ISSUER_ID`. To prepare a release, update `CFBundleShortVersionString` and increment `CFBundleVersion` together in [Info.plist](Info.plist), [Share.plist](Extensions/Share.plist) and [Widgets.plist](Extensions/Widgets.plist). Update [the changelog](CHANGELOG.md) and run the documentation checks below. Push the Mac source to main before uploading that same revision to Apple. Keep main on the candidate until publication.

### Automatic Homebrew publication

[Apple to Homebrew](.github/workflows/apple-homebrew.yml) checks the latest VALID macOS upload in App Store Connect every 15 minutes. A valid upload makes the matching Mac version **public before App Review**, including uploads intended for testing. It does not submit anything to App Review. GitHub may delay scheduled runs. Run the workflow manually on main to check immediately and force a fresh installation.

Each new version needs a higher marketing version and its own build number. If the upload and main disagree, or a published tag has a different build, the workflow fails without replacing a public DMG. An existing tag must have a complete release. The detector uses the signing workflow's App Store Connect credentials with read access to builds. It compares identifiers and version metadata, not executable hashes across signing channels.

For a new version the workflow runs macOS tests, packages the signed and notarized app, checks the app and extensions inside the DMG and compares manuals. It creates the tag and release at the checked commit. The tap's scheduled updater verifies and commits the cask. The workflow waits up to 46 minutes for the public checksum, then installs from the tap on macOS, checks Gatekeeper and compares the app, Widgets and Share against Apple. Successful installation checks are cached by version, build and DMG digest. A failed check is retried on the next schedule. Inspect both Actions logs if the tap falls behind.

If a newer public GitHub release supersedes an already published Apple build, the scheduled check skips the older cask. The tap continues to track the latest public DMG.

For a manual release independent of Apple, check the macOS and packaging runs before tagging the same commit.

```sh
version=$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)
git tag -a "v$version" -m "ownCalendar $version"
git push origin "refs/tags/v$version"
```

A matching tag publishes automatically after packaging and manual comparison succeed. The workflow attaches the disk image and `SHA256SUMS` to a GitHub release. The Developer ID profiles name the signing certificate, so they have to be generated again when the certificate is renewed.

After publication, verify the public DMG against `SHA256SUMS`, check both notarization tickets and confirm the [Homebrew cask](https://github.com/lcajigasm/homebrew-tap/blob/main/Casks/owncalendar.rb) matches the released asset. Preview images may have different checksums.

## Licensing contributions

Submit original code under [MPL-2.0](LICENSE). Keep existing notices and add `SPDX-License-Identifier: MPL-2.0` in a comment near the top of new source files, after any shebang or Swift tools directive. Include upstream terms for third-party material. Identify the author and permissions for any new graphics separately. See [the brand and artwork notice](NOTICE.txt).

Before publishing a binary, provide access to its corresponding source and include the license and notices. If distributing a fork, replace reserved branding and graphics, and point recipients to your own source archive.
