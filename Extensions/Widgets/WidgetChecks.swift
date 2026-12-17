// SPDX-License-Identifier: MPL-2.0
#if SWIFT_PACKAGE
  import AppKit
  import Automation
  import CalendarUI
  import Domain
  import SwiftUI
  import WidgetKit

  @main struct WidgetChecks {
    @MainActor static func main() throws {
      let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: folder) }
      let file = folder.appending(path: "summary.json")
      let now = Calendar.current.date(
        from: DateComponents(year: 2026, month: 12, day: 16, hour: 8))!
      var agenda = Agenda()
      let team = CalendarSet(name: "Oficina", groups: ["Equipo"], view: "Semana")
      try agenda.saveSet(team)
      var review = Item("Revisión de diseño", at: now.addingTimeInterval(3600))
      review.conference = "https://example.invalid/SECRET"
      review.notes = "SECRET"
      review.group = "Equipo"
      agenda.save(review)
      var task = Item("Enviar propuesta", at: now.addingTimeInterval(7200))
      task.task = true
      task.group = "Equipo"
      agenda.save(task)
      var appointment = Item("SECRET", at: now.addingTimeInterval(10800))
      appointment.group = "SECRET"
      appointment.confidential = true
      appointment.guests = ["SECRET"]
      agenda.save(appointment)
      var privateTask = appointment
      privateTask.id = UUID()
      privateTask.uid = UUID().uuidString
      privateTask.task = true
      agenda.save(privateTask)
      for key in [\Item.hidden, \Item.done] {
        var excluded = Item("SECRET", at: now.addingTimeInterval(14400))
        excluded[keyPath: key] = true
        agenda.save(excluded)
      }
      guard Snapshot.load(from: folder) == nil else { throw Failure("Instantánea inesperada") }
      let data = try agenda.widgetData(now: now)
      guard try WidgetSnapshot.publish(agenda, in: folder, now: now),
        try !WidgetSnapshot.publish(agenda, in: folder, now: now),
        try Data(contentsOf: file) == data
      else { throw Failure("Publicación de widget inconsistente") }
      let text = String(decoding: data, as: UTF8.self)
      guard !text.contains("SECRET"), !text.contains(appointment.id.uuidString),
        !text.contains(privateTask.id.uuidString),
        let snapshot = Snapshot.load(from: folder), snapshot.options.map(\.id) == [team.id]
      else { throw Failure("Contenido privado o conjunto incorrecto") }
      func entry(_ id: UUID? = nil, _ groups: String = "", at date: Date? = nil) -> Entry {
        Provider.entry(snapshot: snapshot, now: date ?? now, selected: id, filter: groups)
      }
      let all = entry()
      guard all.rows("Agenda").map(\.title) == [review.title, task.title, "Ocupado"],
        all.rows("Tareas").map(\.title) == [task.title],
        all.rows("Próxima reunión").map(\.title) == [review.title],
        entry(team.id).items.count == 2, entry(team.id, " Otro, Equipo ").items.count == 2,
        entry(team.id, "Otro").items.isEmpty, entry(UUID()).items.isEmpty,
        entry(at: now.addingTimeInterval(18000)).items.isEmpty
      else { throw Failure("Filtros de widgets incorrectos") }
      guard try Navigation(WidgetLinks.new("Tareas")) == .draft("Tarea: Nueva tarea"),
        try Navigation(WidgetLinks.new("Agenda")) == .draft("Cita"),
        try Navigation(WidgetLinks.item(all.items[0])) == .item(review.id),
        all.items[2].id == nil,
        try Navigation(WidgetLinks.item(all.items[2]))
          == .day(Calendar.current.startOfDay(for: appointment.start)),
        try Navigation(WidgetLinks.day(now)) == .day(Calendar.current.startOfDay(for: now))
      else { throw Failure("Rutas de widgets incorrectas") }
      guard try WidgetSnapshot.publish(nil, in: folder, now: now),
        Snapshot.load(from: folder) == nil,
        try !WidgetSnapshot.publish(nil, in: folder, now: now)
      else { throw Failure("El widget conservó datos durante la recuperación") }
      for rejected in [
        text.replacingOccurrences(of: "Ocupado", with: "SECRET"),
        text.replacingOccurrences(of: "\"version\":2", with: "\"version\":1"),
      ] {
        try Data(rejected.utf8).write(to: file, options: .atomic)
        guard Snapshot.load(from: folder) == nil else { throw Failure("Instantánea insegura") }
      }
      let tampered = String(decoding: data, as: UTF8.self).replacingOccurrences(
        of: review.id.uuidString, with: "not a uuid")
      try Data(tampered.utf8).write(to: file, options: .atomic)
      guard Snapshot.load(from: folder) == nil else {
        throw Failure("Identificador de widget no válido")
      }
      try Data("invalid".utf8).write(to: file, options: .atomic)
      guard Snapshot.load(from: folder) == nil,
        Provider.entry(snapshot: nil, now: now, selected: nil, filter: "").items.isEmpty
      else { throw Failure("Instantánea dañada") }
      print("Widgets · datos de la app, privacidad, filtros, rutas y caducidad OK")
      if CommandLine.arguments.dropFirst().first == "--preview" {
        _ = NSApplication.shared
        let view = NSHostingView(
          rootView: Gallery(entry: all).environment(\.locale, Locale(identifier: "es_ES")))
        view.appearance = NSAppearance(named: .darkAqua)
        view.frame = NSRect(origin: .zero, size: view.fittingSize)
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
          throw Failure("Sin imagen")
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".png")
        try rep.representation(using: .png, properties: [:])!.write(to: url)
        print(url.path)
      }
    }
  }

  private struct Gallery: View {
    let entry: Entry
    var body: some View {
      VStack(spacing: 18) {
        HStack(spacing: 20) {
          tile("Fecha", width: 160)
          tile("Mes", width: 160)
          tile("Próxima reunión")
        }
        HStack(spacing: 20) {
          tile("Agenda")
          tile("Tareas")
        }
      }.padding(26).foregroundStyle(.white).background(Color(white: 0.13))
    }
    func tile(_ kind: String, width: CGFloat = 340) -> some View {
      VStack(alignment: .leading, spacing: 10) {
        Text(kind).font(.headline)
        Face(entry: entry, kind: kind).padding(14).frame(
          width: width, height: 160, alignment: .topLeading
        )
        .background(Color(white: 0.22), in: RoundedRectangle(cornerRadius: 20))
      }
    }
  }
#endif
