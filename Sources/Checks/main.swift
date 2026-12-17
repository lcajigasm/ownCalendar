// SPDX-License-Identifier: MPL-2.0
import Automation
import CalendarUI
import Domain
import Foundation
import Providers
import SQLite3
import Storage
import Sync

if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--catalog" {
  let directory = URL(fileURLWithPath: CommandLine.arguments[2])
  var failed = false
  for source in InterestCalendar.catalog {
    do {
      let url = URL(string: source.address)!
      let data = try Data(contentsOf: directory.appending(path: url.lastPathComponent))
      let entries = try Subscription.materialize(data, id: UUID(), name: source.name)
      let count =
        String(decoding: data, as: UTF8.self).components(separatedBy: "BEGIN:VEVENT").count - 1
      guard !entries.isEmpty, entries.count == count,
        entries.allSatisfy({ $0.alert == -1 && $0.alarms == nil && $0.remote != nil })
      else { throw Failure("Se esperaban \(count) registros y se leyeron \(entries.count)") }
      print(source.name, entries.count)
    } catch {
      failed = true
      print(source.name, error.localizedDescription)
    }
  }
  exit(failed ? 1 : 0)
}
var passed = 0
func check(_ value: Bool, _ name: String) throws {
  guard value else { throw Failure(name) }
  passed += 1
  print("OK", name)
}
var c = Calendar(identifier: .gregorian)
c.timeZone = TimeZone(identifier: "Europe/Madrid")!
func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10) -> Date {
  c.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}
let now = date(2026, 3, 27)
let dentist = capture("Dentista el próximo martes de 9 a 10 en Madrid", now: now, calendar: c)
try check(
  dentist.start == date(2026, 3, 31, 9) && dentist.end == date(2026, 3, 31)
    && dentist.title == "Dentista" && dentist.place == "Madrid", "Captura ES")
let reminder = capture("Task Call Ana every two fridays at 12", now: now, calendar: c)
try check(
  reminder.interval == 2 && reminder.task && reminder.start == date(2026, 4, 3, 12), "Captura EN")
var row = Item("Prueba, 🎉; " + String(repeating: "ñ", count: 70), at: now)
row.notes = "uno\ndos\\tres"
row.zone = c.timeZone.identifier
row.frequency = .daily
row.alert = 15
row.count = 4
let span = now..<date(2026, 4, 30)
let dates = row.occurrences(span).map(\.start)
try check(dates == (27...30).map { date(2026, 3, $0) }, "Horario de verano y COUNT")
var monthly = row.moved(to: date(2024, 1, 31))
monthly.frequency = .monthly
try check(
  monthly.occurrences(date(2024, 1, 1)..<date(2024, 5, 1)).map(\.start) == [
    date(2024, 1, 31), date(2024, 3, 31),
  ], "Día 31")
var leap = row.moved(to: date(2024, 2, 29))
leap.frequency = .yearly
try check(
  leap.occurrences(date(2024, 1, 1)..<date(2029, 1, 1)).map(\.start) == [
    date(2024, 2, 29), date(2028, 2, 29),
  ], "Bisiesto")
var agenda = Agenda()
agenda.save(row)
let occurrence = agenda.rows(span)[2]
agenda.replace(occurrence, with: occurrence.moved(to: date(2026, 5, 3)), single: true)
try check(
  agenda.rows(span).count == 3 && agenda.rows(date(2026, 5, 1)..<date(2026, 5, 5)).count == 1,
  "Excepción trasladada")
let ics = Exchange.ics(agenda.items)
try check(ics.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 }, "Plegado UTF-8")
let imported = try Exchange.parse(ics)
var restored = Agenda()
Exchange.merge(imported, into: &restored)
Exchange.merge(try Exchange.parse(ics), into: &restored)
try check(
  restored.items.count == 2 && restored.rows(span).map(\.start) == agenda.rows(span).map(\.start)
    && restored.items.first?.notes == row.notes && restored.items.first?.title == row.title
    && restored.items.first?.alert == 15, "ICS doble importación")
try check(
  (try? Exchange.parse(ics.replacingOccurrences(of: "FREQ=DAILY", with: "FREQ=YEARLY;BYMONTH=")))
    == nil, "Rechazo de regla incompleta")
let stats = durations([row, row.moved(to: now.addingTimeInterval(1800))], in: span)
try check(stats.total == 120 && stats.occupied == 90, "Tiempo solapado")
let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: dir) }
let path = dir.appending(path: "agenda.sqlite")
do {
  let db = try Store(path)
  try db.commit(agenda)
  try db.commit(restored)
}
let db = try Store(path)
try check(try db.load() == restored, "Reinicio SQLite")
try check(try db.load(previous: true) == agenda, "Historial de revisiones")
var client = row
client.tags = "cliente=Ana, proyecto, proyecto"
client.travel = 15
let lines = report(
  [client, client.moved(to: now.addingTimeInterval(1800))],
  range: now.addingTimeInterval(-3600)..<span.upperBound, by: .client, travel: true, allDay: false)
try check(
  lines.count == 1 && lines[0].id == "Ana" && lines[0].total == 150 && lines[0].occupied == 105,
  "Informe por cliente con viajes")
client.allDay = true
try check(
  report([client], range: span, by: .tag, travel: false, allDay: false).isEmpty,
  "Excluir días completos")
try check(
  report([client], range: span, by: .tag, travel: false, allDay: true).count == 2,
  "Etiquetas sin duplicar")
let lastFriday = """
  BEGIN:VCALENDAR
  BEGIN:VEVENT
  UID:friday
  DTSTART;TZID=Europe/Madrid:20260130T100000
  RRULE:FREQ=MONTHLY;BYDAY=FR;BYSETPOS=-1;COUNT=24
  RDATE;TZID=Europe/Madrid:20260204T100000
  END:VEVENT
  END:VCALENDAR
  """
let friday = try Exchange.parse(lastFriday)[0]
let expected = [
  [30, 27, 27, 24, 29, 26, 31, 28, 25, 30, 27, 25],
  [29, 26, 26, 30, 28, 25, 30, 27, 24, 29, 26, 31],
]
var independent = [date(2026, 2, 4)]
for y in 0...1 { for m in 1...12 { independent.append(date(2026 + y, m, expected[y][m - 1])) } }
let twoYears = date(2026, 1, 1)..<date(2028, 1, 1)
try check(
  try Exchange.parse(Exchange.ics([friday]))[0].occurrences(twoYears).map(\.start)
    == independent.sorted(), "Últimos viernes de dos años y RDATE")
let flight = """
  BEGIN:VCALENDAR
  BEGIN:VEVENT
  UID:flight
  DTSTART;TZID=Europe/Madrid:20260315T100000
  DTEND;TZID=America/New_York:20260315T130000
  END:VEVENT
  END:VCALENDAR
  """
let trip = try Exchange.parse(Exchange.ics(Exchange.parse(flight)))[0]
try check(
  trip.end.timeIntervalSince(trip.start) == 8 * 3600 && trip.arrivalZone == "America/New_York",
  "Madrid–Nueva York")
var missing = row.moved(to: date(2026, 3, 28, 2))
missing.count = 2
try check(
  missing.occurrences(span).map(\.start) == [date(2026, 3, 28, 2), date(2026, 3, 30, 2)],
  "Hora inexistente")
let repeated = date(2026, 10, 25, 2)
var fold = row.moved(to: date(2026, 10, 24, 2))
fold.count = 2
try check(
  fold.occurrences(date(2026, 10, 23)..<date(2026, 10, 27)).last?.start == repeated
    && c.component(.hour, from: repeated.addingTimeInterval(3600)) == 2, "Hora repetida")
let slots = openings(
  in: date(2026, 3, 27, 9)..<date(2026, 3, 30, 9), busy: [row], minutes: 30, padding: 15,
  calendar: c)
try check(
  slots.first?.start == date(2026, 3, 27, 9)
    && slots.allSatisfy {
      $0.end <= now.addingTimeInterval(-900) || $0.start >= row.end.addingTimeInterval(900)
    }, "Disponibilidad con márgenes y fin de semana")
var task = row
task.task = true
task.afterCompletion = true
var list = Agenda()
list.save(task)
let finish = date(2026, 3, 31)
try check(list.tasks(.overdue, now: finish, calendar: c).count == 1, "Vencimiento original")
list.complete(task, now: finish)
try check(
  list.tasks(.next, now: finish, calendar: c).map(\.start) == [date(2026, 4, 1)],
  "Repetir desde finalización")
list.complete(list.items.first { $0.done }!, now: finish)
try check(list.items == [task], "Reapertura sin copias")
let rich = capture(
  "Tarea: Llamar a Ana cada dos viernes #Casa !30m @America/New_York", now: now, calendar: c)
