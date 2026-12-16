import AppIntents
import SwiftUI
import WidgetKit

struct Snapshot: Decodable {
  let options: [SavedSet]
  let items: [Summary]
  static func load() -> Snapshot? {
    guard
      let folder = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: "group.dev.owncalendar.mac"),
      let data = try? Data(contentsOf: folder.appending(path: "summary.json"))
    else { return nil }
    return try? JSONDecoder().decode(Self.self, from: data)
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
  var occurrence: String { id + "/" + String(start.timeIntervalSince1970) }
  let id: String, title: String, group: String, start: Date, end: Date, task: Bool
}
struct Entry: TimelineEntry {
  let date: Date
  let items: [Summary]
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
    let now = Date()
    let groups = configuration.groups.split(separator: ",").map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    guard let snapshot = Snapshot.load() else { return Entry(date: now, items: []) }
    let selected = configuration.selected?.id
    let visible = snapshot.items.filter { item in
      item.end > now && (groups.isEmpty || groups.contains(item.group))
        && (selected.map { item.sets.contains($0) } ?? true)
    }
    return Entry(date: now, items: visible)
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
        Link(
          destination: URL(
            string: kind == "Tareas"
              ? "owncalendar://new?text=Tarea%3A%20Nueva%20tarea" : "owncalendar://new?text=Cita")!
        ) {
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
              Link(
                destination: URL(
                  string: "owncalendar://day?date="
                    + String(
                      format: "%04d-%02d-%02d", c.component(.year, from: day),
                      c.component(.month, from: day), c.component(.day, from: day)))!
              ) {
                Text(String(index - padding + 1)).font(.caption2).foregroundStyle(
                  c.isDateInToday(day) ? Color.accentColor : Color.primary)
              }
            }
          }
        }
      } else {
        let visible = entry.items.filter {
          kind == "Agenda" || (kind == "Tareas" ? $0.task : $0.meeting)
        }
        if visible.isEmpty { Text("Sin próximos elementos").font(.caption) }
        ForEach(
          visible.prefix(kind == "Próxima reunión" ? 1 : family == .systemLarge ? 10 : 3),
          id: \.occurrence
        ) {
          item in
          Link(destination: URL(string: "owncalendar://item?id=" + item.id)!) {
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
@main struct CalendarWidgets: WidgetBundle {
  var body: some Widget {
    CalendarWidget(name: "Fecha", key: "date")
    CalendarWidget(name: "Mes", key: "month")
    CalendarWidget(name: "Agenda", key: "agenda")
    CalendarWidget(name: "Próxima reunión", key: "next")
    CalendarWidget(name: "Tareas", key: "tasks")
  }
}
