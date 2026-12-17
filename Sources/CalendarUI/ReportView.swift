// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

public struct ReportView: View {
  private let exportCSV: (Data) -> Void
  public init(rows: [Item], range: Range<Date>, exportCSV: @escaping (Data) -> Void) {
    self.rows = rows
    self.range = range
    self.exportCSV = exportCSV
  }
  @Environment(\.dismiss) var dismiss
  let rows: [Item]
  let range: Range<Date>
  @ReportState var dimension = Dimension.group
  @ReportState var travel = false
  @ReportState var allDay = false
  public var body: some View {
    let lines = report(rows, range: range, by: dimension, travel: travel, allDay: allDay)
    VStack(alignment: .leading, spacing: 16) {
      Text("Tiempo ocupado").font(.title)
      Picker("Agrupar por", selection: $dimension) {
        ForEach(Dimension.allCases, id: \.self) { Text($0.rawValue) }
      }.pickerStyle(.segmented)
      if dimension == .client {
        Text("Usa etiquetas como cliente=Ana, proyecto").foregroundStyle(.secondary)
      }
      Toggle("Incluir desplazamientos", isOn: $travel)
      Toggle("Incluir días completos", isOn: $allDay)
      Table(lines) {
        TableColumn(dimension.rawValue, value: \.id)
        TableColumn("Suma (min)") { Text(String($0.total)) }
        TableColumn("Ocupado (min)") { Text(String($0.occupied)) }
      }
      HStack {
        Button("CSV…") {
          let csv = lines.map { line in
            let key =
              ("=+-@".contains(line.id.first ?? " ") ? "'" : "")
              + line.id.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(key)\",\(line.total),\(line.occupied)"
          }
          exportCSV(
            Data(
              ([dimension.rawValue + ",Suma (min),Ocupado (min)"] + csv).joined(separator: "\r\n")
                .utf8))
        }
        Button("Imprimir…") {
          let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 700))
          view.string =
            (["\(dimension.rawValue) · Suma / Ocupado (min)"]
            + lines.map { "\($0.id) · \($0.total) / \($0.occupied)" }).joined(separator: "\n")
          view.sizeToFit()
          NSPrintOperation(view: view).run()
        }
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
    }.padding(24).frame(width: 580, height: 500)
  }
}
private typealias ReportState<Value> = SwiftUI.State<Value>
