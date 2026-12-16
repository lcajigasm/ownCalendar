import Automation
import CalendarUI
import Domain
import SwiftUI
import WidgetKit

extension AgendaState {
  func refreshSharedContainer() {
    guard !smoke, !recovering,
      let folder = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: "group.dev.owncalendar.mac")
    else { return }
    do {
      let data = try agenda.widgetData(now: Date())
      let file = folder.appending(path: "summary.json")
      if (try? Data(contentsOf: file)) != data {
        try data.write(to: file, options: .atomic)
        WidgetCenter.shared.reloadAllTimelines()
      }
      for url in try FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil) where url.pathExtension == "capture"
      {
        guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
          let text = try? String(contentsOf: url, encoding: .utf8)
        else { continue }
        var row = capture(String(text.prefix(2048)))
        row.id = id
        try receiveShared(row)
        try FileManager.default.removeItem(at: url)
      }
    } catch { self.error = error.localizedDescription }
  }
}
