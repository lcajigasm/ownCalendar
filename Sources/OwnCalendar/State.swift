// SPDX-License-Identifier: MPL-2.0
import Automation
import Combine
import Domain
import EventKit
import Providers
import Storage
import SwiftUI
import Sync
import UniformTypeIdentifiers
import UserNotifications

@MainActor final class AgendaState: ObservableObject {
  static let shared = AgendaState()
  @Published var agenda = Agenda()
  @Published var focusSet: UUID?
  @Published var intentSet: UUID?
  @Published var intentDay: Date?
  @Published var indexIssue = ""
  private let searchIndex = SystemSearch()
  @Published var allowedGroups: Set<String> =
    smoke ? [] : Set(UserDefaults.standard.stringArray(forKey: "systemAccess") ?? [])
  {
    didSet {
      guard !smoke else { return }
      UserDefaults.standard.set(Array(allowedGroups), forKey: "systemAccess")
      refreshSearch()
    }
  }
  var intentAccess: IntentAccess { IntentAccess(groups: recovering ? [] : allowedGroups) }
  func refreshSearch() {
    guard !smoke else { return }
    let remaining = allowedGroups.intersection(agenda.localGroups)
    if remaining != allowedGroups {
      allowedGroups = remaining
      return
    }
    searchIndex.refresh(agenda.items.filter(intentAccess.allows)) { [weak self] message in
      self?.indexIssue = message
    }
  }
  @Published var sharedRows: [UUID: ReadOnlySource] = [:]
  @Published var subscriptions: [UUID: UUID] = [:]
  var updatingSubscriptions = false
  let graph = GraphSession()

