// SPDX-License-Identifier: MPL-2.0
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
  var c: Calendar { (state.agenda.preferences ?? Preferences()).calendar }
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
        Toggle(format.english ? "Chronological order" : "Orden cronológico", isOn: $chronological)
          .toggleStyle(.button).keyboardShortcut(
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
        }.fixedSize()
      }.buttonStyle(.borderless).foregroundStyle(.secondary).padding(.horizontal, 4)
      if chronological {
        let visible = dates.map { $0..<tomorrow($0) }
        ChronologicalGrid(
          rows: rows.filter { item in
            visible.contains { item.start < $0.upperBound && item.end > $0.lowerBound }
          }.sorted { $0.start < $1.start }, format: format, selection: $selection)
      } else {
        HStack(alignment: .top, spacing: 2) {
          Text("Hora").font(.caption).foregroundStyle(.secondary).frame(width: axisWidth)
          ForEach(dates, id: \.self) { day in
            VStack(spacing: 1) {
              Button {
                date = day
              } label: {
                HStack(spacing: 5) {
                  Text(day, format: .dateTime.weekday(.abbreviated)).textCase(.uppercase).font(
                    .caption.weight(.semibold)
                  ).foregroundStyle(.secondary)
                  Text(day, format: .dateTime.day()).font(.system(.headline, design: .rounded))
                    .frame(width: 26, height: 26)
                    .foregroundStyle(c.isDate(day, inSameDayAs: date) ? Color.white : .primary)
                    .background(
                      c.isDate(day, inSameDayAs: date) ? Color.accentColor : .clear, in: Circle()
                    )
                    .overlay {
                      if c.isDateInToday(day) {
                        Circle().strokeBorder(Color.accentColor, lineWidth: 2)
                      }
                    }
                }.padding(.vertical, 3)
              }.buttonStyle(.plain)
                .accessibilityLabel(format.day(day))
              let events = rows.filter { $0.allDay && $0.start < tomorrow(day) && $0.end > day }
              ForEach(events.prefix(2), id: \.key) { item in
                Button(differentiate ? format.title(item) : item.title) { selection = item }
                  .lineLimit(1).accessibilityLabel(
                    format.title(item) + " · " + format.interval(item))
              }
              if events.count > 2 {
                Menu("+\(events.count-2)") {
                  ForEach(events.dropFirst(2), id: \.key) { item in
                    Button(differentiate ? format.title(item) : item.title) { selection = item }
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
          Task { [updated] in
            do {
              var copy = try await updated.copyForEditor()
              copy.frequency = .once
              copy.extraDates = nil
              state.edit { $0.save(copy) }
            } catch { state.error = error.localizedDescription }
          }
        } else {
          state.edit { $0.replace(item, with: updated, single: true) }
        }
        return true
      }
    }.frame(height: Double(hours) * height)
  }
  func block(_ item: Item, width: Double, size: Double) -> some View {
    let tint = CalendarInk.event(item, in: state.agenda)
    let selected = selection?.key == item.key
    return Button {
      selection = item
    } label: {
      ScheduleCard(
        item: item, format: format, width: width, size: size, tint: tint, selected: selected,
        showEnd: state.agenda.preferences?.showEnd == true, contrast: contrast == .increased,
        differentiate: differentiate)
    }.buttonStyle(.plain)
      .help(format.title(item)).accessibilityLabel(format.title(item))
      .accessibilityValue(format.interval(item))
      .accessibilityHint(format.help)
      .draggable(item.key)
      .overlay(alignment: .bottom) {
        if item.remote == nil {
          Capsule().accessibilityHidden(true).foregroundStyle(tint.opacity(selected ? 0.95 : 0.4))
            .frame(
              width: min(width, 20), height: 3
            ).padding(.vertical, 3)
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

struct ScheduleCard: View {
  let item: Item
  let format: ScheduleFormat
  let width: CGFloat
  let size: CGFloat
  let tint: Color
  let selected: Bool
  let showEnd: Bool
  let contrast: Bool
  let differentiate: Bool
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
    return
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 3) {
          if differentiate {
            Text(item.group).lineLimit(1).frame(maxWidth: width * 0.32, alignment: .leading)
            Divider()
          }
          Text((item.task ? (item.done ? "☑ " : "☐ ") : "") + item.title)
            .lineLimit(size > 54 ? 2 : 1)
            .minimumScaleFactor(width < 100 ? 0.9 : 1)
        }.font(.system(size: CGFloat(format.size), weight: .semibold))
          .fixedSize(horizontal: false, vertical: true)
        if size > 38 {
          Text(
            format.time(item.start)
              + (showEnd ? " – " + format.time(item.end) : "")
          )
          .monospacedDigit().lineLimit(1).foregroundStyle(
            Color.primary.opacity(contrast ? 1 : 0.85))
        }
        if size > 76 && width > 100 && !item.place.isEmpty {
          Label(item.place, systemImage: "mappin").lineLimit(1).foregroundStyle(
            Color.primary.opacity(contrast ? 1 : 0.85))
        }
      }.font(.system(size: CGFloat(max(11, format.size - 1))))
      .padding(.leading, min(9, width / 4)).padding(.trailing, 3).padding(.top, size > 32 ? 5 : 0)
      .frame(width: width, height: size, alignment: .topLeading)
      .background(tint.opacity(contrast ? 0.06 : (selected ? 0.25 : 0.13)), in: shape)
      .overlay(alignment: .leading) {
        Capsule().fill(tint).frame(width: min(width, 3)).padding(.vertical, 4)
      }
      .overlay {
        if selected && !contrast && !differentiate { shape.strokeBorder(tint, lineWidth: 2) }
      }
      .contentShape(shape).overlay {
        if contrast || differentiate {
          shape.strokeBorder(
            Color.primary,
            style: StrokeStyle(lineWidth: selected ? 3 : 1, dash: item.task ? [3, 2] : []))
        }
      }.clipped()
  }
}
