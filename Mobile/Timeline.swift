// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct WeekStrip: View {
  @Binding var date: Date
  let events: [Item]
  @Environment(\.calendar) private var calendar

  var body: some View {
    if let week = calendar.dateInterval(of: .weekOfYear, for: date) {
      HStack(spacing: 2) {
        ForEach(0..<7, id: \.self) { index in
          if let day = calendar.date(byAdding: .day, value: index, to: week.start),
            let interval = calendar.dateInterval(of: .day, for: day)
          {
            let selected = calendar.isDate(day, inSameDayAs: date)
            let count = events.filter { $0.start < interval.end && $0.end > interval.start }.count
            Button {
              date = day
            } label: {
              VStack(spacing: 5) {
                Text(day, format: .dateTime.weekday(.narrow)).font(.caption.bold())
                Text(day, format: .dateTime.day()).font(.headline.monospacedDigit())
                Circle().frame(width: 5, height: 5).opacity(count == 0 ? 0 : 1)
              }
              .frame(maxWidth: .infinity).padding(.vertical, 9)
              .foregroundStyle(
                selected ? Color.white : calendar.isDateInToday(day) ? .indigo : .primary
              )
              .background(selected ? Color.indigo : .clear, in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
            .accessibilityValue("\(count) citas")
            .accessibilityAddTraits(selected ? .isSelected : [])
          }
        }
      }
    }
  }
}

struct TimelineRow: View {
  let row: Item
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    let layout =
      textSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
    let color: Color = row.identity == nil ? .indigo : .teal
    layout {
      VStack(alignment: .leading, spacing: 3) {
        if row.allDay {
          Text("Todo el día").font(.subheadline.bold())
        } else {
          Text(row.start, style: .time).font(.subheadline.bold())
          Text(row.end, style: .time).font(.caption).foregroundStyle(.secondary)
        }
      }
      .monospacedDigit().frame(minWidth: 62, alignment: .leading)
      VStack(alignment: .leading, spacing: 6) {
        Text(row.title).font(.headline)
        if !row.place.isEmpty {
          Label(row.place, systemImage: "mappin").font(.subheadline).foregroundStyle(.secondary)
        }
        Label(row.group, systemImage: row.identity == nil ? "internaldrive" : "calendar")
          .font(.caption).foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.leading, 14)
      .overlay(alignment: .leading) { Capsule().fill(color).frame(width: 4) }
    }
    .padding(.vertical, 6).contentShape(Rectangle()).accessibilityElement(children: .combine)
  }
}
