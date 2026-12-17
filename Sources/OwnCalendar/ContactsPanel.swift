// SPDX-License-Identifier: MPL-2.0
import Automation
import Contacts
import Domain
import SwiftUI

struct Person: Identifiable {
  let id: String, name: String
  var aliases: [String] = []
  var group = false
  var own = false
  let emails: [String]
  let dates: [(String, DateComponents)]
}
@MainActor final class Contacts: ObservableObject {
  @Published var entries: [Person] = []
  @Published var error = ""
  private let store = CNContactStore()
  func load() async {
    do {
      guard try await store.requestAccess(for: .contacts) else {
        throw Failure("Acceso a contactos denegado")
      }
      let keys: [CNKeyDescriptor] = [
        CNContactGivenNameKey as NSString, CNContactFamilyNameKey as NSString,
        CNContactEmailAddressesKey as NSString, CNContactBirthdayKey as NSString,
        CNContactDatesKey as NSString, CNContactNicknameKey as NSString,
        CNContactOrganizationNameKey as NSString,
      ]
      let me = try? store.unifiedMeContactWithKeys(toFetch: keys)
      var people = [Person]()
      try store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
        var dates = contact.dates.map { ("Aniversario", $0.value as DateComponents) }
        if let birthday = contact.birthday { dates.append(("Cumpleaños", birthday)) }
        let name = (contact.givenName + " " + contact.familyName).trimmingCharacters(
          in: .whitespaces)
        people.append(
          Person(
            id: contact.identifier,
            name: name.isEmpty
              ? (contact.organizationName.isEmpty ? contact.nickname : contact.organizationName)
              : name,
            aliases: [contact.nickname, contact.organizationName],
            own: contact.identifier == me?.identifier,
            emails: contact.emailAddresses.map { $0.value as String }, dates: dates))
      }
      for group in try store.groups(matching: nil) {
        let members = try store.unifiedContacts(
          matching: CNContact.predicateForContactsInGroup(withIdentifier: group.identifier),
          keysToFetch: keys)
        people.append(
          Person(
            id: group.identifier, name: "Grupo · " + group.name, group: true,
            emails: members.flatMap { $0.emailAddresses.map { $0.value as String } }, dates: []))
      }
      entries = people
      error = ""
    } catch {
      entries = []
      self.error = error.localizedDescription
    }
  }
  var identities: [String] { entries.first(where: { $0.own })?.emails ?? [] }
  func suggestions(_ text: String) -> [Person] {
    guard !text.isEmpty else { return [] }
    return Array(
      entries.lazy.filter {
        $0.name.localizedStandardContains(text)
          || $0.aliases.contains(where: { $0.localizedStandardContains(text) })
          || $0.emails.contains(where: { $0.localizedCaseInsensitiveContains(text) })
      }.prefix(6))
  }
}
struct ContactsPanel: View {
  @EnvironmentObject var state: AgendaState
  @ObservedObject var contacts: Contacts
  @Environment(\.dismiss) var dismiss
  @LocalState var query = ""
  @LocalState var age = false
  @LocalState var notice = true
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Personas y grupos").font(.title)
      Text(
        "Las sugerencias se calculan en este Mac. Las asociaciones elegidas guardan el identificador local en la agenda y en las copias. Solo se añade un correo al seleccionarlo."
      )
      HStack {
        Button("Leer Contactos") { Task { await contacts.load() } }
        Button("Olvidar sugerencias") { contacts.entries = [] }
      }
      Text(contacts.error)
      TextField("Nombre, empresa, alias o correo", text: $query)
      Toggle("Mostrar edad en la próxima celebración", isOn: $age)
      Toggle("Avisar la tarde anterior", isOn: $notice)
      List(contacts.suggestions(query)) { person in
        VStack(alignment: .leading) {
          Text(person.name).bold()
          if !person.group, let url = ContactLinks.busyContacts(person.emails.first ?? person.id),
            NSWorkspace.shared.urlForApplication(toOpen: url) != nil
          {
            Button("Abrir en BusyContacts") { NSWorkspace.shared.open(url) }
          }
          Text(person.emails.joined(separator: ", ")).textSelection(.enabled)
          ForEach(person.dates.indices, id: \.self) { i in
            Button("Añadir " + person.dates[i].0) { add(person, index: i) }
          }
          let related = state.agenda.items.filter { item in
            item.relates(to: person.id, emails: person.emails)
          }.sorted { $0.start > $1.start }
          ForEach(related) { item in
            Text(item.start.formatted() + " · " + item.title).foregroundStyle(.secondary)
          }
        }
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 510, height: 530)
  }
  func add(_ person: Person, index: Int) {
    let entry = person.dates[index]
    let calendar = Calendar.current
    guard let month = entry.1.month, let day = entry.1.day,
      let date = calendar.nextDate(
        after: calendar.startOfDay(for: Date()).addingTimeInterval(-1),
        matching: DateComponents(month: month, day: day, hour: 0), matchingPolicy: .strict)
    else { return }
    var row = Item(entry.0 + " · " + person.name, at: date)
    row.linkContact(person.id)
    row.uid =
      RemoteKey("contacts", "local", person.id, String(index)).identifier(original: nil).uuidString
    if age, let year = entry.1.year {
      row.title += " (\(calendar.component(.year,from:date)-year))"
      row.frequency = .once
    } else {
      row.frequency = .yearly
    }
    row.group = "Aniversarios"
    row.allDay = true
    row.end = calendar.date(byAdding: .day, value: 1, to: date)!
    row.busy = false
    row.alert = notice ? 360 : -1
    row.confidential = true
    state.edit { agenda in
      if let old = agenda.items.first(where: {
        $0.uid == row.uid || $0.uid == "contact-" + person.id + "-" + String(index)
      }) {
        row.id = old.id
      }
      agenda.save(row)
    }
  }
}
