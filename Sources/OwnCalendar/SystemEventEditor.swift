// SPDX-License-Identifier: MPL-2.0
import Domain
import EventKit
import SwiftUI

#if os(macOS)
  import Providers
#endif

/// Keep the default search interval and the visible intervals of all open windows.
/// Fetch each interval independently so distant dates never create an oversized predicate.
struct SystemEventWindows {
  private var visible: [UUID: Range<Date>] = [:]

  func ranges(at now: Date) -> Set<Range<Date>> {
    let baseline = now.addingTimeInterval(-365 * 86400)..<now.addingTimeInterval(365 * 86400)
    var ranges: Set<Range<Date>> = [baseline]
    for interval in visible.values
    where interval.lowerBound < baseline.lowerBound || interval.upperBound > baseline.upperBound {
      ranges.insert(interval)
    }
    return ranges
  }

  mutating func update(_ window: UUID, interval: Range<Date>?) -> Bool {
    let now = Date()
    let old = ranges(at: now)
    visible[window] = interval
    return old != ranges(at: now)
  }

  func read(from store: EKEventStore) -> (rows: [Item], editable: Set<UUID>) {
    var rows = [UUID: Item]()
    var editable = Set<UUID>()
    for interval in ranges(at: Date()) {
      let predicate = store.predicateForEvents(
        withStart: interval.lowerBound,
        end: interval.upperBound, calendars: nil)
      for event in store.events(matching: predicate) {
        guard let row = event.agendaSnapshot else { continue }
        rows[row.id] = row
        if event.canEditInAgenda { editable.insert(row.id) }
      }
    }
    return (
      rows.values.sorted {
        $0.start == $1.start ? $0.id.uuidString < $1.id.uuidString : $0.start < $1.start
      }, editable
    )
  }
}

extension EKCalendarItem {
  var systemRecord: SystemRecord? {
    guard let calendar, let source = calendar.source else { return nil }
    return SystemRecord(
      source: source.sourceIdentifier, collection: calendar.calendarIdentifier,
      record: calendarItemIdentifier, group: source.title + " · " + calendar.title,
      title: title, externalID: calendarItemExternalIdentifier, modified: lastModifiedDate)
  }
}

struct SystemDestination: Identifiable, Hashable {
  let id: String
  let account: String
  let name: String

  init?(_ calendar: EKCalendar) {
    guard calendar.allowsContentModifications, !calendar.isSubscribed,
      let source = calendar.source
    else { return nil }
    id = calendar.calendarIdentifier
    account = source.sourceIdentifier
    name = source.title + " · " + calendar.title
  }
}

extension EKEvent {
  var agendaSnapshot: Item? {
    systemRecord?.event(
      start: startDate, end: endDate, occurrence: occurrenceDate,
      guests: attendees?.compactMap { $0.name }, allDay: isAllDay, notes: notes,
      url: url, location: location, free: availability == .free)
  }

  var canEditInAgenda: Bool {
    guard let calendar, SystemDestination(calendar) != nil else { return false }
    return status != .canceled && !hasAttendees && (organizer?.isCurrentUser ?? true)
  }
}

struct SystemDraft: Identifiable {
  let id = UUID()
  let row: Item
  let original: SystemDestination?
  let epoch: UUID
  var copying = false
  var local = false
  var existingLocal = false
  var editing: Bool { original != nil || existingLocal }
}

extension AgendaState {
  func showSystemInterval(_ interval: Range<Date>?, in window: UUID) {
    if eventWindows.update(window, interval: interval), connected { refresh() }
  }

  func calendarCopy(of item: Item) -> SystemDraft? {
    guard connected, !recovering, !systemDestinations.isEmpty,
      let row = SystemWrite.copyOfLocalOccurrence(item)
    else { return nil }
    return SystemDraft(row: row, original: nil, epoch: connectionEpoch, copying: true)
  }

  func systemDraft(for row: Item) -> SystemDraft? {
    guard !recovering, let key = row.identity, key.provider == "EventKit",
      editableEvents.contains(row.id),
      let destination = systemDestinations.first(where: {
        $0.id == key.collection && $0.account == key.account
      }), let snapshot = systemEvents?.items.first(where: { $0.id == row.id })
    else { return nil }
    return SystemDraft(row: snapshot, original: destination, epoch: connectionEpoch)
  }