try check(
  rich.task && rich.group == "Casa" && rich.alert == 30 && rich.interval == 2
    && rich.zone == "America/New_York", "Captura con zona, lista y aviso")
try check(ambiguity("Cita 1/2") != nil, "Aviso de ambigüedad")
let backup = try Backup.encode(agenda)
try check(try Backup.decode(backup) == agenda, "Copia versionada")
var box = try JSONSerialization.jsonObject(with: backup) as! [String: Any]
box["digest"] = "AAAA"
let corrupt = try JSONSerialization.data(withJSONObject: box)
try check((try? Backup.decode(corrupt)) == nil, "Rechazo de copia corrupta")
var archive = agenda
archive.save(task)
archive.save(dentist)
try check(
  archive.archivalCandidates(before: Date.distantFuture) == [dentist],
  "Archivo conserva series y tareas abiertas")
let rotation = Rotation(directory: dir.appending(path: "rotation"))
for day in 1...4 { try rotation.save(agenda, at: date(2026, 4, day), keep: 2) }
try check(try rotation.snapshots().count == 2, "Rotación de copias")
let subscription = try Subscription.materialize(Data(ics.utf8), id: UUID(), name: "Remoto")
try check(
  subscription.allSatisfy { $0.remote != nil && $0.group == "Remoto" && $0.alert == -1 },
  "Solo lectura sin alarmas externas")
do {
  let fixture = Data(
    """
    BEGIN:VCALENDAR
    VERSION:2.0
    BEGIN:VEVENT
    UID:same-account-independent
    DTSTART:20260329T090000Z
    DTEND:20260329T100000Z
    RRULE:FREQ=WEEKLY;COUNT=3
    EXDATE:20260405T090000Z
    SUMMARY:Conferencia
    CLASS:PRIVATE
    ORGANIZER:mailto:owner@example.invalid
    ATTENDEE;PARTSTAT=ACCEPTED:mailto:guest@example.invalid
    ATTACH:https://files.example.invalid/example
    X-ACCOUNT-METADATA:local
    BEGIN:VALARM
    ACTION:DISPLAY
    TRIGGER:-PT15M
    END:VALARM
    END:VEVENT
    BEGIN:VTODO
    UID:sample-todo
    DTSTART:20260329T090000Z
    DUE:20260329T110000Z
    PRIORITY:4
    PERCENT-COMPLETE:20
    SUMMARY:Revisar
    END:VTODO
    END:VCALENDAR
    """.utf8)
  let id = UUID()
  var identities = Set<UUID>()
  for origin in ["ICS", "CalDAV"] {
    let rows = try Subscription.materialize(fixture, id: id, name: "Equipo", origin: origin)
    let second = try Subscription.materialize(fixture, id: UUID(), name: "Equipo", origin: origin)
    guard let event = rows.first(where: { !$0.task }), let todo = rows.first(where: { $0.task })
    else { throw Failure("Faltan datos de la suscripción") }
    try check(
      rows.count == 2 && event.identity?.provider == origin
        && event.identity?.account == id.uuidString
        && Set(second.map(\.id)).isDisjoint(with: rows.map(\.id))
        && identities.insert(event.id).inserted,
      origin + " · identificadores aislados entre cuentas y proveedores")
    let adapter = ReadOnlySource(rows, origin: origin, updated: now)
    let range = event.start..<event.start.addingTimeInterval(22 * 86400)
    try check(
      adapter.read(range).filter { !$0.task }.count == 2 && event.frequency == .weekly
        && event.excluded.count == 1 && (try? adapter.write(event)) == nil
        && (try? adapter.remove(todo)) == nil,
      origin + " · serie con excepción y escritura denegada")
    try check(
      event.confidential && event.participants?.count == 2
        && event.participants?.last?.response == "ACCEPTED" && event.alert == -1
        && event.alarms == nil, origin + " · privacidad y asistentes sin ejecutar alarmas externas")
    try check(
      event.attachments == nil
        && event.unmapped?.contains("ATTACH:https://files.example.invalid/example") == true
        && event.unmapped?.contains("X-ACCOUNT-METADATA:local") == true && todo.priority == 4
        && todo.progress == 20 && todo.group == "Equipo",
      origin + " · campos sin interpretar, adjunto sin descargar y progreso de tarea")
  }
}
let req = Subscription.request(
  url: URL(string: "https://example.invalid/calendar")!, user: "a", password: "b", etag: "v1",
  modified: nil)
try check(
  req.value(forHTTPHeaderField: "Authorization") == "Basic YTpi"
    && req.value(forHTTPHeaderField: "If-None-Match") == "v1",
  "Autenticación y consulta condicional")
var series = Agenda()
series.save(row)
let pivot = series.rows(span)[1]
let last = series.rows(span)[3]
series.replace(last, with: last.moved(to: last.start.addingTimeInterval(7200)), single: true)
try check(
  series.rows(span).last?.occurrenceID == last.occurrenceID, "Identidad de excepción movida")
try series.split(pivot, future: pivot.moved(to: pivot.start.addingTimeInterval(1800)))
try check(
  series.rows(span).count == 4 && series.rows(span)[1].start == pivot.start.addingTimeInterval(1800)
    && series.rows(span).last?.start == last.start.addingTimeInterval(7200),
  "División conserva excepción y COUNT")
try series.split(series.rows(span)[2], future: nil)
try check(series.rows(span).count == 2, "Eliminar desde aquí")
var privateEvent = dentist
privateEvent.guests = ["Ana"]
privateEvent.notes = "No compartir"
privateEvent.tags = "viajes"
privateEvent.link = "https://example.invalid"
privateEvent.confidential = true
var firstRule = Mirror()
firstRule.source = privateEvent.group
firstRule.destination = "Otro"
firstRule.padding = 10
firstRule.title = true
firstRule.location = true
var reverse = Mirror()
reverse.source = "Otro"
reverse.destination = firstRule.source
var blocks = Agenda()
blocks.mirrors = [firstRule, reverse]
blocks.save(privateEvent)
let mirrored = blocks.rows(span)
try check(
  mirrored.count == 2 && mirrored[0].title == "Ocupado" && mirrored[0].place.isEmpty
    && mirrored[0].link.isEmpty && mirrored[0].notes.isEmpty && mirrored[0].guests == nil
    && mirrored[0].start == privateEvent.start.addingTimeInterval(-600),
  "Reflejo privado sin ciclos")
let beforeMeeting = privateEvent.start.addingTimeInterval(-300)..<privateEvent.start
try check(
  blocks.displayRows(beforeMeeting, zone: .current).count == 1,
  "Conservar reflejos al limitar la semana")
var outOfRange = privateEvent.moved(to: privateEvent.start.addingTimeInterval(-86400))
outOfRange.extraDates = [privateEvent.start]
var sparse = Agenda()
sparse.items = [outOfRange]
try check(
  sparse.displayRows(privateEvent.start..<privateEvent.end, zone: .current).count == 1,
  "Mantener fechas adicionales de citas fuera del intervalo")
blocks.replace(privateEvent, with: nil, single: false)
try check(blocks.rows(span).isEmpty, "Cancelar elimina reflejos")
try check(
  privateEvent.search("todas fecha:2026-03-31 lugar:madrid persona:Ana tag:viajes")
    && privateEvent.search("alguna lugar:Paris tipo:evento")
    && !privateEvent.search("ninguna nota:compartir"), "Búsquedas por campos y operadores")
try check(
  privateEvent.replacing("dentista", with: "Clínica")?.title == "Clínica"
    && mirrored[0].replacing("Ocupado", with: "Nuevo") == nil, "Reemplazo excluye solo lectura")
let feedID = UUID()
let firstFeed = try Subscription.materialize(Data(ics.utf8), id: feedID, name: "Cuenta")
let secondFeed = try Subscription.materialize(Data(ics.utf8), id: feedID, name: "Cuenta")
try check(
  firstFeed.map(\.id) == secondFeed.map(\.id) && Set(firstFeed.map(\.id)).count == 2,
  "IDs remotos estables")
var inbox = Item("Entrada", at: now)
inbox.task = true
inbox.undated = true
inbox.progress = 35
inbox.section = "Proyecto"
var planner = Agenda()
planner.save(inbox)
try check(
  planner.rows(span).isEmpty && planner.tasks(.inbox, now: now).count == 1
    && planner.tasks(.overdue, now: finish).isEmpty, "Tarea sin fecha en bandeja")
let unscheduled = try Exchange.parse(Exchange.ics([inbox]))[0]
try check(unscheduled.undated == true && unscheduled.progress == 35, "ICS sin fecha ficticia")
var fileItem = dentist
fileItem.local.annotation = "NOTA PRIVADA"
fileItem.attachments = [Attachment("ejemplo.txt", .copy(Data("ADJUNTO PRIVADO".utf8)))]
fileItem.alarms = [
  Alarm(.start, minutes: 20), Alarm(.end, minutes: -5), Alarm(.absolute, date: now),
]
planner.save(fileItem)
try check(
  try Backup.decode(Backup.encode(planner)) == planner, "Adjunto y anotación sobreviven a la copia")
