import Automation
import Domain
import PDFKit
import SwiftUI

let smoke = CommandLine.arguments.contains("--smoke-test")
@MainActor enum WindowCheck {
  static var running = false
  static var firstWindow = false
  static var secondWindow = false
  static var editor = false
  static var independent = false
}
@main struct OwnCalendar: App {
  @Environment(\.openWindow) var openWindow
  @AppStorage("hotkey") var shortcut = -1
  @StateObject private var state = AgendaState.shared
  var body: some Scene {
    WindowGroup("ownCalendar", id: "main") {
      Workspace().environmentObject(state).frame(minWidth: 900, minHeight: 600).task {
        guard smoke else {
          let action = openWindow
          state.miniAction = {
            action(id: "mini")
            NSApp.activate(ignoringOtherApps: true)
          }
          _ = HotKey.shared.install(shortcut)
          return
        }
        guard !WindowCheck.running else { return }
        WindowCheck.running = true
        var row = Item("Control")
        row.frequency = .weekly
        let sample = row
        state.edit { $0.save(sample) }
        state.undo()
        guard state.agenda.items.isEmpty else { exit(2) }
        state.redo()
        for _ in 0..<120 {
          if WindowCheck.editor { break }
          try? await Task.sleep(for: .milliseconds(100))
        }
        guard WindowCheck.editor else { exit(7) }
        openWindow(id: "main")
        for _ in 0..<80 {
          if WindowCheck.independent { break }
          try? await Task.sleep(for: .milliseconds(100))
        }
        let windows = NSApp.windows.filter {
          $0.isVisible && $0.toolbar?.allowsUserCustomization == true
        }
        guard windows.count >= 2, WindowCheck.independent else {
          print("Ventanas configurables", windows.count, WindowCheck.independent)
          exit(8)
        }
        print("Dos ventanas independientes, inspector y barra configurable OK")
        guard NSApp.windows.contains(where: { $0.isVisible && $0.contentView != nil }),
          state.agenda.items == [sample]
        else { exit(3) }
        do { try await verifySystemActions(state, sample) } catch {
          print(error.localizedDescription)
          exit(6)
        }
        let printable = Array(repeating: sample, count: 80)
        let file = PrintPanel(visible: printable, from: sample.start, to: sample.end).render(
          printable)
        guard let pdf = PDFDocument(data: file), pdf.pageCount > 1,
          pdf.string?.contains("Ocupado") == true, pdf.string?.contains("Control") == false
        else { exit(5) }
        print("Ventana, alta, deshacer, rehacer y PDF privado OK")
        exit(0)
      }
    }.commands {
      CommandGroup(replacing: .undoRedo) {
        Button("Deshacer cambio de agenda") { state.undo() }.keyboardShortcut("z")
        Button("Rehacer cambio de agenda") { state.redo() }.keyboardShortcut(
          "z", modifiers: [.command, .shift])
      }
    }
    Settings { MenuSettings() }
    Window("Miniagenda", id: "mini") { Mini().environmentObject(state) }.windowResizability(
      .contentSize)
    MenuBarExtra("ownCalendar", systemImage: "calendar") {
      Mini().environmentObject(state)
    }.menuBarExtraStyle(.window)
  }
}
struct Mini: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.openWindow) var open
  @LocalState private var query = ""
  @LocalState private var draft: Draft?
  var body: some View {
    TimelineView(.everyMinute) { time in
      VStack(alignment: .leading, spacing: 12) {
        Text(time.date.formatted(date: .complete, time: .shortened)).font(.headline)
        TextField("Buscar o crear", text: $query).onSubmit { draft = Draft(row: capture(query)) }
        HStack {
          Button("Crear") { draft = Draft(row: capture(query)) }
          Button("Separar") {
            open(id: "mini")
            NSApp.activate(ignoringOtherApps: true)
          }
        }
        if let next = state.rows(time.date..<time.date.addingTimeInterval(7 * 86400)).first(where: {
          !$0.hidden && !$0.done && $0.start >= time.date
        }) {
          HStack {
            Text(next.confidential ? "Ocupado" : next.title).lineLimit(1)
            Text(next.start, style: .timer).monospacedDigit()
          }
        }
        ForEach(
          Array(
            state.rows(time.date..<time.date.addingTimeInterval(7 * 86400)).filter {
              $0.matches(query) && !$0.hidden && !$0.done
            }.prefix(7)), id: \.key
        ) { row in
          HStack {
            Text(row.start, format: .dateTime.weekday().hour().minute()).foregroundStyle(.secondary)
            Text(row.confidential ? "Ocupado" : row.title).lineLimit(1)
            CallMenu(item: row)
          }
        }
        Divider()
        HStack {
          Button("Abrir agenda") {
            open(id: "main")
            NSApp.activate(ignoringOtherApps: true)
          }
          Spacer()
          Button("Salir") { NSApp.terminate(nil) }
        }
      }.padding().frame(width: 340).sheet(item: $draft) { Editor(draft: $0) }
    }
  }
}
func meeting(_ row: Item) -> URL? { CallDetails(row).url }
struct CallMenu: View {
  let item: Item
  var body: some View {
    let details = CallDetails(item)
    if details.url != nil || details.number != nil {
      Menu("Reunión") {
        if let url = details.url {
          Link("Unirse", destination: url)
          Button("Copiar enlace") { copy(url.absoluteString) }
        }
        if let code = details.code { Button("Copiar código " + code) { copy(code) } }
        if let number = details.number, let url = URL(string: "tel:" + number) {
          Link("Llamar " + number, destination: url)
        }
      }
    }
  }
  func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }
}
typealias LocalState<Value> = SwiftUI.State<Value>