  let google = GoogleSession()
  @Published var graphSources: [ReadOnlySource] = []
  @Published var googleSources: [ReadOnlySource] = []
  let todoist = TodoistSession()
  @Published var todoistSource: ReadOnlySource?
  @Published private(set) var systemEvents: ReadOnlySource?
  @Published private(set) var systemReminders: ReadOnlySource?
  @Published var error: String?
  private var accountSources: [ReadOnlySource] {
    [systemEvents, systemReminders, todoistSource].compactMap { $0 }
      + graphSources + googleSources + sharedRows.values
  }
  var allExternal: [Item] { accountSources.flatMap(\.items) }
  var sources: [ReadOnlySource] {
    accountSources
      + feeds.entries.map {
        ReadOnlySource(
          $0.items, origin: ($0.isDAV ? "CalDAV " : "ICS ") + String($0.id.uuidString.prefix(6)),
          updated: $0.last)
      }
  }
  func currentSelection(_ selection: Item?) -> Item? {
    guard let selection, selection.identity != nil else { return selection }
    for source in sources {
      if let row = source.resolve(selection) { return row }
    }
    return nil
  }
  @Published var connected = false
  @Published private(set) var systemDestinations: [SystemDestination] = []
  @Published private(set) var editableEvents: Set<UUID> = []
  @Published private(set) var connecting = false
  private let connectionKey = "restoreEventKit"
  private(set) var connectionEpoch = UUID()
  @Published var alerts = false
  let feeds = Feeds()
  let contacts = Contacts()
  private var feedObserver: AnyCancellable?
  var store: Store?
  @Published var replicas: [UUID: Replica] = [:]
  @Published var runningSync: Set<UUID> = []
  var clients: [UUID: SyncOrigin] = [:]
  var watches: [UUID: Task<Void, Never>] = [:]
  @Published var estimates: [String: RouteEstimate] = [:]
  var refreshingTravel = false
  var nextTravel = Date.distantPast
  private var syncTimer: Timer?
  @Published var preview: ImportPreview?
  @Published var recoveredDrafts: [Item] = []
  @Published var changedIDs: Set<UUID> = []
  @Published var recovering = false
  func receiveShared(_ row: Item) throws {
    guard let store else { throw Failure("Almacén no disponible") }
    try store.saveDraft(row)
    if let index = recoveredDrafts.firstIndex(where: { $0.id == row.id }) {
      recoveredDrafts[index] = row
    } else {
      recoveredDrafts.append(row)
    }
  }
  func draft(_ row: Item) {
    do { try store?.saveDraft(row) } catch { self.error = error.localizedDescription }
  }
  func discard(_ row: Item) {
    do {
      try store?.discardDraft(row.id)
      recoveredDrafts.removeAll { $0.id == row.id }
    } catch { self.error = error.localizedDescription }
  }
  func rebuild() { do { try store?.rebuild() } catch { self.error = error.localizedDescription } }
  func restoreSQLite() {
    let panel = NSOpenPanel()
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let restored = try Store.validateRestore(url)
      let alert = NSAlert()
      alert.messageText =
        "¿Restaurar \(restored.items.count) elementos de la copia SQLite verificada?"
      alert.addButton(withTitle: "Restaurar")
      alert.addButton(withTitle: "Cancelar")
      if alert.runModal() == .alertFirstButtonReturn {
        guard replicas.isEmpty else {
          throw Failure("Desvincula las cuentas antes de reemplazar la agenda")
        }
        allowedGroups = []
        _ = update(restored)
      }
    } catch { self.error = error.localizedDescription }
  }
  func indexed(_ range: Range<Date>, query: String) -> [Item] {
    guard query.hasPrefix("fts:"), let store else { return rows(range) }
    do {
      let ids = try store.lookup(range, text: String(query.dropFirst(4)))
      return rows(range).filter { ids.contains($0.id) }
    } catch { return [] }
  }
  private var rotation: Rotation?
  @Published var snapshots: [URL] = []
  func snapshot() {
    guard let rotation, !agenda.items.isEmpty || !agenda.templates.isEmpty else { return }
    do {
      try rotation.save(agenda)
      snapshots = try rotation.snapshots()
    } catch { self.error = error.localizedDescription }
  }
  func restore(_ url: URL) {
    do {
      let next = try Backup.decode(Data(contentsOf: url))
      let message = NSAlert()
      message.messageText =
        "¿Reemplazar la agenda local por la copia de \(next.items.count) elementos?"
      message.addButton(withTitle: "Restaurar")
      message.addButton(withTitle: "Cancelar")
      if message.runModal() == .alertFirstButtonReturn {
        guard replicas.isEmpty else {
          throw Failure("Desvincula las cuentas antes de reemplazar la agenda")
        }
        allowedGroups = []
        _ = update(next)
      }
    } catch { self.error = error.localizedDescription }
  }
  var eventWindows = SystemEventWindows()
  private let events = EKEventStore()
  private var undoStack: [Agenda] = [], redoStack: [Agenda] = []
  private var observer: NSObjectProtocol?
  private var lifecycle: [NSObjectProtocol] = []
  private var foreground: NSObjectProtocol?
  @Published var accessNote = ""
  var miniAction: (() -> Void)?
  private var generation = 0
  init() {
    do {
      let dir =
        smoke
        ? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        : URL.applicationSupportDirectory.appending(path: "ownCalendar")
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      let path = dir.appending(path: "agenda.sqlite")
      let database: Store
      do { database = try Store(path) } catch {
        self.error = "Recuperación de solo lectura. " + error.localizedDescription
        recovering = true
        database = try Store(path, readOnly: true)
      }
      database.didChange = { [weak self] changes in self?.changedIDs = changes }
      recoveredDrafts = (try? database.drafts()) ?? []
      do { agenda = try database.load() } catch {
        agenda = try database.load(previous: true)
        recovering = true
        self.error = "Se muestra la revisión anterior en modo de solo lectura."
      }
      if !recovering, let data = try database.replicaData() {
        replicas = try JSONDecoder().decode([UUID: Replica].self, from: data)
      }
      store = database
      rotation = Rotation(directory: dir.appending(path: "Copies"))
      snapshots = try rotation?.snapshots() ?? []
      snapshot()
    } catch { self.error = error.localizedDescription }
    refreshSearch()
    refreshSharedContainer()
    feedObserver = feeds.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    if !smoke {
      if UserDefaults.standard.bool(forKey: connectionKey) { refresh() }
      Task { await feeds.poll() }
      pollAccounts()
      syncTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
        Task { @MainActor in
          self?.checkSystemAccess()
          self?.pollAccounts()
          await self?.refreshSubscriptions()
          await self?.refreshTravel()
        }
      }
    }
    lifecycle.append(
      NotificationCenter.default.addObserver(forName: .showMini, object: nil, queue: .main) {
        [weak self] _ in
        Task { @MainActor in self?.miniAction?() }
      })
    observer = NotificationCenter.default.addObserver(
      forName: .EKEventStoreChanged, object: events, queue: .main
    ) { [weak self] _ in
      Task { @MainActor in if self?.connected == true { self?.refresh() } }
    }
    foreground = NotificationCenter.default.addObserver(
      forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        if self?.connected == true { self?.refresh() }
        self?.pollAccounts()
        self?.schedule()
        self?.snapshot()
        self?.refreshSharedContainer()
      }
    }
    for (center, name) in [
      (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
      (NotificationCenter.default, NSNotification.Name.NSSystemTimeZoneDidChange),
    ] {
      lifecycle.append(
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          Task { @MainActor in
            if self?.connected == true { self?.refresh() }
            self?.schedule()
          }
        })
    }
    if !smoke && Bundle.main.bundleIdentifier != nil && UserDefaults.standard.bool(forKey: "alerts")
    {
      enableAlerts()
    }
  }
  func update(
    _ next: Agenda, history: Bool = true, closing draft: UUID? = nil, replica: Replica? = nil
  ) -> Bool {
    do {
      guard let store, !recovering else { throw Failure("Almacén en modo de solo lectura") }
      snapshot()
      var accounts = replicas
      if let replica { accounts[replica.id] = replica }
      for (id, var value) in accounts {
        let previous = value.pending.mapValues(\.operation)
        try value.stage(next)
        if previous != value.pending.mapValues(\.operation), value.failures == 0 {
          value.retry = .distantPast
        }
        accounts[id] = value
      }
      try store.commit(next, closing: draft, replicas: JSONEncoder().encode(accounts))
      replicas = accounts
      if replica != nil && next != agenda && !history {
        undoStack = []
        redoStack = []
      }
      if let draft { recoveredDrafts.removeAll { $0.id == draft } }
      if history {
        undoStack = Array((undoStack + [agenda]).suffix(20))
        redoStack = []
      }
      agenda = next
      refreshSearch()
      refreshSharedContainer()
      schedule()
      return true
    } catch {
      self.error = error.localizedDescription
      return false
    }
  }
  func edit(_ body: (inout Agenda) -> Void) {
    var next = agenda
    body(&next)
    _ = update(next)
  }
  func undo() {
    if let prior = undoStack.last {
      let old = agenda
      if update(prior, history: false) {
        redoStack.append(old)
        undoStack.removeLast()
      }
    }
  }
  func redo() {
    if let next = redoStack.last {
      let old = agenda
      if update(next, history: false) {
        undoStack.append(old)
        redoStack.removeLast()
      }
    }
  }
  func rows(_ range: Range<Date>) -> [Item] {
    let local = agenda.displayRows(range, zone: .current)
    let extra = sources.flatMap { $0.read(range) }
    return extra.isEmpty ? local : (local + extra).sorted { $0.start < $1.start }
  }
  func maintenance(clear: Bool) {
    do {
      guard let store, try store.pending().isEmpty, try store.drafts().isEmpty else {
        throw Failure("Hay operaciones o borradores pendientes. Resuélvelos antes de continuar.")
      }
      let message = NSAlert()
      message.messageText =
        clear
        ? "¿Vaciar la agenda local? Se conservarán el historial, las copias y las cuentas externas."
        : "¿Restablecer los ajustes de vista y avisos? Se conservarán citas y tareas."
      message.addButton(withTitle: "Guardar copia y continuar")
      message.addButton(withTitle: "Cancelar")
      guard message.runModal() == .alertFirstButtonReturn else { return }
      let panel = NSSavePanel()
      panel.nameFieldStringValue = "antes-de-cambios.json"
      guard panel.runModal() == .OK, let url = panel.url else { return }
      try Backup.encode(agenda).write(to: url, options: .atomic)
      guard try Backup.decode(Data(contentsOf: url)) == agenda else {
        throw Failure("No se pudo verificar la copia")
      }
      if clear {
        guard replicas.isEmpty else {
          throw Failure("Desvincula las cuentas antes de reemplazar la agenda")
        }
        allowedGroups = []
        _ = update(Agenda())
      } else {
        edit {
          $0.preferences = nil
          $0.policy = nil
          $0.eventGroup = nil
          $0.taskGroup = nil
        }
        for key in [
          "hourHeight", "workStarts", "workEnds", "otherZone", "secondScale", "carryTasks",
          "alerts",
        ] { UserDefaults.standard.removeObject(forKey: key) }
        alerts = false
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
      }
    } catch { self.error = error.localizedDescription }
  }
  func connect() async {
    guard !connecting, !smoke else { return }
    if connected {
      UserDefaults.standard.removeObject(forKey: connectionKey)
      disconnectSystem()
      return
    }
    connecting = true
    defer { connecting = false }
    var errors: [String] = []
    do { _ = try await events.requestFullAccessToEvents() } catch {
      errors.append(error.localizedDescription)
    }
    do { _ = try await events.requestFullAccessToReminders() } catch {
      errors.append(error.localizedDescription)
    }
    refresh()
    if connected { UserDefaults.standard.set(true, forKey: connectionKey) }
    if !connected { errors.append("Sin acceso. Revisa Privacidad y seguridad en Ajustes.") }
    if !errors.isEmpty { error = errors.joined(separator: " ") }
  }
  private func checkSystemAccess() {
    guard connected else { return }
    if (systemEvents != nil && EKEventStore.authorizationStatus(for: .event) != .fullAccess)
      || (systemReminders != nil && EKEventStore.authorizationStatus(for: .reminder) != .fullAccess)
    {
      refresh()
    }
  }
  private func updateAccess(calendars: Bool, reminders: Bool) {
    connected = calendars || reminders
    if !calendars {
      systemEvents = nil
      editableEvents = []
      systemDestinations = []
      connectionEpoch = UUID()
    }
    if !connected && !smoke { UserDefaults.standard.removeObject(forKey: connectionKey) }
    if !reminders { systemReminders = nil }
    accessNote = [
      calendars ? "Citas ±1 año y vista actual" : nil, reminders ? "Tareas con fecha" : nil,
    ].compactMap { $0 }.joined(separator: " · ")
  }
  private func disconnectSystem() {
    generation += 1
    updateAccess(calendars: false, reminders: false)
  }
  func refresh() {
    guard !smoke else { return }
    generation += 1
    let version = generation
    let calendars = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    let reminders = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    updateAccess(calendars: calendars, reminders: reminders)
    guard connected else { return }
    if calendars {
      systemDestinations = events.calendars(for: .event).compactMap(SystemDestination.init)
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
      let snapshot = eventWindows.read(from: events)
      editableEvents = snapshot.editable
      systemEvents = ReadOnlySource(snapshot.rows, origin: "Calendario", updated: Date())
    }
    if reminders {
      events.fetchReminders(
        matching: events.predicateForIncompleteReminders(
          withDueDateStarting: nil, ending: nil, calendars: nil)
      ) { [weak self] reminders in
        let tasks = (reminders ?? []).compactMap { reminder -> Item? in
          reminder.systemRecord?.reminder(due: reminder.dueDateComponents)
        }
        Task { @MainActor in
          guard let self, self.generation == version else { return }
          guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            self.refresh()
            return
          }
          self.systemReminders = ReadOnlySource(tasks, origin: "Recordatorios", updated: Date())
        }
      }
    }
  }
  func enableAlerts() {
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
      Task { @MainActor in
        self.alerts = granted
        UserDefaults.standard.set(granted, forKey: "alerts")
        if !granted { self.error = "Avisos desactivados en el sistema" }
        self.schedule()
      }
    }
  }
  func schedule() {
    guard alerts && !recovering else { return }
    let now = Date()
    let center = UNUserNotificationCenter.current()
    center.removeAllPendingNotificationRequests()
    let plan = agenda.policy ?? AlarmPlan()
    for alarm in agenda.reminders(now: now, estimates: estimates).filter({ $0.date > now }).prefix(
      60)
    {
      let row = alarm.item
      let date = alarm.date
      let content = UNMutableNotificationContent()
      content.title = row.confidential || plan.redact ? "Aviso de agenda" : row.title
      if alarm.id.hasSuffix("/departure") { content.title = "Hora de salir · " + content.title }
      if plan.sound { content.sound = .default }
      let trigger = UNTimeIntervalNotificationTrigger(
        timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
      center.add(UNNotificationRequest(identifier: alarm.id, content: content, trigger: trigger)) {
        err in
        if let err { Task { @MainActor in self.error = err.localizedDescription } }
      }
    }
  }
  @discardableResult func write(_ data: Data, name: String) -> Bool {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = name
    if panel.runModal() == .OK, let url = panel.url {
      do {
        try data.write(to: url, options: .atomic)
        return true
      } catch {
        self.error = error.localizedDescription
      }
    }
    return false
  }
  func importCalendar(_ raw: String) throws {
    if raw.components(separatedBy: .newlines).contains(where: {
      $0.hasPrefix("METHOD:") && $0 != "METHOD:PUBLISH"
    }) {
      var next = agenda
      try next.receive(Invitation.parse(raw))
      _ = update(next)
    } else {
      preview = try ImportPreview(raw)
    }
  }
  func read(backup: Bool) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = backup ? [.json] : [UTType(filenameExtension: "ics") ?? .data]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let data = try Data(contentsOf: url)
      var next = agenda
      let message: NSAlert = NSAlert()
      if backup {
        next = try Backup.decode(data)
        message.messageText = "¿Reemplazar la agenda local por \(next.items.count) elementos?"
      } else {
        try importCalendar(String(decoding: data, as: UTF8.self))
        return
      }
      message.addButton(withTitle: "Continuar")
      message.addButton(withTitle: "Cancelar")
      if message.runModal() == .alertFirstButtonReturn {
        guard replicas.isEmpty else {
          throw Failure("Desvincula las cuentas antes de reemplazar la agenda")
        }
        allowedGroups = []
        _ = update(next)
      }
    } catch { self.error = error.localizedDescription }
  }
  func archive(before date: Date) {
    let candidates = agenda.archivalCandidates(before: date)
    guard !candidates.isEmpty else {
      error = "No hay elementos para archivar"
      return
    }
    let message = NSAlert()
    message.messageText =
      "Guardar y retirar de la agenda \(candidates.count) eventos y tareas completadas. Se conservan las series y las tareas abiertas."
    message.addButton(withTitle: "Elegir archivo")
    message.addButton(withTitle: "Cancelar")
    guard message.runModal() == .alertFirstButtonReturn else { return }
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "archivo.json"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      var archive = Agenda()
      archive.items = candidates
      try Backup.encode(archive).write(to: url, options: .atomic)
      guard try Backup.decode(Data(contentsOf: url)) == archive else {
        throw Failure("Error de verificación del archivo")
      }
      let ids = Set(candidates.map(\.id))
      edit { $0.items.removeAll { ids.contains($0.id) } }
    } catch { self.error = error.localizedDescription }
  }
  func recover() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let archive = try Backup.decode(Data(contentsOf: url))
      var next = agenda
      let ids = Set(next.items.map(\.id))
      let existing = Set(
        next.items.map { entry in entry.uid + "|" + String(describing: entry.original) })
      let missing = archive.items.filter {
        !ids.contains($0.id) && !existing.contains($0.uid + "|" + String(describing: $0.original))
      }
      let message = NSAlert()
      message.messageText = "¿Recuperar \(missing.count) elementos sin reemplazar los existentes?"
      message.addButton(withTitle: "Recuperar")
      message.addButton(withTitle: "Cancelar")
      if message.runModal() == .alertFirstButtonReturn {
        next.items += missing
        _ = update(next)
      }
    } catch { self.error = error.localizedDescription }
  }
  func backup() {
    do { write(try Backup.encode(agenda), name: "ownCalendar.json") } catch {
      self.error = error.localizedDescription
    }
  }
}

