// SPDX-License-Identifier: MPL-2.0
import Domain
import Security
import SwiftUI

private enum Subscription {
  static var key: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "dev.owncalendar.tv.feed",
      kSecAttrAccount as String: "family",
    ]
  }

  static func read() -> String? {
    var query = key
    query[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess,
      let data = value as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }

  static func save(_ value: String?) throws {
    if let value {
      var query = key
      query[kSecValueData as String] = Data(value.utf8)
      query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else {
        throw Failure("No se pudo guardar la suscripción en el Llavero.")
      }
    } else {
      let status = SecItemDelete(key as CFDictionary)
      guard status == errSecSuccess || status == errSecItemNotFound else {
        throw Failure("No se pudo retirar la suscripción del Llavero.")
      }
    }
  }
}

private final class FeedSession: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }

  func load(_ address: String) async throws -> [Item] {
    guard let url = URL(string: address), url.scheme?.lowercased() == "https",
      url.host != nil, url.user == nil, url.password == nil
    else {
      throw Failure("Usa el enlace HTTPS directo del calendario ICS.")
    }
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForResource = 30
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("--feed-test") {
        config.protocolClasses = [TestCalendarProtocol.self]
      }
    #endif
    config.urlCache = nil
    config.httpShouldSetCookies = false
    let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let (bytes, response) = try await session.bytes(from: url)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw Failure("El servidor no entregó el calendario. Comprueba el enlace directo.")
    }
    var data = Data()
    for try await byte in bytes {
      guard data.count < 2_000_000 else { throw Failure("El calendario supera 2 MB.") }
      data.append(byte)
    }
    return try FamilySchedule.parse(data)
  }
}

@main struct FamilyTV: App {
  var body: some Scene { WindowGroup { FamilyAgenda() } }
}

private struct FamilyAgenda: View {
  @Environment(\.scenePhase) private var phase
  @State private var address = ""
  @State private var feed = Subscription.read()
  @State private var demo = false
  @State private var reveal = false
  @State private var offset = 0
  @State private var items: [Item] = []
  @State private var message = ""
  @State private var loading = false
  @State private var help = false
  @State private var reload = UUID()