  func writeSystem(_ draft: SystemDraft, to destination: SystemDestination, changes: Item?) throws {
    guard !smoke, !recovering, connected, draft.epoch == connectionEpoch,
      EKEventStore.authorizationStatus(for: .event) == .fullAccess
    else {
      throw Failure("Conexión interrumpida. Revisa los permisos y vuelve a abrir la cita.")
    }
    // A separate store keeps failed edits out of the reader and subsequent commits.
    let writer = EKEventStore()
    defer { refresh() }
    guard let calendar = writer.calendar(withIdentifier: destination.id),
      SystemDestination(calendar) == destination, calendar.allowedEntityTypes.contains(.event)
    else { throw Failure("Calendario no disponible o de solo lectura.") }
    let event: EKEvent
    if let original = draft.original {
      guard original == destination else { throw Failure("El calendario de origen ha cambiado.") }
      let start = draft.row.start
      let query = writer.predicateForEvents(
        withStart: start.addingTimeInterval(-1),
        end: start.addingTimeInterval(1), calendars: [calendar])
      let matches = writer.events(matching: query).compactMap { event in
        event.agendaSnapshot.map { (event, $0) }
      }
      let index = try SystemWrite.target(draft.row, in: matches.map { $0.1 })
      event = matches[index].0
      guard event.canEditInAgenda else { throw Failure("Ya no se puede editar esta cita.") }
      if changes == nil {
        try writer.remove(event, span: .thisEvent, commit: true)
        return
      }
    } else {
      event = EKEvent(eventStore: writer)
      event.calendar = calendar
    }
    guard let changes else { throw Failure("No existe la cita.") }
    try SystemWrite.validate(changes)
    let creating = draft.original == nil
    if creating || draft.row.title != changes.title { event.title = changes.title }
    if creating || draft.row.place != changes.place { event.location = changes.place }
    if creating || draft.row.notes != changes.notes { event.notes = changes.notes }
    if creating || draft.row.allDay != changes.allDay { event.isAllDay = changes.allDay }
    if creating || draft.row.start != changes.start { event.startDate = changes.start }
    if creating || draft.row.end != changes.end { event.endDate = changes.end }
    if creating {
      if let frequency = changes.frequency.eventKitFrequency {
        event.addRecurrenceRule(
          EKRecurrenceRule(
            recurrenceWith: frequency,
            interval: changes.interval, end: EKRecurrenceEnd(occurrenceCount: changes.count)))
      }
      if changes.alert >= 0 {
        event.addAlarm(EKAlarm(relativeOffset: -Double(changes.alert) * 60))
      }
    }
    try writer.save(event, span: .thisEvent, commit: true)
  }
}

extension Domain.Frequency {
  fileprivate var eventKitFrequency: EKRecurrenceFrequency? {
    switch self {
    case .once: nil
    case .daily: .daily
    case .weekly: .weekly
    case .monthly: .monthly
    case .yearly: .yearly
    }
  }
}