let publicFile = Exchange.ics([fileItem])
try check(!publicFile.contains("PRIVAD"), "ICS excluye anotaciones y adjuntos locales")
let importedAlarms = try Exchange.parse(publicFile)[0]
try check(
  importedAlarms.alarms?.map { $0.trigger(fileItem) }
    == fileItem.alarms?.map { $0.trigger(fileItem) }, "Avisos absolutos y relativos ICS")
let pending = planner.reminders(now: now, calendar: c)
try check(
  pending.count == 3 && pending.last?.date == fileItem.end.addingTimeInterval(300),
  "Avisos múltiples")
var policy = AlarmPlan()
policy.quiet = true
try check(
  policy.adjusted(date(2026, 3, 28, 23), calendar: c) == date(2026, 3, 29, 8),
  "Descanso con cambio de hora")
policy.dismissed.insert(pending[0].id)
policy.snoozed[pending[1].id] = finish
planner.policy = policy
try check(
  planner.reminders(now: now, calendar: c).count == 2
    && planner.reminders(now: now, calendar: c).contains { $0.date == finish },
  "Posponer y descartar")
for host in [
  "zoom.us", "meet.google.com", "teams.microsoft.com", "webex.com", "call.example.invalid",
] {
  var video = Item()
  video.notes = "https://" + host + "/123 Código: 789 Tel: +34 123 456 789"
  let call = CallDetails(video)
  try check(
    call.url?.host == host && call.number == "+34123456789" && call.code == "789", "Reunión " + host
  )
}
let legacy = dir.appending(path: "old.sqlite")
var handle: OpaquePointer?
try check(sqlite3_open(legacy.path, &handle) == SQLITE_OK, "Preparar base antigua")
let oldData = try JSONEncoder().encode(planner).base64EncodedString()
try check(
  sqlite3_exec(
    handle,
    "CREATE TABLE revisions(id INTEGER PRIMARY KEY,payload BLOB NOT NULL);INSERT INTO revisions(payload) VALUES ('\(oldData)')",
    nil, nil, nil) == SQLITE_OK, "Esquema 0")
sqlite3_close(handle)
let migrated = try Store(legacy)
let prior = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
  .first { $0.lastPathComponent.hasPrefix("pre-v1-") }!
try check(try Store.validateRestore(prior) == planner, "Copia anterior a migración")
try check(
  try migrated.lookup(span, group: dentist.group, text: "dent") == [fileItem.id],
  "FTS y búsqueda por intervalo")
let readonly = try Store(legacy, readOnly: true)
try check((try? readonly.commit(Agenda())) == nil, "Recuperación de solo lectura")
var changeLog = Set<UUID>()
migrated.didChange = { changeLog = $0 }
var outgoing = Item("Mensaje")
outgoing.identity = RemoteKey("test", "cuenta", "grupo", "remoto")
try migrated.saveDraft(outgoing)
var working = planner
working.save(outgoing)
var duplicate = working
duplicate.items.append(outgoing)
try check(
  (try? migrated.commit(duplicate, closing: outgoing.id)) == nil, "Rollback por clave duplicada")
try check(try migrated.drafts() == [outgoing], "Rollback conserva borrador")
try migrated.commit(working, closing: outgoing.id)
try check(
  try migrated.drafts().isEmpty && changeLog == [outgoing.id],
  "Publicación incremental y cierre de borrador")
try migrated.commit(planner)
try check(
  try migrated.pending().count == 2 && migrated.pending().last!.contains("delete"),
  "Compensación y borrado en cola")
try migrated.acknowledge(1)
try migrated.rebuild()
try check(
  try migrated.pending().count == 1 && migrated.lookup(span, text: "dentista") == [fileItem.id],
  "Reconstrucción conserva operaciones")
// Fail after the first DDL statement, then recover the data from the preflight copy.
do {
  let scratch = dir.appending(path: "migration-test")
  try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
  let collision = scratch.appending(path: "conflict.sqlite")
  func execute(_ path: URL, _ sql: String) throws {
    var connection: OpaquePointer?
    guard sqlite3_open(path.path, &connection) == SQLITE_OK else { throw Failure("SQLite") }
    defer { sqlite3_close(connection) }
    guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else {
      throw Failure(String(cString: sqlite3_errmsg(connection)))
    }
  }
  try execute(
    collision,
    """
    CREATE TABLE revisions(id INTEGER PRIMARY KEY,payload BLOB NOT NULL);
    INSERT INTO revisions(payload) VALUES ('\(oldData)');
    CREATE TABLE entries(id TEXT);
    """)
  try check((try? Store(collision)) == nil, "Migración interrumpida por esquema incompatible")
  let existing = try Store(collision, readOnly: true)
  let preflight = try FileManager.default.contentsOfDirectory(
    at: scratch, includingPropertiesForKeys: nil
  )
  .first { $0.lastPathComponent.hasPrefix("pre-v1-") }!
  let recovered = try Store.validateRestore(preflight)
  try check(
    try existing.load() == planner && recovered == planner, "Recuperación tras fallo de migración")
  let clean = try Store(scratch.appending(path: "clean.sqlite"))
  try clean.commit(recovered)
  try check(
    try clean.lookup(span, text: "dentista") == [fileItem.id], "Reindexar al restaurar la agenda")
  try execute(collision, "DROP TABLE entries")
  let retried = try Store(collision)
  try check(
    try retried.load() == planner && retried.lookup(span, text: "dentista") == [fileItem.id],
    "Reintento tras revertir el esquema incompleto")
  let update = scratch.appending(path: "update.sqlite")
  try migrated.backup(to: update)
  try check(
    try Store.validateRestore(update) == planner, "Restaurar una copia WAL sin archivos auxiliares")
  let liveURL = scratch.appending(path: "live.sqlite")
  let live = try Store(liveURL)
  try live.commit(planner)
  var secondRevision = planner
  secondRevision.save(Item("Cambio en WAL"))
  try live.commit(secondRevision)
  try check(
    try Store.validateRestore(liveURL) == secondRevision,
    "Incluir cambios confirmados en el WAL activo")
  let pendingBefore = try migrated.pending()
  try execute(update, "DROP TABLE replicas")
  let upgraded = try Store(update)
  try check(
    try upgraded.pending() == pendingBefore && upgraded.load() == planner
      && upgraded.replicaData() == nil,
    "Actualización de esquema 1 con cola pendiente")
  let future = scratch.appending(path: "future.sqlite")
  try migrated.backup(to: future)
  try execute(future, "PRAGMA user_version=999")
  try check(
    (try? Store(future)) == nil && (try? Store.validateRestore(future)) == nil,
    "No restaurar una versión futura perdiendo campos")
  let empty = scratch.appending(path: "empty.sqlite")
  try execute(empty, "CREATE TABLE revisions(id INTEGER PRIMARY KEY,payload BLOB NOT NULL)")
  try check(
    (try? Store.validateRestore(empty)) == nil, "Una base sin revisión no puede vaciar la agenda")
}
let migrationText = """
  BEGIN:VCALENDAR
  BEGIN:VEVENT
  UID:float1
  SUMMARY:Flotante
  DTSTART:20260329T090000
  X-EXAMPLE:custom
  END:VEVENT
  BEGIN:VEVENT
  UID:invalid
  DTSTART:invalid
  END:VEVENT
  END:VCALENDAR
  """
let preview = try ImportPreview(migrationText)
let simulated = preview.simulate(in: Agenda(), destination: "Migración")
try check(
  simulated.0.items.count == 1 && preview.rejected == [2] && simulated.1.count == 2,
  "Aislar evento no válido e informar")
let floating = preview.accepted[0]
let floatingExport = Exchange.ics([floating])
try check(
  floatingExport.contains("DTSTART:20260329T090000") && floatingExport.contains("X-EXAMPLE:custom"),
  "Conservar hora flotante y propiedades desconocidas")
let pacific = floating.displayed(in: TimeZone(identifier: "America/Los_Angeles")!)
try check(pacific.calendar.component(.hour, from: pacific.start) == 9, "Hora flotante en otro huso")
var civil = row
civil.allDay = true
civil.start = date(2026, 3, 29, 0)
civil.end = date(2026, 3, 30, 0)
let coastal = civil.displayed(in: TimeZone(identifier: "America/Los_Angeles")!)
try check(
  coastal.calendar.component(.day, from: coastal.start) == 29
    && coastal.end.timeIntervalSince(coastal.start) == 86400, "Día civil al cambiar de zona")
