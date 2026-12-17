// SPDX-License-Identifier: MPL-2.0
import AppKit
import ApplicationServices

// Never change a developer's display or post events on a personal desktop.
guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true",
  ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted",
  AXIsProcessTrusted()
else { exit(40) }

let display = CGMainDisplayID()
func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
if CommandLine.arguments.last == "--display" {
  let modes = CGDisplayCopyAllDisplayModes(display, nil) as? [CGDisplayMode] ?? []
  print("Display modes", modes.map { "\($0.width)x\($0.height)" })
  let wide = modes.filter { $0.width >= 1820 && $0.height >= 800 }.sorted { $0.width < $1.width }
  if CGDisplayPixelsWide(display) < 1820 {
    // A process-scoped change disappears before the calendar launches.
    var config: CGDisplayConfigRef?
    guard let mode = wide.first, CGBeginDisplayConfiguration(&config) == .success,
      let config, CGConfigureDisplayWithDisplayMode(config, display, mode, nil) == .success,
      CGCompleteDisplayConfiguration(config, .forSession) == .success
    else {
      print("No mode wide enough for two 900-point windows")
      exit(41)
    }
    pause(2)
  }
  print("Desktop", CGDisplayBounds(display))
  exit(CGDisplayBounds(display).width >= 1820 ? 0 : 41)
}

func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
  var value: CFTypeRef?
  guard AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success else { return nil }
  return value
}
func children(_ node: AXUIElement) -> [AXUIElement] {
  attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? []
}
func title(_ node: AXUIElement) -> String {
  attribute(node, kAXTitleAttribute) as? String ?? ""
}
func press(_ node: AXUIElement) {
  let error = AXUIElementPerformAction(node, kAXPressAction as CFString)
  print("Selecting", title(node), error.rawValue)
  pause(0.5)
}
func choose(_ item: AXUIElement, _ label: String) -> AXUIElement {
  var entries = children(item).flatMap(children)
  for _ in 0..<10 where entries.isEmpty {
    pause(0.2)
    entries = children(item).flatMap(children)
  }
  guard let match = entries.first(where: { title($0) == label }) else {
    print("Missing", label, "in", entries.map(title))
    exit(43)
  }
  return match
}

guard let pid = Int32(CommandLine.arguments.last ?? ""),
  let running = NSRunningApplication(processIdentifier: pid),
  running.executableURL?.standardizedFileURL
    == URL(
      fileURLWithPath: ".build/ownCalendar.app/Contents/MacOS/OwnCalendar"
    ).standardizedFileURL
else { exit(44) }
let target = AXUIElementCreateApplication(pid)
running.activate(options: [])
func waitForAttribute(_ name: String) -> CFTypeRef {
  for _ in 0..<20 {
    if let value = attribute(target, name) { return value }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
  }
  print("Missing app attribute", name)
  exit(45)
}
guard let windows = waitForAttribute(kAXWindowsAttribute) as? [AXUIElement] else { exit(45) }
let raw = waitForAttribute(kAXMenuBarAttribute)
guard CFGetTypeID(raw) == AXUIElementGetTypeID() else { exit(45) }
let bar = raw as! AXUIElement
let mainWindows = windows.filter {
  guard let raw = attribute($0, kAXSizeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else {
    return false
  }
  var size = CGSize.zero
  return AXValueGetValue(raw as! AXValue, .cgSize, &size) && size.width >= 900
}
guard mainWindows.count == 2,
  let menu = children(bar).first(where: { title($0) == "Window" })
else {
  print("Main windows", mainWindows.count, "menu", children(bar).map(title))
  exit(46)
}
func click(_ point: CGPoint) {
  for kind in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    guard !running.isTerminated else { exit(48) }
    CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)?
      .post(tap: .cghidEventTap)
    pause(0.2)
  }
}
let bounds = CGDisplayBounds(display)
// The floating mini calendar may become key on launch. Focus the left calendar first.
click(CGPoint(x: bounds.width * 0.21, y: 51))
for _ in 0..<20 {
  if attribute(target, kAXFrontmostAttribute) as? Bool == true { break }
  running.activate(options: [])
  RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
}
guard attribute(target, kAXFrontmostAttribute) as? Bool == true else {
  print("Calendar not frontmost after activation")
  exit(51)
}
press(menu)
let tile = choose(menu, "Full Screen Tile")
press(tile)
let left = choose(tile, "Left of Screen")
guard attribute(left, kAXEnabledAttribute) as? Bool == true else { exit(47) }
press(left)
pause(3)
// Only one other primary window on this isolated desktop. The app verifies both
// full-screen flags, shared Space, visibility and geometry independently.
let point = CGPoint(x: bounds.width * 0.75, y: bounds.midY)
click(point)
pause(4)
if running.isTerminated { exit(0) }
print("Full screen states", mainWindows.map { attribute($0, "AXFullScreen") as? Bool ?? false })
