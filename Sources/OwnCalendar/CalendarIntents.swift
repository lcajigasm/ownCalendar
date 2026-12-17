// SPDX-License-Identifier: MPL-2.0
import AppIntents
import Automation
import Domain
import Foundation

struct AllowedCalendarOptions: DynamicOptionsProvider {
  @MainActor func results() async throws -> [String] {
    let state = AgendaState.shared
    return state.agenda.localGroups.filter(state.intentAccess.groups.contains)
  }
}
struct IntentSet: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Conjunto de calendarios"
  static var defaultQuery = IntentSetQuery()
  let id: UUID
  let name: String
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}
struct IntentSetQuery: EntityQuery {
  @MainActor func suggestedEntities() async throws -> [IntentSet] {
    (AgendaState.shared.agenda.calendarSets ?? []).map { IntentSet(id: $0.id, name: $0.name) }
  }
  func entities(for identifiers: [UUID]) async throws -> [IntentSet] {
    try await suggestedEntities().filter { identifiers.contains($0.id) }
  }
}
struct PendingTask: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Tarea pendiente"
  static var defaultQuery = PendingTaskQuery()
  let id: UUID
  let name: String
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}
struct PendingTaskQuery: EntityStringQuery {
  @MainActor func entries(_ query: String) -> [PendingTask] {
    let state = AgendaState.shared
    return state.intentAccess.matches(state.agenda, title: query).filter { $0.task && !$0.done }.map
    { PendingTask(id: $0.id, name: $0.title) }
  }
  func entities(matching string: String) async throws -> [PendingTask] { await entries(string) }
  func entities(for identifiers: [UUID]) async throws -> [PendingTask] {
    await entries("").filter { identifiers.contains($0.id) }
  }
  func suggestedEntities() async throws -> [PendingTask] { await Array(entries("").prefix(30)) }
}
@MainActor private func summary(query: String, day: Date?) -> String {
  let state = AgendaState.shared
  let items = state.intentAccess.matches(state.agenda, title: query, day: day)
  if items.isEmpty { return "Sin resultados en calendarios autorizados" }
  return items.prefix(50).map { row in
    row.undated == true ? row.title : row.start.formatted() + " · " + row.title
  }.joined(separator: "\n")
}
struct ReadAgendaIntent: AppIntent {
  static var title: LocalizedStringResource = "Consultar agenda"
  static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
  @Parameter(title: "Día") var day: Date?
  @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String>
    & ProvidesDialog
  {
    let result = summary(query: "", day: day ?? Date())
    return .result(value: result, dialog: "\(result)")
  }
}
struct SearchAgendaIntent: AppIntent {
  static var title: LocalizedStringResource = "Buscar en la agenda"
  static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
  @Parameter(title: "Título") var query: String
  @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String>
    & ProvidesDialog
  {
    let result = summary(query: query, day: nil)
    return .result(value: result, dialog: "\(result)")
  }
}
struct GoToDayIntent: AppIntent {
  static var title: LocalizedStringResource = "Ir a fecha"
  static var openAppWhenRun = true
  @Parameter(title: "Fecha") var day: Date
  @MainActor func perform() async throws -> some IntentResult {
    AgendaState.shared.intentDay = day
    return .result()
  }
}
struct CreateEntryIntent: AppIntent {
  static var title: LocalizedStringResource = "Crear cita o tarea"
  static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
  @Parameter(title: "Título") var name: String
  @Parameter(title: "Inicio") var date: Date
  @Parameter(title: "Calendario", optionsProvider: AllowedCalendarOptions()) var group: String
  @Parameter(title: "Es tarea", default: false) var task: Bool
  @MainActor func perform() async throws -> some IntentResult {
    let state = AgendaState.shared
    guard state.intentAccess.groups.contains(group) else {
      throw Failure("Calendario no disponible")
    }
    try await confirmChange("¿Crear \(name) en \(group) el \(date.formatted())?")
    var agenda = state.agenda
    _ = try state.intentAccess.create(&agenda, title: name, start: date, group: group, task: task)
    guard state.update(agenda) else { throw Failure("No se pudo guardar") }
    return .result()
  }
}
struct FinishTaskIntent: AppIntent {
  static var title: LocalizedStringResource = "Completar tarea"
  static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
  @Parameter(title: "Tarea") var task: PendingTask
  @MainActor func perform() async throws -> some IntentResult {
    let state = AgendaState.shared
    let original = try state.intentAccess.pending(state.agenda, id: task.id)
    try await confirmChange("¿Completar \(original.title) en \(original.group)?")
    var next = state.agenda
    try state.intentAccess.complete(&next, expected: original, now: Date())
    guard state.update(next) else { throw Failure("No se pudo guardar") }
    return .result()
  }
}
struct SelectSetIntent: AppIntent {
  static var title: LocalizedStringResource = "Cambiar conjunto"
  static var openAppWhenRun = true
  @Parameter(title: "Conjunto") var preset: IntentSet
  @MainActor func perform() async throws -> some IntentResult {
    let state = AgendaState.shared
    guard state.agenda.calendarSets?.contains(where: { $0.id == preset.id }) == true else {
      throw Failure("Conjunto no disponible")
    }
    state.intentSet = preset.id
    return .result()
  }
}
struct CalendarFocusFilter: SetFocusFilterIntent {
  static var title: LocalizedStringResource = "Mostrar un conjunto de calendarios"
  @Parameter(title: "Conjunto") var preset: IntentSet?
  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(preset?.name ?? "Todos")")
  }
  @MainActor func perform() async throws -> some IntentResult {
    AgendaState.shared.focusSet = preset?.id
    return .result()
  }
}
struct CalendarShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: ReadAgendaIntent(), phrases: ["Consulta mi agenda en \(.applicationName)"],
      shortTitle: "Consultar agenda", systemImageName: "calendar")
    AppShortcut(
      intent: SearchAgendaIntent(), phrases: ["Busca en \(.applicationName)"], shortTitle: "Buscar",
      systemImageName: "magnifyingglass")
    AppShortcut(
      intent: GoToDayIntent(), phrases: ["Ir a una fecha en \(.applicationName)"],
      shortTitle: "Ir a fecha", systemImageName: "calendar.circle")
    AppShortcut(
      intent: CreateEntryIntent(), phrases: ["Crea una cita en \(.applicationName)"],
      shortTitle: "Crear", systemImageName: "plus.circle")
    AppShortcut(
      intent: FinishTaskIntent(), phrases: ["Completa una tarea en \(.applicationName)"],
      shortTitle: "Completar", systemImageName: "checkmark.circle")
    AppShortcut(
      intent: SelectSetIntent(), phrases: ["Cambia de conjunto en \(.applicationName)"],
      shortTitle: "Cambiar conjunto", systemImageName: "square.stack")
  }
}

extension AppIntent {
  fileprivate func confirmChange(_ message: IntentDialog) async throws {
    if #available(macOS 15, *) {
      try await requestConfirmation(dialog: message)
    } else {
      try await requestConfirmation(result: .result(dialog: message))
    }
  }
}

@MainActor func verifySystemActions(_ state: AgendaState, _ sample: Item) async throws {
  guard smoke, state === AgendaState.shared else { throw Failure("Sesión de prueba incorrecta") }
  state.allowedGroups = [sample.group]
  defer { state.allowedGroups = [] }
  let search = SearchAgendaIntent()
  search.query = sample.title
  let lookup = try await search.perform()
  guard lookup.value?.contains(sample.title) == true else {
    throw Failure("Búsqueda de Atajos incorrecta")
  }
  let read = ReadAgendaIntent()
  read.day = sample.start
  let matches = try await read.perform()
  guard matches.value?.contains(sample.title) == true else {
    throw Failure("Agenda de Atajos incorrecta")
  }
  state.allowedGroups = []
  let denied = try await search.perform()
  guard denied.value?.contains(sample.title) == false else {
    throw Failure("Fallo al revocar Atajos")
  }
  print("Agenda y búsqueda de App Intents con revocación OK")
}