var mergedPlanner = planner
Exchange.merge(try Exchange.parse(publicFile), into: &mergedPlanner)
try check(
  mergedPlanner.items.last?.local.annotation == "NOTA PRIVADA"
    && mergedPlanner.items.last?.attachments == fileItem.attachments,
  "Importar conserva datos locales")
let layout = Placement.layout(
  [row, row.moved(to: now.addingTimeInterval(900)), row.moved(to: now.addingTimeInterval(7200))],
  in: span)
try check(
  layout.map(\.lanes) == [2, 2, 1] && layout.map(\.lane) == [0, 1, 0],
  "Columnas de solapamiento independientes")
let night = row.moved(to: date(2026, 3, 28, 23).addingTimeInterval(1800))
try check(
  Placement.layout([night], in: date(2026, 3, 29, 0)..<date(2026, 3, 30, 0)).count == 1,
  "Cruce de medianoche")
var team = Agenda()
try team.rename("", to: "Trabajo", color: "Azul")
team.eventGroup = "Trabajo"
var teamEvent = dentist
teamEvent.group = "Trabajo"
try team.write(teamEvent)
try team.rename("Trabajo", to: "Oficina", color: "Rojo")
try check(
  team.eventGroup == "Oficina" && team.read(span).first?.group == "Oficina"
    && team.colors?["Oficina"] == "Rojo", "Colección y valores predeterminados")
let protectedSource = ReadOnlySource(team.items, origin: "ICS", updated: now)
try check(
  (try? protectedSource.remove(teamEvent)) == nil && (try? protectedSource.write(teamEvent)) == nil
    && protectedSource.collections.first?.writable == false, "Adaptador de lectura")
team.deleteGroup("Oficina")
try check(
  team.items.isEmpty && team.eventGroup == nil && protectedSource.read(span).count == 1,
  "Eliminar colección no afecta a otra fuente")
var left = dentist
var right = dentist
left.title = "Desde A"
right.place = "Desde B"
let automatic = try Reconciliation(base: [dentist], local: [left], incoming: [right])
try check(
  automatic.conflicts.isEmpty && automatic.items[0].place == right.place
    && automatic.items[0].title == left.title, "Fusión de cambios independientes")
right.title = "Desde B"
var collision = try Reconciliation(base: [dentist], local: [left], incoming: [right])
try check(collision.conflicts.first?.fields == ["title"], "Conflicto concurrente del mismo campo")
collision.resolve(collision.conflicts[0], keepLocal: true, copy: true)
try check(
  collision.items.count == 2 && collision.items[0].uid != collision.items[1].uid,
  "Resolver conservando copia")
try check(
  try Reconciliation(base: [dentist], local: [], incoming: [right]).conflicts.count == 1,
  "Borrado frente a modificación")
let sharedPath = dir.appending(path: "shared.json")
let publication = SharedRevision(items: [fileItem])
try publication.publish(to: sharedPath, expected: nil)
try publication.publish(to: sharedPath, expected: nil)
try check(
  try SharedRevision.read(from: sharedPath)?.items.first?.attachments == nil
    && publication.items[0].details == nil, "Reintento idempotente y privacidad")
try check(
  (try? SharedRevision(items: [left]).publish(to: sharedPath, expected: nil)) == nil,
  "Rechazar escritura obsoleta")
let meteo = try JSONDecoder().decode(
  Forecast.self,
  from: Data(
    #"{"daily":{"time":["2026-03-29"],"temperature_2m_max":[21],"temperature_2m_min":[5],"precipitation_probability_max":[15],"sunrise":["2026-03-29T07:15"],"sunset":["2026-03-29T20:01"]}}"#
      .utf8))
try check(
  meteo.description(0).contains("15 %") && meteo.description(0).contains("07:15")
    && !Forecast.moon("2026-03-29").isEmpty, "Previsión, salida y fase lunar")
var prefs = Preferences()
prefs.combine = true
var copyOfAppointment = dentist
copyOfAppointment.id = UUID()
copyOfAppointment.group = "Otra"
try check(
  prefs.visible([dentist, copyOfAppointment]).count == 1, "Combinar visualmente entre calendarios")
var remoteCopy = copyOfAppointment
remoteCopy.identify(RemoteKey("ICS", "external", "festivos", "1"), original: nil)
try check(
  prefs.visible([remoteCopy, dentist]) == [dentist],
  "Dar prioridad a la copia local al combinar fuentes")
try check(
  Set(InterestCalendar.catalog.map(\.id)).count == InterestCalendar.catalog.count
    && InterestCalendar.catalog.allSatisfy { URL(string: $0.address)?.scheme == "https" },
  "Catálogo sin duplicados y con HTTPS")
prefs.combine = false
try check(prefs.visible([dentist, copyOfAppointment]).count == 2, "Recuperar originales")
planner.preferences = prefs
let roundTrip = try Backup.decode(Backup.encode(planner))
try check(
  roundTrip.preferences == prefs && roundTrip.policy == planner.policy,
  "Restaurar preferencias y avisos")
var floatingAlert = floating
floatingAlert.alert = 10
var floatingAgenda = Agenda()
floatingAgenda.save(floatingAlert)
let alertInPacific = floatingAgenda.reminders(now: now, calendar: pacific.calendar)
try check(
  alertInPacific.first?.date == pacific.start.addingTimeInterval(-600),
  "Aviso flotante en la zona de visualización")
let relativeES = capture(
  "Tarea: Revisar en 3 días a las 9 cada mes #Casa !20m", now: now, calendar: c)
try check(
  relativeES.task && relativeES.frequency == .monthly && relativeES.start == date(2026, 3, 30, 9)
    && relativeES.alert == 20, "Fecha relativa y repetición mensual")
let relativeEN = capture("Review day after tomorrow from 22 to 2 every week", now: now, calendar: c)
try check(
  relativeEN.start == date(2026, 3, 29, 22) && relativeEN.end == date(2026, 3, 30, 2)
    && relativeEN.frequency == .weekly, "Captura nocturna EN")
try check(
  [1, 2, 3, 10].map(Subscription.delay) == [60, 120, 240, 3600], "Espera progresiva con límite")
try check(
  try Navigation(URL(string: "owncalendar://new?text=Viaje%20a%20Par%C3%ADs")!)
    == .draft("Viaje a París"), "Enlace externo abre solo borrador")
for invalid in [
  "owncalendar://delete?id=1", "owncalendar://new?text=a&text=b",
  "owncalendar://day?date=2026-02-29", "webcal://user:pass@example.invalid/test.ics",
  "file:///tmp/test.pdf",
] {
  try check((try? Navigation(URL(string: invalid)!)) == nil, "Rechazar acción externa no válida")
}
var widgetAgenda = Agenda()
widgetAgenda.save(privateEvent)
var hidden = Item("Oculta", at: now)
hidden.hidden = true
widgetAgenda.save(hidden)
let widgetText = String(decoding: try widgetAgenda.widgetData(now: now), as: UTF8.self)
try check(
  widgetText.contains("Ocupado") && !widgetText.contains("Dentista")
    && !widgetText.contains("Oculta") && !widgetText.contains("Ana")
    && !widgetText.contains("No compartir"), "Widgets sin datos sensibles")
var birthday = Item("Aniversario", at: now)
birthday.zone = c.timeZone.identifier
birthday.uid = "contact-test"
birthday.allDay = true
birthday.group = "Familia"
var familyAgenda = Agenda()
familyAgenda.save(birthday)
var familyPolicy = AlarmPlan()
familyPolicy.accountDefaults = ["Local/aniversario": 360, "Local/día": 60]
familyAgenda.policy = familyPolicy
try check(
  familyAgenda.reminders(now: now, calendar: c).first?.date == now.addingTimeInterval(-21600),
  "Preferencia de aniversario por cuenta")
familyAgenda.policy?.defaults["Familia/aniversario"] = 15
try check(
  familyAgenda.reminders(now: now, calendar: c).first?.date == now.addingTimeInterval(-900),
  "La preferencia del calendario tiene prioridad")
var madrid = Schedule("Ana", group: "ES")
madrid.zone = "Europe/Madrid"
var ny = Schedule("Lee", group: "US")
ny.zone = "America/New_York"
var room = Schedule("Sala", group: "Room")
room.room = true
let afternoon = date(2026, 3, 27, 15)
let groupSlots = CommonSlot.find(
  afternoon..<afternoon.addingTimeInterval(3600), people: [madrid, ny, room], items: [],
  minutes: 30, margin: 0)
try check(groupSlots.count == 3 && groupSlots.allSatisfy(\.available), "Huecos entre husos y sala")
try check(
  Schedule("Desconocido").status(groupSlots[0].window, items: [], margin: 0) == .unknown,
  "Disponibilidad desconocida")
var later = Item("Viaje", at: afternoon.addingTimeInterval(3600))
later.travel = 45
later.group = "ES"
try check(
  madrid.status(groupSlots[0].window, items: [later], margin: 0) == .busy, "Viaje impide reunión")
