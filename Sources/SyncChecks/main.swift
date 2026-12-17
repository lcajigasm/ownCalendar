// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import Providers
import Sync

if CommandLine.arguments.dropFirst().first == "--public-feeds" {
  var failed = InterestCalendar.catalog.isEmpty
  for source in InterestCalendar.catalog {
    let request = Subscription.request(
      url: URL(string: source.address)!, user: "", password: "", etag: nil, modified: nil)
    for attempt in 1...3 {
      do {
        guard let result = try await Subscription.download(request, id: UUID(), name: source.name),
          !result.items.isEmpty,
          result.items.count == String(decoding: result.contents, as: UTF8.self).components(
            separatedBy: "BEGIN:VEVENT"
          ).count - 1,
          result.items.allSatisfy({ $0.alert == -1 && $0.alarms == nil && $0.remote != nil })
        else { throw Failure("Contenido incompleto") }
        print(source.name, result.items.count)
        break
      } catch {
        print(source.name, attempt, error.localizedDescription)
        if attempt == 3 { failed = true } else { try await Task.sleep(for: .seconds(attempt * 2)) }
      }
    }
  }
  exit(failed ? 1 : 0)
}
if CommandLine.arguments.dropFirst().first == "--dav-check" {
  do {
    try await verifyCalDAV(CommandLine.arguments)
    exit(0)
  } catch {
    print(error)
    exit(1)
  }
}
if CommandLine.arguments.dropFirst().first == "--provider-contracts" {
  try verifySystemRecords()
  try await verifyVideoMeetings()
  try await verifyTodoist()
  try await verifyGoogle()
  try await verifyGoogleLogin()
  try await verifyGraph()
  try await verifyMicrosoftLogin()
  exit(0)
}
if CommandLine.arguments.dropFirst().first == "--local-discovery" {
  do {
    try await verifyDiscovery()
    exit(0)
  } catch {
    print(error)
    exit(1)
  }
}
let env = ProcessInfo.processInfo.environment
guard let port = env["OWNCAL_TEST_PORT"].flatMap(Int.init), let key = env["OWNCAL_TEST_KEY"],
  let url = URL(string: "http://127.0.0.1:" + String(port))
else { throw Failure("Ejecuta scripts/verify_sync.py") }
let first = try SyncOrigin(url: url, key: key)
let second = try SyncOrigin(url: url, key: key)
let account = try await first.authorize()
var source = Replica(account: account, group: "Original")
var target = Replica(account: account, group: "Destino")
var agendaA = Agenda()
var agendaB = Agenda()
var row = Item("Viaje", at: Date())
row.group = source.group
agendaA.save(row)
try source.stage(agendaA)
func post(_ change: PendingWrite) async throws -> Int {
  try await first.write(
    account: account, object: change.id, operation: change.operation, expected: change.expected,
    payload: change.payload)
}
func read(_ client: SyncOrigin, _ cursor: Int) async throws -> ChangePage {
  let data = try await client.changes(account: account, cursor: cursor)
  return try JSONDecoder().decode(ChangePage.self, from: data)
}
let create = try source.prepare(row.id)
async let notification = second.watch(account: account, cursor: 0)
if env["OWNCAL_DROP_REPLY"] == "1" {
  do {
    _ = try await post(create)
    throw Failure("No se interrumpió la respuesta")
  } catch is URLError {
    source.fail("Red interrumpida", object: row.id)
    source = try JSONDecoder().decode(Replica.self, from: JSONEncoder().encode(source))
    source.retryItem(row.id)
    let retry = try source.prepare(row.id)
    guard retry.operation == create.operation, retry.payload == create.payload else {
      throw Failure("Reintento modificado")
    }
    print("Corte de red tras escritura · operación conservada al recuperar la cola")
  }
}
let version = try await post(source.prepare(row.id))
guard try await notification else { throw Failure("No llegó el aviso de cambio") }
guard try await post(create) == version else { throw Failure("Alta duplicada") }
try source.accept(await read(first, source.cursor), into: &agendaA)
try target.accept(await read(second, target.cursor), into: &agendaB)
guard agendaB.items.first?.title == "Viaje", agendaB.items.first?.group == "Destino",
  source.pending.isEmpty, target.pending.isEmpty