extension AgendaState {
  // Exercise the same inspector binding and permission transitions as a connected session.
  func auditSourceChanges(_ selection: Binding<Item?>) async throws {
    guard smoke, !connected, allExternal.isEmpty else {
      throw Failure("Se necesita una agenda de prueba aislada")
    }
    let previous = selection.wrappedValue
    defer {
      disconnectSystem()
      google.book = AccountBook()
      googleSources = []
      selection.wrappedValue = previous
    }
    let now = Date()
    func sample(_ provider: String, _ account: String) -> Item {
      var row = Item("Prueba de acceso", at: now)
      row.group = "Trabajo"
      row.identify(RemoteKey(provider, account, "calendar", "42"), original: nil)
      return row
    }
    var event = sample("EventKit", "A")
    var task = sample("Reminders", "A")
    task.task = true
    let client = GoogleClient(token: "sample") { request in
      let json =
        request.url?.lastPathComponent == "calendarList"
        ? #"{"items":[{"id":"B","summary":"Trabajo","primary":true,"accessRole":"owner"}]}"#
        : #"{"items":[],"nextSyncToken":"test"}"#
      return (200, Data(json.utf8))
    }
    let snapshot = try await client.read(tasks: false)
    google.book.save(
      id: [snapshot.account], label: "B",
      client: GoogleSession.Connection(client: client, tasks: false), snapshot: snapshot,
      items: [sample("Google Calendar", "B")], origin: "Google")
    guard let other = google.book.sources.first?.items.first else {
      throw Failure("No se registró la cuenta de prueba")
    }
    let prior = now.addingTimeInterval(-3600)
    googleSources = [ReadOnlySource([other], origin: "Google", updated: prior)]
    updateAccess(calendars: true, reminders: true)
    systemEvents = ReadOnlySource([event], origin: "Calendario", updated: now)
    systemReminders = ReadOnlySource([task], origin: "Recordatorios", updated: now)
    let collections = sources.flatMap(\.collections)
    guard Set(collections.map(\.id)).count == 3,
      collections.first(where: { $0.origin == "Google" })?.updated == prior
    else { throw Failure("Se mezclaron las fechas de lectura o los orígenes") }
    selection.wrappedValue = event
    try await Task.sleep(for: .milliseconds(200))
    event.title = "Título actualizado"
    systemEvents = ReadOnlySource([event], origin: "Calendario", updated: Date())
    for _ in 0..<50 where selection.wrappedValue?.title != event.title {
      try await Task.sleep(for: .milliseconds(100))
    }
    guard selection.wrappedValue == event else {
      throw Failure("El inspector conserva una revisión anterior")
    }
    updateAccess(calendars: false, reminders: true)
    for _ in 0..<50 where selection.wrappedValue != nil {
      try await Task.sleep(for: .milliseconds(100))
    }
    guard connected, selection.wrappedValue == nil, currentSelection(event) == nil,
      currentSelection(task) == task, currentSelection(other) == other
    else { throw Failure("No se aisló la pérdida de acceso a Calendario") }
    disconnectSystem()
    guard !connected, accessNote.isEmpty, currentSelection(task) == nil, allExternal == [other]
    else { throw Failure("Desconexión incompleta de Recordatorios") }
    google.disconnect(self)
    guard google.book.entries.isEmpty, currentSelection(other) == nil,
      currentSelection(previous) == previous
    else {
      throw Failure("Desconexión incompleta del proveedor")
    }
    print("Inspector y acceso parcial · simulación con tres orígenes OK")
  }
}
