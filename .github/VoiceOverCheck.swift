// SPDX-License-Identifier: MPL-2.0
import AppKit
import ApplicationServices

// Disposable GitHub desktop only. Never inspect a developer's personal clipboard.
guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true",
  ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted",
  NSWorkspace.shared.isVoiceOverEnabled, AXIsProcessTrusted()
else { exit(40) }

let app = Process()
app.executableURL = URL(fileURLWithPath: ".build/ownCalendar.app/Contents/MacOS/OwnCalendar")
app.arguments = ["--smoke-test", "--dense-week", "--require-voiceover"]
try app.run()
let target = AXUIElementCreateApplication(app.processIdentifier)
func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
  var value: CFTypeRef?
  guard AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success else { return nil }
  return value
}
func press(_ key: CGKeyCode, flags: CGEventFlags = []) {
  guard app.isRunning,
    NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
  else { exit(41) }
  let source = CGEventSource(stateID: .hidSystemState)
  func send(_ code: CGKeyCode, _ down: Bool, _ state: CGEventFlags) {
    guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else {
      exit(42)
    }
    event.flags = state
    event.post(tap: .cghidEventTap)
    Thread.sleep(forTimeInterval: 0.075)
  }
  // VoiceOver tracks modifier transitions, including the Control-Option chord.
  let modifiers: [(CGKeyCode, CGEventFlags)] = [
    (59, .maskControl), (58, .maskAlternate), (56, .maskShift),
  ]
  var held: CGEventFlags = []
  for (code, flag) in modifiers where flags.contains(flag) {
    held.insert(flag)
    send(code, true, held)
  }
  send(key, true, flags)
  send(key, false, flags)
  for (code, flag) in modifiers.reversed() where flags.contains(flag) {
    held.remove(flag)
    send(code, false, held)
  }
}
var schedule: AXUIElement?
for _ in 0..<120 where app.isRunning {
  Thread.sleep(forTimeInterval: 0.1)
  guard let running = NSRunningApplication(processIdentifier: app.processIdentifier) else {
    continue
  }
  if !running.isActive {
    running.activate(options: [])
    continue
  }
  guard let focused = attribute(target, kAXFocusedUIElementAttribute),
    CFGetTypeID(focused) == AXUIElementGetTypeID()
  else { continue }
  let table = focused as! AXUIElement
  if let rows = attribute(table, kAXRowsAttribute) as? [AXUIElement], rows.count == 700 {
    schedule = table
    break
  }
}
guard let schedule else {
  print("No focused schedule with 700 rows")
  exit(43)
}
let clipboard = NSPasteboard.general
var heard = Set<String>()
for _ in 0..<3 {
  Thread.sleep(forTimeInterval: 0.7)
  press(125, flags: [.maskSecondaryFn, .maskNumericPad])
  Thread.sleep(forTimeInterval: 1.1)
  if let selection = attribute(schedule, kAXSelectedRowsAttribute) as? [AXUIElement],
    let selected = selection.first, let index = attribute(selected, kAXIndexAttribute) as? Int
  {
    print("Selected row", index)
  }
  let previous = clipboard.changeCount
  // VO-Shift-C copies the last phrase spoken by the system screen reader.
  press(8, flags: [.maskControl, .maskAlternate, .maskShift])
  for _ in 0..<15 where clipboard.changeCount == previous {
    Thread.sleep(forTimeInterval: 0.06)
  }
  guard clipboard.changeCount != previous, let phrase = clipboard.string(forType: .string) else {
    print("No copied phrase")
    continue
  }
  if let found = phrase.range(of: "Prueba [0-9]+", options: .regularExpression) {
    let title = String(phrase[found])
    heard.insert(title)
    print("VoiceOver identified", title)
  } else {
    print("No sample title in the spoken phrase")
  }
  clipboard.clearContents()
  if heard.count == 2 { break }
}
app.waitUntilExit()
guard app.terminationStatus == 0, heard.count == 2 else { exit(44) }
