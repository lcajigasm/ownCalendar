// SPDX-License-Identifier: MPL-2.0
import Domain
import Providers
import SwiftUI
import Sync

extension AgendaState {
  func sharedClient(_ replica: Replica) throws -> SyncOrigin {
    guard !recovering, let current = replicas[replica.id], !current.paused,
      current.account == replica.account
    else {
      throw Failure("Cuenta pausada o desvinculada")
    }
    if let client = clients[replica.id] { return client }
    let secret = try Secret.read(replica.id)
    let client = try SyncOrigin(url: secret.url, key: secret.password)
    clients[replica.id] = client
    return client
  }

  func displayShared(_ rows: [Item], grant: UUID) {
    sharedRows[grant] = ReadOnlySource(
      rows, origin: "ownCalendar · " + String(grant.uuidString.prefix(8)), updated: Date())
  }

  func clearShared(_ id: UUID) {
    for grant in Array(subscriptions.keys) where subscriptions[grant] == id {
      subscriptions[grant] = nil
      sharedRows[grant] = nil
    }
  }

  func refreshSubscriptions() async {
    guard !updatingSubscriptions, !subscriptions.isEmpty else { return }
    updatingSubscriptions = true
    defer { updatingSubscriptions = false }
    for (grant, id) in subscriptions {
      guard let replica = replicas[id], !replica.paused else {
        clearShared(id)
        continue
      }
      do {
        let client = try sharedClient(replica)
        let rows = try await client.sharedEntries(replica.account, grant: grant)
        if subscriptions[grant] == id { displayShared(rows.map(\.item), grant: grant) }
      } catch {
        sharedRows[grant] = nil
        if let status = (error as? OriginError)?.status, [401, 403].contains(status) {
          subscriptions[grant] = nil
        }
      }
    }
  }
}