  private func showExample() {
    demo = true
    address = ""
    message = "Ejemplo · datos ficticios"
    let examples = [
      (0, 9, "Desayuno en familia"), (0, 14, "Paseo por el parque"), (0, 19, "Cena"),
      (1, 10, "Biblioteca"), (1, 16, "Natación"), (3, 12, "Visita al museo"),
      (5, 17, "Clase de música"), (6, 9, "Excursión"), (8, 18, "Teatro"),
    ]
    let calendar = Calendar.current
    items = examples.compactMap { day, hour, title in
      guard let date = calendar.date(byAdding: .day, value: day, to: Date()),
        let time = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date)
      else { return nil }
      return Item(title, at: time)
    }
  }

  private var date: Date {
    Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      HStack {
        Label("ownCalendar", systemImage: "calendar").font(.title2.bold())
        Spacer()
        Button("Privacidad y ayuda") { help = true }
      }
      if feed == nil && !demo {
        Text("La semana en familia").font(.largeTitle.bold())
        Text(
          "Consulta hoy y los próximos 13 días. Usa un calendario familiar dedicado. Cualquier persona que utilice este Apple TV podrá mostrar los títulos públicos."
        )
        SecureField("Enlace HTTPS del calendario ICS", text: $address)
        HStack {
          Button("Conectar") { reload = UUID() }.disabled(address.isEmpty || loading)
          Button("Ver ejemplo") {
            showExample()
          }.disabled(loading)
        }
      } else {
        HStack {
          Text(date.formatted(date: .complete, time: .omitted)).font(.largeTitle.bold())
          Spacer()
          Text(offset == 0 ? "Hoy" : offset == 1 ? "Mañana" : "En \(offset) días")
            .font(.headline).foregroundStyle(.secondary)
        }
        FamilyWeek(offset: $offset, items: items)
        HStack {
          Button("Anterior") { offset -= 1 }.disabled(offset == 0)
          Button("Hoy") { offset = 0 }
          Button("Siguiente") { offset += 1 }.disabled(offset == 13)
          Button(reveal ? "Ocultar títulos" : "Mostrar títulos") { reveal.toggle() }
          if !demo { Button("Actualizar") { reload = UUID() }.disabled(loading) }
          Button(demo ? "Salir" : "Desconectar") {
            do {
              if !demo { try Subscription.save(nil) }
              feed = nil
              address = ""
              demo = false
              items = []
              reveal = false
              message = ""
              offset = 0
              reload = UUID()
            } catch { message = error.localizedDescription }
          }.disabled(loading)
        }
        let interval = Calendar.current.dateInterval(of: .day, for: date)!
        let visible = items.filter { $0.start < interval.end && $0.end > interval.start }
        if visible.isEmpty && !loading {
          Label("Sin citas para mostrar", systemImage: "calendar").foregroundStyle(.secondary)
        }
        ScrollView {
          LazyVStack(spacing: 16) {
            ForEach(Array(visible.enumerated()), id: \.offset) { _, item in
              HStack(spacing: 30) {
                Capsule().fill(item.allDay ? Color.orange : .mint).frame(width: 8, height: 56)
                if item.allDay {
                  Text("Todo el día").frame(width: 300, alignment: .leading)
                } else {
                  HStack {
                    Text(max(interval.start, item.start), style: .time)
                    Text("–").foregroundStyle(.secondary)
                    Text(min(interval.end, item.end), style: .time)
                  }.monospacedDigit().frame(width: 300, alignment: .leading)
                }
                Text(FamilySchedule.title(item, reveal: reveal)).font(.headline).lineLimit(1)
                Spacer()
                if !reveal || item.confidential {
                  Image(systemName: "lock.fill").foregroundStyle(.secondary)
                }
              }.padding(.horizontal, 26).padding(.vertical, 16)
                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                .accessibilityElement(children: .combine).focusable()
            }
          }.padding()
        }
      }
      if loading { ProgressView() }
      Text(message).font(.caption)
      if feed == nil && !demo { Spacer() }
    }.padding(48)
      .background(
        LinearGradient(
          colors: [Color.indigo.opacity(0.24), Color.teal.opacity(0.07), .clear],
          startPoint: .topLeading, endPoint: .bottomTrailing
        ).ignoresSafeArea()
      )
      #if targetEnvironment(simulator)
        .task {
          guard CommandLine.arguments.contains("--feed-test"), feed == nil else { return }
          let output = URL.cachesDirectory.appendingPathComponent("qa-result.txt")
          do {
            let url = "https://family.invalid/qa.ics"
            try Subscription.save(url)
            defer { try? Subscription.save(nil) }
            guard Subscription.read() == url else { throw Failure("Llavero sin suscripción") }
            let rows = try await FeedSession().load(url)
            guard rows.count == 2, rows[0].title == "Actividad",
              FamilySchedule.title(rows[0], reveal: false) == "Ocupado",
              FamilySchedule.title(rows[1], reveal: true) == "Ocupado",
              rows.allSatisfy({ $0.notes.isEmpty && $0.guests == nil })
            else {
              throw Failure("Fallo de privacidad en tvOS")
            }
            try Subscription.save(nil)
            guard Subscription.read() == nil else { throw Failure("No se eliminó el enlace.") }
            try "OK".write(to: output, atomically: true, encoding: .utf8)
          } catch {
            try? error.localizedDescription.write(to: output, atomically: true, encoding: .utf8)
          }
        }
        .onAppear {
          if CommandLine.arguments.contains("--store-sample"), feed == nil {
            showExample()
            reveal = true
            try? "OK".write(
              to: URL.cachesDirectory.appendingPathComponent("qa-result.txt"),
              atomically: true, encoding: .utf8)
          }
        }
      #endif
      .sheet(isPresented: $help) {
        VStack(alignment: .leading, spacing: 28) {
          Text("Privacidad y soporte").font(.title.bold())
          Text(
            "El enlace se guarda en el Llavero del Apple TV. Se consulta al proveedor por HTTPS al conectar, al volver a la app y cada 15 minutos en primer plano. Las citas se mantienen en memoria. Desconectar elimina el enlace guardado. Para invalidarlo, revócalo también en el proveedor."
          )
          Text(
            "No se muestran notas ni asistentes. Los eventos marcados como privados muestran solo Ocupado. El desarrollador no recibe el enlace ni el calendario."
          )
          Text("lcajigasm.github.io/ownCalendar/privacy.html · dev@cajigas.es")
          Button("Cerrar") { help = false }
        }.padding(80)
      }
      .onChange(of: phase) { _, value in
        if value != .active {
          reveal = false
          address = ""
        }
        reload = UUID()
      }
      .task(id: reload) {
        guard phase == .active, !demo else {
          loading = false
          return
        }
        repeat {
          let target = feed ?? address.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !target.isEmpty else {
            loading = false
            return
          }
          loading = true
          do {
            let result = try await FeedSession().load(target)
            try Task.checkCancellation()
            if feed == nil {
              try Subscription.save(target)
              feed = target
            }
            address = ""
            items = result
            message = "Actualizado " + Date().formatted(date: .omitted, time: .shortened)
          } catch {
            guard !Task.isCancelled else { return }
            message =
              (error as? Failure)?.localizedDescription
              ?? "No se pudo actualizar. Revisa la conexión."
            items = []
          }
          loading = false
          guard feed != nil else { return }
          do { try await Task.sleep(for: .seconds(900)) } catch { return }
        } while !Task.isCancelled
      }
  }
}

