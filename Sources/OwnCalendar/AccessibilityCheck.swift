import AppKit

/// Inspect the current process only, including controls outside the first viewport.
@MainActor
func auditDenseWeek() -> Bool {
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
    guard let button = table.view(atColumn: 0, row: index, makeIfNecessary: true) as? NSButton,
      let cell = button.cell, cell.accessibilityRole() == .button, cell.isAccessibilityElement(),
      let label = cell.accessibilityLabel(), label.contains("Prueba \(index) · "),
      label.contains(" – "), label.contains(english ? "Event · " : "Cita · "),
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
  return button.cell?.accessibilityPerformPress() == true
}