madrid.pause = 15
madrid.resume = 16
try check(madrid.status(groupSlots[0].window, items: [], margin: 0) == .busy, "Descanso personal")
var meetingTest = dentist
meetingTest.participants = [
  Attendee("org@example.org", role: .organizer), Attendee("guest@example.org", role: .optional),
  Attendee("room@example.org", role: .room),
]
meetingTest.sequence = 4
meetingTest.comment = "Prueba"
let incomingICS = Exchange.ics([meetingTest]).replacingOccurrences(
  of: "BEGIN:VCALENDAR\r\n", with: "BEGIN:VCALENDAR\r\nMETHOD:REQUEST\r\n")
let incomingMeeting = try Invitation.parse(incomingICS)
try check(
  incomingMeeting.sequence == 4 && incomingMeeting.row.participants?.last?.role == .room
    && incomingMeeting.row.comment == "Prueba", "Invitación iTIP")
var inboxTest = Agenda()
try inboxTest.receive(incomingMeeting)
try check((try? inboxTest.receive(incomingMeeting)) == nil, "Duplicado")
try inboxTest.apply(incomingMeeting, response: "ACCEPTED")
try check(inboxTest.items.first?.status == "ACCEPTED", "Aceptar invitación")
let oldMeeting = Invitation(.request, row: meetingTest, sequence: 3, stamp: "20261216T000000Z")
try check((try? inboxTest.receive(oldMeeting)) == nil, "Solicitud antigua")
let cancelTest = Invitation(.cancel, row: meetingTest, sequence: 5, stamp: "20261216T010000Z")
try inboxTest.receive(cancelTest)
try inboxTest.apply(cancelTest, response: "")
try check(
  inboxTest.items.isEmpty && (try? inboxTest.receive(incomingMeeting)) == nil,
  "Cancelación definitiva")
let emlTest = try incomingMeeting.message(to: ["guest@example.org"])
try check(String(decoding: emlTest, as: UTF8.self).contains("method=REQUEST"), "Mensaje iMIP")
try check(
  (try? incomingMeeting.message(to: ["guest@example.org\r\nBcc: other@example.org"])) == nil,
  "Cabecera inválida")
var instanceTest = meetingTest
instanceTest.original = meetingTest.start
let instanceNotice = Invitation(.request, row: instanceTest, sequence: 4, stamp: "20261216T015000Z")
try check(
  (try? inboxTest.receive(instanceNotice)) == nil, "Serie cancelada bloquea una excepción antigua")
var seriesTest = Agenda()
seriesTest.save(meetingTest)
let staleException = Invitation(.cancel, row: instanceTest, sequence: 2, stamp: "20261216T023000Z")
try seriesTest.receive(staleException)
try check(
  (try? seriesTest.apply(staleException, response: "")) == nil
    && seriesTest.items[0].excluded.isEmpty, "No cancelar una aparición de una serie actualizada")
var replyTest = meetingTest
replyTest.participants = [
  Attendee("org@example.org", role: .organizer),
  Attendee("guest@example.org", role: .optional, response: "TENTATIVE"),
]
let provisional = Invitation(.reply, row: replyTest, sequence: 4, stamp: "20261216T030000Z")
try seriesTest.receive(provisional)
try seriesTest.apply(provisional, response: "")
try check(seriesTest.items.first?.participants?[1].response == "TENTATIVE", "Respuesta provisional")
replyTest.start = replyTest.start.addingTimeInterval(3600)
replyTest.end = replyTest.end.addingTimeInterval(3600)
let proposalTest = Invitation(.counter, row: replyTest, sequence: 4, stamp: "20261216T033000Z")
try seriesTest.receive(proposalTest)
try seriesTest.apply(proposalTest, response: "ACCEPTED")
try check(
  seriesTest.items.first?.start == replyTest.start && seriesTest.items.first?.sequence == 5,
  "Aceptar propuesta de hora")
var organizedSeries = meetingTest
organizedSeries.frequency = .weekly
organizedSeries.count = 3
organizedSeries.participants?.append(Attendee("required@example.org", role: .required))
organizedSeries.participants?.append(Attendee("projector@example.org", role: .equipment))
let occurrencesToSend = organizedSeries.occurrences(
  organizedSeries.start..<organizedSeries.start.addingTimeInterval(30 * 86400))
let secondStart = occurrencesToSend[1].start
let thirdStart = occurrencesToSend[2].start
let updateOnly = try OutgoingMeeting(
  organizedSeries.moved(to: secondStart.addingTimeInterval(3600)), method: .request,
  affected: "guest@example.org", occurrence: secondStart)
func decodedMessage(_ mail: OutgoingMeeting) throws -> Invitation {
  let data = try mail.notice.message(to: mail.recipients)
  let encoded = String(decoding: data, as: UTF8.self).components(separatedBy: "\r\n\r\n").last!
  let body = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters)!
  return try Invitation.parse(String(decoding: body, as: UTF8.self))
}
let changedOne = try decodedMessage(updateOnly)
try check(
  changedOne.row.original == secondStart && changedOne.row.uid == organizedSeries.uid
    && changedOne.row.frequency == .once && changedOne.sequence == 5
    && updateOnly.recipients == ["guest@example.org"],
  "Actualizar una aparición solo para afectados")
try check(
  changedOne.row.participants?.last?.role == .equipment && changedOne.row.participants?.count == 5,
  "Conservar asistentes y recursos en iMIP")
try check(
  (try? OutgoingMeeting(organizedSeries, method: .request, affected: "other@example.org")) == nil
    && (try? OutgoingMeeting(
      organizedSeries, method: .request, affected: "guest@example.org,GUEST@example.org")) == nil,
  "Rechazar destinatarios ajenos o repetidos")
var receiver = Agenda()
receiver.save(organizedSeries)
try receiver.receive(changedOne)
try receiver.apply(changedOne, response: "ACCEPTED")
let cancelledOne = try decodedMessage(
  OutgoingMeeting(occurrencesToSend[2], method: .cancel, occurrence: thirdStart))
try receiver.receive(cancelledOne)
try receiver.apply(cancelledOne, response: "")
let remainingDates = receiver.rows(
  organizedSeries.start..<organizedSeries.start.addingTimeInterval(30 * 86400)
).map(\.start)
try check(
  remainingDates == [organizedSeries.start, secondStart.addingTimeInterval(3600)]
    && (try? receiver.receive(cancelledOne)) == nil, "Cancelar otra aparición sin duplicar la serie"
)
let futureReply = Invitation(.reply, row: replyTest, sequence: 20, stamp: "20261216T040000Z")
try check(
  (try? seriesTest.receive(futureReply)) == nil,
  "Bloquear respuestas de revisiones inexistentes")
let pageCalendar =
  "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:page-test\r\nDTSTART:20270101T120000Z\r\nDTEND:20270101T130000Z\r\nSUMMARY:Consulta\r\nX-OWNCALENDAR-GROUP:Trabajo\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
try check(
  try Exchange.parse(pageCalendar).first?.group == "Trabajo", "Calendario destino de la reserva")
let reservationPreview = try ImportPreview(pageCalendar)
let reservationImport = reservationPreview.simulate(
  in: Agenda(), destination: reservationPreview.suggestedDestination)
try check(
  reservationImport.0.items.first?.group == "Trabajo"
    && preview.suggestedDestination == "Importados", "Destino en la revisión de importación")
func ruleSample(_ rule: String) throws -> Item {
  try Exchange.parse(
    "BEGIN:VEVENT\nUID:rule\nDTSTART;TZID=Europe/Madrid:20260130T100000\nRRULE:" + rule
      + "\nEND:VEVENT")[0]
}
var alternating = try ruleSample("FREQ=WEEKLY;INTERVAL=2;BYDAY=FR,SU;WKST=MO;COUNT=4")
try check(
  alternating.occurrences(twoYears).map(\.start) == [
    date(2026, 1, 30), date(2026, 2, 1), date(2026, 2, 13), date(2026, 2, 15),
  ], "Semana quincenal desde lunes")
alternating.weekStart = 1
try check(
  alternating.occurrences(twoYears).map(\.start) == [
    date(2026, 1, 30), date(2026, 2, 8), date(2026, 2, 13), date(2026, 2, 22),
  ], "Invalidar caché al cambiar WKST")
let workMonth = try ruleSample("FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1,-1;COUNT=5")
try check(
  try Exchange.parse(Exchange.ics([workMonth]))[0].occurrences(twoYears).map(\.start) == [
    date(2026, 1, 30), date(2026, 2, 2), date(2026, 2, 27), date(2026, 3, 2), date(2026, 3, 31),
  ], "Primer y último laborable con horario de verano")
