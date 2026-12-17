// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct MeetingFields: View {
  @Binding var row: Item
  @EnvironmentObject var state: AgendaState
  let draft: Draft
  @LocalState private var subset = ""
  @LocalState private var proposedMail: OutgoingMeeting?
  func field(_ label: String, _ role: Attendee.Role) -> some View {
    TextField(
      label,
      text: Binding(
        get: {
          (row.participants ?? []).filter { $0.role == role }.map(\.address).joined(separator: ",")
        },
        set: { value in
          let previous = row.participants ?? []
          row.participants =
            previous.filter { $0.role != role }
            + value.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.map { address in
              previous.first { $0.role == role && $0.address == address }
                ?? Attendee(address, role: role)
            }
        }))
  }
  var body: some View {
    DisclosureGroup("Invitación por correo") {
      field("Organizador", .organizer)
      if !state.contacts.identities.isEmpty {
        Menu("Usar mi dirección") {
          ForEach(state.contacts.identities, id: \.self) { email in
            Button(email) {
              row.participants =
                [Attendee(email, role: .organizer)]
                + (row.participants ?? []).filter { $0.role != .organizer }
            }
          }
        }
      }
      field("Obligatorios", .required)
      field("Opcionales", .optional)
      field("Salas", .room)
      field("Recursos", .equipment)
      TextField("Comentario", text: Binding(get: { row.comment ?? "" }, set: { row.comment = $0 }))
      ForEach((row.participants ?? []).filter { $0.role != .organizer }, id: \.address) { person in
        Text(person.address + " · " + person.response)
      }
      TextField("Solo afectados (correos separados por comas)", text: $subset)
      Text(
        "El correo incluye notas y asistentes. Comprueba el remitente y confirma el envío en tu cliente. Guarda la cita para conservar la revisión."
      )
      if draft.future { Text("Guarda la nueva serie antes de convocar a sus asistentes.") }
      Group {
        HStack {
          Button("Guardar EML") { prepare(.request, export: true) }
          Button("Guardar cancelación EML") { prepare(.cancel, export: true) }
        }
        HStack {
          Button(subset.isEmpty ? "Enviar convocatoria…" : "Actualizar afectados…") {
            prepare(.request)
          }
          Button("Enviar cancelación…") { prepare(.cancel) }
        }
      }.disabled(draft.future)
    }.confirmationDialog(
      "Revisar envío",
      isPresented: Binding(get: { proposedMail != nil }, set: { if !$0 { proposedMail = nil } }),
      titleVisibility: .visible, presenting: proposedMail
    ) { mail in
      Button("Abrir correo para enviar") {
        do {
          try MailComposer.shared.compose(mail) { message in state.error = message }
          row.sequence = mail.notice.sequence
        } catch { state.error = error.localizedDescription }
      }
      Button("Volver", role: .cancel) {}
    } message: { mail in
      Text(
        mail.notice.method.rawValue + " · " + mail.notice.organizer + " → "
          + mail.recipients.joined(separator: ", "))
    }
  }
  func prepare(_ method: Domain.Method, export: Bool = false) {
    do {
      let mail = try OutgoingMeeting(
        row, method: method, affected: subset,
        occurrence: draft.single ? draft.original?.start : nil)
      if export {
        if state.write(try mail.notice.message(to: mail.recipients), name: "reunion.eml") {
          row.sequence = mail.notice.sequence
        }
      } else {
        proposedMail = mail
      }
    } catch { state.error = error.localizedDescription }
  }
}

struct InvitationsView: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState private var identity = ""
  @LocalState private var comment = ""
  @LocalState private var proposed = Date()
  @LocalState private var problem = ""
  var body: some View {
    VStack(alignment: .leading) {
      HStack {
        Text("Invitaciones").font(.title)
        Spacer()
        Button("Abrir ICS") { state.read(backup: false) }
        Button("Cerrar") { dismiss() }
      }
      Text("Comprueba el remitente en tu correo. Los archivos ICS no acreditan su identidad.")
      TextField("Mi dirección para responder", text: $identity)
      if !state.contacts.identities.isEmpty {
        Menu("Mis identidades") {
          ForEach(state.contacts.identities, id: \.self) { email in
            Button(email) { identity = email }
          }
        }
      }
      TextField("Comentario para el organizador", text: $comment)
      DatePicker("Hora alternativa", selection: $proposed)
      Text(problem).foregroundStyle(.red)
      List((state.agenda.inbox ?? []).reversed()) { notice in
        VStack(alignment: .leading) {
          Text(notice.row.title + " · " + notice.method.rawValue + " · " + notice.sender).bold()
          Text(notice.row.start.formatted() + " · " + (notice.row.comment ?? ""))
          if notice.processed {
            Text("Procesado").foregroundStyle(.secondary)
          } else {
            HStack {
              if notice.method == .request || notice.method == .counter {
                Button("Aceptar") { resolve(notice, "ACCEPTED") }
                Button("Rechazar") { resolve(notice, "DECLINED") }
                if notice.method == .request {
                  Button("Provisional") { resolve(notice, "TENTATIVE") }
                  Button("Proponer hora") { resolve(notice, "COUNTER") }
                }
              } else {
                Button("Aplicar") { resolve(notice, "") }
              }
            }.buttonStyle(.bordered)
          }
        }
      }
    }.padding().frame(width: 650, height: 480)
  }
  func resolve(_ notice: Invitation, _ answer: String) {
    do {
      var next = state.agenda
      if answer != "COUNTER" { try next.apply(notice, response: answer) }
      if notice.method == .request {
        var row = notice.row
        guard
          var me = row.participants?.first(where: {
            $0.role != .organizer && $0.address.lowercased() == identity.lowercased()
          })
        else { throw Failure("Selecciona una dirección invitada") }
        if answer == "COUNTER" {
          row.end = proposed.addingTimeInterval(row.end.timeIntervalSince(row.start))
          row.start = proposed
        } else {
          me.response = answer
        }
        row.participants = [Attendee(notice.organizer, role: .organizer), me]
        row.comment = comment
        let data = try Invitation(
          answer == "COUNTER" ? .counter : .reply, row: row, sequence: notice.sequence, stamp: ""
        ).message(to: [notice.organizer])
        guard state.write(data, name: "respuesta.eml") else { return }
      }
      if answer != "COUNTER" { _ = state.update(next) }
      problem = ""
    } catch { problem = error.localizedDescription }
  }
}
