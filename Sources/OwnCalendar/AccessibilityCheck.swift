// SPDX-License-Identifier: MPL-2.0
import AppKit
import CalendarUI
import Domain
import SwiftUI

/// Inspect the current process only, including controls outside the first viewport.
@MainActor
func auditDenseWeek() async -> Bool {
  func schedule(in view: NSView) -> ScheduleTable? {
    if let table = view as? ScheduleTable { return table }
    for child in view.subviews {
      if let table = schedule(in: child) { return table }
    }
    return nil
  }
  guard
    let content = NSApp.windows.first(where: { $0.isVisible && $0.frame.width >= 900 })?
      .contentView,
    let table = schedule(in: content), table.numberOfRows == 700,
    table.accessibilityRole() == .table
  else { return false }
  let full = CommandLine.arguments.contains("--full-keyboard")
  if full || CommandLine.arguments.contains("--focus-loop") {
    guard !full || NSApp.isFullKeyboardAccessEnabled else {
      print("Acceso completo por teclado desactivado en macOS")
      return false
    }
    guard let window = table.window,
      window.makeFirstResponder(table), window.firstResponder === table
    else {
      print("Navegación completa por teclado no disponible")
      return false
    }
    func reportFocus(_ action: String) {
      print(action, window.firstResponder.map { String(describing: type(of: $0)) } ?? "nil")
    }
    window.recalculateKeyViewLoop()
    window.selectNextKeyView(nil)
    try? await Task.sleep(for: .milliseconds(300))
    reportFocus("Tab")
    guard window.firstResponder !== table, window.firstResponder != nil else {
      print("El foco no salió de la lista")
      return false
    }
    window.selectPreviousKeyView(nil)
    try? await Task.sleep(for: .milliseconds(300))
    reportFocus("⇧Tab")
    guard window.firstResponder === table else {
      print("El foco no volvió a la lista")
      return false
    }
    print("Foco de ida y vuelta · navegación completa", NSApp.isFullKeyboardAccessEnabled)
  }
  guard
    let down = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
      timestamp: ProcessInfo.processInfo.systemUptime,
      windowNumber: table.window?.windowNumber ?? 0,
      context: nil, characters: "\u{F701}", charactersIgnoringModifiers: "\u{F701}",
      isARepeat: false, keyCode: 125)
  else { return false }
  table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
  table.keyDown(with: down)
  guard table.selectedRow == 1 else {
    print("Fallo de navegación")
    return false
  }
  // Verify keyboard dispatch without opening three simultaneous inspectors.
  let previous = table.open
  var opened: [String] = []
  table.open = { opened.append($0.key) }
  defer { table.open = previous }
  for (code, characters) in [(36, "\r"), (76, "\u{3}"), (49, " ")] {
    for modifiers: NSEvent.ModifierFlags in [
      [], .command, .shift, .control, .option, [.control, .option],
    ] {
      guard
        let event = NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: modifiers,
          timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: table.window?.windowNumber ?? 0,
          context: nil, characters: characters, charactersIgnoringModifiers: characters,
          isARepeat: false, keyCode: UInt16(code)),
        ScheduleTable.isActivation(event) == modifiers.isEmpty
      else { return false }
      if modifiers.isEmpty { table.keyDown(with: event) }
    }
  }
  guard opened == Array(repeating: table.rows[1].key, count: 3) else { return false }
  table.open = previous
  print("Intro, Intro numérico y Espacio · modificadores reservados")
  guard let payload = table.tableView(table, pasteboardWriterForRow: table.selectedRow) as? String,
    payload == table.rows[1].key
  else { return false }
  let english = CommandLine.arguments.contains("--english-week")
  let expectedDay = english ? 1 : 2
  let size: CGFloat = english ? 24 : 13
  guard Calendar.current.component(.weekday, from: table.rows[0].start) == expectedDay,
    table.accessibilityLabel()
      == (english ? "Events in chronological order" : "Citas en orden cronológico"),
    table.rowHeight >= size + 12
  else {
    print("Inicio de semana o tamaño incorrecto")
    return false
  }
  var labels = Set<String>()
  for index in 0..<table.numberOfRows {
    if !table.rows(in: table.visibleRect).contains(index) {
      table.scrollRowToVisible(index)
      table.layoutSubtreeIfNeeded()
    }
    let expectedKind: String
    switch index {
    case 1: expectedKind = english ? "Pending task" : "Tarea pendiente"
    case 2: expectedKind = english ? "Completed task" : "Tarea completada"
    default: expectedKind = english ? "Event" : "Cita"
    }
    guard let button = table.view(atColumn: 0, row: index, makeIfNecessary: true) as? NSButton,
      let cell = button.cell, cell.accessibilityRole() == .button, cell.isAccessibilityElement(),
      let label = cell.accessibilityLabel(),
      label.hasSuffix("\(expectedKind) · Prueba \(index) · \(table.rows[index].group)"),
      label.contains(" – "),
      button.font?.pointSize == size,
      cell.accessibilityHelp() == (english ? "Open the inspector" : "Abrir el inspector")
    else {
      print("Control sin información", index)
      return false
    }
    if index == 0 {
      guard label.lowercased().contains(english ? "sunday" : "lunes"),
        label.contains(english ? "12:00 AM – 1:00 AM" : "00:00 – 01:00")
      else {
        print("Inicio incorrecto", label)
        return false
      }
    }
    if index == 72 && !label.contains(english ? "12:00 PM – 1:00 PM" : "12:00 – 13:00") {
      print("Mediodía incorrecto", label)
      return false
    }
    labels.insert(label)
  }
  print(
    "Accesibilidad de Semana", labels.count, "citas con horario",
    english ? "EN · 12 h · domingo · 24 pt" : "ES · 24 h · lunes · 13 pt")
  guard labels.count == 700,
    let button = table.view(atColumn: 0, row: 699, makeIfNecessary: true) as? NSButton
  else { return false }
  return button.cell?.accessibilityPerformPress() == true && table.selectedRow == 699
}

