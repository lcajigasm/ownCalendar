"""Instrument only the SwiftPM debug demo in the temporary release checkout."""
from pathlib import Path
import subprocess
import sys

HOOK = """
        if let output = ProcessInfo.processInfo.environment["PROFILE_WINDOW"] {
          period = .week
          NSApp.appearance = NSAppearance(named: .aqua)
          NSApp.activate(ignoringOtherApps: true)
          window.makeKeyAndOrderFront(nil)
          try await Task.sleep(for: .seconds(3))
          window.contentView?.layoutSubtreeIfNeeded()
          window.displayIfNeeded()
          // The sidebar uses a separate layer omitted by NSView.cacheDisplay.
          let capture = Process()
          capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
          capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), output]
          try capture.run()
          while capture.isRunning { try await Task.sleep(for: .milliseconds(100)) }
          exit(capture.terminationStatus)
        }
"""


def instrument():
    path = Path("Sources/OwnCalendar/Workspace.swift")
    source = path.read_text()
    marker = "        state.agenda = sample\n        func save("
    if source.count(marker) != 1 or "#if DEBUG && SWIFT_PACKAGE" not in source:
        raise RuntimeError("Review the demo capture hook for this release")
    path.write_text(source.replace(marker, "        state.agenda = sample\n" + HOOK + "        func save("))


def verify(path):
    from PIL import Image
    with Image.open(path) as image:
        if image.format != "PNG" or image.width < 900 or image.height < 500:
            raise ValueError("Invalid calendar capture")
        # Inspect the interior, excluding the window frame and title bar.
        gray = image.convert("L")
        for top, bottom in ((0.12, 0.38), (0.42, 0.80)):
            region = gray.crop((int(gray.width * .025), int(gray.height * top),
                                int(gray.width * .155), int(gray.height * bottom)))
            hist = region.histogram()
            if min(sum(hist[:155]), sum(hist[200:])) < region.width * region.height * .005:
                raise ValueError(f"Missing sidebar content at {top}–{bottom}")


if __name__ == "__main__":
    if sys.argv[1:] == ["instrument"]:
        instrument()
    elif sys.argv[1:] == ["capture"]:
        import os
        target = Path("../profile-week.png").resolve()
        for attempt in range(3):
            target.unlink(missing_ok=True)
            try:
                subprocess.run([".build/debug/OwnCalendar",
                                "--smoke-test", "--screenshots", "-AppleLocale", "es_ES",
                                "-AppleLanguages", "(es)"], check=True, timeout=45,
                               env=dict(os.environ, PROFILE_WINDOW=str(target)))
                verify(target)
                break
            except (OSError, ValueError, subprocess.SubprocessError) as error:
                print(error, flush=True)
                if attempt == 2:
                    raise
    else:
        verify(sys.argv[1])
