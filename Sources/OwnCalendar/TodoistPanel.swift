// SPDX-License-Identifier: MPL-2.0
import Domain
import Providers
import SwiftUI

@MainActor final class TodoistSession: ObservableObject {
  @Published private(set) var board: TodoistBoard?
  @Published private(set) var busy = false
  @Published private(set) var needsRefresh = false
  @Published private(set) var pending = false
  @Published var message = ""
  @Published private(set) var review: String?
  private var token = ""
  private let client = TodoistClient(
    file: URL.applicationSupportDirectory.appending(path: "ownCalendar/todoist-operation.json"))
  #if DEBUG && SWIFT_PACKAGE
    func preview() async throws {
      guard smoke else { return }
      let sample = TodoistClient(
        file: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      ) { _ in
        (
          200,
          Data(
            """
            {"full_sync":true,"user":{"id":"demo"},"projects":[{"id":"p","name":"Estudio"},{"id":"h","name":"Casa"}],
            "sections":[{"id":"s","project_id":"p","name":"Diseño"}],
            "items":[
              {"id":"1","project_id":"p","section_id":"s","content":"Preparar los bocetos","labels":["equipo"],"priority":4,"due":{"date":"2026-12-17","string":"17 dic"}},
              {"id":"2","project_id":"p","section_id":"s","content":"Revisar el prototipo","labels":["diseño"],"priority":3,"due":{"date":"2026-12-18","string":"cada viernes","is_recurring":true}},
              {"id":"3","project_id":"p","content":"Enviar el presupuesto","labels":[],"priority":2},
              {"id":"4","project_id":"h","content":"Comprar pan","labels":["compras"],"priority":1,"due":{"date":"2026-12-16","string":"16 dic"}}
            ]}
            """.utf8)
        )
      }
      board = try await sample.read(token: "demo")
    }
  #endif
  func disconnect(_ state: AgendaState) {
    guard !busy else { return }
    board = nil
    needsRefresh = false
    state.todoistSource = nil
    token = ""
    pending = false
    review = nil
    message = ""
  }
  func run(
    _ state: AgendaState, connect: String? = nil, action: TodoistChange? = nil, retry: Bool = false,
    discard: Bool = false
  ) async -> Bool {
    guard !busy, !smoke else { return false }
    busy = true
    defer { busy = false }
    message = ""
    do {
      let result: TodoistBoard
      if discard {
        guard let board else { return false }
        try await client.discard(account: board.account)
        review = nil
        pending = false
        return true
      }
      if let connect { token = connect }
      if let board, action != nil || retry {
        result = try await client.apply(action, account: board.account, token: token)
      } else {
        result = try await client.read(token: token)
      }
      board = result
      needsRefresh = false
      pending = await client.hasPending()
      review = try? await client.review(account: self.board?.account ?? "")
      state.todoistSource = ReadOnlySource(result.datedItems(), origin: "Todoist", updated: Date())
      return true
    } catch TodoistFailure.acceptedWithoutRefresh {
      pending = false
      review = nil
      needsRefresh = true
      message = "Cambio aceptado por Todoist. Actualiza la lista antes de continuar."
      return true
    } catch {
      pending = await client.hasPending()
      review = try? await client.review(account: self.board?.account ?? "")
      if board == nil { token = "" }
      message =
        error is Failure
        ? error.localizedDescription
        : "Sin respuesta válida de Todoist. Comprueba el token y vuelve a actualizar."
      return false
    }
  }
}

