// SPDX-License-Identifier: MPL-2.0
import AppIntents
import SwiftUI
import WidgetKit

struct Snapshot: Decodable {
  let version: Int
  let options: [SavedSet]
  let items: [Summary]
  static func load() -> Snapshot? {
    guard
      let folder = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: "group.dev.owncalendar.mac")
    else { return nil }
    return load(from: folder)
  }
  static func load(from folder: URL) -> Snapshot? {
    guard let data = try? Data(contentsOf: folder.appending(path: "summary.json"))
    else { return nil }
    guard let snapshot = try? JSONDecoder().decode(Self.self, from: data),
      snapshot.version == 2, snapshot.items.count <= 200,
      snapshot.items.allSatisfy({ $0.valid })
    else { return nil }
    return snapshot
  }
}
struct SavedSet: AppEntity, Decodable {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Conjunto"
  static var defaultQuery = SetQuery()
  let id: UUID
  let name: String
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}
struct SetQuery: EntityQuery {
  func entities(for identifiers: [UUID]) async throws -> [SavedSet] {
    (Snapshot.load()?.options ?? []).filter { identifiers.contains($0.id) }
  }
  func suggestedEntities() async throws -> [SavedSet] { Snapshot.load()?.options ?? [] }
}
struct Options: WidgetConfigurationIntent {
  @Parameter(title: "Conjunto guardado") var selected: SavedSet?
  static var title: LocalizedStringResource = "Calendarios"
  @Parameter(title: "Filtro adicional de calendarios separados por comas", default: "") var groups:
    String
}
struct Summary: Decodable {
  let meeting: Bool
  let sets: [UUID]
  var occurrence: String {
    (id ?? "busy") + "/" + String(start.timeIntervalSince1970) + "/"
      + String(end.timeIntervalSince1970)
  }
  var valid: Bool {
    guard start < end else { return false }
    if let id { return UUID(uuidString: id) != nil }
    return title == "Ocupado" && group.isEmpty && sets.isEmpty && !meeting && !task
  }
  let id: String?, title: String, group: String, start: Date, end: Date, task: Bool
}
struct Entry: TimelineEntry {
  let date: Date
  let items: [Summary]
  func rows(_ kind: String) -> [Summary] {
    items.filter { kind == "Agenda" || (kind == "Tareas" ? $0.task : $0.meeting) }
  }
}
struct Provider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> Entry { Entry(date: Date(), items: []) }
  func snapshot(for configuration: Options, in context: Context) async -> Entry {
    read(configuration)
  }
  func timeline(for configuration: Options, in context: Context) async -> Timeline<Entry> {
    let now = Date()
    let next = Calendar.current.date(
      byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
    return Timeline(
      entries: [read(configuration)], policy: .after(min(next, now.addingTimeInterval(900))))
  }
  func read(_ configuration: Options) -> Entry {
    Self.entry(
      snapshot: Snapshot.load(), now: Date(), selected: configuration.selected?.id,
      filter: configuration.groups)
  }
  static func entry(snapshot: Snapshot?, now: Date, selected: UUID?, filter: String) -> Entry {
    let groups = filter.split(separator: ",").map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    guard let snapshot else { return Entry(date: now, items: []) }
    let visible = snapshot.items.filter { item in
      item.end > now && (groups.isEmpty || groups.contains(item.group))
        && (selected.map { item.sets.contains($0) } ?? true)
    }
    return Entry(date: now, items: visible)
  }
}
enum WidgetLinks {
  static func new(_ kind: String) -> URL {
    URL(
      string: kind == "Tareas"
        ? "owncalendar://new?text=Tarea%3A%20Nueva%20tarea" : "owncalendar://new?text=Cita")!
  }
  static func day(_ date: Date) -> URL {
    let c = Calendar(identifier: .gregorian)
    let iso = String(
      format: "%04d-%02d-%02d", c.component(.year, from: date), c.component(.month, from: date),
      c.component(.day, from: date))
    return URL(string: "owncalendar://day?date=" + iso)!
  }
  static func item(_ row: Summary) -> URL {
    guard let id = row.id else { return day(row.start) }
    return URL(string: "owncalendar://item?id=" + id)!
  }
}
struct Face: View {
  let entry: Entry
  let kind: String
  @Environment(\.widgetFamily) var family
  var body: some View {
    let c = Calendar.current
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(entry.date, format: .dateTime.weekday().day().month()).font(.headline)
        Spacer()
        Link(destination: WidgetLinks.new(kind)) {
          Image(systemName: "plus.circle").accessibilityLabel(
            kind == "Tareas" ? "Nueva tarea" : "Nueva cita")
        }
      }
      if kind == "Fecha" {
        Text(entry.date, format: .dateTime.day()).font(.system(size: 56, weight: .bold))
      } else if kind == "Mes" {
        let first = c.dateInterval(of: .month, for: entry.date)!.start
        let padding = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 1
        ) {
          ForEach(0..<(padding + c.range(of: .day, in: .month, for: first)!.count), id: \.self) {
            index in
            if index < padding {
              Color.clear
            } else {
              let day = c.date(byAdding: .day, value: index - padding, to: first)!
              Link(destination: WidgetLinks.day(day)) {
                let current = c.isDate(day, inSameDayAs: entry.date)
                Text(String(index - padding + 1)).font(.caption2).fontWeight(
                  current ? .heavy : .regular
                ).underline(current).foregroundStyle(.primary)
              }.accessibilityLabel(Text(day, format: .dateTime.weekday().day().month().year()))
                .accessibilityAddTraits(c.isDate(day, inSameDayAs: entry.date) ? .isSelected : [])
            }
          }
        }
      } else {
        let visible = entry.rows(kind)
        if visible.isEmpty { Text("Sin próximos elementos").font(.caption) }
        ForEach(
          visible.prefix(kind == "Próxima reunión" ? 1 : family == .systemLarge ? 10 : 3),
          id: \.occurrence
        ) {
          item in
          Link(destination: WidgetLinks.item(item)) {
            HStack {
              Text(item.start, format: .dateTime.day().hour().minute()).monospacedDigit()
              Text(item.title).lineLimit(1)
            }.font(.caption).privacySensitive()
          }
        }
      }
      Spacer(minLength: 0)
    }.containerBackground(.background, for: .widget)
  }
}
struct CalendarWidget: Widget {
  init() {
    name = "Agenda"
    key = "agenda"
  }
  init(name: String, key: String) {
    self.name = name
    self.key = key
  }
  let name: String
  let key: String
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "dev.owncalendar." + key, intent: Options.self, provider: Provider()
    ) { entry in Face(entry: entry, kind: name) }
    .configurationDisplayName(name).supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}
#if !SWIFT_PACKAGE && !WIDGET_GROUP_CHECK
  @main struct CalendarWidgets: WidgetBundle {
    var body: some Widget {
      CalendarWidget(name: "Fecha", key: "date")
      CalendarWidget(name: "Mes", key: "month")
      CalendarWidget(name: "Agenda", key: "agenda")
      CalendarWidget(name: "Próxima reunión", key: "next")
      CalendarWidget(name: "Tareas", key: "tasks")
    }
  }

#endif
