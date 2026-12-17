// SPDX-License-Identifier: MPL-2.0
import Domain
import PDFKit
import SwiftUI

struct PrintPanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  let visible: [Item]
  @LocalState var from: Date
  @LocalState var to: Date
  @LocalState var mode = "Selección"
  @LocalState var landscape = false
  @LocalState var scale = 1.0
  @LocalState var redact = true
  @LocalState var separate = false
  var body: some View {
    let items =
      mode == "Selección"
      ? visible
      : state.rows(from..<max(to, from)).filter { !$0.hidden && (mode != "Tareas" || $0.task) }
    let pdf = render(items)
    VStack(alignment: .leading, spacing: 10) {
      Picker("Periodo", selection: $mode) {
        ForEach(["Selección", "Día", "Semana", "Mes", "Año", "Agenda", "Tareas"], id: \.self) {
          Text($0)
        }
      }.pickerStyle(.segmented)
        .onChange(of: mode) { _, _ in update() }
      HStack {
        DatePicker("Desde", selection: $from, displayedComponents: .date).onChange(of: from) {
          _, _ in update()
        }
        DatePicker("Hasta (excluido)", selection: $to, displayedComponents: .date)
      }.disabled(mode == "Selección")
      HStack {
        Toggle("Horizontal", isOn: $landscape)
        Toggle("Solo ocupado", isOn: $redact)
        Toggle("Página por día", isOn: $separate)
        Slider(value: $scale, in: 0.7...1.5, step: 0.1)
      }
      PreviewPDF(data: pdf)
      HStack {
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        Button("Guardar PDF…") { state.write(pdf, name: "agenda.pdf") }
        Button("Imprimir…") {
          let info = NSPrintInfo.shared.copy() as! NSPrintInfo
          info.orientation = landscape ? .landscape : .portrait
          PDFDocument(data: pdf)?.printOperation(
            for: info, scalingMode: .pageScaleToFit, autoRotate: true)?.run()
        }
      }
    }.padding(20).frame(width: 700, height: 620)
  }
  func update() {
    if let period = Period.allCases.first(where: { $0.rawValue == mode }) {
      let r = period.range(from)
      from = r.lowerBound
      to = r.upperBound
    }
  }
  func render(_ items: [Item]) -> Data {
    let data = NSMutableData()
    var rect = CGRect(x: 0, y: 0, width: landscape ? 842 : 595, height: landscape ? 595 : 842)
    guard let consumer = CGDataConsumer(data: data),
      let pdf = CGContext(consumer: consumer, mediaBox: &rect, nil)
    else { return Data() }
    var y = 0.0
    var count = 0
    func text(_ string: String, bold: Bool = false) {
      let font =
        bold ? NSFont.boldSystemFont(ofSize: 14 * scale) : NSFont.systemFont(ofSize: 11 * scale)
      let style = NSMutableParagraphStyle()
      style.lineBreakMode = .byTruncatingTail
      NSString(string: string).draw(
        in: NSRect(x: 36, y: y, width: rect.width - 72, height: 22 * scale),
        withAttributes: [.font: font, .foregroundColor: NSColor.black, .paragraphStyle: style])
      y -= 24 * scale
    }
    func nextPage() {
      if count > 0 {
        NSGraphicsContext.restoreGraphicsState()
        pdf.endPDFPage()
      }
      pdf.beginPDFPage(nil)
      count += 1
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: pdf, flipped: false)
      y = rect.height - 60
      text("ownCalendar · " + mode + " · " + String(count), bold: true)
    }
    nextPage()
    var previous: Date?
    for item in items {
      let day = Calendar.current.startOfDay(for: item.start)
      if y < 90 || (separate && previous != nil && previous != day) {
        nextPage()
        previous = nil
      }
      if previous != day { text(day.formatted(date: .complete, time: .omitted), bold: true) }
      previous = day
      let time =
        item.allDay
        ? "Todo el día"
        : item.start.formatted(date: .omitted, time: .shortened) + " – "
          + item.end.formatted(date: .omitted, time: .shortened)
      text(
        time + "    " + (redact || item.confidential ? "Ocupado" : item.title + " · " + item.group))
    }
    NSGraphicsContext.restoreGraphicsState()
    pdf.endPDFPage()
    pdf.closePDF()
    return data as Data
  }
}
private struct PreviewPDF: NSViewRepresentable {
  let data: Data
  func makeNSView(context: Context) -> PDFView {
    let view = PDFView()
    view.autoScales = true
    return view
  }
  func updateNSView(_ view: PDFView, context: Context) { view.document = PDFDocument(data: data) }
}
