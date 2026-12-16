import Automation
import CalendarUI
import Domain
import SwiftUI
import WidgetKit

extension AgendaState {
  func refreshSharedContainer() {
    guard !smoke,
      let folder = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: "group.dev.owncalendar.mac")
    else { return }
    do {
      let available = !recovering && store != nil
      do {
        if try WidgetSnapshot.publish(available ? agenda : nil, in: folder, now: Date()) {
          WidgetCenter.shared.reloadAllTimelines()
        }
      } catch {
        if available { _ = try? WidgetSnapshot.publish(nil, in: folder, now: Date()) }
        WidgetCenter.shared.reloadAllTimelines()
        throw error
      }
      guard available else { return }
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
