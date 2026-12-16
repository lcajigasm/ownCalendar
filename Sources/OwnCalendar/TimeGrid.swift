import CalendarUI
import Domain
import SwiftUI

struct TimeGrid: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
  @Environment(\.colorSchemeContrast) private var contrast
  var format: ScheduleFormat { ScheduleFormat(state.agenda.preferences ?? Preferences()) }
  var axisWidth: CGFloat { (secondScale ? 2 : 1) * 64 }
  let first: Date
  let days: Int
  let rows: [Item]
  @Binding var date: Date
  @Binding var selection: Item?
  @Binding var draft: Draft?
  @AppStorage("hoursVisible") var hoursVisible = 0
  @AppStorage("hourHeight") var height = 60.0
  @AppStorage("workStarts") var workStarts = 9
  @AppStorage("workEnds") var workEnds = 18
  @AppStorage("otherZone") var otherZone = "UTC"
  @AppStorage("secondScale") var secondScale = false
  @Binding var chronological: Bool
  let c = Calendar.current
  var dates: [Date] {
    (0..<days).compactMap { c.date(byAdding: .day, value: $0, to: first) }.filter {
      days == 1 || state.agenda.preferences?.weekends != false || !c.isDateInWeekend($0)
    }
  }
  var body: some View {
    VStack(spacing: 4) {
      HStack {
        Button {
          hoursVisible = 0
          height = max(36, height - 12)
        } label: {
          Image(systemName: "minus.magnifyingglass")
        }.accessibilityLabel("Alejar").keyboardShortcut("-", modifiers: .command)
        Button {
          hoursVisible = 0
          height = min(144, height + 12)
        } label: {
          Image(systemName: "plus.magnifyingglass")
        }.accessibilityLabel("Acercar").keyboardShortcut("+", modifiers: .command)
        Toggle("Orden cronológico", isOn: $chronological).toggleStyle(.button).keyboardShortcut(
          "l", modifiers: [.command, .shift])
        Toggle("Otra zona", isOn: $secondScale)
        if secondScale {
          Picker("Segunda zona horaria", selection: $otherZone) {
            ForEach(["UTC"] + TimeZone.knownTimeZoneIdentifiers.filter { $0 != "UTC" }, id: \.self)
            { Text($0) }
          }.labelsHidden().frame(width: 170)
        }
        Spacer()
        Menu("Jornada") {
          Stepper(
            hoursVisible == 0 ? "Zoom manual" : "Ver \(hoursVisible) horas", value: $hoursVisible,
            in: 0...24)
          Stepper("Inicio \(workStarts)", value: $workStarts, in: 0...(workEnds - 1))
          Stepper("Fin \(workEnds)", value: $workEnds, in: (workStarts + 1)...24)
        }
      }
      if chronological {
        let visible = dates.map { $0..<tomorrow($0) }
        ChronologicalGrid(
          rows: rows.filter { item in
            visible.contains { item.start < $0.upperBound && item.end > $0.lowerBound }
          }.sorted { $0.start < $1.start }, format: format, selection: $selection)
      } else {
        HStack(alignment: .top, spacing: 2) {
          Text("Día").font(.caption).frame(width: axisWidth)
          ForEach(dates, id: \.self) { day in
            VStack(spacing: 1) {
              Button {
                date = day
              } label: {
                Text(day, format: .dateTime.weekday().day()).bold()
              }.buttonStyle(.plain)
                .accessibilityLabel(format.day(day))
              let events = rows.filter { $0.allDay && $0.start < tomorrow(day) && $0.end > day }
              ForEach(events.prefix(2), id: \.key) { item in
                Button(item.title) { selection = item }.lineLimit(1).accessibilityLabel(
                  format.title(item) + " · " + format.interval(item))
              }
              if events.count > 2 {
                Menu("+\(events.count-2)") {
                  ForEach(events.dropFirst(2), id: \.key) { item in
                    Button(item.title) { selection = item }
                  }
                }
              }
            }.frame(maxWidth: .infinity)
          }
        }
        GeometryReader { viewport in
          ScrollViewReader { proxy in
            ScrollView {
              HStack(alignment: .top, spacing: 2) {
                VStack(spacing: 0) {
                  ForEach(0..<25, id: \.self) { h in
                    HStack(spacing: 2) {
                      if secondScale {
                        Text(
                          format.time(
                            first.addingTimeInterval(Double(h) * 3600),
                            zone: TimeZone(identifier: otherZone) ?? .current)
                        ).foregroundStyle(.secondary)
                      }
                      Text(format.time(first.addingTimeInterval(Double(h) * 3600)))
                    }.font(.caption2).monospacedDigit().frame(
                      width: axisWidth, height: height, alignment: .top
                    ).id(h)
                  }
                }
                ForEach(dates, id: \.self) { day in column(day) }
              }
            }.onChange(of: viewport.size.height, initial: true) { _, size in
              if hoursVisible > 0 { height = max(12, size / Double(hoursVisible)) }
            }
            .onChange(of: hoursVisible) { _, n in
              if n > 0 { height = max(12, viewport.size.height / Double(n)) }
            }
            .simultaneousGesture(
              MagnifyGesture().onEnded { value in
                hoursVisible = 0
                height = min(144, max(36, height * value.magnification))
              }
            )
            .onAppear { proxy.scrollTo(max(0, workStarts - 1), anchor: .top) }
          }
        }
      }
    }
  }
  func tomorrow(_ day: Date) -> Date { c.date(byAdding: .day, value: 1, to: day)! }
  func column(_ day: Date) -> some View {
    let end = tomorrow(day)
    let hours = Int(end.timeIntervalSince(day) / 3600)
    let layout = Placement.layout(rows, in: day..<end)
    return GeometryReader { geo in
      ZStack(alignment: .topLeading) {
        VStack(spacing: 0) {
          ForEach(0..<hours, id: \.self) { h in
            let instant = day.addingTimeInterval(Double(h) * 3600)
            let hour = c.component(.hour, from: instant)
            Rectangle().fill(
              (workStarts..<workEnds).contains(hour)
                ? Color.accentColor.opacity(0.035) : Color.secondary.opacity(0.1)
            )
            .overlay(alignment: .top) { Divider() }.frame(height: height)
            .onTapGesture(count: 2) { location in
              draft = Draft(
                row: Item(at: instant.addingTimeInterval(floor(location.y / height * 4) * 900)))
            }.accessibilityLabel(
              (format.english ? "Create event · " : "Crear cita · ") + format.timestamp(instant)
            ).accessibilityAction {
              draft = Draft(row: Item(at: instant))
            }
          }
        }
        ForEach(layout) { place in
          let y = max(0, place.row.start.timeIntervalSince(day) / 3600 * height)
          let bottom = min(place.row.end, end).timeIntervalSince(day) / 3600 * height
          let width = geo.size.width / Double(place.lanes)
          block(place.row, width: max(1, width - 1), size: max(14, bottom - y - 1)).offset(
            x: Double(place.lane) * width, y: y)
        }
        if c.isDateInToday(day) {
          TimelineView(.everyMinute) { context in
            Rectangle().fill(.red).frame(height: 1.5).offset(
              y: context.date.timeIntervalSince(day) / 3600 * height
            ).allowsHitTesting(false)
          }
        }
      }
      .dropDestination(for: String.self) { keys, point in
        guard
          let item = rows.first(where: { $0.key == keys.first })
            ?? state.agenda.items.first(where: { $0.task && $0.key == keys.first }),
          item.remote == nil
        else { return false }
        let target = day.addingTimeInterval(floor(point.y / height * 4) * 900)
        var updated = item.moved(to: target)
        updated.undated = nil
        updated.allDay = false
        if NSEvent.modifierFlags.contains(.option) {
          updated.id = UUID()
          updated.uid = UUID().uuidString
          updated.original = nil
          updated.frequency = .once
          updated.excluded = []
          updated.extraDates = nil
          updated.successor = nil
          state.edit { $0.save(updated) }
        } else {
          state.edit { $0.replace(item, with: updated, single: true) }
        }
        return true
      }
    }.frame(height: Double(hours) * height)
  }
  func block(_ item: Item, width: Double, size: Double) -> some View {
    Button {
      selection = item
    } label: {
      VStack(alignment: .leading, spacing: 1) {
        Text((differentiate && item.task ? "☐ " : "") + item.title).bold().lineLimit(2)
        if size > 36 { Text(format.time(item.start)).monospacedDigit() }
      }.font(.system(size: CGFloat(format.size))).frame(
        width: width, height: size, alignment: .topLeading
      ).background(
        (item.task ? Color.orange : Color.accentColor).opacity(0.25),
        in: RoundedRectangle(cornerRadius: 4)
      ).overlay {
        if contrast == .increased || differentiate {
          RoundedRectangle(cornerRadius: 4).strokeBorder(
            Color.primary, style: StrokeStyle(lineWidth: 1, dash: item.task ? [3, 2] : []))
        }
      }.clipped()
    }.buttonStyle(.plain)
      .accessibilityLabel(format.title(item))
      .accessibilityValue(format.interval(item))
      .accessibilityHint(format.help)
      .draggable(item.key)
      .overlay(alignment: .bottom) {
        if item.remote == nil {
          Capsule().accessibilityHidden(true).foregroundStyle(.secondary).frame(
            width: min(width, 28), height: 4
          ).padding(.vertical, 2)
            .gesture(
              DragGesture().onEnded { value in
                var resized = item
                resized.end = max(
                  item.start.addingTimeInterval(900),
                  item.end.addingTimeInterval(
                    (value.translation.height / height * 4).rounded() * 900))
                state.edit { $0.replace(item, with: resized, single: true) }
              })
        }
      }
  }
}
