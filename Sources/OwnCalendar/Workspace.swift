// SPDX-License-Identifier: MPL-2.0
import Automation
import CalendarUI
import CoreLocation
import CoreSpotlight
import Domain
import SwiftUI
import Sync

enum Period: String, CaseIterable {
  case day = "Día"
  case week = "Semana"
  case month = "Mes"
  case quarter = "Trimestre"
  case year = "Año"
  case list = "Agenda"
  var unit: Calendar.Component {
    switch self {
    case .day: return .day
    case .week: return .weekOfYear
    case .year: return .year
    default: return .month
    }
  }
  func range(_ date: Date) -> Range<Date> {
    let c = Calendar.current
    var start = c.dateInterval(of: unit, for: date)!.start
    if self == .quarter {
      start = c.date(
        byAdding: .month, value: -((c.component(.month, from: date) - 1) % 3), to: start)!
    }
    if self == .list { start = c.startOfDay(for: date) }
    return start..<c.date(byAdding: unit, value: self == .quarter ? 3 : 1, to: start)!
  }
}
struct Draft: Identifiable {
  var row: Item
  var original: Item?
  var single = false
  var future = false
  var source: String?
  var id: UUID { row.id }
}
struct Workspace: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.colorScheme) var scheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
  @LocalState private var explicitChronology: Bool?
  private var chronological: Bool {
    get {
      if let explicitChronology { return explicitChronology }
      if smoke && !CommandLine.arguments.contains("--require-voiceover") {
        return CommandLine.arguments.contains("--audit-accessibility")
      }
      return voiceOver
    }
    nonmutating set { explicitChronology = newValue }
  }
  @AppStorage("introduced") var introduced = false
  @LocalState private var support = false
  @LocalState private var reporting = false
  @LocalState private var findingTime = false
  @LocalState private var taskPanel = false
  @LocalState private var graphPanel = false
  @LocalState private var googlePanel = false
  @LocalState private var todoistPanel = false
  @LocalState private var feedPanel = false
  @LocalState private var mirror: Mirror?
  @LocalState private var replacePanel = false
  @LocalState private var backDate: Date?
  @LocalState private var backPeriod = Period.year
  @LocalState private var alarmPanel = false
  @LocalState private var collections = false
  @LocalState private var directSync = false
  #if DEBUG && SWIFT_PACKAGE
    @LocalState private var videoDemo = false
    @LocalState private var davDemo = false
    @Environment(\.openWindow) private var openDemoWindow
    @LocalState private var sharingDemo = false
  #endif
  @LocalState private var profilePanel = false
  @LocalState private var syncPanel = false
  @LocalState private var assistantPanel = false
  @LocalState private var batch = false
  @LocalState private var printing = false
  @LocalState private var people = false
  @LocalState private var invitations = false
  @LocalState private var joint = false
  @LocalState private var sessionDate = Date()
  @SceneStorage("ownCalendar.date") private var savedDate: Double?
  private var date: Date {
    get {
      guard !smoke || RelaunchAudit.enabled, let savedDate else { return sessionDate }
      return Date(timeIntervalSinceReferenceDate: savedDate)
    }
    nonmutating set {
      if !smoke || RelaunchAudit.enabled {
        savedDate = newValue.timeIntervalSinceReferenceDate
      } else {
        sessionDate = newValue
      }
    }
  }
  private var selectedDate: Binding<Date> { Binding(get: { date }, set: { date = $0 }) }
  @SceneStorage("ownCalendar.period") var period = Period.month
  @SceneStorage("ownCalendar.continuous") var continuous = false
  @AccessibilityFocusState private var headingFocused: Bool
  @LocalState private var query = ""
  @LocalState private var input = ""
  @StateObject private var locator = SetLocator()
  @LocalState private var automatic = false
  @LocalState private var automationPanel = false
  @LocalState private var manualOverride = false
  @LocalState private var permissions = false
  @LocalState private var previousFocus: UUID?
  @LocalState private var savingSet = false
  @LocalState private var activeSetID: UUID?
  var activeSet: CalendarSet? { state.agenda.calendarSets?.first { $0.id == activeSetID } }
  @LocalState private var muted: Set<String> = []
  @LocalState private var systemWindow = UUID()
  @LocalState private var systemDraft: SystemDraft?
  @LocalState private var draft: Draft?
  @LocalState private var showTasks = false
  @LocalState private var reveal = false
  @LocalState private var selection: Item?
  var c: Calendar { settings.calendar }
  var schedule: ScheduleFormat { ScheduleFormat(settings) }
  @LocalState private var appearance = false
  @SceneStorage("ownCalendar.toolbar") private var toolbarID = UUID().uuidString
  @LocalState private var columns = NavigationSplitViewVisibility.all
  @SceneStorage("ownCalendar.pinned") private var pinned = false
  @LocalState private var showingDate = false
  var sidebarCalendars: [SidebarCalendar] {
    SidebarCalendar.build(
      agenda: state.agenda, external: state.allExternal,
      feeds: Dictionary(
        state.feeds.entries.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }))
  }
  var groups: [String] { sidebarCalendars.map(\.id).sorted() }
  var body: some View {
    let range = interval(date)
    let allRows = filtered(range)
    let rows = settings.visible(allRows)
    let current = state.currentSelection(selection)
    windowSheets(range, rows).popover(item: floatingSelection) { row in
      if let latest = state.currentSelection(row) {
        ScrollView { inspector(latest, allRows) }.frame(width: 350, height: 440)
      }
    }
    .inspector(isPresented: $pinned) {
      ScrollView {
        if let row = current {
          inspector(row, allRows)
        } else {
          ContentUnavailableView("Selecciona una cita o tarea", systemImage: "sidebar.right")
        }
      }.inspectorColumnWidth(min: 340, ideal: 360, max: 460)
    }
    .onChange(of: range, initial: true) { _, interval in
      state.showSystemInterval(interval, in: systemWindow)
    }
    .onDisappear { state.showSystemInterval(nil, in: systemWindow) }
    .onChange(of: current) { _, value in
      if selection?.identity != nil && selection != value { selection = value }
    }
    .transaction { transaction in
      CalendarMotion.apply(to: &transaction, reduce: reduceMotion)
    }
    .background {
      if !smoke || RelaunchAudit.enabled { SceneFrame() }
    }
    .toolbar(id: "ownCalendar.main." + toolbarID) { windowTools }
    .sheet(isPresented: $showingDate) {
      VStack {
        DatePicker("Ir a fecha y hora", selection: selectedDate)
        Button("Mostrar día") {
          period = .day
          showingDate = false
        }.keyboardShortcut(.defaultAction)
        Button("Cerrar") { showingDate = false }.keyboardShortcut(.cancelAction)
      }.padding(24)
    }
    .alert(
      "ownCalendar",
      isPresented: Binding(get: { state.error != nil }, set: { if !$0 { state.error = nil } })
    ) {
      Button("Cerrar") { state.error = nil }
    } message: {
      Text(state.error ?? "")
    }
  }

  private var floatingSelection: Binding<Item?> {
    Binding(
      get: { pinned ? nil : state.currentSelection(selection) },
      set: { value in if !pinned { selection = value } })
  }
  private func sourceSheets(_ range: Range<Date>, _ rows: [Item]) -> some View {
    calendarWindow(range, rows)
      .sheet(isPresented: $directSync) { DirectSyncPanel() }
      .sheet(isPresented: $profilePanel) { ProfilePanel() }
      .sheet(isPresented: $feedPanel) { FeedPanel(feeds: state.feeds) }
      .sheet(isPresented: $todoistPanel) { TodoistPanel(model: state.todoist) }
      .sheet(isPresented: $googlePanel) { GooglePanel(model: state.google) }
      .sheet(isPresented: $graphPanel) { GraphPanel(model: state.graph) }
  }
  private func navigation(_ range: Range<Date>, _ rows: [Item]) -> some View {
    sourceSheets(range, rows).modifier(
      ExternalNavigation(
        period: $period, date: selectedDate, draft: $draft, query: $query, selected: $selection)
    )
    .modifier(NoteLink(selected: $selection, date: selectedDate, period: $period))
    .onChange(of: period) { _, _ in headingFocused = true }
    .sheet(isPresented: $invitations) { InvitationsView() }
    .sheet(isPresented: $joint) { CommonTimeView(day: date) }.sheet(isPresented: $appearance) {
      AppearancePanel(value: settings)
    }
    .preferredColorScheme(
      settings.theme == "Oscuro"
        ? .dark : settings.theme == "Claro" || settings.theme == "Mixto" ? .light : nil
    )
    .environment(
      \.locale, settings.region.isEmpty ? Locale.current : Locale(identifier: settings.region)
    )
    .tint(
      ["Azul": Color.blue, "Rojo": .red, "Verde": .green, "Morado": .purple][settings.accent]
        ?? .accentColor
    )
    #if DEBUG && SWIFT_PACKAGE
      .sheet(isPresented: $davDemo) { FeedPanel(feeds: state.feeds, dav: true) }
      .sheet(isPresented: $videoDemo) { VideoPanel(row: .constant(Item("Revisión de diseño"))) }
      .sheet(isPresented: $sharingDemo) {
        SharingPanel(replica: Replica(account: UUID(), group: "Equipo"))
      }
    #endif
    .sheet(isPresented: $support) { SupportPanel(report: SupportReport(state)) }
    .sheet(isPresented: $permissions) { SearchPermissions() }
    .onContinueUserActivity(CSSearchableItemActionType) { activity in
      guard let value = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
        let id = UUID(uuidString: value),
        let row = state.agenda.items.first(where: { $0.id == id }), state.intentAccess.allows(row)
      else { return }
      date = row.start
      selection = row
    }
    .onChange(of: state.intentSet, initial: true) { _, value in
      guard let value, let set = state.agenda.calendarSets?.first(where: { $0.id == value }) else {
        return
      }
      state.intentSet = nil
      manualOverride = true
      activate(set)
    }
    .onChange(of: state.intentDay, initial: true) { _, value in
      guard let value else { return }
      state.intentDay = nil
      date = value
      period = .day
    }
    .onChange(of: state.focusSet, initial: true) { _, id in
      guard !manualOverride else { return }
      if let id, let set = state.agenda.calendarSets?.first(where: { $0.id == id }) {
        if state.focusSet != activeSetID { previousFocus = activeSetID }
        activate(set)
      } else if previousFocus != nil || activeSetID != nil {
        if let original = state.agenda.calendarSets?.first(where: { $0.id == previousFocus }) {
          activate(original)
        } else {
          activeSetID = nil
          query = ""
          muted = []
          showTasks = false
        }
        previousFocus = nil
        applyLocation(locator.location)
      }
    }
    .onAppear {
      dock()
    }.onChange(of: settings.dock) { _, _ in dock() }.onReceive(
      NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
    ) { _ in dock() }
  }
  private func windowSheets(_ range: Range<Date>, _ rows: [Item]) -> some View {
    navigation(range, rows)
      .task {
        if !smoke {
          Task { await state.google.restore(state) }
          Task { await state.graph.restore(state) }
        }
        if !smoke, let current = try? await CalendarFocusFilter.current {
          state.focusSet = current.preset?.id
        }
        if smoke {
          if RelaunchAudit.enabled {
            let index = RelaunchAudit.scenes.count
            RelaunchAudit.configure.append { [self] in
              date = Date(
                timeIntervalSinceReferenceDate: RelaunchAudit.baseDate + Double(index) * 90_000_000)
              period = index == 0 ? .day : .year
              pinned = index == 0
            }
            RelaunchAudit.scenes.append {
              [self] in
              [
                toolbarID, period.rawValue, String(pinned),
                String(Int(date.timeIntervalSinceReferenceDate)),
              ]
            }
            return
          }
          #if DEBUG && SWIFT_PACKAGE
            if CommandLine.arguments.contains("--screenshots") {
              await photograph()
              return
            }
          #endif
          if denseWeek {
            period = .week
            WindowCheck.firstWindow = true
            return
          }
          if WindowCheck.firstWindow {
            guard period == .month, query.isEmpty, !pinned, selection == nil else { exit(9) }
            period = .year
            query = "Segunda"
            WindowCheck.secondWindow = true
            return
          }
          WindowCheck.firstWindow = true
          for view in Period.allCases {
            period = view
            try? await Task.sleep(for: .milliseconds(160))
            print("Vista", view.rawValue)
          }
          draft = Draft(row: Item("Prueba"))
          try? await Task.sleep(for: .milliseconds(500))
          guard NSApp.windows.contains(where: { $0.attachedSheet != nil }) else { exit(4) }
          draft = nil
          try? await Task.sleep(for: .milliseconds(400))
          columns = .detailOnly
          pinned = true
          selection = state.agenda.items.first
          let selectedKey = selection?.key
          period = .week
          try? await Task.sleep(for: .milliseconds(200))
          period = .list
          continuous = true
          try? await Task.sleep(for: .milliseconds(250))
          let expected = c.date(byAdding: .day, value: 7, to: date)!
          date = expected
          try? await Task.sleep(for: .milliseconds(300))
          guard selection?.key == selectedKey,
            c.isDate(date, equalTo: expected, toGranularity: .weekOfYear)
          else { exit(11) }
          print("Agenda continua y selección entre vistas OK")
          do { try await state.auditSourceChanges($selection) } catch {
            print(error.localizedDescription)
            exit(36)
          }
          continuous = false
          query = "Control"
          try? await Task.sleep(for: .milliseconds(500))
          WindowCheck.editor = true
          for _ in 0..<70 {
            if WindowCheck.secondWindow { break }
            try? await Task.sleep(for: .milliseconds(100))
          }
          WindowCheck.independent =
            WindowCheck.secondWindow && period == .list && query == "Control" && pinned
            && selection?.title == "Control"
        }
      }.sheet(isPresented: Binding(get: { !introduced && !smoke }, set: { introduced = !$0 })) {
        Welcome(presented: Binding(get: { !introduced }, set: { introduced = !$0 }))
      }.sheet(isPresented: $reporting) {
        ReportView(rows: rows, range: range) { data in state.write(data, name: "tiempo.csv") }
      }.sheet(item: $systemDraft) { entry in
        SystemEventEditor(entry: entry) { saved in date = saved.start }
      }.sheet(item: $draft) {
        Editor(draft: $0)
      }
      .sheet(
        isPresented: Binding(get: { state.preview != nil }, set: { if !$0 { state.preview = nil } })
      ) {
        if let preview = state.preview {
          Migration(preview: preview, destination: preview.suggestedDestination)
        }
      }
      .sheet(isPresented: $printing) {
        PrintPanel(visible: rows, from: range.lowerBound, to: range.upperBound)
      }
      .sheet(isPresented: $batch) {
        BatchEditor(ids: Set(rows.filter { $0.remote == nil }.map(\.id)), target: date)
      }
      .sheet(item: $mirror) { MirrorPanel(rule: $0) }
      .sheet(isPresented: $replacePanel) {
        ReplacePanel(ids: Set(rows.filter { $0.remote == nil }.map(\.id)))
      }
  }
  private func calendarWindow(_ range: Range<Date>, _ rows: [Item]) -> some View {
    NavigationSplitView(columnVisibility: $columns) {
      sidebar.environment(\.colorScheme, settings.theme == "Mixto" ? .dark : scheme)
        .navigationSplitViewColumnWidth(min: 235, ideal: 248, max: 300)
    } detail: {
      VStack(spacing: 13) {
        HStack(spacing: 12) {
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            if period != .year {
              Text(
                date.formatted(
                  .dateTime.month(.wide).locale(
                    settings.region.isEmpty ? .current : Locale(identifier: settings.region))
                ).capitalized
              )
              .font(.system(size: 28, weight: .bold, design: .rounded))
            }
            Text(date, format: .dateTime.year()).font(
              .system(size: 27, weight: .medium, design: .rounded)
            )
            .foregroundStyle(period == .year ? .primary : .secondary)
          }.lineLimit(1).minimumScaleFactor(0.75).accessibilityElement(children: .combine)
            .accessibilityLabel(
              period.rawValue + " · " + date.formatted(date: .long, time: .omitted)
            )
            .accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
          Spacer()
          Picker("", selection: $period) {
            ForEach(Period.allCases, id: \.self) { Text($0.rawValue) }
          }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Vista de calendario")
            .frame(maxWidth: 430)
        }
        HStack(spacing: 10) {
          HStack(spacing: 12) {
            Button {
              step(-1)
            } label: {
              Image(systemName: "chevron.left")
            }
            .accessibilityLabel("Periodo anterior").keyboardShortcut(
              .leftArrow, modifiers: .command)
            Button("Hoy") { date = Date() }.keyboardShortcut("t")
            Button {
              step(1)
            } label: {
              Image(systemName: "chevron.right")
            }
            .accessibilityLabel("Periodo siguiente").keyboardShortcut(
              .rightArrow, modifiers: .command)
          }.font(.body.weight(.medium)).buttonStyle(.plain)
            .padding(.horizontal, 12).frame(height: 30).background(
              .quaternary.opacity(0.5), in: Capsule())
          if let previous = backDate {
            Button("Volver", systemImage: "arrow.uturn.backward") {
              date = previous
              period = backPeriod
              backDate = nil
            }.buttonStyle(.borderless)
          }
          Spacer()
          HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Buscar en este periodo", text: $query).textFieldStyle(.plain)
              .help(
                "todas, alguna o ninguna · fecha:2026-03-15 cuenta:Casa cal:Trabajo tipo:tarea persona:Ana lugar:Madrid nota:tren tag:viaje estado:pendiente"
              )
            if !query.isEmpty {
              Button {
                query = ""
              } label: {
                Image(systemName: "xmark.circle.fill")
              }.accessibilityLabel("Borrar búsqueda")
            }
            Button {
              state.edit { $0.filters[query] = query }
            } label: {
              Image(systemName: "bookmark")
            }.disabled(query.isEmpty).accessibilityLabel("Guardar búsqueda")
          }.buttonStyle(.plain).padding(.horizontal, 10).frame(maxWidth: 244, minHeight: 30)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 9))
        }
        HStack(spacing: 10) {
          Image(systemName: "calendar.badge.plus").foregroundStyle(.tint).font(.title3)
          TextField("Ej. Dentista mañana a las 9", text: $input).onSubmit {
            add()
          }.textFieldStyle(.plain).accessibilityLabel("Crear con texto")
            .modifier(MessageTarget(draft: $draft))
          Button("Manual", systemImage: "square.and.pencil") {
            draft = Draft(row: Item(input, at: newDate))
          }.buttonStyle(.borderless)
          Button("Crear", systemImage: "plus") { add() }.keyboardShortcut(
            "n", modifiers: [.command, .shift]
          ).buttonStyle(.borderedProminent)
          Divider().frame(height: 18)
          Button("Huecos", systemImage: "clock") { findingTime = true }.buttonStyle(.borderless)
            .sheet(isPresented: $findingTime) {
              FindTime(day: date)
            }
          Menu("Archivo") {
            Button("Siri, Atajos y Spotlight…") { permissions = true }
            Button("Invitaciones…") { invitations = true }
            Button("Disponibilidad conjunta…") { joint = true }
            Button("Vista y aspecto…") { appearance = true }
            Menu("Mantenimiento") {
              Button("Restablecer ajustes…") { state.maintenance(clear: false) }
              Button("Vaciar agenda local…") { state.maintenance(clear: true) }
            }
            Button("Reconstruir índices") { state.rebuild() }
            Button("Restaurar copia SQLite…") { state.restoreSQLite() }
            Button("Reemplazar en resultados…") { replacePanel = true }
            Button("Reglas de bloqueo…") { mirror = Mirror() }
            Button("Diagnóstico y soporte…") { support = true }
            Button("Informe de tiempo…") { reporting = true }
            Button("Pegar líneas como tareas") {
              let lines =
                NSPasteboard.general.string(forType: .string)?.split(whereSeparator: {
                  $0.isNewline
                }) ?? []
              guard !lines.isEmpty, lines.count <= 500 else {
                state.error = "Copia entre 1 y 500 líneas"
                return
              }
              state.edit { agenda in
                for line in lines {
                  var row = Item(String(line), at: newDate)
                  row.task = true
                  agenda.save(row)
                }
              }
            }
            Button("Importar ICS…") { state.read(backup: false) }
            Button("Exportar periodo visible como citas independientes…") {
              state.write(
                Data(Exchange.ics(rows.filter { $0.remote == nil }.map(\.standalone)).utf8),
                name: "periodo.ics")
            }
            Menu("Exportar calendario local") {
              ForEach(Set(state.agenda.items.map(\.group)).sorted(), id: \.self) { name in
                Button(name) {
                  state.write(
                    Data(Exchange.ics(state.agenda.items.filter { $0.group == name }).utf8),
                    name: "calendario.ics")
                }
              }
            }
            Button("Exportar agenda local…") {
              state.write(Data(Exchange.ics(state.agenda.items).utf8), name: "agenda.ics")
            }
            Button("Exportar selección visible CSV…") {
              state.write(Data(Exchange.csv(rows).utf8), name: "agenda.csv")
            }
            Button("Edición múltiple…") { batch = true }
            Button("Imprimir o guardar PDF…") { printing = true }.keyboardShortcut("p")
            Divider()
            Button("Archivar anteriores a la fecha seleccionada…") {
              state.archive(before: c.startOfDay(for: date))
            }
            Button("Recuperar ausentes de archivo o copia…") { state.recover() }
            Menu("Copias diarias locales") {
              ForEach(state.snapshots, id: \.self) { url in
                let timestamp =
                  Double(url.deletingPathExtension().lastPathComponent.dropFirst(12)) ?? 0
                Button(
                  Date(timeIntervalSince1970: timestamp).formatted(date: .long, time: .omitted)
                ) { state.restore(url) }
              }
            }.disabled(state.snapshots.isEmpty)
            Button("Crear copia…") { state.backup() }
            Button("Restaurar copia…") { state.read(backup: true) }
          }.fixedSize().menuStyle(.borderlessButton)
        }.padding(.horizontal, 12).padding(.vertical, 9)
          .background(.background, in: RoundedRectangle(cornerRadius: 12))
          .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary) }
        if !input.isEmpty {
          let parsed = capture(input)
          HStack {
            let term = input.split(separator: " ").last.map(String.init) ?? ""
            if term.count > 1 {
              ForEach(state.contacts.suggestions(term).prefix(2)) { person in
                Button(person.name) {
                  var item = parsed
                  item.linkContact(person.id)
                  draft = Draft(row: item, source: input)
                }
              }
              ForEach(
                Set(
                  state.agenda.items.filter {
                    !$0.confidential && !$0.hidden && $0.place.localizedStandardContains(term)
                  }.map(\.place)
                ).sorted().prefix(2), id: \.self
              ) { place in
                Button(place) {
                  var item = parsed
                  item.place = place
                  draft = Draft(row: item, source: input)
                }
              }
            }
          }
          HStack {
            Button {
              add()
            } label: {
              Text(
                [
                  parsed.title, parsed.start.formatted(), parsed.group, parsed.place,
                  parsed.frequency.rawValue,
                ].filter { !$0.isEmpty }.joined(separator: " · ")
              ).lineLimit(1)
            }
            if let warning = ambiguity(input) { Text(warning).foregroundStyle(.orange) }
          }.font(.caption)
        }
        ForEach(
          rows.filter {
            $0.local.sticky || ($0.local.daily && c.isDate($0.start, inSameDayAs: date))
          }, id: \.key
        ) { note in
          Button(note.title + " · " + note.local.annotation) { selection = note }.buttonStyle(
            .plain
          ).lineLimit(1).padding(5).background(.yellow.opacity(0.2))
        }
        if period == .day || period == .week {
          TimeGrid(
            first: range.lowerBound, days: period == .day ? 1 : settings.days, rows: rows,
            date: selectedDate,
            selection: $selection, draft: $draft,
            chronological: Binding(get: { chronological }, set: { chronological = $0 }))
        } else if period == .month
          || (period == .quarter && (settings.quarterWeeks > 0 || settings.mobile))
        {
          grid(range, rows)
        } else if period == .quarter || period == .year {
          overview(range, rows)
        } else {
          if period == .list {
            HStack {
              ForEach(-3...3, id: \.self) { offset in
                let day = c.date(byAdding: .day, value: offset, to: date)!
                Button {
                  date = day
                } label: {
                  Text(day, format: .dateTime.weekday().day()).fontWeight(
                    offset == 0 ? .bold : .regular
                  )
                  .frame(maxWidth: .infinity, minHeight: 30)
                  .background(
                    offset == 0 ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.07),
                    in: Capsule())
                }.buttonStyle(.plain)
              }
            }
            Toggle("Desplazamiento continuo", isOn: $continuous).keyboardShortcut(
              "l", modifiers: [.option, .command])
            if continuous {
              ContinuousAgenda(
                date: selectedDate, calendar: c, entries: { settings.visible(filtered($0)) },
                select: { selection = $0 })
            } else {
              AgendaTable(rows: rows) { row in
                backPeriod = period
                backDate = date
                date = row.start
                period = .day
                selection = row
              }
            }
          } else {
            agendaList(rows)
          }
        }
        let stats = durations(rows, in: range)
        HStack {
          Label("\(rows.count) elementos", systemImage: "calendar")
          Spacer()
          Label(
            "Suma \(stats.total) min   ·   Ocupación \(stats.occupied) min", systemImage: "clock"
          ).monospacedDigit()
        }.foregroundStyle(.secondary).font(.callout)
      }.padding()
    }
  }
  @ToolbarContentBuilder var windowTools: some CustomizableToolbarContent {
    ToolbarItem(id: "calendar.today") { Button("Hoy", systemImage: "calendar") { date = Date() } }
    ToolbarItem(id: "calendar.jump") {
      Button("Ir a fecha", systemImage: "calendar.badge.clock") { showingDate = true }
        .keyboardShortcut("j", modifiers: [.command])
    }
    ToolbarItem(id: "calendar.create") { Button("Crear", systemImage: "plus") { add() } }
    ToolbarItem(id: "calendar.availability") {
      Button("Buscar hueco", systemImage: "clock") { findingTime = true }
    }
    ToolbarItem(id: "calendar.inbox") {
      Button("Invitaciones", systemImage: "envelope") { invitations = true }
    }
    ToolbarItem(id: "calendar.inspector") {
      Button(pinned ? "Desacoplar inspector" : "Acoplar inspector", systemImage: "sidebar.right") {
        pinned.toggle()
      }
    }
  }
  func inspector(_ row: Item, _ allRows: [Item]) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Button(pinned ? "Desacoplar" : "Acoplar") { pinned.toggle() }
        Spacer()
        Button("Cerrar") {
          selection = nil
          pinned = false
        }
      }
      Text(row.title).font(.title2.bold()).onAppear {
        if denseWeek && row.title == "Prueba 699" { WindowCheck.inspected = true }
      }
      if settings.combine {
        ForEach(
          allRows.filter {
            Preferences.matchKey($0) == Preferences.matchKey(row) && $0.key != row.key
          }, id: \.key
        ) { other in
          Button("Ver original · " + other.group) { selection = other }
        }
      }
      Text(row.start.formatted() + " – " + row.end.formatted())
      Text(row.group).foregroundStyle(.secondary)
      if !row.place.isEmpty {
        Text(row.place)
        if let query = row.place.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
          let url = URL(string: "https://maps.apple.com/?q=" + query)
        {
          Link("Buscar en Mapas", destination: url)
        }
      }
      if !row.local.annotation.isEmpty {
        Text(row.local.annotation).padding().background(.yellow.opacity(0.18))
      }
      if !row.notes.isEmpty { Text(row.notes).lineLimit(8).textSelection(.enabled) }
      if let message = URL(string: row.link), message.scheme == "message" {
        Link("Abrir mensaje en Mail", destination: message)
      }
      CallMenu(item: row)
      if let url = meeting(row) {
        Link("Abrir enlace", destination: url)
        Button("Copiar enlace") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(url.absoluteString, forType: .string)
        }
      }
      if let copy = state.calendarCopy(of: row) {
        Button("Copiar a Calendario…") {
          selection = nil
          systemDraft = copy
        }
      }
      if row.remote == nil {
        Button("Copiar enlace permanente") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(
            "owncalendar://item?id=" + row.id.uuidString, forType: .string)
        }
        if !row.task && row.busy {
          Button("Bloquear en otro calendario…") {
            var rule = Mirror()
            rule.source = row.group
            rule.origin = row.id
            selection = nil
            mirror = rule
          }
        }
        if row.task {
          Button(row.done ? "Reabrir" : "Completar") {
            state.edit { $0.complete(row, now: Date()) }
            selection = nil
          }
        }
        if row.frequency != .once {
          Button("Editar esta aparición") {
            selection = nil
            draft = Draft(row: row, original: row, single: true)
          }
          Button("Editar desde aquí") {
            selection = nil
            draft = Draft(row: row, original: row, future: true)
          }
          Button("Editar serie") {
            selection = nil
            if let base = state.agenda.items.first(where: { $0.id == row.id }) {
              draft = Draft(row: base, original: base)
            }
          }
        } else {
          Button("Editar") {
            selection = nil
            draft = Draft(row: row, original: row)
          }
        }
      } else if let entry = state.systemDraft(for: row) {
        Button("Editar en Calendario…") {
          selection = nil
          systemDraft = entry
        }
      } else {
        Text((row.identity?.provider ?? "Calendario") + " · Solo lectura")
      }
      Button("Duplicar en local") {
        selection = nil
        duplicate(row)
      }
    }.padding().frame(width: 330)
  }
  func mutedGroups(_ set: CalendarSet) -> Set<String> {
    var visible = set.groups
    for entry in sidebarCalendars where !entry.local {
      let legacy = entry.accountID == "feeds" ? entry.title : entry.account + " · " + entry.title
      if set.groups.contains(legacy) && !state.agenda.localGroups.contains(legacy) {
        visible.insert(entry.id)
      }
    }
    return Set(groups).subtracting(visible)
  }
  func activate(_ value: CalendarSet) {
    activeSetID = value.id
    period = Period(rawValue: value.view) ?? .month
    muted = mutedGroups(value)
    query = value.filter
    showTasks = value.tasksOnly
    reveal = false
  }
  func applyLocation(_ location: CLLocation?) {
    guard automatic, !manualOverride, state.focusSet == nil else { return }
    if let location,
      let set = state.agenda.automaticSet(
        latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
        accuracy: location.horizontalAccuracy)
    {
      if set.id != activeSetID { activate(set) }
    } else if activeSetID != nil {
      activeSetID = nil
      muted = []
      query = ""
      showTasks = false
    }
  }
  var sidebar: some View {
    List {
      DatePicker("Ir a fecha", selection: selectedDate, displayedComponents: .date).datePickerStyle(
        .graphical
      ).labelsHidden().frame(maxWidth: .infinity)
      Section("Calendarios") {
        Button("Gestionar calendarios…", systemImage: "slider.horizontal.3") { collections = true }
          .sheet(isPresented: $collections) {
            CollectionPanel()
          }
        CalendarSidebar(
          calendars: sidebarCalendars, colors: state.agenda.colors ?? [:], muted: $muted)
        Button("Panel de tareas…", systemImage: "checklist") { taskPanel = true }.sheet(
          isPresented: $taskPanel
        ) {
          TaskPanel()
        }
        Button("Microsoft 365 y Outlook…", systemImage: "envelope") { graphPanel = true }
        Button("Google Calendar y Tasks…", systemImage: "calendar") { googlePanel = true }
        Button("Todoist…", systemImage: "checkmark.circle") { todoistPanel = true }
        Toggle("Solo tareas", isOn: $showTasks)
        Toggle("Mostrar ocultos", isOn: $reveal)
      }
      Section("Conjuntos") {
        Toggle("Activar por ubicación", isOn: $automatic).onChange(of: automatic) { _, enabled in
          manualOverride = false
          locator.enable(enabled)
        }
        if (automatic || state.focusSet != nil) && manualOverride {
          Button("Reanudar automatización") {
            manualOverride = false
            if let current = state.agenda.calendarSets?.first(where: { $0.id == state.focusSet }) {
              activate(current)
            } else {
              applyLocation(locator.location)
            }
          }
        }
        if !locator.issue.isEmpty { Text(locator.issue) }
        Button("Ubicación y etiquetas…", systemImage: "location") { automationPanel = true }.sheet(
          isPresented: $automationPanel
        ) {
          SetAutomation(locator: locator)
        }

        Button("Guardar vista actual…", systemImage: "square.stack") { savingSet = true }.sheet(
          isPresented: $savingSet
        ) {
          SaveCalendarSet(
            groups: Set(groups).subtracting(muted),
            labels: sidebarCalendars.filter { !muted.contains($0.id) }.map(\.title),
            view: period.rawValue, filter: query,
            tasksOnly: showTasks)
        }
        ForEach(state.agenda.calendarSets ?? []) { value in
          Button {
            manualOverride = true
            activate(value)
          } label: {
            Label(
              value.name, systemImage: value.id == activeSetID ? "checkmark.circle.fill" : "circle")
          }
          .keyboardShortcut(
            value.shortcut.flatMap {
              (1...9).contains($0)
                ? KeyboardShortcut(
                  KeyEquivalent(Character(String($0))), modifiers: [.option, .command]) : nil
            }
          )
          .contextMenu {
            Button("Eliminar conjunto", role: .destructive) {
              state.edit { $0.calendarSets?.removeAll { $0.id == value.id } }
            }
          }
        }
        if activeSet != nil {
          Button("Salir del conjunto") {
            manualOverride = true
            activeSetID = nil
            muted = []
            query = ""
            showTasks = false
          }
        }
      }
      if let recent = state.agenda.suggestions, !recent.isEmpty {
        Section("Captura reciente") {
          ForEach(recent, id: \.self) { entry in
            Button(entry) { input = entry }
          }
          Button("Borrar historial") { state.edit { $0.suggestions = [] } }
        }
      }
      if !state.agenda.templates.isEmpty {
        Section("Plantillas") {
          ForEach(state.agenda.templates) { row in
            Button(row.title) {
              duplicate(
                row.moved(
                  to: c.date(
                    bySettingHour: c.component(.hour, from: row.start),
                    minute: c.component(.minute, from: row.start), second: 0, of: date) ?? newDate))
            }.contextMenu {
              Button("Eliminar") { state.edit { $0.templates.removeAll { $0.id == row.id } } }
            }
          }
        }
      }
      if !state.agenda.filters.isEmpty {
        Section("Búsquedas") {
          ForEach(state.agenda.filters.keys.sorted(), id: \.self) { name in
            Button(name) { query = name }.contextMenu {
              Button("Eliminar") { state.edit { $0.filters[name] = nil } }
            }
          }
        }
      }
      if state.recovering { Text("Recuperación · Solo lectura").foregroundStyle(.orange) }
      if !state.recoveredDrafts.isEmpty {
        Section("Borradores recuperados") {
          ForEach(state.recoveredDrafts) { entry in
            Button(entry.title.isEmpty ? "Sin título" : entry.title) {
              draft = Draft(row: entry, original: state.agenda.items.first { $0.id == entry.id })
            }.contextMenu { Button("Descartar") { state.discard(entry) } }
          }
        }
      }
      Section("Mac") {
        Button("Personas y grupos…", systemImage: "person.2") { people = true }.sheet(
          isPresented: $people
        ) {
          ContactsPanel(contacts: state.contacts)
        }
        Button("Asistentes locales…", systemImage: "sparkles") { assistantPanel = true }.sheet(
          isPresented: $assistantPanel
        ) { AssistantPanel() }
        Button("Sincronización directa…", systemImage: "arrow.triangle.2.circlepath") {
          directSync = true
        }
        Button("Perfil privado entre Macs…", systemImage: "lock") { profilePanel = true }
        Button("Intercambiar por carpeta…", systemImage: "folder") { syncPanel = true }.sheet(
          isPresented: $syncPanel
        ) {
          SyncPanel()
        }
        Button("Suscripciones ICS…", systemImage: "antenna.radiowaves.left.and.right") {
          feedPanel = true
        }
        Button(state.connected ? "Desconectar" : "Ver calendarios y tareas") {
          Task { await state.connect() }
        }
        .disabled(state.connecting)
        if state.connected {
          Text(state.accessNote).font(.caption)
          if !state.systemDestinations.isEmpty && !state.recovering {
            Button("Nueva cita en Calendario…", systemImage: "calendar.badge.plus") {
              systemDraft = SystemDraft(
                row: Item(input, at: newDate), original: nil,
                epoch: state.connectionEpoch)
            }
          } else if state.systemEvents != nil {
            Text("Calendarios de solo lectura").font(.caption)
          }
        }
        if state.connected { Button("Actualizar") { state.refresh() } }
        Button("Avisos y descanso…", systemImage: "bell") { alarmPanel = true }.sheet(
          isPresented: $alarmPanel
        ) {
          AlarmPanel()
        }
        if !state.alerts { Button("Activar avisos") { state.enableAlerts() } }
      }
    }.listStyle(.sidebar).buttonStyle(.plain).labelStyle(.titleAndIcon).lineLimit(2)
      .minimumScaleFactor(0.94)
      .onChange(of: groups) { _, updated in
        if let activeSet { muted = mutedGroups(activeSet) }
      }
      .onReceive(locator.$location) { applyLocation($0) }
      .onChange(of: state.agenda.calendarSets) { _, _ in applyLocation(locator.location) }

  }
  var newDate: Date { c.date(bySettingHour: 10, minute: 0, second: 0, of: date) ?? date }
  func add() {
    var row = input.isEmpty ? Item(at: newDate) : capture(input)
    if showTasks { row.task = true }
    if !input.contains("#") {
      row.group =
        row.task
        ? activeSet?.taskGroup ?? state.agenda.taskGroup ?? "Entrada"
        : activeSet?.eventGroup ?? state.agenda.eventGroup ?? "Personal"
    }
    draft = Draft(row: row, source: input)
    input = ""
    date = row.start
  }
  func duplicate(_ item: Item) {
    Task {
      do { draft = Draft(row: try await item.copyForEditor()) } catch {
        state.error = error.localizedDescription
      }
    }
  }
  private func filtered(_ range: Range<Date>) -> [Item] {
    state.indexed(range, query: query).filter {
      !muted.contains(SidebarCalendar.key($0)) && (reveal || !$0.hidden) && (!showTasks || $0.task)
        && (query.hasPrefix("fts:") || $0.search(query))
    }
  }
  func step(_ n: Int) {
    if (period == .list && continuous) || period == .week
      || (period == .month && settings.weeks > 0)
      || (period == .quarter && settings.quarterWeeks > 0)
    {
      let range = interval(date)
      let count = c.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day ?? 7
      date = c.date(byAdding: .day, value: n * count, to: date) ?? date
      return
    }
    date = c.date(byAdding: period.unit, value: n * (period == .quarter ? 3 : 1), to: date) ?? date
  }
  func agendaList(_ rows: [Item]) -> some View {
    List(rows, id: \.key) { row in
      HStack {
        Text(row.start, format: .dateTime.weekday().day().month()).frame(
          width: 110, alignment: .leading)
        Text(
          row.allDay
            ? schedule.allDay
            : schedule.time(row.start) + " – " + schedule.time(row.end)
        ).monospacedDigit().frame(width: 168)
        chip(row)
        Spacer()
        Text(row.group).foregroundStyle(.secondary)
        if let url = meeting(row) { Link("Entrar", destination: url) }
      }.padding(.vertical, 4)
    }.overlay {
      if rows.isEmpty { ContentUnavailableView("Sin elementos", systemImage: "calendar") }
    }
  }
  var chipHeight: CGFloat { ceil(CGFloat(settings.size) * 1.3) + 4 }
  func chip(_ row: Item) -> some View {
    Button {
      selection = row
    } label: {
      HStack(spacing: 4) {
        Capsule().fill(CalendarInk.event(row, in: state.agenda)).frame(
          width: 3, height: CGFloat(settings.size))
        if settings.showBadges && !row.local.icon.isEmpty { Text(row.local.icon) }
        if settings.showBadges && !row.local.graphic.isEmpty {
          Image(systemName: row.local.graphic)
        }
        if row.local.sticky || row.local.daily { Image(systemName: "note.text") }
        if row.task { Image(systemName: row.done ? "checkmark.circle.fill" : "circle") }
        if !row.allDay && (period == .month || period == .week) {
          Text(schedule.time(row.start)).monospacedDigit()
          if settings.showEnd { Text(schedule.time(row.end)) }
        }
        Text(differentiate && period != .list ? row.group + " · " + row.title : row.title)
          .fontWeight(.medium).strikethrough(row.done).lineLimit(1)
      }.font(.system(size: Double(settings.size))).lineLimit(1).padding(.horizontal, 4)
        .frame(height: chipHeight)
        .frame(maxWidth: .infinity, alignment: .leading).background(
          CalendarInk.event(row, in: state.agenda).opacity(contrast == .increased ? 0.06 : 0.16),
          in: RoundedRectangle(cornerRadius: 5))
    }.buttonStyle(.plain).help(schedule.title(row)).accessibilityLabel(schedule.title(row))
      .accessibilityValue(
        schedule.interval(row)
      ).accessibilityHint(schedule.help).draggable(row.key)
  }
  func grid(_ range: Range<Date>, _ rows: [Item]) -> some View {
    let offset = (c.component(.weekday, from: range.lowerBound) - c.firstWeekday + 7) % 7
    let count = c.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day!
    let weeks = (offset + count + 6) / 7
    let columns = (0..<7).filter { index in
      settings.weekends
        || !c.isDateInWeekend(c.date(byAdding: .day, value: index - offset, to: range.lowerBound)!)
    }
    return VStack(spacing: 2) {
      HStack {
        if settings.numbers { Text("S").frame(width: 24) }
        ForEach(columns, id: \.self) { index in
          Text(c.shortWeekdaySymbols[(index + c.firstWeekday - 1) % 7]).frame(maxWidth: .infinity)
            .foregroundStyle(.secondary)
        }
      }
      ForEach(0..<weeks, id: \.self) { week in
        HStack(spacing: 2) {
          if settings.numbers {
            let start = c.date(byAdding: .day, value: week * 7 - offset, to: range.lowerBound)!
            Text(String(c.component(.weekOfYear, from: start))).font(.caption).frame(width: 24)
          }
          ForEach(columns, id: \.self) { index in
            let n = week * 7 + index - offset
            if n >= 0 && n < count {
              cell(c.date(byAdding: .day, value: n, to: range.lowerBound)!, rows)
            } else {
              Color.clear.frame(maxWidth: .infinity)
            }
          }
        }
      }
    }.frame(maxHeight: .infinity)
  }
  func cell(_ day: Date, _ rows: [Item]) -> some View {
    let next = c.date(byAdding: .day, value: 1, to: day)!
    let entries = rows.filter { $0.start < next && $0.end > day }
    return VStack(alignment: .leading, spacing: 2) {
      HStack {
        Button {
          date = day
          period = .day
        } label: {
          Text(day, format: .dateTime.day()).font(.system(.body, design: .rounded).bold())
            .frame(width: 23, height: 23).foregroundStyle(
              c.isDateInToday(day) ? Color.white : .primary
            )
            .background(c.isDateInToday(day) ? Color.accentColor : .clear, in: Circle())
        }
        Spacer()
        Button {
          date = day
          draft = Draft(row: Item(at: newDate))
        } label: {
          Image(systemName: "plus").foregroundStyle(.secondary)
        }
      }.buttonStyle(.plain)
      GeometryReader { bounds in
        let capacity = max(0, Int((bounds.size.height + 2) / (chipHeight + 2)))
        let overflow = capacity < entries.count
        let visible =
          overflow ? max(0, Int((bounds.size.height - 17) / (chipHeight + 2))) : entries.count
        VStack(alignment: .leading, spacing: 2) {
          ForEach(entries.prefix(visible), id: \.key) { chip($0) }
          if overflow {
            Button("+\(entries.count - visible) más") {
              backDate = date
              backPeriod = period
              date = day
              period = .day
            }.font(.caption.weight(.medium)).buttonStyle(.borderless)
              .accessibilityLabel("Ver las \(entries.count) citas")
          }
        }
      }
    }.padding(CGFloat(settings.density)).frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(
        .quaternary.opacity(c.isDate(day, inSameDayAs: date) ? 0.9 : 0.35),
        in: RoundedRectangle(cornerRadius: 6)
      )
      .dropDestination(for: String.self) { keys, _ in
        guard
          let row = rows.first(where: { $0.key == keys.first })
            ?? state.agenda.items.first(where: { $0.task && $0.key == keys.first }),
          row.remote == nil
        else {
          return false
        }
        let delta = c.dateComponents([.day], from: c.startOfDay(for: row.start), to: day).day!
        var moved = row.moved(to: c.date(byAdding: .day, value: delta, to: row.start)!)
        moved.undated = nil
        state.edit { $0.replace(row, with: moved, single: true) }
        return true
      }
  }
  func overview(_ range: Range<Date>, _ rows: [Item]) -> some View {
    let calendar = c
    let counts = rows.reduce(into: [Date: Int]()) { result, item in
      result[calendar.startOfDay(for: item.start), default: 0] += 1
    }
    let quarter = period == .quarter
    let diameter: CGFloat = quarter ? 32 : 24
    let weekdays = calendar.veryShortStandaloneWeekdaySymbols
    let columns = [GridItem(.adaptive(minimum: quarter ? 280 : 214), spacing: 16, alignment: .top)]
    return ScrollView {
      LazyVGrid(columns: columns, spacing: 16) {
        ForEach(0..<(quarter ? 3 : 12), id: \.self) { i in
          let month = calendar.date(byAdding: .month, value: i, to: range.lowerBound)!
          VStack(spacing: 12) {
            Button {
              date = month
              period = .month
            } label: {
              Text(month, format: .dateTime.month(.wide)).font(.headline)
            }.buttonStyle(.plain)
            LazyVGrid(
              columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 5
            ) {
              ForEach(0..<7, id: \.self) { n in
                Text(weekdays[(calendar.firstWeekday - 1 + n) % 7])
                  .font(.caption.bold()).foregroundStyle(.secondary).accessibilityHidden(true)
              }
              ForEach(
                0..<((calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7),
                id: \.self
              ) { _ in Color.clear }
              ForEach(0..<calendar.range(of: .day, in: .month, for: month)!.count, id: \.self) {
                n in
                let d = calendar.date(byAdding: .day, value: n, to: month)!
                let count = counts[calendar.startOfDay(for: d), default: 0]
                Button {
                  backDate = date
                  backPeriod = period
                  date = d
                  period = .day
                } label: {
                  Text("\(n+1)").monospacedDigit().fontWeight(count > 0 ? .bold : .regular)
                    .frame(width: diameter, height: diameter)
                    .background(
                      Color.accentColor.opacity(min(0.75, Double(count) * 0.18)), in: Circle()
                    )
                    .overlay {
                      if calendar.isDate(d, inSameDayAs: date) { Circle().strokeBorder(.primary) }
                    }
                    .contentShape(Circle())
                }.buttonStyle(.plain)
                  .accessibilityLabel(
                    Text(d, format: .dateTime.weekday(.wide).day().month(.wide).year())
                  )
                  .accessibilityValue(Text(count == 1 ? "1 elemento" : "\(count) elementos"))
              }
            }
          }.padding(12).background(
            .quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        }
      }.padding(8)
    }.frame(maxHeight: .infinity)
  }
}

#if DEBUG && SWIFT_PACKAGE
  extension Workspace {
    @MainActor private func photograph() async {
      do {
        try await Task.sleep(for: .seconds(1))
        guard
          let window = NSApp.windows.first(where: {
            $0.isVisible && $0.contentView != nil && $0.frame.width >= 900
          })
        else { exit(21) }
        let storeCapture = CommandLine.arguments.contains("--store-captures")
        window.setContentSize(
          storeCapture ? NSSize(width: 1280, height: 800) : NSSize(width: 1320, height: 830))
        NSApp.appearance = NSAppearance(
          named: CommandLine.arguments.contains("--light") ? .aqua : .darkAqua)
        window.makeKeyAndOrderFront(nil)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        print(folder.path)
        var sample = Agenda()
        sample.colors = [
          "Equipo": "Azul", "Estudio": "Morado", "Personal": "Verde", "Viajes": "Rojo",
        ]
        let base = c.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        date = base.addingTimeInterval(2 * 86400)
        for (day, hour, name, group) in [
          (0, 9, "Plan semanal", "Equipo"), (0, 12, "Bocetos", "Estudio"),
          (0, 16, "Escalada", "Personal"),
          (1, 8, "Tren a Madrid", "Viajes"), (1, 11, "Taller de color", "Estudio"),
          (1, 14, "Comida con Leo", "Personal"),
          (2, 9, "Café con Alba", "Personal"), (2, 11, "Revisión de diseño", "Equipo"),
          (2, 15, "Prototipos", "Estudio"),
          (3, 10, "Entrevistas", "Equipo"), (3, 13, "Yoga", "Personal"),
          (3, 16, "Tren a Valencia", "Viajes"),
          (4, 8, "Piscina", "Personal"), (4, 11, "Ilustración", "Estudio"),
          (4, 14, "Demo", "Equipo"),
          (5, 10, "Mercado", "Personal"), (5, 13, "Exposición", "Estudio"),
          (6, 9, "Ruta en bici", "Viajes"),
          (6, 14, "Paella", "Personal"), (-5, 9, "Tipografía", "Estudio"),
          (-8, 10, "Excursión", "Viajes"),
          (8, 11, "Retrospectiva", "Equipo"), (10, 12, "Cocina", "Personal"),
          (14, 10, "Museo", "Estudio"),
        ] {
          var item = Item(name, at: base.addingTimeInterval(Double(day * 24 + hour) * 3600))
          item.group = group
          item.end = item.start.addingTimeInterval(5400)
          if name == "Revisión de diseño" {
            item.place = "Sala Azul"
            item.notes = "Elegir la portada y revisar la paleta de color."
          }
          sample.items.append(item)
        }
        state.agenda = sample
        func save(_ name: String, sheet: Bool = false) async throws {
          try await Task.sleep(for: .milliseconds(850))
          guard
            let view = (name == "mini" ? WindowCheck.mini : sheet ? window.attachedSheet : window)?
              .contentView,
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
          else {
            print(name)
            exit(22)
          }
          view.cacheDisplay(in: view.bounds, to: rep)
          // AppKit leaves the window material transparent in cached view contents.
          guard let context = NSGraphicsContext(bitmapImageRep: rep) else { exit(24) }
          NSGraphicsContext.saveGraphicsState()
          NSGraphicsContext.current = context
          let dark = view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
          NSColor(white: dark ? 0.14 : 0.975, alpha: 1).setFill()
          NSRect(x: 0, y: 0, width: rep.pixelsWide, height: rep.pixelsHigh).fill(
            using: .destinationOver)
          NSGraphicsContext.restoreGraphicsState()
          try rep.representation(using: .png, properties: [:])!.write(
            to: folder.appendingPathComponent(name + ".png"))
        }
        for (view, name) in [
          (Period.week, "week"), (.month, "month"), (.day, "day"), (.list, "agenda"),
          (.quarter, "quarter"), (.year, "year"),
        ] {
          period = view
          try await save(name)
        }
        period = .week
        let previous = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .aqua)
        try await save("week-light")
        if storeCapture { exit(0) }
        window.setContentSize(NSSize(width: 900, height: 600))
        try await save("compact")
        window.setContentSize(NSSize(width: 1320, height: 830))
        NSApp.appearance = previous
        chronological = true
        var formatting = Preferences()
        formatting.region = "es_ES"
        formatting.firstWeekday = 2
        formatting.clock = .twentyFour
        state.agenda.preferences = formatting
        try await save("chronological")
        formatting.region = "en_US"
        formatting.firstWeekday = 1
        formatting.clock = .twelve
        formatting.size = 18
        state.agenda.preferences = formatting
        try await save("chronological-en")
        chronological = false
        state.agenda.preferences = nil
        draft = Draft(row: sample.items[7])
        try await save("editor", sheet: true)
        draft = nil
        try await Task.sleep(for: .milliseconds(600))
        state.preview = try ImportPreview(Exchange.ics(Array(sample.items.prefix(5))))
        try await save("migration", sheet: true)
        state.preview = nil
        for (flag, name) in [
          ($permissions, "permissions"), ($findingTime, "availability"), ($reporting, "report"),
          ($appearance, "appearance"), ($directSync, "sync"), ($feedPanel, "feeds"),
          ($automationPanel, "rules"), ($support, "support"), ($profilePanel, "profile"),
          ($sharingDemo, "sharing"), ($videoDemo, "video"), ($davDemo, "caldav"),
          ($todoistPanel, "todoist"), ($googlePanel, "google"), ($graphPanel, "outlook"),
        ] {
          try await Task.sleep(for: .milliseconds(600))
          if name == "outlook" { try await state.graph.preview() }
          if name == "google" { try await state.google.preview() }
          if name == "todoist" { try await state.todoist.preview() }
          flag.wrappedValue = true
          try await save(name, sheet: true)
          flag.wrappedValue = false
        }
        try await Task.sleep(for: .milliseconds(600))
        openDemoWindow(id: "mini")
        try await save("mini")
        for (index, title) in [
          "Revisar el prototipo", "Reservar el tren", "Enviar la propuesta", "Buscar referencias",
        ].enumerated() {
          var row = Item(title, at: c.date(byAdding: .day, value: index, to: Date())!)
          row.task = true
          row.group = ["Estudio", "Viajes", "Equipo", "Estudio"][index]
          row.undated = index == 3
          sample.items.append(row)
        }
        state.agenda = sample
        window.makeKeyAndOrderFront(nil)
        taskPanel = true
        try await save("tasks", sheet: true)
        exit(0)
      } catch {
        print(error)
        exit(23)
      }
    }
  }
#endif

enum CalendarMotion {
  static func apply(to transaction: inout Transaction, reduce: Bool) {
    if reduce {
      transaction.disablesAnimations = true
      transaction.animation = nil
    }
  }
}