else { throw Failure("Descarga incorrecta") }
row.title = "Nuevo viaje"
agendaA.save(row)
try source.stage(agendaA)
_ = try await post(source.prepare(row.id))
try source.accept(await read(first, source.cursor), into: &agendaA)
try target.accept(await read(second, target.cursor), into: &agendaB)
guard agendaB.items.first?.title == "Nuevo viaje" else { throw Failure("Actualización incorrecta") }
guard let recipientKey = env["OWNCAL_RECIPIENT"] else { throw Failure("Falta cuenta receptora") }
let subscriber = try SyncOrigin(url: url, key: recipientKey)
let other = try await subscriber.authorize()
let code = try await first.publication(account)
try await subscriber.subscribe(other, code: code)
guard let subscription = try await subscriber.grants(other).first,
  let published = try await subscriber.sharedEntries(other, grant: subscription.id).first,
  published.item.title == row.title, published.item.remote != nil, published.item.identity != nil,
  published.item.id != row.id, published.id == row.id,
  let link = try await first.grants(account).first(where: { $0.recipient == nil })
else { throw Failure("No se recibió la publicación") }
do {
  try await subscriber.rename(
    other, grant: subscription.id, entry: published, title: "No permitido")
  throw Failure("El lector pudo escribir")
} catch let error as OriginError where error.status == 403 {}
try await first.revoke(account, grant: link.id)
guard try await subscriber.grants(other).isEmpty else { throw Failure("Revocación incompleta") }
try await first.grant(account, calendar: account, to: other, role: "editor")
let editor = try await subscriber.grants(other)[0]
let editable = try await subscriber.sharedEntries(other, grant: editor.id)[0]
try await subscriber.rename(other, grant: editor.id, entry: editable, title: "Edición compartida")
try source.accept(await read(first, source.cursor), into: &agendaA)
guard agendaA.items.first?.title == "Edición compartida" else {
  throw Failure("Edición no recibida")
}
agendaA.items[0].confidential = true
try source.stage(agendaA)
_ = try await post(source.prepare(row.id))
try source.accept(await read(first, source.cursor), into: &agendaA)
guard try await subscriber.sharedEntries(other, grant: editor.id).isEmpty else {
  throw Failure("Cita privada visible")
}
try await first.revoke(account, grant: editor.id)
print("Segunda cuenta Swift · publicación, suscripción, edición, privacidad y revocación OK")
agendaA.items = []
try source.stage(agendaA)
_ = try await post(source.prepare(row.id))
try target.accept(await read(second, target.cursor), into: &agendaB)
guard agendaB.items.isEmpty, target.cursor == 5 else { throw Failure("Eliminación incorrecta") }
print("Dos clientes Swift y servidor HTTP · alta idempotente, actualización y borrado OK")

guard let address = env["OWNCAL_BOOK_URL"].flatMap(URL.init(string:)),
  let resourceKey = env["OWNCAL_ROOM"]
else { throw Failure("Falta servidor de reservas") }
let booking = try SyncOrigin(url: address, key: resourceKey)
let start = Date(
  timeIntervalSince1970: env["OWNCAL_SLOT_START"].flatMap(Double.init) ?? 1_900_000_020)
var occupied = Item("Privado", at: start)
occupied.travel = 10
var free = Item("Libre", at: start.addingTimeInterval(7200))
free.busy = false
let revision = try await booking.publishBusy(
  [occupied, free], range: start.addingTimeInterval(-3600)..<start.addingTimeInterval(86400),
  padding: 5, lifetime: CommandLine.arguments.contains("--short-availability") ? 8 : 3600)
guard revision == 1 else { throw Failure("Error de publicación") }
