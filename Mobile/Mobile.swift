// SPDX-License-Identifier: MPL-2.0
import Domain
import EventKit
import SwiftUI

let smoke = false

@MainActor final class AgendaState: ObservableObject {
  struct Snapshot { let items: [Item] }
  var eventWindows = SystemEventWindows()
  let store = EKEventStore()
  let recovering = false
  let storage = LocalAgenda()
  @Published var local = [Item]()
  @Published var connected = false
  @Published var systemEvents: Snapshot?
  @Published var systemDestinations = [SystemDestination]()
  @Published var notice: String?
  @Published var requesting = false
  var editableEvents = Set<UUID>()
  var connectionEpoch = UUID()
  private let key = "restoreEventKit"

  init() {
    do { local = try storage.load() } catch { notice = error.localizedDescription }
    connected = UserDefaults.standard.bool(forKey: key)
    refresh()
  }

  func connect() async {
    guard !requesting else { return }
    requesting = true
    defer { requesting = false }
    do {
      guard try await store.requestFullAccessToEvents() else {
        notice = "Permite el acceso completo a Calendarios en Ajustes."
        return
      }
      connected = true
      UserDefaults.standard.set(true, forKey: key)
      refresh()
    } catch { notice = error.localizedDescription }
  }

  func disconnect() {
    UserDefaults.standard.removeObject(forKey: key)
    connectionEpoch = UUID()
    connected = false
    systemDestinations = []
    editableEvents = []
    systemEvents = nil
  }

  func refresh() {
    guard connected else { return }
    guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
      disconnect()
      return
    }
    systemDestinations = store.calendars(for: .event).compactMap(SystemDestination.init)
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    let snapshot = eventWindows.read(from: store)
    editableEvents = snapshot.editable
    systemEvents = Snapshot(items: snapshot.rows)
  }
}

@main struct MobileCalendar: App {
  @StateObject private var state = AgendaState()
  var body: some Scene {
    WindowGroup {
      MobileAgenda().environmentObject(state).tint(.indigo)
        #if targetEnvironment(simulator)
          .task { await state.simulatorScenario() }
        #endif
    }
  }
}