let ordinalMonth = try ruleSample("FREQ=MONTHLY;BYDAY=2MO,-1FR;UNTIL=20260227T090000Z")
try check(
  ordinalMonth.occurrences(twoYears).map(\.start) == [
    date(2026, 1, 30), date(2026, 2, 9), date(2026, 2, 27),
  ], "Ordinales y fin inclusivo")
for badRule in [
  "FREQ=WEEKLY;BYDAY=2MO", "FREQ=MONTHLY;BYDAY=TU;BYSETPOS=0", "FREQ=WEEKLY;WKST=XX",
  "FREQ=DAILY;COUNT=2;COUNT=1",
] {
  try check((try? ruleSample(badRule)) == nil, "Rechazar " + badRule)
}
let aliasCalendar = """
  BEGIN:VCALENDAR
  BEGIN:VTIMEZONE
  TZID:Office
  X-LIC-LOCATION:Europe/Madrid
  END:VTIMEZONE
  BEGIN:VEVENT
  UID:office
  DTSTART;TZID=Office:20260328T100000
  RRULE:FREQ=DAILY;COUNT=3
  END:VEVENT
  END:VCALENDAR
  """
let officeSeries = try ImportPreview(aliasCalendar).accepted[0]
try check(
  officeSeries.occurrences(twoYears).map(\.start) == [
    date(2026, 3, 28), date(2026, 3, 29), date(2026, 3, 30),
  ], "VTIMEZONE y cambio de hora")
let zoneExport = Exchange.ics([officeSeries])
try check(
  zoneExport.contains("BEGIN:DAYLIGHT") && zoneExport.contains("TZOFFSETTO:+0200"),
  "Exportar transiciones de Madrid")
let fixedCalendar = aliasCalendar.replacingOccurrences(
  of: "X-LIC-LOCATION:Europe/Madrid", with: "BEGIN:STANDARD\nTZOFFSETTO:+0530\nEND:STANDARD")
try check(
  try Exchange.parse(fixedCalendar)[0].calendar.timeZone.secondsFromGMT() == 19800,
  "VTIMEZONE de desplazamiento fijo")
let customCalendar = aliasCalendar.replacingOccurrences(
  of: "X-LIC-LOCATION:Europe/Madrid",
  with: """
    BEGIN:STANDARD
    DTSTART:20241027T030000
    TZOFFSETFROM:+0330
    TZOFFSETTO:+0230
    RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU
    END:STANDARD
    BEGIN:DAYLIGHT
    DTSTART:20240331T020000
    TZOFFSETFROM:+0230
    TZOFFSETTO:+0330
    RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU
    END:DAYLIGHT
    """)
let customSeries = try ImportPreview(customCalendar).accepted[0]
let customDates = customSeries.occurrences(twoYears).map(\.start)
try check(
  customDates.count == 3 && customDates[1].timeIntervalSince(customDates[0]) == 23 * 3600
    && customDates[2].timeIntervalSince(customDates[1]) == 86400,
  "Transición personalizada de primavera")
let otherSeries = try Exchange.parse(
  customCalendar.replacingOccurrences(of: "+0330", with: "+0430"))[0]
try check(
  otherSeries.occurrences(twoYears)[1].start == customDates[1].addingTimeInterval(-3600),
  "Aislar cachés de zonas homónimas")
let bothCustom = try Exchange.parse(Exchange.ics([customSeries, otherSeries]))
try check(
  bothCustom[0].occurrences(twoYears).map(\.start) == customDates
    && bothCustom[1].customZoneName == otherSeries.customZoneName,
  "Exportar dos zonas independientes")
var zoneAgenda = Agenda()
zoneAgenda.save(customSeries)
try check(
  try Backup.decode(Backup.encode(zoneAgenda)) == zoneAgenda, "Restaurar zona personalizada")
let monthEnds = try ruleSample("FREQ=MONTHLY;BYMONTHDAY=15,-1;BYHOUR=10,14;BYSETPOS=-1;COUNT=4")
try check(
  try Exchange.parse(Exchange.ics([monthEnds]))[0].occurrences(twoYears).map(\.start) == [
    date(2026, 1, 30), date(2026, 1, 31, 14), date(2026, 2, 28, 14), date(2026, 3, 31, 14),
  ], "BYSETPOS después de mes y hora")
let monthChoice = try ruleSample("FREQ=YEARLY;BYMONTH=1,3;BYDAY=-1FR;COUNT=4")
try check(
  monthChoice.occurrences(twoYears).map(\.start) == [
    date(2026, 1, 30), date(2026, 3, 27), date(2027, 1, 29), date(2027, 3, 26),
  ], "Ordinal dentro de los meses elegidos")
let countdown = try ruleSample("FREQ=YEARLY;BYYEARDAY=30,-1;COUNT=3")
try check(
  countdown.occurrences(twoYears).map(\.start) == [
    date(2026, 1, 30), date(2026, 12, 31), date(2027, 1, 30),
  ], "Días del año positivos y negativos")
try check((try? ruleSample("FREQ=DAILY;BYHOUR=24")) == nil, "Rechazar hora fuera del día")
var linkedMeeting = dentist
linkedMeeting.linkContact("private-contact-id")
linkedMeeting.linkContact("private-contact-id")
try check(
  linkedMeeting.details?.contactIDs?.count == 1
    && linkedMeeting.relates(to: "private-contact-id", emails: []), "Asociar persona sin correo")
try check(
  !Exchange.ics([linkedMeeting]).contains("private-contact-id"), "Identificador local fuera de ICS")
linkedMeeting.participants = [Attendee("TEST@example.org", role: .optional)]
try check(
  linkedMeeting.relates(to: "other", emails: [" test@example.org "]),
  "Historial por alias de asistente")
try check(
  ContactLinks.busyContacts("a+b/x@example.org")?.absoluteString
    == "busycontacts://show/a%2Bb%2Fx%40example%2Eorg", "Codificar dirección BusyContacts")
var setsAgenda = Agenda()
var setMeeting = dentist
setMeeting.group = "Trabajo"
setMeeting.conference = "https://example.invalid/privateRoom"
setsAgenda.save(setMeeting)
let savedSet = CalendarSet(
  name: "Oficina", groups: ["Trabajo"], view: "Semana", eventGroup: "Trabajo", shortcut: 1)
try setsAgenda.saveSet(savedSet)
let duplicateKey = CalendarSet(name: "Otro", groups: ["Trabajo"], view: "Mes", shortcut: 1)
try check((try? setsAgenda.saveSet(duplicateKey)) == nil, "Atajos de conjuntos exclusivos")
let setData = try setsAgenda.widgetData(now: now)
let setSnapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: setData)
try check(
  setSnapshot.items.first?.sets == [savedSet.id] && setSnapshot.items.first?.meeting == true
    && !String(decoding: setData, as: UTF8.self).contains("privateRoom"),
  "Selección de conjunto y privacidad de reunión")
try setsAgenda.rename("Trabajo", to: "Proyectos", color: "Azul")
try check(
  setsAgenda.calendarSets?.first?.eventGroup == "Proyectos"
    && setsAgenda.calendarSets?.first?.groups == ["Proyectos"], "Renombrar calendario en conjuntos")
try check(
  try Backup.decode(Backup.encode(setsAgenda)).calendarSets == setsAgenda.calendarSets,
  "Conservar conjuntos en copias")
setsAgenda.deleteGroup("Proyectos")
try check(setsAgenda.calendarSets?.isEmpty == true, "Eliminar conjunto vacío")
var priorityAgenda = Agenda()
for level in 1...2 {
  var preset = CalendarSet(name: "Zona " + String(level), groups: ["Personal"], view: "Día")
  preset.location = SetLocation(latitude: 40, longitude: 3, radius: 500, priority: level)
  try priorityAgenda.saveSet(preset)
}
try check(
  priorityAgenda.automaticSet(latitude: 40, longitude: 3, accuracy: 10)?.name == "Zona 2",
  "Prioridad de lugares superpuestos")
try check(
  priorityAgenda.automaticSet(latitude: 40, longitude: 3, accuracy: 800) == nil,
  "Evitar activación con baja precisión")
priorityAgenda.tagRules = [try TagRule(query: "lugar:Madrid", tag: "Ciudad")]
let taggedDentist = priorityAgenda.tagged(dentist)
try check(
  taggedDentist.tags.contains("Ciudad") && !dentist.tags.contains("Ciudad")
    && priorityAgenda.tagged(taggedDentist) == taggedDentist,
  "Simulación sin cambios y etiquetas idempotentes")
var shortcutAgenda = Agenda()
let shortcutAccess = IntentAccess(groups: ["Personal"])
let noShortcutAccess = IntentAccess(groups: [])
let shortcutRow = try shortcutAccess.create(
  &shortcutAgenda, title: "Visita", start: now, group: "Personal", task: true)
