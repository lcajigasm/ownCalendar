// SPDX-License-Identifier: MPL-2.0
import Automation
import Domain
import PDFKit
import SwiftUI

let smoke = CommandLine.arguments.contains("--smoke-test")
let denseWeek = smoke && CommandLine.arguments.contains("--dense-week")
@MainActor enum WindowCheck {
  static weak var mini: NSWindow?
  static var running = false
  static var firstWindow = false
  static var secondWindow = false
  static var editor = false
  static var inspected = false
  static var independent = false
}
@main struct OwnCalendar: App {
  @Environment(\.openWindow) var openWindow
  @AppStorage("hotkey") var shortcut = -1
  @StateObject private var state = AgendaState.shared
  var body: some Scene {
    WindowGroup("ownCalendar", id: "main") {
      Workspace().environmentObject(state).frame(minWidth: 900, minHeight: 600).task {
        NSApp.servicesProvider = SelectionService.shared
        guard smoke else {
          if UserDefaults.standard.bool(forKey: WindowMode.key), !WindowMode.apply(true) {
            UserDefaults.standard.set(false, forKey: WindowMode.key)
          }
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
        if CommandLine.arguments.contains("--audit-widget-group") {
          do {
            try publishWidgetProbe()
            exit(0)
          } catch {
            print(error)
            exit(35)
          }
        }
        if RelaunchAudit.enabled {
          await RelaunchAudit.run(open: openWindow)
          return
        }
        #if DEBUG && SWIFT_PACKAGE
          if CommandLine.arguments.contains("--screenshots") { return }
        #endif
        if denseWeek {
          var fixture = Agenda()
          var style = Preferences()
          if CommandLine.arguments.contains("--audit-accessibility") {
            let english = CommandLine.arguments.contains("--english-week")
            style.firstWeekday = english ? 1 : 2
            style.region = english ? "en_US" : "es_ES"
            style.size = english ? 24 : 13
            style.clock = english ? .twelve : .twentyFour
            fixture.preferences = style
          }
          let start = style.calendar.dateInterval(of: .weekOfYear, for: Date())!.start
          for index in 0..<100_000 {
            let day = style.calendar.date(byAdding: .day, value: index / 100, to: start)!
            let time = day.addingTimeInterval(Double(index % 100) * 600)
            var item = Item("Prueba " + String(index), at: time)
            item.group =
              index % 20 == 0
              ? "Personal" : index % 20 == 1 ? "Entrada" : "Grupo " + String(index % 20)
            if CommandLine.arguments.contains("--audit-accessibility") && [1, 2].contains(index) {
              item.task = true
              item.done = index == 2
            }
            fixture.items.append(item)
          }
          state.agenda = fixture
          try? await Task.sleep(for: .seconds(4))
          guard NSApp.windows.contains(where: { $0.isVisible }), WindowCheck.firstWindow else {
            exit(12)
          }
          if CommandLine.arguments.contains("--audit-accessibility") {
            if CommandLine.arguments.contains("--require-voiceover") {
              guard NSWorkspace.shared.isVoiceOverEnabled else {
                print("VoiceOver no está activo en esta sesión de macOS")
                exit(33)
              }
              print("VoiceOver activo en macOS")
            }
            if CommandLine.arguments.contains("--audit-cards") && !auditScheduleCards() { exit(34) }
            guard await auditDenseWeek() else { exit(16) }
            for _ in 0..<50 where !WindowCheck.inspected {
              try? await Task.sleep(for: .milliseconds(100))
            }
            guard WindowCheck.inspected else { exit(17) }
            print("Inspector abierto desde accesibilidad")
            exit(0)
          }
          var before = rusage()
          var after = rusage()
          getrusage(RUSAGE_SELF, &before)
          let begin = ProcessInfo.processInfo.systemUptime
          try? await Task.sleep(for: .seconds(10))
          let elapsed = ProcessInfo.processInfo.systemUptime - begin
          getrusage(RUSAGE_SELF, &after)
          func seconds(_ value: rusage) -> Double {
            Double(value.ru_utime.tv_sec + value.ru_stime.tv_sec) + Double(
              value.ru_utime.tv_usec + value.ru_stime.tv_usec) / 1e6
          }
          print(
            "Ventana con 100000 citas · CPU en reposo (%)",
            100 * (seconds(after) - seconds(before)) / elapsed, "· pico MiB",
            Double(after.ru_maxrss) / 1_048_576)
          exit(0)
        }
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
        if CommandLine.arguments.contains("--audit-windows") {
          do { try await auditWindowModes(windows[0], open: openWindow) } catch {
            print(error)
            exit(26)
          }
        }
        guard NSApp.windows.contains(where: { $0.isVisible && $0.contentView != nil }),
          state.agenda.items == [sample]
        else { exit(3) }
        do { try await verifySystemActions(state, sample) } catch {
          print(error.localizedDescription)
          exit(6)
        }
        let board = NSPasteboard.withUniqueName()
        board.setString("Dentista el próximo martes", forType: .string)
        var problem: NSString?
        SelectionService.shared.captureSelection(board, userData: nil, error: &problem)
        board.releaseGlobally()
        guard problem == nil,
          let captured = state.recoveredDrafts.first(where: { $0.title.contains("Dentista") }),
          state.agenda.items == [sample]
        else { exit(13) }
        state.discard(captured)
        let note = NSUserActivity(activityType: NoteLink.type)
        NoteLink.configure(note, row: sample)
        var locked = sample
        locked.confidential = true
        guard note.persistentIdentifier == sample.id.uuidString, !note.isEligibleForSearch,
          !NoteLink.allows(locked)
        else { exit(14) }
        print("Servicio de selección y enlace privado de Notas rápidas OK")
        let previousIssue = state.indexIssue
        state.indexIssue = "privado@example.org"
        let report = SupportReport(state)
        state.indexIssue = previousIssue
        let full = report.text(includeCounts: true)
        guard !full.contains(sample.title), !full.contains(sample.id.uuidString),
          !full.contains("privado@example.org"), full.contains("Elementos locales: 1"),
          !report.text(includeCounts: false).contains("Elementos locales")
        else { exit(15) }
        print("Diagnóstico sin nombres, identificadores ni mensajes privados OK")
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
      CommandGroup(after: .help) {
        Link(
          "Conectar calendarios y contactar con soporte",
          destination: URL(string: "https://lcajigasm.github.io/ownCalendar/support.html")!)
        Link(
          "Política de privacidad",
          destination: URL(string: "https://lcajigasm.github.io/ownCalendar/privacy.html")!)
      }
      CommandGroup(replacing: .undoRedo) {
        Button("Deshacer cambio de agenda") { state.undo() }.keyboardShortcut("z")
        Button("Rehacer cambio de agenda") { state.redo() }.keyboardShortcut(
          "z", modifiers: [.command, .shift])
      }
    }
    Settings { MenuSettings() }
    Window("Miniagenda", id: "mini") {
      Mini().environmentObject(state).background(MiniWindowMode())
    }.windowResizability(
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
        DockToggle()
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