struct SharingPanel: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  let replica: Replica
  @LocalState private var permissions: [CalendarGrant] = []
  @LocalState private var recipient = ""
  @LocalState private var role = "reader"
  @LocalState private var selection: UUID?
  @LocalState private var subscription = ""
  @LocalState private var published = ""
  @LocalState private var entries: [SharedEntry] = []
  @LocalState private var selectedEntry: SharedEntry?
  @LocalState private var title = ""
  @LocalState private var revoke: CalendarGrant?
  @LocalState private var issue = ""
  @LocalState private var busy = false
  private var account: UUID { replica.account }
  private var selected: CalendarGrant? { permissions.first { $0.id == selection } }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Calendarios compartidos").font(.title2.bold())
      Text("Tu cuenta · " + account.uuidString).textSelection(.enabled)
      Text(
        "Se comparten los detalles de las citas no privadas, incluidos notas y asistentes. Los lectores pueden consultar, los editores cambiar títulos y los delegados conceder lectura y edición."
      )
      HStack {
        SecureField("Código de publicación", text: $subscription)
        Button("Suscribirme") {
          perform { client in
            try await client.subscribe(account, code: subscription)
            subscription = ""
          }
        }.disabled(subscription.isEmpty)
        Button("Publicar para lectura…") {
          perform { client in published = try await client.publication(account) }
        }
      }
      if !published.isEmpty {
        Text("Código para cuentas de este servidor · " + published).textSelection(.enabled)
      }
      HStack {
        Picker("Calendario", selection: $selection) {
          Text(replica.group).tag(nil as UUID?)
          ForEach(permissions.filter { $0.recipient == account }) { grant in
            Text(grant.calendar.uuidString.prefix(8) + " · " + label(grant.role)).tag(
              Optional(grant.id))
          }
        }.onChange(of: selection) { _, _ in
          entries = []
          selectedEntry = nil
          role = "reader"
        }
        if let selected {
          Button("Consultar") {
            perform { client in
              entries = try await client.sharedEntries(account, grant: selected.id)
              selectedEntry = nil
              if state.subscriptions[selected.id] == replica.id {
                state.displayShared(entries.map(\.item), grant: selected.id)
              }
            }
          }
          Toggle(
            "Mostrar en agenda",
            isOn: Binding(
              get: { state.subscriptions[selected.id] == replica.id },
              set: { on in
                state.subscriptions[selected.id] = on ? replica.id : nil
                state.sharedRows[selected.id] = nil
                if on { Task { await state.refreshSubscriptions() } }
              }))
        }
      }
      if selected == nil || selected?.role == "delegate" {
        HStack {
          TextField("UUID de la cuenta receptora", text: $recipient)
          Picker("Permiso", selection: $role) {
            Text("Lectura").tag("reader")
            Text("Edición").tag("editor")
            if selected == nil { Text("Delegación").tag("delegate") }
          }.frame(width: 200)
          Button("Conceder") {
            guard let target = UUID(uuidString: recipient) else { return }
            perform { client in
              try await client.grant(
                account, calendar: selected?.calendar ?? account, to: target, role: role)
              recipient = ""
            }
          }.disabled(UUID(uuidString: recipient) == nil)
        }
      }
      if let selected {
        List(entries) { entry in
          HStack {
            Text(entry.item.start.formatted())
            Text(entry.item.title)
            Spacer()
            if selected.role != "reader" {
              Button("Editar título") {
                selectedEntry = entry
                title = entry.item.title
              }
            }
          }
        }
        if let entry = selectedEntry {
          HStack {
            TextField("Nuevo título", text: $title)
            Button("Guardar") {
              perform { client in
                try await client.rename(account, grant: selected.id, entry: entry, title: title)
                selectedEntry = nil
                entries = try await client.sharedEntries(account, grant: selected.id)
                await state.refreshSubscriptions()
              }
            }.disabled(title.isEmpty)
          }
        }
      }
      Text("Permisos y publicaciones").font(.headline)
      List(permissions) { grant in
        HStack {
          Text(
            grant.recipient == nil
              ? "Publicación " + grant.id.uuidString.prefix(8)
              : grant.recipient == account
                ? "Recibido de " + grant.calendar.uuidString.prefix(8)
                : "Para " + (grant.recipient?.uuidString ?? ""))
          Text(label(grant.role))
          Spacer()
          Button(grant.recipient == account ? "Dejar de seguir" : "Revocar") { revoke = grant }
        }
      }.frame(minHeight: 90)
      Text(
        "Mostrar en agenda se activa por sesión. Al revocar se retiran también los permisos derivados. Las copias ya exportadas quedan fuera de este control."
      ).font(.caption)
      if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
      HStack {
        Button("Actualizar permisos") { perform { _ in } }
        if busy { ProgressView().controlSize(.small) }
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
    }.padding(20).frame(width: 720, height: 610).disabled(busy)
      .onAppear { if !smoke { perform { _ in } } }
      .task {
        while !Task.isCancelled {
          do { try await Task.sleep(for: .seconds(30)) } catch { return }
          guard !busy, let selected else { continue }
          do {
            let client = try state.sharedClient(replica)
            let current = try await client.sharedEntries(account, grant: selected.id)
            guard !busy, selection == selected.id else { continue }
            entries = current
            if let entry = selectedEntry,
              !current.contains(where: { $0.id == entry.id && $0.version == entry.version })
            {
              selectedEntry = nil
              title = ""
            }
          } catch {
            if selection == selected.id {
              entries = []
              selectedEntry = nil
              issue = error.localizedDescription
            }
          }
        }
      }
      .confirmationDialog(
        "¿Retirar este acceso y los permisos derivados?",
        isPresented: Binding(
          get: { revoke != nil }, set: { if !$0 { revoke = nil } }), presenting: revoke
      ) { grant in
        Button("Retirar acceso", role: .destructive) {
          perform { client in
            try await client.revoke(account, grant: grant.id)
            state.sharedRows[grant.id] = nil
            state.subscriptions[grant.id] = nil
            published = ""
          }
        }
      }
  }

  private func label(_ role: String) -> String {
    ["reader": "Lectura", "editor": "Edición", "delegate": "Delegación"][role] ?? role
  }

  private func perform(_ action: @escaping @MainActor (SyncOrigin) async throws -> Void) {
    guard !busy else { return }
    busy = true
    issue = ""
    Task { @MainActor in
      defer { busy = false }
      do {
        let client = try state.sharedClient(replica)
        try await action(client)
        permissions = try await client.grants(account)
        for (grant, id) in state.subscriptions
        where id == replica.id && !permissions.contains(where: { $0.id == grant }) {
          state.sharedRows[grant] = nil
          state.subscriptions[grant] = nil
        }
        if selected == nil {
          selection = nil
          entries = []
          selectedEntry = nil
        }
      } catch {
        entries = []
        selectedEntry = nil
        issue = error.localizedDescription
      }
    }
  }
}