// Exercise the same SwiftUI label used in the graphical grid. Sample solid strokes
// inside each text line, excluding the calendar stripe, outlines and rounded corners.
@MainActor
func auditScheduleCards() -> Bool {
  var transaction = Transaction(animation: .default)
  CalendarMotion.apply(to: &transaction, reduce: false)
  guard transaction.animation != nil && !transaction.disablesAnimations else { return false }
  CalendarMotion.apply(to: &transaction, reduce: true)
  guard transaction.animation == nil && transaction.disablesAnimations else { return false }
  var item = Item("Design")
  item.group = "Work"
  var preferences = Preferences()
  preferences.size = 15
  preferences.clock = .twentyFour
  let format = ScheduleFormat(preferences)
  var count = 0
  var minimum = 21.0
  for dark in [false, true] {
    for increased in [false, true] {
      for selected in [false, true] {
        for alternate in [false, true] {
          for color in ["Azul", "Rojo", "Verde", "Morado", ""] {
            item.task = color.isEmpty
            let card = ScheduleCard(
              item: item, format: format, width: 240, size: 72,
              tint: CalendarInk.tint(color, task: item.task), selected: selected, showEnd: true,
              contrast: increased, differentiate: alternate
            )
            .background(dark ? Color(white: 0.15) : Color(white: 0.96))
            .environment(\.colorScheme, dark ? .dark : .light)
            let renderer = ImageRenderer(content: card)
            renderer.scale = 2
            guard let image = renderer.cgImage else { return false }
            let bitmap = NSBitmapImageRep(cgImage: image)
            func luminance(_ x: Int, _ y: Int) -> Double {
              guard let rgb = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
                return .nan
              }
              func linear(_ channel: CGFloat) -> Double {
                channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
              }
              return linear(rgb.redComponent) * 0.2126 + linear(rgb.greenComponent) * 0.7152
                + linear(rgb.blueComponent) * 0.0722
            }
            let background = luminance(450, 90)
            for band in [14..<45, 56..<83] {
              var hits = 0
              var best = 1.0
              for y in band {
                for x in stride(from: 24, to: 320, by: 2) {
                  let ink = luminance(x, y)
                  let ratio = (max(ink, background) + 0.05) / (min(ink, background) + 0.05)
                  if ratio >= 4.5 { hits += 1 }
                  best = max(best, ratio)
                }
              }
              guard hits > 20 else {
                print(
                  "Contraste insuficiente", dark, increased, selected, alternate, color, band, hits,
                  best)
                return false
              }
              minimum = min(minimum, best)
            }
            count += 1
          }
        }
      }
    }
  }
  print(
    "Movimiento reducido y contraste de", count,
    "tarjetas · mínimo entre trazos de mayor contraste", minimum)
  return true
}
