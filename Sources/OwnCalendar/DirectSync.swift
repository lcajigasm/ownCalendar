// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import Providers
import Storage
import SwiftUI
import Sync

extension AgendaState {
  func saveAccounts(_ next: [UUID: Replica]) throws {
    guard let store, !recovering else { throw Failure("Almacén en recuperación") }
    try store.saveReplicas(JSONEncoder().encode(next))
    replicas = next
  }
  func attachOrigin(url: URL, key: String, group: String, renew: UUID?) async throws {
    let client = try SyncOrigin(url: url, key: key)
    let account = try await client.authorize()
    guard agenda.localGroups.contains(group), !recovering else {
      throw Failure("El calendario ya no está disponible")
    }
    let id = renew ?? UUID()
    if let renew {
      guard let old = replicas[renew], old.account == account, old.group == group,
        !runningSync.contains(renew)
      else { throw Failure("La clave no pertenece a esta cuenta o hay una operación en curso") }
    } else {
      guard !replicas.values.contains(where: { $0.group == group || $0.account == account }) else {
        throw Failure("Cuenta o calendario ya vinculado")
      }
    }
    var replica = replicas[id] ?? Replica(id: id, account: account, group: group)
    try replica.stage(agenda)
    replica.retry = .distantPast
    replica.paused = false
    replica.issue = nil
    let credential = Secret(url: url, user: "", password: key)
    if renew != nil {
      try credential.replace(id)
    } else {
      try credential.store(id)
    }
    var next = replicas
    next[id] = replica
    do { try saveAccounts(next) } catch {
      if renew == nil { try? Secret.remove(id) }
      throw error
    }
    clients[id] = client
    await sync(id, manual: true)
  }
  func detach(_ id: UUID) throws {
    guard !runningSync.contains(id) else { throw Failure("Espera al final de la operación") }
    var next = replicas
    next[id] = nil
    try saveAccounts(next)
    watches.removeValue(forKey: id)?.cancel()
    clearShared(id)
    clients[id] = nil
    try Secret.remove(id)
  }
  func modifyReplica(_ id: UUID, _ body: (inout Replica) -> Void) {
    guard var value = replicas[id] else { return }
    body(&value)
    if value.paused {
      clearShared(id)
      watches.removeValue(forKey: id)?.cancel()
    }
    var next = replicas
    next[id] = value
    do { try saveAccounts(next) } catch { self.error = error.localizedDescription }
  }
  func sync(_ id: UUID, manual: Bool = false) async {
    guard !smoke, !recovering, !runningSync.contains(id), let initial = replicas[id],
      !initial.paused,
      manual || initial.retry <= Date()
    else { return }
    watches.removeValue(forKey: id)?.cancel()
    runningSync.insert(id)
    defer { runningSync.remove(id) }
    var object: UUID?
    do {
      let client: SyncOrigin
      if let existing = clients[id] {
        client = existing
      } else {
        let secret = try Secret.read(id)
        client = try SyncOrigin(url: secret.url, key: secret.password)
        clients[id] = client
      }
      var quota = 40
      while quota > 0 {
        guard let current = replicas[id], !current.paused else { return }
        let data = try await client.changes(account: current.account, cursor: current.cursor)
        quota -= 1
        guard var fresh = replicas[id], !fresh.paused, fresh.cursor == current.cursor else {
          return
        }
        let page = try JSONDecoder().decode(ChangePage.self, from: data)
        if !page.changes.isEmpty || fresh.rebuildingCache {
          var next = agenda
          try fresh.accept(page, into: &next)
          guard update(next, history: false, replica: fresh) else {
            throw Failure("No se pudo confirmar la página")
          }
        } else if page.more || page.cursor != current.cursor {
          throw Failure("Respuesta de cursor incorrecta")
        }
        if page.more { continue }
        guard var latest = replicas[id], !latest.paused else { return }
        let jobs = latest.pending.values.filter { !$0.conflict && $0.error == nil }.sorted {
          $0.id.uuidString < $1.id.uuidString
        }
        if jobs.isEmpty {
          modifyReplica(id) { $0.succeeded() }
          listen(id, client: client)
          return
        }
        for job in jobs.prefix(min(10, quota)) {
          guard let active = replicas[id], !active.paused else { return }
          latest = active
          guard latest.pending[job.id]?.operation == job.operation else { continue }
          object = job.id
          let write = try latest.prepare(job.id)
          var checkpoints = replicas
          checkpoints[id] = latest
          try saveAccounts(checkpoints)
          quota -= 1
          _ = try await client.write(
            account: latest.account, object: write.id, operation: write.operation,
            expected: write.expected, payload: write.payload)
          object = nil
        }
      }
      modifyReplica(id) { $0.retry = Date().addingTimeInterval(60) }
    } catch {
      let response = error as? OriginError
      let message =
        response?.localizedDescription
        ?? (error is Failure
          ? error.localizedDescription : "Error de conexión o respuesta no válida")
      modifyReplica(id) { account in
        if let object, let status = response?.status, [400, 409, 413].contains(status) {
          account.rejected(object)
        }
        if response?.status == 401 || response?.status == 410 { account.paused = true }
        account.fail(
          message, after: response?.delay ?? 0, object: response?.status == 413 ? object : nil)
      }
    }
  }
  func resolveRemote(_ id: UUID, _ object: UUID, local: Bool, copy: Bool) {
    guard var replica = replicas[id], !runningSync.contains(id) else { return }
    do {
      var next = agenda
      try replica.resolve(object, keepLocal: local, copy: copy, agenda: &next)
      _ = update(next, replica: replica)
    } catch { self.error = error.localizedDescription }
  }
  private func listen(_ id: UUID, client: SyncOrigin) {
    watches[id] = Task { [weak self] in
      while !Task.isCancelled, let current = self?.replicas[id], !current.paused {
        do {
          let changed = try await client.watch(account: current.account, cursor: current.cursor)
          guard !Task.isCancelled else { return }
          if changed {
            self?.watches[id] = nil
            await self?.sync(id, manual: true)
            return
          }
          try await Task.sleep(for: .seconds(1))
        } catch {
          if !Task.isCancelled, let response = error as? OriginError, response.status == 429 {
            self?.modifyReplica(id) { $0.fail("Cuota temporal agotada", after: response.delay) }
          }
          return
        }
      }
    }
  }
  func pollAccounts() {
    guard !smoke, !recovering else { return }
    for id in replicas.keys { Task { await sync(id) } }
  }
}

