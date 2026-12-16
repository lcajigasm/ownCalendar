import Domain
import Providers
import Security
import SwiftUI

struct Feed: Codable, Identifiable {
  var id = UUID()
  var name: String
  var minutes: Int
  var catalogID: String?
  var revisions: [String: DAVRevision]?
  var isDAV: Bool { revisions != nil }
  var coverage: String? {
    guard catalogID != nil, let first = items.map(\.start).min(), let last = items.map(\.end).max()
    else { return nil }
    return (last < Date() ? "Sin fechas futuras · " : "")
      + first.formatted(date: .abbreviated, time: .omitted) + " – "
      + last.formatted(date: .abbreviated, time: .omitted)
  }
  var etag: String?
  var modified: String?
  var last: Date?
  var items: [Item] = []
  var issue: String?
  var paused: Bool?
  var retry: Date?
  var failures: Int?
}
struct Secret: Codable {
  let url: URL
  let user: String
  let password: String
  static func query(_ id: UUID) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "dev.owncalendar.mac.feed",
      kSecAttrAccount as String: id.uuidString,
    ]
  }
  func store(_ id: UUID) throws {
    var attributes = Self.query(id)
    attributes[kSecValueData as String] = try JSONEncoder().encode(self)
    attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else {
      throw Failure("No se pudo guardar la suscripción en Llavero")
    }
  }
  func replace(_ id: UUID) throws {
    let attributes = [kSecValueData as String: try JSONEncoder().encode(self)]
    let status = SecItemUpdate(Self.query(id) as CFDictionary, attributes as CFDictionary)
    if status == errSecItemNotFound {
      try store(id)
    } else if status != errSecSuccess {
      throw Failure("No se pudo renovar la clave del Llavero")
    }
  }
  static func read(_ id: UUID) throws -> Secret {
    var q = query(id)
    q[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data
    else { throw Failure("Llavero no disponible") }
    return try JSONDecoder().decode(Secret.self, from: data)
  }
  static func remove(_ id: UUID) throws {
    let status = SecItemDelete(query(id) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw Failure("No se pudo eliminar la entrada del Llavero")
    }
  }
}
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
@MainActor final class Feeds: ObservableObject {
  @Published var entries: [Feed] = []
  @Published var error: String?
  @Published private(set) var active: Set<UUID> = []
  private let file = URL.applicationSupportDirectory.appending(path: "ownCalendar/feeds.json")
  private var locked = false
  init() {
    guard !smoke, FileManager.default.fileExists(atPath: file.path) else { return }
    do { entries = try JSONDecoder().decode([Feed].self, from: Data(contentsOf: file)) } catch {
      self.error = "No se pudo leer la caché de suscripciones"
      locked = true
    }
  }
  func save(_ values: [Feed]) throws {
    guard !locked && !smoke else { throw Failure("No se puede guardar la caché") }
    try JSONEncoder().encode(values).write(to: file, options: .atomic)
    entries = values
  }
  func add(
    _ name: String, _ address: String, _ user: String, _ password: String, _ minutes: Int,
    dav: Bool = false
  )
    async
  {
    do {
      guard var parts = URLComponents(string: address), let scheme = parts.scheme?.lowercased(),
        ["https", "webcal"].contains(scheme), parts.host != nil, parts.user == nil,
        parts.password == nil
      else { throw Failure("Usa una URL https o webcal sin credenciales") }
      parts.scheme = "https"
      guard let url = parts.url else { throw Failure("URL inválida") }
      var feed = Feed(name: name, minutes: minutes)
      if dav {
        feed.revisions = [:]
      } else if InterestCalendar.catalog.contains(where: { $0.address == url.absoluteString }) {
        guard user.isEmpty, password.isEmpty else {
          throw Failure("Los calendarios públicos no requieren credenciales")
        }
        guard !entries.contains(where: { $0.catalogID == url.absoluteString }) else {
          throw Failure("Ya existe esta suscripción")
        }
        feed.catalogID = url.absoluteString
      }
      try Secret(url: url, user: user, password: password).store(feed.id)
      do { try save(entries + [feed]) } catch {
        try? Secret.remove(feed.id)
        throw error
      }
      await refresh(feed)
    } catch { self.error = error.localizedDescription }
  }
  func remove(_ feed: Feed) {
    do {
      try Secret.remove(feed.id)
      try save(entries.filter { $0.id != feed.id })
    } catch { self.error = error.localizedDescription }
  }
  func toggle(_ feed: Feed) {
    var copy = feed
    copy.paused = feed.paused != true
    do { try save(entries.map { $0.id == feed.id ? copy : $0 }) } catch {
      self.error = error.localizedDescription
    }
  }
  func refresh(_ feed: Feed, rebuild: Bool = false) async {
    guard entries.contains(where: { $0.id == feed.id && $0.paused != true }) else { return }
    guard active.insert(feed.id).inserted else { return }
    defer { active.remove(feed.id) }
    var updated = feed
    do {
      let secret = try Secret.read(feed.id)
      if feed.isDAV {
        let client = try CalDAV(url: secret.url, user: secret.user, password: secret.password)
        let result = try await client.read(
          id: feed.id, name: feed.name, previous: rebuild ? [] : feed.items,
          revisions: rebuild ? [:] : feed.revisions ?? [:])
        updated.items = result.items
        updated.revisions = result.revisions
      } else {
        let request = Subscription.request(
          url: secret.url, user: secret.user, password: secret.password,
          etag: rebuild ? nil : feed.etag,
          modified: rebuild ? nil : feed.modified)
        let session = URLSession(
          configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, [200, 304].contains(http.statusCode) else {
          throw Failure("El servidor no ha aceptado la consulta")
        }
        if http.statusCode == 200 {
          var data = Data()
          for try await byte in bytes {
            guard data.count < 10_000_000 else { throw Failure("Calendario demasiado grande") }
            data.append(byte)
          }
          let contents = data
          updated.items = try await Task.detached {
            try Subscription.materialize(contents, id: feed.id, name: feed.name)
          }.value
          updated.etag = http.value(forHTTPHeaderField: "ETag")
          updated.modified = http.value(forHTTPHeaderField: "Last-Modified")
        }
      }
      updated.issue = nil
      updated.retry = nil
      updated.failures = 0
      updated.last = Date()
    } catch {
      updated.failures = min(10, (feed.failures ?? 0) + 1)
      updated.retry = Date().addingTimeInterval(Subscription.delay(updated.failures ?? 1))
      updated.issue =
        feed.isDAV
        ? "Sin actualizar. Comprueba la colección CalDAV y los permisos."
        : "Sin actualizar. Comprueba URL, permisos y formato ICS."
    }
    guard entries.contains(where: { $0.id == feed.id && $0.paused != true }) else { return }
    do { try save(entries.map { $0.id == feed.id ? updated : $0 }) } catch {
      self.error = error.localizedDescription
    }
  }
  func poll() async {
    while !Task.isCancelled {
      for feed in entries
      where feed.paused != true
        && (feed.retry.map { $0 <= Date() }
          ?? (Date().timeIntervalSince(feed.last ?? .distantPast) >= Double(feed.minutes) * 60))
      {
        await refresh(feed)
      }
      do { try await Task.sleep(for: .seconds(60)) } catch { return }
    }
  }
}
struct FeedPanel: View {
  @ObservedObject var feeds: Feeds
  @Environment(\.dismiss) var dismiss
  @LocalState var name = ""
  @LocalState var address = ""
  @LocalState var user = ""
  @LocalState var password = ""
  @LocalState var minutes = 60
  @LocalState var dav = false
  @LocalState private var loading = false
  @LocalState private var options: [DAVCollection] = []
  @LocalState private var selected: URL?
  private func discover() {
    guard !loading, let url = URL(string: address), url.scheme == "https" else {
      feeds.error = "Usa una dirección HTTPS"
      return
    }
    loading = true
    feeds.error = nil
    options = []
    selected = nil
    Task {
      defer { loading = false }
      do {
        let found = try await CalDAV(url: url, user: user, password: password).discover()
        options = found
        selected = found.first?.id
        if name.isEmpty { name = found.first?.name ?? "" }
      } catch {
        feeds.error =
          "No se pudo descubrir CalDAV. Comprueba la dirección HTTPS, la cuenta y los permisos."
      }
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Suscripciones de solo lectura").font(.title)
      Text(
        "URL y credenciales en Llavero. Las alarmas externas se omiten. Quitar una suscripción solo elimina la copia local."
      ).foregroundStyle(.secondary)
      Group {
        HStack {
          Picker("Tipo", selection: $dav) {
            Text("ICS / webcal").tag(false)
            Text("CalDAV").tag(true)
          }.pickerStyle(.segmented).frame(width: 280)
          if !dav {
            Menu("Calendarios de interés") {
              ForEach(InterestCalendar.catalog) { option in
                Button(option.category + " · " + option.name) {
                  name = option.name
                  address = option.address
                  user = ""
                  password = ""
                  minutes = 1440
                }.disabled(feeds.entries.contains { $0.catalogID == option.id })
              }
            }.frame(width: 210)
            if let option = InterestCalendar.catalog.first(where: { $0.address == address }) {
              Text(URL(string: option.address)?.host ?? "").font(.caption)
            }
          } else {
            Button("Descubrir calendarios") { discover() }.disabled(address.isEmpty)
            if loading { ProgressView().controlSize(.small) }
          }
        }
        Text("En Apariencia puedes combinar coincidencias visuales sin borrar los originales.")
          .font(
            .caption)
        TextField("Nombre", text: $name)
        SecureField(
          dav ? "https://servidor/ o URL de la colección" : "https:// o webcal://", text: $address)
        HStack {
          TextField("Usuario opcional", text: $user)
          SecureField("Contraseña", text: $password)
        }
        if dav && !options.isEmpty {
          Picker("Colección", selection: $selected) {
            ForEach(options) { option in Text(option.name).tag(Optional(option.id)) }
          }.onChange(of: selected) { _, id in
            if let option = options.first(where: { $0.id == id }) { name = option.name }
          }
        }
        Stepper("Actualizar cada \(minutes) minutos", value: $minutes, in: 15...1440, step: 15)
        Button("Suscribirme") {
          Task {
            guard !loading, !dav || selected != nil else { return }
            loading = true
            defer { loading = false }
            feeds.error = nil
            await feeds.add(
              name, dav ? selected?.absoluteString ?? "" : address, user, password, minutes,
              dav: dav)
            if feeds.error == nil {
              password = ""
              address = ""
            }
          }
        }.disabled(name.isEmpty || address.isEmpty || (dav && selected == nil))
      }.disabled(loading).onChange(of: [address, user, password, String(dav)]) { _, _ in
        options = []
        selected = nil
        feeds.error = nil
      }.onChange(of: dav) { _, _ in
        name = ""
        address = ""
        user = ""
        password = ""
      }
      if let error = feeds.error { Text(error).foregroundStyle(.red) }
      List(feeds.entries) { feed in
        HStack {
          VStack(alignment: .leading) {
            Text((feed.isDAV ? "CalDAV · " : "") + feed.name)
            if let coverage = feed.coverage { Text(coverage).font(.caption) }
            Text(feed.issue ?? feed.last?.formatted() ?? "Consultando…").font(.caption)
          }
          Spacer()
          if feeds.active.contains(feed.id) { ProgressView().controlSize(.small) }
          if let retry = feed.retry { Text(retry, style: .relative).font(.caption) }
          Button(feed.paused == true ? "Reanudar" : "Pausar") { feeds.toggle(feed) }
          Menu("Sincronizar") {
            Button("Actualizar ahora") { Task { await feeds.refresh(feed) } }
            Button("Reconstruir caché") { Task { await feeds.refresh(feed, rebuild: true) } }
          }.disabled(feed.paused == true || feeds.active.contains(feed.id))
          Button("Quitar") { feeds.remove(feed) }
        }
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 700, height: 620)
  }
}
