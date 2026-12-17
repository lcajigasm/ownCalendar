// SPDX-License-Identifier: MPL-2.0
import Foundation

// Compiled only for the short-lived, sandboxed reader on the distribution runner.
@main struct WidgetGroupCheck {
  static func main() {
    guard CommandLine.arguments.dropFirst().first == "--audit-widget-group" else { exit(36) }
    guard CommandLine.arguments.count == 3,
      let nonce = UUID(uuidString: CommandLine.arguments[2])
    else {
      exit(36)
    }
    guard Self.verifyGroup(nonce.uuidString) else { exit(37) }
    print("WIDGET_GROUP_OK", nonce.uuidString)
    exit(0)
  }

  private static func verifyGroup(_ nonce: String) -> Bool {
    let files = FileManager.default
    guard
      let group = files.containerURL(
        forSecurityApplicationGroupIdentifier: "group.dev.owncalendar.mac")
    else { return false }
    let folder = group.appending(path: "probe-" + nonce)
    guard
      let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
      values.isDirectory == true, values.isSymbolicLink == false,
      let snapshot = Snapshot.load(from: folder),
      snapshot.options.count == 1, let option = snapshot.options.first, option.name == nonce
    else { return false }
    let now = Date()
    let all = Provider.entry(snapshot: snapshot, now: now, selected: nil, filter: "")
    let selected = Provider.entry(
      snapshot: snapshot, now: now, selected: option.id, filter: "Demo")
    guard all.items.map(\.title) == ["Meeting", "Task", "Ocupado"], all.items.last?.id == nil,
      selected.items.count == 2, selected.rows("Tareas").map(\.title) == ["Task"],
      selected.rows("Próxima reunión").map(\.title) == ["Meeting"],
      WidgetLinks.item(all.items[2]).host == "day",
      WidgetLinks.item(all.items[0]).host == "item",
      WidgetLinks.new("Tareas").host == "new"
    else { return false }
    do {
      try files.removeItem(at: folder.appending(path: "summary.json"))
      return rmdir(folder.path) == 0
    } catch {
      return false
    }
  }
}