struct SystemEventEditor: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  let entry: SystemDraft
  @State private var row: Item
  @State private var destination: SystemDestination?
  @State private var deleting = false
  @State private var error: String?

  let saved: (Item) -> Void

  init(entry: SystemDraft, saved: @escaping (Item) -> Void = { _ in }) {
    self.saved = saved
    self.entry = entry
    _row = State(initialValue: entry.row)
    _destination = State(initialValue: entry.original)
  }

  private func commit(delete: Bool = false) {
    #if os(iOS)
      if entry.local {
        do {
          state.local = try state.storage.save(
            original: entry.existingLocal ? entry.row : nil,
            changes: delete ? nil : row)
          if !delete { saved(row) }
          dismiss()
        } catch { self.error = error.localizedDescription }
        return
      }
    #endif
    guard let destination else { return }
    do {
      try state.writeSystem(entry, to: destination, changes: delete ? nil : row)
      if !delete { saved(row) }
      dismiss()
    } catch { self.error = error.localizedDescription }
  }

  var body: some View {
    #if os(iOS)
      ScrollView { form }.textFieldStyle(.roundedBorder)
    #else
      form.frame(width: 520)
    #endif
  }

  private var actionLayout: AnyLayout {
    #if os(iOS)
      AnyLayout(VStackLayout(spacing: 16))
    #else
      AnyLayout(HStackLayout())
    #endif
  }

  private var form: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(
        entry.local
          ? "En este dispositivo"
          : entry.editing ? "Editar en Calendario" : "Nueva cita en Calendario"
      )
      .font(.title2.bold())
      if let original = entry.original {
        Text(original.name).bold()
      } else if !entry.local {
        Picker("Calendario", selection: $destination) {
          Text("Selecciona una cuenta y un calendario").tag(nil as SystemDestination?)
          ForEach(state.systemDestinations) { calendar in
            Text(calendar.name).tag(Optional(calendar))
          }
        }
      }
      if entry.copying {
        Text(
          "Se creará una copia independiente de esta aparición. Revisa el título, las fechas, el lugar y las notas antes de compartirlos con la cuenta elegida."
        ).font(.callout)
      }
      TextField("Título", text: $row.title)
      Toggle("Todo el día", isOn: $row.allDay)
        .onChange(of: row.allDay) { _, value in
          if value {
            let calendar = Calendar.current
            row.start = calendar.startOfDay(for: row.start)
            let last = calendar.startOfDay(for: max(row.start, row.end.addingTimeInterval(-1)))
            row.end = calendar.date(byAdding: .day, value: 1, to: last) ?? row.end
          }
        }
      DatePicker(
        "Inicio", selection: $row.start,
        displayedComponents: row.allDay ? [.date] : [.date, .hourAndMinute])
      DatePicker(
        row.allDay ? "Fin (día no incluido)" : "Fin", selection: $row.end,
        displayedComponents: row.allDay ? [.date] : [.date, .hourAndMinute])
      if !entry.editing && !entry.local {
        Picker("Repetición", selection: $row.frequency) {
          ForEach(Domain.Frequency.allCases, id: \.self) { frequency in
            Text(frequency.rawValue).tag(frequency)
          }
        }.onChange(of: row.frequency) { _, value in
          if value != .once && row.count < 2 { row.count = 4 }
        }
        if row.frequency != .once {
          Stepper("Apariciones: \(row.count)", value: $row.count, in: 2...999)
        }
        Picker("Aviso", selection: $row.alert) {
          Text("Predeterminado del calendario").tag(-1)
          Text("Al empezar").tag(0)
          ForEach([5, 10, 15, 30, 60], id: \.self) { minutes in
            Text("\(minutes) minutos antes").tag(minutes)
          }
        }
      }
      TextField("Lugar", text: $row.place)
      TextField("Notas", text: $row.notes, axis: .vertical).lineLimit(3...6)
      Text(
        entry.local
          ? "Esta cita se guarda solo en este dispositivo."
          : entry.editing
            ? "Los cambios se sincronizan con la cuenta de origen. En una serie solo cambia esta aparición."
            : "Calendario guarda la cita y la sincroniza con la cuenta elegida."
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      if let error {
        Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
      }
      actionLayout {
        if entry.editing {
          Button("Eliminar…", role: .destructive) { deleting = true }
            .confirmationDialog(
              entry.local
                ? "¿Eliminar esta cita local?"
                : "¿Eliminar esta cita de su calendario y de los dispositivos sincronizados?",
              isPresented: $deleting, titleVisibility: .visible
            ) {
              Button("Eliminar solo esta cita", role: .destructive) { commit(delete: true) }
            }
        }
        Spacer()
        Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
        Button(entry.local ? "Guardar en el dispositivo" : "Guardar en Calendario") { commit() }
          .keyboardShortcut(.defaultAction)
          .disabled((!entry.local && destination == nil) || (entry.editing && row == entry.row))
      }
    }.padding(24).interactiveDismissDisabled(row != entry.row)
  }
}