struct DirectSyncPanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState private var address = ""
  @LocalState private var key = ""
  @LocalState private var group = "Personal"
  @LocalState private var renewing: UUID?
  @LocalState private var sharing: Replica?
  @LocalState private var removing: UUID?
  @LocalState private var issue = ""
  @LocalState private var connecting = false
  @LocalState private var discovery = LocalDiscovery()
  @LocalState private var results: [URL] = []
  @LocalState private var searching = false
  @LocalState private var searchTimer: Task<Void, Never>?
  private func stopSearch() {
    searchTimer?.cancel()
    searchTimer = nil
    discovery.stop()
    searching = false
  }
  private func findServers() {
    guard !smoke else { return }
    stopSearch()
    results = []
    issue = ""
    searching = true
    do {
      try discovery.start { urls, failed in
        if failed {
          issue = "Revisa el permiso de red local en Ajustes del Sistema."
          results = []
          searching = false
        } else {
          results = urls
        }
      }
      searchTimer = Task {
        do { try await Task.sleep(for: .seconds(20)) } catch { return }
        guard searching else { return }
        stopSearch()
        if results.isEmpty { issue = "No se encontraron servidores locales." }
      }
    } catch {
      searching = false
      issue = error.localizedDescription
    }
  }
  @ViewBuilder private var localSearch: some View {
    HStack {
      if searching {
        ProgressView().controlSize(.small)
        Button("Detener búsqueda") { stopSearch() }
      } else {
        Button("Buscar en la red local") { findServers() }
      }
      if !results.isEmpty {
        Menu("Servidores · \(results.count)") {
          ForEach(results, id: \.self) { server in
            Button(server.absoluteString) {
              key = ""
              address = server.absoluteString
              stopSearch()
              results = []
              issue =
                "Comprueba el nombre del servidor con su administrador antes de introducir la clave."
            }
          }
        }.fixedSize()
      }
      Text("Bonjour · Confirma la dirección HTTPS antes de vincular.").font(.caption)
    }.disabled(connecting)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Sincronización directa · ownCalendar").font(.title2)
      Text(
        "Cada cuenta comparte un calendario local completo, incluidas citas privadas, notas y asistentes. Los adjuntos y anotaciones locales permanecen en el Mac. Los borrados también se propagan."
      )
      localSearch
      HStack {
        TextField("URL del servidor", text: $address)
        SecureField("Clave de cuenta", text: $key)
        Picker("Calendario", selection: $group) {
          ForEach(state.agenda.localGroups, id: \.self) { Text($0) }
        }.disabled(renewing != nil)
      }
      HStack {
        Button(renewing == nil ? "Vincular y sincronizar" : "Renovar y sincronizar") {
          guard let url = URL(string: address) else { return }
          stopSearch()
          connecting = true
          Task {
            defer { connecting = false }
            do {
              try await state.attachOrigin(url: url, key: key, group: group, renew: renewing)
              key = ""
              address = ""
              renewing = nil
              issue = ""
            } catch {
              issue =
                error is URLError ? "No se pudo conectar al servidor" : error.localizedDescription
            }
          }
        }.disabled(connecting || key.isEmpty || address.isEmpty)
        if renewing != nil {
          Button("Cancelar renovación") {
            renewing = nil
            key = ""
            address = ""
          }
        }
      }
      Text(issue).foregroundStyle(.red)
      List(state.replicas.values.sorted { $0.group < $1.group }) { account in
        VStack(alignment: .leading, spacing: 6) {
          let busy = state.runningSync.contains(account.id)
          Text(account.group + " · " + String(account.account.uuidString.prefix(8))).bold()
          Text(
            "\(account.pending.count) pendientes · revisión \(account.cursor) · "
              + (account.last?.formatted() ?? "Sin sincronizar"))
          Button("Compartir y suscribirse…") { sharing = account }.disabled(account.paused)
          if account.rebuildingCache { Text("Reconstruyendo caché…") }
          if let error = account.issue { Text(error).foregroundStyle(.red) }
          if !account.paused && !busy {
            Text("Próximo intento: " + account.retry.formatted()).font(.caption)
          }
          HStack {
            Button(account.paused ? "Reanudar" : "Pausar") {
              state.modifyReplica(account.id) {
                $0.paused.toggle()
                $0.retry = .distantPast
              }
            }
            Button(busy ? "Sincronizando…" : "Sincronizar") {
              Task { await state.sync(account.id, manual: true) }
            }.disabled(busy || account.paused)
            Button("Reconstruir caché") {
              state.modifyReplica(account.id) {
                $0.rebuild()
                $0.paused = false
              }
              Task { await state.sync(account.id, manual: true) }
            }.disabled(busy)
            Button("Renovar clave") {
              group = account.group
              renewing = account.id
              key = ""
              address = (try? Secret.read(account.id).url.absoluteString) ?? ""
            }.disabled(busy)
            Button("Desvincular") { removing = account.id }.disabled(busy)
          }
          ForEach(account.pending.values.sorted { $0.id.uuidString < $1.id.uuidString }) { job in
            let local = state.agenda.items.first { $0.id == job.id }
            Text((local?.title ?? "Eliminar") + " · " + (job.error ?? "Pendiente"))
            if job.conflict {
              Text("Servidor: " + (account.base[job.id]?.title ?? "Eliminado"))
              HStack {
                Button("Usar Mac") {
                  state.resolveRemote(account.id, job.id, local: true, copy: false)
                }
                Button("Usar servidor") {
                  state.resolveRemote(account.id, job.id, local: false, copy: false)
                }
                Button("Conservar copia") {
                  state.resolveRemote(account.id, job.id, local: true, copy: true)
                }
              }.disabled(busy)
            } else if job.error != nil {
              Button("Reintentar") {
                state.modifyReplica(account.id) { $0.retryItem(job.id) }
                Task { await state.sync(account.id, manual: true) }
              }.disabled(busy || account.paused)
            }
          }
        }.padding(6).buttonStyle(.bordered)
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(20).frame(width: 760, height: 570)
      .onDisappear { stopSearch() }
      .sheet(item: $sharing) { SharingPanel(replica: $0) }
      .confirmationDialog(
        "Se conservarán los elementos locales y se retirará la cola de esta cuenta.",
        isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
        presenting: removing
      ) { id in
        Button("Desvincular", role: .destructive) {
          do { try state.detach(id) } catch { issue = error.localizedDescription }
        }
      }
  }
}