private struct FamilyWeek: View {
  @Binding var offset: Int
  let items: [Item]

  var body: some View {
    let calendar = Calendar.current
    let first = offset < 7 ? 0 : 7
    HStack(spacing: 20) {
      ForEach(first..<(first + 7), id: \.self) { day in
        if let date = calendar.date(byAdding: .day, value: day, to: Date()),
          let interval = calendar.dateInterval(of: .day, for: date)
        {
          let count = items.filter { $0.start < interval.end && $0.end > interval.start }.count
          Button {
            offset = day
          } label: {
            HStack(spacing: 12) {
              VStack(alignment: .leading, spacing: 3) {
                Text(date, format: .dateTime.weekday(.abbreviated)).font(.caption)
                Text(date, format: .dateTime.day()).font(.title3.bold())
              }
              Spacer()
              if count > 0 {
                Text("\(count)").font(.caption.bold()).padding(10)
                  .background(.primary.opacity(0.13), in: Circle())
              }
            }.padding(.horizontal, 20).padding(.vertical, 10)
              .foregroundStyle(day == offset ? Color.white : .primary)
              .background(
                day == offset ? Color.indigo : Color.primary.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 20))
          }.buttonStyle(.card)
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            .accessibilityValue("\(count) citas")
        }
      }
    }
  }
}

#if targetEnvironment(simulator)
  private final class TestCalendarProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
      guard let url = request.url, url.absoluteString == "https://family.invalid/qa.ics",
        let response = HTTPURLResponse(
          url: url, statusCode: 200, httpVersion: nil,
          headerFields: ["Content-Type": "text/calendar"])
      else {
        client?.urlProtocol(self, didFailWithError: URLError(.badURL))
        return
      }
      let now = Date()
      var regular = Item("Actividad", at: now.addingTimeInterval(3600))
      regular.notes = "No mostrar"
      var personal = Item("Cita privada", at: now.addingTimeInterval(7200))
      personal.confidential = true
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: Data(Exchange.ics([regular, personal]).utf8))
      client?.urlProtocolDidFinishLoading(self)
    }
  }
#endif