struct TodoistPanel: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var model: TodoistSession
  @LocalState private var token = ""
  @LocalState private var project: String?
  @LocalState private var section: String?
  @LocalState private var title = ""
  @LocalState private var priority = 1
  @LocalState private var editing: TodoistTask?
  @LocalState private var completing: TodoistTask?
  @LocalState private var confirmDiscard = false
  @LocalState private var confirmRetry = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Todoist").font(.title2.bold())
      if let board = model.board {
        HStack {
          Text("Tareas activas · \(board.tasks.count)")
          Spacer()
          Button("Actualizar") { Task { _ = await model.run(state) } }
          Button("Desconectar") {
            model.disconnect(state)
            reset()
          }
        }
        if model.pending {
          Text(
            "Envío pendiente. Comprueba la tarea en Todoist antes de actuar. Reintentar usa la misma operación."
          )
          HStack {
            Text(model.review ?? "Reconecta la cuenta original").lineLimit(2)
            Button("Reintentar…") { confirmRetry = true }
            Button("Descartar envío…") { confirmDiscard = true }
          }.disabled(model.review == nil)
        }
        browser(board).disabled(model.needsRefresh)
      } else {
        Text(
          "Usa tu token personal de Todoist. Solo se conserva en memoria durante esta sesión. Las tareas con fecha aparecerán en tu agenda. Las tareas sin fecha se consultan aquí."
        )
        SecureField("Token personal", text: $token)
        Text(
          "Crear, cambiar el título o completar una tarea modifica tu cuenta de Todoist. La operación pendiente se guarda en este Mac hasta recibir confirmación."
        )
        Button("Conectar y leer tareas") {
          Task {
            if await model.run(state, connect: token) { reset() }
            token = ""
          }
        }.disabled(token.isEmpty)
      }
      if !model.message.isEmpty { Text(model.message).foregroundStyle(.secondary) }
      HStack {
        if model.busy { ProgressView().controlSize(.small) }
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
    }.padding(24).frame(width: 650).disabled(model.busy).interactiveDismissDisabled(model.busy)
      .confirmationDialog(
        "¿Completar la tarea en Todoist? También puede afectar a subtareas o avanzar la serie.",
        isPresented: Binding(get: { completing != nil }, set: { if !$0 { completing = nil } }),
        presenting: completing
      ) { item in
        Button("Completar") { send(.close(item)) }
      } message: { item in
        Text(item.content)
      }
      .confirmationDialog(
        "¿Eliminar el intento local? No se deshará ningún cambio remoto.",
        isPresented: $confirmDiscard
      ) {
        Button("Descartar", role: .destructive) {
          Task { _ = await model.run(state, discard: true) }
        }
      }
      .confirmationDialog(
        "¿Reenviar la operación pendiente a la cuenta original?", isPresented: $confirmRetry
      ) { Button("Reintentar") { Task { if await model.run(state, retry: true) { reset() } } } }
  }
  private func reset() {
    editing = nil
    title = ""
    priority = 1
    project = model.board?.projects.first?.id
    section = nil
  }
  private func send(_ change: TodoistChange) {
    Task {
      if await model.run(state, action: change) || model.pending {
        editing = nil
        title = ""
      }
    }
  }
  @ViewBuilder private func browser(_ board: TodoistBoard) -> some View {
    HStack {
      Picker("Proyecto", selection: $project) {
        Text("Todos").tag(nil as String?)
        ForEach(board.projects) { Text($0.name).tag(Optional($0.id)) }
      }.onChange(of: project) { _, _ in section = nil }
      Picker("Sección", selection: $section) {
        Text("Todas").tag(nil as String?)
        ForEach(board.sections.filter { $0.projectId == project }) {
          Text($0.name).tag(Optional($0.id))
        }
      }.disabled(project == nil)
    }.disabled(editing != nil)
    HStack {
      TextField(
        editing == nil ? "Nueva tarea en el proyecto seleccionado" : "Nuevo título", text: $title)
      if let editing {
        Button("Renombrar en Todoist") { send(.rename(editing, title)) }
        Button("Cancelar") {
          self.editing = nil
          title = ""
        }
      } else {
        Picker("Prioridad", selection: $priority) { forEachPriority }.labelsHidden().frame(
          width: 70)
        Button("Crear en Todoist") {
          if let project {
            send(.add(project: project, section: section, title: title, priority: priority))
          }
        }.disabled(project == nil)
      }
    }.disabled(model.pending)
    List(
      board.tasks.filter {
        (project == nil || $0.projectId == project) && (section == nil || $0.sectionId == section)
      }
    ) { item in
      HStack {
        VStack(alignment: .leading) {
          Text(item.content)
          Text(detail(item, board)).font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Button("Editar") {
          editing = item
          title = item.content
        }
        Button("Completar…") { completing = item }
      }.buttonStyle(.borderless).disabled(model.pending || editing != nil)
    }.frame(height: 310)
  }
  private var forEachPriority: some View {
    ForEach(1...4, id: \.self) { value in Text("P" + String(value)).tag(5 - value) }
  }
  private func detail(_ item: TodoistTask, _ board: TodoistBoard) -> String {
    let project = board.projects.first { $0.id == item.projectId }?.name
    let section = board.sections.first { $0.id == item.sectionId }?.name
    let date = item.due.map { ($0.isRecurring == true ? "↻ " : "") + ($0.string ?? $0.date) }
    let labels = item.labels.map { "@" + $0 }
    let fields: [String?] = [project, section, "P" + String(5 - item.priority), date]
    return (fields.compactMap { $0 } + labels).joined(separator: " · ")
  }
}
