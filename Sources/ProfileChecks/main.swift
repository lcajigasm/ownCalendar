// SPDX-License-Identifier: MPL-2.0
import CryptoKit
import Domain
import Foundation
import Providers
import Storage
import Sync

// Only synthetic data. The two jobs derive a disposable, public test key independently.
func checkProfile() async throws {
  let env = ProcessInfo.processInfo.environment
  guard let phase = env["PROFILE_PHASE"], ["send", "reply", "receive"].contains(phase),
    let port = env["PROFILE_PORT"], let token = env["PROFILE_TOKEN"],
    let run = env["PROFILE_RUN"], let directory = env["PROFILE_DIR"]
  else { throw Failure("Usa python3 scripts/verify_profile.py") }
  let root = URL(fileURLWithPath: directory, isDirectory: true)
  let exchange = root.appending(path: "exchange")
  let profile = exchange.appending(path: "test.ocprofile")
  let replicaURL = root.appending(path: "local.json")
  let localURL = root.appending(path: "local.sqlite")
  let secret = Data(SHA256.hash(data: Data(("fixture-" + run).utf8))).base64EncodedString()
  let client = try SyncOrigin(url: URL(string: "http://127.0.0.1:" + port)!, key: token)
  let account = try await client.authorize()
  let returning = phase == "receive"
  let sending = phase == "send"
  let contact = phase == "reply" ? "contact-B" : "contact-A"
  var replica =
    returning
    ? try JSONDecoder().decode(Replica.self, from: Data(contentsOf: replicaURL))
    : Replica(account: account, group: "Intercambio")
  guard replica.account == account else { throw Failure("Cuenta distinta al volver") }
  var local = returning ? try Store(localURL).load() : Agenda()
  let source = InterestCalendar.catalog.first { $0.address.contains("england-and-wales.ics") }!
  let request = Subscription.request(
    url: URL(string: source.address)!, user: "", password: "", etag: nil, modified: nil)
  var subscription: [Item] = []
  for attempt in 1...3 {
    do {
      guard let result = try await Subscription.download(request, id: account, name: source.name),
        !result.items.isEmpty, result.items.allSatisfy({ $0.remote != nil })
      else { throw Failure("Suscripción vacía") }
      subscription = result.items
      break
    } catch {
      if attempt == 3 { throw error }
      try await Task.sleep(for: .seconds(2))
    }
  }
  let fingerprint = Data(
    SHA256.hash(data: Data(subscription.map(\.uid).sorted().joined(separator: "\n").utf8)))
  let identity = exchange.appending(path: "source.json")
  let sources = [account.uuidString, source.address, fingerprint.base64EncodedString()]
  if sending {
    try JSONEncoder().encode(sources).write(to: identity)
  } else {
    guard try JSONDecoder().decode([String].self, from: Data(contentsOf: identity)) == sources
    else {
      throw Failure("Cuenta o suscripción diferente")
    }
  }
  print(phase, "· cuenta autenticada y suscripción", source.name, subscription.count)
  if sending {
    var row = Item("Viaje A")
    row.group = replica.group
    row.local.annotation = "privado-A"
    row.local.contactIDs = [contact]
    local.save(row)
    local.filters["Viaje"] = "tipo:evento"
    local.templates = [Item("Plantilla A")]
    local.preferences = Preferences()
    local.preferences?.firstWeekday = 2
    try local.saveSet(
      CalendarSet(name: "Viajes", groups: [replica.group, source.name], view: "Semana"))
  } else {
    let changes = try await client.changes(account: account, cursor: replica.cursor)
    try replica.accept(JSONDecoder().decode(ChangePage.self, from: changes), into: &local)
    guard local.items.count == 1, local.items[0].title == (returning ? "Viaje B" : "Viaje A"),
      local.items[0].details?.annotation == (returning ? "privado-A" : nil)
    else { throw Failure("El origen no aisló la anotación privada") }
    if !returning { local.items[0].local.contactIDs = [contact] }
  }
  let previous = try PrivateProfile.read(profile, secret: secret)
  if !sending {
    guard let previous else { throw Failure("Falta el perfil") }
    var input = local
    input.items += subscription
    var updated = try previous.applying(to: input)
    guard Array(updated.items.dropFirst()) == subscription,
      updated.items[0].local.contactIDs == [contact],
      updated.items[0].local.annotation == (returning ? "privado-B" : "privado-A"),
      updated.preferences?.firstWeekday == (returning ? 1 : 2),
      updated.templates.map(\.title) == [returning ? "Plantilla B" : "Plantilla A"],
      updated.filters == (returning ? [:] : ["Viaje": "tipo:evento"]),
      updated.calendarSets?.first?.name == "Viajes"
    else { throw Failure("El perfil no coincide o alteró la suscripción") }
    updated.items.removeSubrange(1...)
    local = updated
    try replica.stage(local)
    guard replica.pending.isEmpty else { throw Failure("Se publicaron cambios privados") }
    if !returning {
      local.items[0].title = "Viaje B"
      local.items[0].local.annotation = "privado-B"
      local.preferences?.firstWeekday = 1
      local.templates[0].title = "Plantilla B"
      local.filters = [:]
    }
  }
  if !returning {
    try replica.stage(local)
    let change = try replica.prepare(local.items[0].id)
    _ = try await client.write(
      account: account, object: change.id, operation: change.operation,
      expected: change.expected, payload: change.payload)
    let changes = try await client.changes(account: account, cursor: replica.cursor)
    try replica.accept(JSONDecoder().decode(ChangePage.self, from: changes), into: &local)
  }
  guard replica.cursor == (sending ? 1 : 2), replica.pending.isEmpty else {
    throw Failure("Revisión incorrecta")
  }
  try Store(localURL).commit(local)
  let persisted = try Store(localURL).load()
  guard persisted == local else { throw Failure("El perfil no sobrevivió al reinicio") }
  if !returning {
    try PrivateProfile(persisted).publish(profile, secret: secret, expected: previous?.revision)
    try JSONEncoder().encode(replica).write(to: replicaURL)
  }
  print(phase, "· perfil privado y calendario compartido independientes, revisión", replica.cursor)
}

do {
  try await checkProfile()
} catch {
  print(error)
  exit(1)
}