try check(
  shortcutAccess.matches(shortcutAgenda, title: "vis", day: now).count == 1,
  "Atajos por título y fecha")
try check(noShortcutAccess.matches(shortcutAgenda).isEmpty, "Atajos sin autorización")
try check(
  (try? noShortcutAccess.create(
    &shortcutAgenda, title: "Visita", start: now, group: "Personal", task: true)) == nil,
  "Creación sin permiso rechazada")
try check(
  (try? noShortcutAccess.complete(&shortcutAgenda, expected: shortcutRow, now: now)) == nil,
  "Revocación durante confirmación")
var modifiedShortcutRow = shortcutRow
modifiedShortcutRow.title = "Cambio"
shortcutAgenda.save(modifiedShortcutRow)
try check(
  (try? shortcutAccess.complete(&shortcutAgenda, expected: shortcutRow, now: now)) == nil,
  "No completar una tarea modificada")
try shortcutAccess.complete(&shortcutAgenda, expected: modifiedShortcutRow, now: now)
try check(
  shortcutAgenda.items.first?.done == true
    && (try? shortcutAccess.pending(shortcutAgenda, id: shortcutRow.id)) == nil,
  "Completar una sola vez")
for kind in 0...3 {
  var excluded = shortcutRow
  switch kind {
  case 0: excluded.hidden = true
  case 1: excluded.confidential = true
  case 2: excluded.remote = "Mac"
  default: excluded.identity = RemoteKey("test", "account", "group", "id")
  }
  try check(!shortcutAccess.allows(excluded), "Exclusión de Spotlight y Siri " + String(kind))
}
var sharedNameA = dentist
sharedNameA.group = "Trabajo · Equipo"
sharedNameA.identify(RemoteKey("EventKit", "accountA", "shared", "1"), original: nil)
var sharedNameB = sharedNameA
sharedNameB.identify(RemoteKey("EventKit", "accountB", "shared", "2"), original: nil)
let accountSidebar = SidebarCalendar.build(
  agenda: Agenda(), external: [sharedNameA, sharedNameB, sharedNameA], feeds: [:])
try check(
  accountSidebar.filter { !$0.local }.count == 2
    && SidebarCalendar.key(sharedNameA) != SidebarCalendar.key(sharedNameB),
  "Calendarios homónimos aislados por cuenta")
let sidebarFeedID = UUID()
let sidebarFeed = try Subscription.materialize(
  Data(Exchange.ics([dentist]).utf8), id: sidebarFeedID, name: "Personal")[0]
let feedSidebar = SidebarCalendar.build(
  agenda: Agenda(), external: [], feeds: [sidebarFeedID: "Personal"])
try check(
  feedSidebar.contains(where: { $0.id == SidebarCalendar.key(sidebarFeed) })
    && SidebarCalendar.key(sidebarFeed) != "Personal",
  "Visibilidad independiente de suscripción y calendario local")
var localReplica = Replica(account: UUID(), group: "Personal")
var localCalendar = Agenda()
var replicaEntry = Item("Entrega", at: now)
replicaEntry.linkContact("only-on-device")
localCalendar.save(replicaEntry)
try localReplica.stage(localCalendar)
let firstWrite = try localReplica.prepare(replicaEntry.id)
try check(
  firstWrite.payload != nil
    && !String(decoding: firstWrite.payload!, as: UTF8.self).contains("only-on-device"),
  "No transmitir anotaciones locales")
let replicaPath = dir.appending(path: "replica.sqlite")
let replicaDatabase = try Store(replicaPath)
try replicaDatabase.commit(localCalendar, replicas: JSONEncoder().encode(localReplica))
let reopenedReplicaDB = try Store(replicaPath)
var resumedReplica = try JSONDecoder().decode(Replica.self, from: reopenedReplicaDB.replicaData()!)
try check(
  try resumedReplica.prepare(replicaEntry.id).operation == firstWrite.operation,
  "Reabrir y conservar operación en vuelo")
let confirmed = RemoteChange(
  seq: 1, object: firstWrite.id, operation: firstWrite.operation, payload: firstWrite.payload)
replicaEntry.title = "Editado mientras se enviaba"
localCalendar.save(replicaEntry)
try resumedReplica.stage(localCalendar)
try resumedReplica.accept(
  ChangePage(changes: [confirmed], cursor: 1, more: false), into: &localCalendar)
try check(
  resumedReplica.pending[replicaEntry.id]?.expected == 1
    && localCalendar.items.first == replicaEntry, "Conservar edición tras perder respuesta")
let oldCheckpoint = try JSONEncoder().encode(resumedReplica)
try reopenedReplicaDB.commit(localCalendar, replicas: oldCheckpoint)
var badCommit = localCalendar
badCommit.items.append(replicaEntry)
try check(
  (try? reopenedReplicaDB.commit(badCommit, replicas: Data([99]))) == nil,
  "Rechazar página con identidad duplicada")
try check(
  try reopenedReplicaDB.replicaData() == oldCheckpoint && reopenedReplicaDB.load() == localCalendar,
  "Rollback conjunto de agenda y cursor")
var remoteReplicaEntry = try JSONDecoder().decode(Item.self, from: firstWrite.payload!)
remoteReplicaEntry.title = "Editado en otro Mac"
let otherWrite = RemoteChange(
  seq: 2, object: replicaEntry.id, operation: UUID(),
  payload: try JSONEncoder().encode(remoteReplicaEntry))
let gap = RemoteChange(seq: 4, object: replicaEntry.id, operation: UUID(), payload: nil)
try check(
  (try? resumedReplica.accept(
    ChangePage(changes: [otherWrite, gap], cursor: 4, more: false), into: &localCalendar)) == nil
    && resumedReplica.cursor == 1 && localCalendar.items.first == replicaEntry,
  "No confirmar una página interrumpida")
try resumedReplica.accept(
  ChangePage(changes: [otherWrite], cursor: 2, more: false), into: &localCalendar)
try check(
  resumedReplica.pending[replicaEntry.id]?.conflict == true
    && (try? resumedReplica.prepare(replicaEntry.id)) == nil, "Bloquear escritura en conflicto")
try resumedReplica.resolve(replicaEntry.id, keepLocal: false, copy: true, agenda: &localCalendar)
try check(
  localCalendar.items.count == 2 && localCalendar.items.first?.title == remoteReplicaEntry.title
    && localCalendar.items.first?.details == replicaEntry.details,
  "Resolver conflicto conservando copia y datos locales")
let queuedBefore = resumedReplica.pending.mapValues(\.operation)
resumedReplica.rebuild()
try resumedReplica.accept(
  ChangePage(changes: [confirmed, otherWrite], cursor: 2, more: false), into: &localCalendar)
try check(
  queuedBefore == resumedReplica.pending.mapValues(\.operation),
  "Reconstruir caché sin perder cambios")
resumedReplica.fail("red", now: now)
let retryOne = resumedReplica.retry
resumedReplica.fail("red", now: now)
try check(resumedReplica.retry > retryOne, "Reintento creciente")
resumedReplica.fail("cuota", after: 600, now: now)
try check(resumedReplica.retry == now.addingTimeInterval(600), "Respetar espera del servidor")
try check(
  (try? SyncOrigin(url: URL(string: "http://example.org")!, key: "test")) == nil,
  "No entregar credenciales por HTTP externo")
resumedReplica.rebuild()
try check(
  (try? resumedReplica.accept(ChangePage(changes: [], cursor: 0, more: false), into: &localCalendar))
    == nil && resumedReplica.rebuildingCache, "Suspender envíos ante un historial incompleto")
try resumedReplica.accept(
  ChangePage(changes: [confirmed], cursor: 1, more: true), into: &localCalendar)
resumedReplica = try JSONDecoder().decode(Replica.self, from: JSONEncoder().encode(resumedReplica))
try resumedReplica.accept(
  ChangePage(changes: [otherWrite], cursor: 2, more: false), into: &localCalendar)
try check(
  !resumedReplica.rebuildingCache && resumedReplica.pending.mapValues(\.operation) == queuedBefore,
  "Reanudar reconstrucción tras cerrar la app")
var futurePayload = try JSONSerialization.jsonObject(with: firstWrite.payload!) as! [String: Any]
futurePayload["future-attribute"] = true
let unknownChange = RemoteChange(
  seq: 3, object: firstWrite.id, operation: UUID(),
  payload: try JSONSerialization.data(withJSONObject: futurePayload))
try check(
  (try? resumedReplica.accept(
    ChangePage(changes: [unknownChange], cursor: 3, more: false), into: &localCalendar)) == nil
    && resumedReplica.cursor == 2, "No descartar campos de otra versión del servidor")
