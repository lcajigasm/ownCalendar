// SPDX-License-Identifier: MPL-2.0
import AppKit
import Automation
import Domain

@objc(OwnCalendarLinkCommand)
final class CalendarLinkCommand: NSScriptCommand {
  override func performDefaultImplementation() -> Any? {
    guard let raw = directParameter as? String, let url = URL(string: raw),
      url.scheme == "owncalendar", (try? Navigation(url)) != nil
    else {
      scriptErrorNumber = -1700
      scriptErrorString = "Enlace de calendario no admitido"
      return false
    }
    NSWorkspace.shared.open(
      [url], withApplicationAt: Bundle.main.bundleURL,
      configuration: NSWorkspace.OpenConfiguration())
    return true
  }
}
