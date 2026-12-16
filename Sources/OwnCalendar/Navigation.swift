import Automation
import Domain
import SwiftUI

struct ExternalNavigation: ViewModifier {
  @EnvironmentObject var state: AgendaState
  @Binding var period: Period
  @Binding var date: Date
  @Binding var draft: Draft?
  @Binding var query: String
  @Binding var selected: Item?
  @LocalState var address = ""
  @LocalState var subscribing = false
  func body(content: Content) -> some View {
    content.onOpenURL { url in
      do {
        switch try Navigation(url) {
        case .calendar(let file):
          let accessed = file.startAccessingSecurityScopedResource()
          defer { if accessed { file.stopAccessingSecurityScopedResource() } }
          guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size <= 10_000_000
          else { throw Failure("Archivo demasiado grande") }
          try state.importCalendar(String(contentsOf: file, encoding: .utf8))
        case .subscription(let url):
          address = url.absoluteString
          subscribing = true
        case .draft(let text): draft = Draft(row: capture(text))
        case .search(let text): query = text
        case .day(let target):
          date = target
          period = .day
        case .item(let id):
          guard let row = state.agenda.items.first(where: { $0.id == id }) else {
            throw Failure("No se encontró el elemento")
          }
          date = row.start
          selected = row
        }
      } catch { state.error = error.localizedDescription }
    }.sheet(isPresented: $subscribing) { FeedPanel(feeds: state.feeds, address: address) }
  }
}

private struct AgendaWeek: View {
  @EnvironmentObject var state: AgendaState
  let start: Date
  let calendar: Calendar
  let entries: (Range<Date>) -> [Item]
  let select: (Item) -> Void
  var body: some View {
    let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
    let rows = entries(start..<end)
    VStack(alignment: .leading, spacing: 6) {
      Text(start, format: .dateTime.weekday().day().month(.wide).year()).font(.headline)
        .accessibilityAddTraits(.isHeader)
      if rows.isEmpty { Text("Semana sin resultados").foregroundStyle(.secondary) }
      ForEach(rows, id: \.key) { row in
        if let travel = row.journey(state.estimates[row.key]), travel.end >= start {
          Label(
            "Viaje · " + travel.start.formatted() + " – "
              + travel.end.formatted(date: .omitted, time: .shortened), systemImage: "map"
          ).font(.callout).foregroundStyle(.secondary)
        }
        Button {
          select(row)
        } label: {
          HStack {
            Text(row.start, format: .dateTime.weekday().day().month().hour().minute())
              .monospacedDigit()
            Text(row.title).bold()
            Spacer()
            Text(row.group).foregroundStyle(.secondary)
          }.padding(6).contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
      Divider()
    }.padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct ContinuousAgenda: View {
  @Binding var date: Date
  let calendar: Calendar
  let entries: (Range<Date>) -> [Item]
  let select: (Item) -> Void
  @LocalState private var anchor: Date?
  @LocalState private var position: Date?
  @AccessibilityFocusState private var heading: Bool
  private func start(_ day: Date) -> Date {
    calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? calendar.startOfDay(for: day)
  }
  private func jump(_ n: Int) {
    date = calendar.date(byAdding: .day, value: n * 7, to: date) ?? date
    heading = true
  }
  var body: some View {
    let center = anchor ?? start(date)
    let weeks = (-52...52).compactMap { calendar.date(byAdding: .day, value: 7 * $0, to: center) }
    VStack {
      HStack {
        Button("Semana anterior") { jump(-1) }.keyboardShortcut(
          .upArrow, modifiers: [.command, .option])
        Text(start(date), format: .dateTime.day().month(.wide).year()).accessibilityFocused(
          $heading)
        Button("Semana siguiente") { jump(1) }.keyboardShortcut(
          .downArrow, modifiers: [.command, .option])
      }
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(weeks, id: \.self) { week in
            AgendaWeek(start: week, calendar: calendar, entries: entries, select: select).id(week)
          }
        }.scrollTargetLayout()
      }
      .scrollPosition(id: $position, anchor: .top)
      .onAppear {
        anchor = start(date)
        position = start(date)
      }
      .onChange(of: position) { _, visible in
        guard let visible, anchor != nil else { return }
        if abs(calendar.dateComponents([.day], from: center, to: visible).day ?? 0) > 280 {
          anchor = visible
        }
        if start(date) != visible { date = visible }
      }
      .onChange(of: date) { _, value in
        let target = start(value)
        if position != target {
          if !weeks.contains(target) { anchor = target }
          position = target
        }
      }
    }
  }
}
