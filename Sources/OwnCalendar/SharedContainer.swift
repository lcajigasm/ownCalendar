// SPDX-License-Identifier: MPL-2.0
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

// A disposable subdirectory avoids reading or replacing the user's live snapshot.
func publishWidgetProbe() throws {
  let files = FileManager.default
  guard
    let group = files.containerURL(
      forSecurityApplicationGroupIdentifier: "group.dev.owncalendar.mac")
  else { throw Failure("App Group no disponible en la aplicación") }
  let nonce = UUID().uuidString
  let folder = group.appending(path: "probe-" + nonce)
  try files.createDirectory(at: folder, withIntermediateDirectories: false)
  do {
    var sample = Agenda()
    try sample.saveSet(CalendarSet(name: nonce, groups: ["Demo"], view: "Semana"))
    let now = Date()
    var meeting = Item("Meeting", at: now.addingTimeInterval(3600))
    meeting.group = "Demo"
    meeting.conference = "https://example.invalid/SECRET"
    sample.save(meeting)
    var task = Item("Task", at: now.addingTimeInterval(7200))
    task.group = "Demo"
    task.task = true
    sample.save(task)
    var privateRow = Item("SECRET", at: now.addingTimeInterval(10800))
    privateRow.group = "SECRET"
    privateRow.confidential = true
    sample.save(privateRow)
    guard try WidgetSnapshot.publish(sample, in: folder, now: now)
    else { throw Failure("No se publicó la prueba de widgets") }
    let data = try Data(contentsOf: folder.appending(path: "summary.json"))
    guard data.range(of: Data("SECRET".utf8)) == nil,
      data.range(of: Data(privateRow.id.uuidString.utf8)) == nil
    else { throw Failure("Instantánea de prueba no anonimizada") }
    print("WIDGET_PROBE", nonce)
  } catch {
    try? files.removeItem(at: folder)
    throw error
  }
}