struct MobileAgenda: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.scenePhase) private var phase
  @Environment(\.horizontalSizeClass) private var widthClass
  @Environment(\.verticalSizeClass) private var heightClass
  @State private var columns: NavigationSplitViewVisibility = .all
  @State private var compactColumn: NavigationSplitViewColumn = .detail
  @State private var systemWindow = UUID()
  @State private var date = Date()
  @State private var search = ""
  @State private var draft: SystemDraft?
  @State private var settings = false
  @State private var week = false
  @State private var calendarID: String?
  @State private var detail: Item?

  private var filteredEvents: [Item] {
    (state.local + (state.systemEvents?.items ?? [])).filter {
      calendarID == nil || calendarID == $0.identity?.collection
    }
  }

  private var timeline: [(day: Date, items: [Item])] {
    let calendar = Calendar.current
    guard let period = calendar.dateInterval(of: week ? .weekOfYear : .day, for: date) else {
      return []
    }
    let rows = filteredEvents.filter {
      search.isEmpty
        ? $0.start < period.end && $0.end > period.start
        : ($0.title + " " + $0.place).localizedCaseInsensitiveContains(search)
    }
    let grouped = Dictionary(grouping: rows) {
      calendar.startOfDay(for: search.isEmpty ? max($0.start, period.start) : $0.start)
    }
    return grouped.keys.sorted().map { key in
      (key, (grouped[key] ?? []).sorted { $0.start < $1.start })
    }
  }

  private var calendarPanel: some View {
    List {
      DatePicker("Fecha", selection: $date, displayedComponents: .date).datePickerStyle(.graphical)
      Button("Hoy") {
        date = Date()
        search = ""
      }
      if state.connected {
        Section("Calendarios") {
          Button("Todos") {
            calendarID = nil
            compactColumn = .detail
          }
          ForEach(state.store.calendars(for: .event), id: \.calendarIdentifier) { calendar in
            Button(calendar.source.title + " · " + calendar.title) {
              calendarID = calendar.calendarIdentifier
              compactColumn = .detail
            }
          }
        }
      }
      if widthClass == .compact { Button("Ver agenda") { compactColumn = .detail } }
      Button("Cuentas y privacidad") { settings = true }
    }.navigationTitle("ownCalendar")
  }

  var body: some View {
    NavigationSplitView(columnVisibility: $columns, preferredCompactColumn: $compactColumn) {
      calendarPanel.navigationSplitViewColumnWidth(min: 270, ideal: 310, max: 360)
    } detail: {
      NavigationStack {
        List {
          if !state.connected && state.local.isEmpty {
            Section {
              Label("Tu agenda en todos tus dispositivos", systemImage: "calendar.badge.checkmark")
                .font(.headline)
              Text(
                "Añade iCloud, Google o Exchange en los ajustes de Calendario y activa Calendarios. Verás aquí las citas de esas cuentas. Puedes modificar citas sin invitados en calendarios editables."
              )
              Button("Conectar Calendarios") { Task { await state.connect() } }
                .disabled(state.requesting)
            }
          }
          Group {
            Picker("Vista", selection: $week) {
              Text("Día").tag(false)
              Text("Semana").tag(true)
            }.pickerStyle(.segmented)
            HStack {
              Button {
                move(-1)
              } label: {
                Image(systemName: "chevron.left")
              }
              .accessibilityLabel("Anterior")
              Spacer()
              DatePicker("Fecha", selection: $date, displayedComponents: .date).labelsHidden()
              Spacer()
              Button {
                move(1)
              } label: {
                Image(systemName: "chevron.right")
              }
              .accessibilityLabel("Siguiente")
            }.buttonStyle(.borderless)
            if calendarID != nil { Button("Mostrar todos los calendarios") { calendarID = nil } }
            if search.isEmpty && !week && heightClass != .compact
              && (widthClass != .regular || columns == .detailOnly)
            {
              WeekStrip(date: $date, events: filteredEvents)
            }
          }
          let sections = timeline
          if sections.isEmpty {
            ContentUnavailableView(
              "Sin citas", systemImage: "calendar",
              description: Text("Elige otra fecha o crea una cita."))
          }
          ForEach(sections, id: \.day) { section in
            Section {
              ForEach(section.items) { row in
                Button {
                  open(row)
                } label: {
                  TimelineRow(row: row)
                }.buttonStyle(.plain)
                  .contextMenu {
                    if let copy = state.calendarCopy(of: row) {
                      Button("Copiar a Calendario", systemImage: "calendar.badge.plus") {
                        draft = copy
                      }
                    }
                  }
              }
            } header: {
              Text(section.day, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.subheadline.bold()).textCase(nil)
            }
          }
        }
        .refreshable { state.refresh() }
        .navigationTitle("Agenda")
        .navigationBarTitleDisplayMode(
          widthClass == .regular || heightClass == .compact ? .inline : .automatic
        )
        .searchable(text: $search, prompt: "Buscar en la agenda")
        .toolbar {
          Button("Hoy") {
            date = Date()
            search = ""
          }
          Button("Cuentas", systemImage: "person.crop.circle") { settings = true }
          Menu("Nueva cita", systemImage: "plus") {
            if !state.systemDestinations.isEmpty {
              Button("En Calendario") { create(local: false) }
            }
            Button("En este dispositivo") { create(local: true) }
          }
        }
      }
    }
    .navigationSplitViewStyle(.balanced)
    .onChange(of: widthClass) { _, value in
      if value == .regular { columns = .all }
      if value == .compact { compactColumn = .detail }
    }
    .sheet(item: $draft) { entry in
      SystemEventEditor(entry: entry) { saved in
        date = saved.start
        search = ""
      }
    }
    .sheet(item: $detail) { row in
      NavigationStack {
        List {
          Text(row.title)
          Text(row.group)
          Text(row.place)
          Text(row.notes)
        }
        .navigationTitle("Solo lectura").toolbar { Button("Cerrar") { detail = nil } }
      }
    }
    .sheet(isPresented: $settings) {
      NavigationStack {
        List {
          Text(
            "La conexión se recuerda en este dispositivo. Para sincronizar, usa la misma cuenta en todos tus dispositivos. Los cambios se guardan en la cuenta elegida."
          )
          if state.connected {
            Button("Desconectar", role: .destructive) {
              state.disconnect()
              settings = false
            }
          } else {
            Button("Conectar Calendarios") {
              settings = false
              Task { await state.connect() }
            }
            Link("Abrir ajustes", destination: URL(string: UIApplication.openSettingsURLString)!)
          }
          Link(
            "Privacidad",
            destination: URL(string: "https://lcajigasm.github.io/ownCalendar/privacy.html")!)
          Link(
            "Soporte",
            destination: URL(string: "https://lcajigasm.github.io/ownCalendar/support.html")!)
        }.navigationTitle("Cuentas").toolbar { Button("Cerrar") { settings = false } }
      }
    }
    .onChange(of: date, initial: true) { _, value in
      if let week = Calendar.current.dateInterval(of: .weekOfYear, for: value) {
        state.showSystemInterval(week.start..<week.end, in: systemWindow)
      }
    }
    .onDisappear { state.showSystemInterval(nil, in: systemWindow) }
    .onChange(of: phase) { _, value in if value == .active { state.refresh() } }
    .onChange(of: state.connected) { _, value in
      if !value {
        if draft?.local != true { draft = nil }
        detail = nil
        calendarID = nil
        search = ""
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged, object: state.store))
    { _ in
      state.refresh()
    }
    .alert(
      "Calendarios",
      isPresented: Binding(get: { state.notice != nil }, set: { if !$0 { state.notice = nil } })
    ) {
      Button("Aceptar") { state.notice = nil }
    } message: {
      Text(state.notice ?? "")
    }
  }

  private func open(_ row: Item) {
    if row.identity == nil {
      draft = SystemDraft(
        row: row, original: nil, epoch: state.connectionEpoch,
        local: true, existingLocal: true)
    } else if let entry = state.systemDraft(for: row) {
      draft = entry
    } else {
      detail = row
    }
  }

  private func create(local: Bool) {
    let start = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: date) ?? date
    calendarID = nil
    search = ""
    draft = SystemDraft(
      row: Item(at: start), original: nil, epoch: state.connectionEpoch, local: local)
  }

  func move(_ step: Int) {
    date = Calendar.current.date(byAdding: .day, value: (week ? 7 : 1) * step, to: date) ?? date
  }
}