var movedEntry = localCalendar.items.first { $0.id == firstWrite.id }!
movedEntry.group = "Destino"
localCalendar.save(movedEntry)
try resumedReplica.stage(localCalendar)
let removal = try resumedReplica.prepare(movedEntry.id)
let tombstone = RemoteChange(seq: 3, object: removal.id, operation: removal.operation, payload: nil)
try resumedReplica.accept(
  ChangePage(changes: [tombstone], cursor: 3, more: false), into: &localCalendar)
try check(
  removal.payload == nil && resumedReplica.pending[removal.id] == nil
    && localCalendar.items.contains(movedEntry), "Mover entre calendarios conserva el destino")
resumedReplica.rebuild()
try resumedReplica.accept(
  ChangePage(changes: [confirmed, otherWrite, tombstone], cursor: 3, more: false),
  into: &localCalendar)
try check(
  localCalendar.items.contains(movedEntry) && !resumedReplica.rebuildingCache,
  "Reconstruir tras mover a otro calendario")
var road = Item("Viaje", at: now.addingTimeInterval(3600))
road.travel = 15
road.local.departureMargin = 10
road.latitude = 40
road.longitude = -3
let route = RoutePlan(latitude: 40, longitude: -3, mode: "Coche")
road.local.route = route
let normalETA = RouteEstimate(plan: route, minutes: 30, date: now)
try check(
  road.journey()?.duration == 900 && road.departure() == road.start.addingTimeInterval(-1500),
  "Viaje manual con margen de salida")
try check(
  road.departure(normalETA) == road.start.addingTimeInterval(-2400), "Tráfico actualiza la salida")
var itinerary = Agenda()
itinerary.save(road)
let congested = RouteEstimate(plan: route, minutes: 65, date: now).comparing(normalETA, for: road)
let leaveNow = itinerary.reminders(now: now, estimates: [road.key: congested])
try check(
  leaveNow.count == 1 && leaveNow.first?.date == now.addingTimeInterval(3),
  "Adelanto de salida por tráfico")
let repeatedETA = RouteEstimate(plan: route, minutes: 68, date: now.addingTimeInterval(300))
  .comparing(congested, for: road)
try check(repeatedETA.urgent == congested.urgent, "Evitar avisos urgentes duplicados")
try check(
  SharedRevision(items: [road]).items.first?.activeRoute == nil,
  "El permiso de ubicación no se comparte")
road.latitude = 38
try check(
  road.activeRoute == nil && road.journey(normalETA)?.duration == 900,
  "Invalidar estimación al cambiar destino")
let draggedMessage = try MailDrop.draft(
  Data("Subject: Reunión\r\n mañana\r\nMessage-ID: <a@example.org>\r\n\r\ntexto secreto".utf8))
try check(
  draggedMessage.title == "Reunión mañana" && draggedMessage.confidential
    && draggedMessage.notes.isEmpty
    && draggedMessage.link.removingPercentEncoding == "message://<a@example.org>",
  "Mensaje arrastrado sin cuerpo y con enlace a Mail")
let ambiguousMessage = try MailDrop.draft(
  Data("Subject: Abrir\nMessage-ID: <a@b>\nMessage-ID: <b@c>\n\n".utf8))
try check(
  ambiguousMessage.link.isEmpty && (try? MailDrop.draft(Data("Sin cabeceras".utf8))) == nil,
  "Rechazar referencias ambiguas y correos incompletos")
do {
  let profileURL = dir.appending(path: "private.ocprofile")
  let key = PrivateProfile.newKey()
  let first = try Store(dir.appending(path: "profileA.sqlite"))
  let second = try Store(dir.appending(path: "profileB.sqlite"))
  var a = Agenda()
  var local = Item("Solo en la agenda")
  local.local.annotation = "Anotación muy privada"
  local.local.route = RoutePlan(latitude: 10, longitude: 22, mode: "walk")
  local.local.contactIDs = ["Contacto A"]
  local.local.videoAccount = UUID()
  a.save(local)
  a.preferences = Preferences()
  a.preferences?.firstWeekday = 2
  a.filters["Mañana"] = "tipo:evento"
  var template = Item("Plantilla privada")
  template.local.videoAccount = UUID()
  template.attachments = [Attachment("local", .copy(Data("privado".utf8)))]
  a.templates = [template]
  var preset = CalendarSet(name: "Clases", groups: ["Personal"], view: "Semana")
  preset.location = SetLocation(latitude: 22, longitude: 10, radius: 100, priority: 1)
  try a.saveSet(preset)
  try first.commit(a)
  let revision = PrivateProfile(try first.load())
  try revision.publish(profileURL, secret: key, expected: nil)
  let encrypted = try Data(contentsOf: profileURL)
  try check(
    encrypted.range(of: Data("Plantilla privada".utf8)) == nil
      && encrypted.range(of: Data("Anotación muy privada".utf8)) == nil,
    "Perfil cifrado sin texto privado visible")
  try check(
    (try? PrivateProfile.read(profileURL, secret: PrivateProfile.newKey())) == nil,
    "Perfil rechaza otra clave")
  var b = Agenda()
  var same = Item("Título del segundo Mac")
  same.id = local.id
  same.local.contactIDs = ["Contacto B"]
  same.local.videoAccount = UUID()
  b.save(same)
  b.save(Item("No sincronizado"))
  let loaded = try PrivateProfile.read(profileURL, secret: key)!
  let applied = try loaded.applying(to: b)
  try second.commit(applied)
  let restored = try second.load()
  try check(
    restored.items.count == 2 && restored.items[0].title == same.title
      && restored.items[0].local.annotation == local.local.annotation
      && restored.filters == a.filters && restored.preferences == a.preferences
      && restored.templates.first?.title == template.title,
    "Dos almacenes conservan citas y sincronizan datos privados")
  try check(
    restored.items[0].local.contactIDs == ["Contacto B"] && restored.items[0].local.route == nil
      && restored.templates[0].attachments == nil && restored.calendarSets?.first?.location == nil,
    "Las referencias locales y la autorización de ubicación permanecen en el dispositivo")
  try check(
    restored.templates[0].local.videoAccount == nil
      && restored.items[0].local.videoAccount == same.local.videoAccount,
    "Las cuentas de vídeo no viajan entre equipos")
  var changed = restored
  changed.filters = [:]
  changed.items[0].local.annotation = ""
  let latest = PrivateProfile(changed)
  try latest.publish(profileURL, secret: key, expected: loaded.revision)
  try check(
    (try? revision.publish(profileURL, secret: key, expected: loaded.revision)) == nil,
    "No sobrescribir otra revisión del perfil privado")
  let returned = try PrivateProfile.read(profileURL, secret: key)!.applying(to: a)
  try check(
    returned.filters.isEmpty && returned.items[0].local.annotation.isEmpty
      && returned.items[0].local.route == local.local.route && returned.templates == a.templates
      && returned.calendarSets == a.calendarSets,
    "Propagar borrados sin perder adjuntos ni ajustes del equipo")
  var altered = encrypted
  altered[altered.count - 1] ^= 1
  try altered.write(to: profileURL)
  try check(
    (try? PrivateProfile.read(profileURL, secret: key)) == nil, "Rechazar un perfil manipulado")
}
do {
  var preferences = Preferences()
  let old = try JSONEncoder().encode(preferences)
  let decoded = try JSONDecoder().decode(Preferences.self, from: old)
  try check(decoded.clock == nil, "Recuperar preferencias anteriores al selector horario")
  let midnight = Date(timeIntervalSince1970: 0)
  let utc = TimeZone(secondsFromGMT: 0)!
  preferences.clock = .twelve
  preferences.region = "en_US"
  let english = ScheduleFormat(preferences)
  try check(
    english.time(midnight, zone: utc) == "12:00 AM"
      && english.time(midnight.addingTimeInterval(43200), zone: utc) == "12:00 PM"
      && english.time(midnight, zone: TimeZone(identifier: "America/Los_Angeles")!) == "4:00 PM",
    "Formato de doce horas, mediodía y zona secundaria")
  preferences.clock = .twentyFour
  preferences.region = "es_ES"
  let spanish = ScheduleFormat(preferences)
  try check(
    spanish.time(midnight, zone: utc) == "00:00"
      && spanish.time(midnight.addingTimeInterval(86399), zone: utc) == "23:59",
    "Formato de 24 horas y cambio de fecha")
  var event = Item("Example", at: Calendar.current.startOfDay(for: midnight))
  event.allDay = true
  event.end = Calendar.current.date(byAdding: .day, value: 1, to: event.start)!
  let single = spanish.interval(event)
  event.end = Calendar.current.date(byAdding: .day, value: 1, to: event.end)!
  try check(
    !single.contains(" – ") && spanish.interval(event).contains(" – ")
      && !spanish.interval(event).contains(spanish.day(event.end))
      && english.interval(event).hasSuffix("All day"),
    "La fecha final exclusiva no se anuncia en los eventos de día completo")
}
print(passed, "comprobaciones superadas")
