import AppKit
import Domain
import SwiftUI

/// A keyboard-accessible projection of the same visible range, without overlapping hit targets.
struct ChronologicalGrid: NSViewRepresentable {
  let rows: [Item]
  @Binding var selection: Item?
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    let table = ScheduleTable()
    scroll.documentView = table
    table.frame = scroll.bounds
    table.autoresizingMask = [.width]
    table.setAccessibilityLabel("Citas en orden cronológico")
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("event"))
    column.title = "Fecha, hora, título y calendario"
    column.resizingMask = .autoresizingMask
    table.addTableColumn(column)
    table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
    table.usesAlternatingRowBackgroundColors = true
    table.rowHeight = 32
    table.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
    table.setDraggingSourceOperationMask([], forLocal: false)
    table.delegate = table
    table.dataSource = table
    table.target = table
    table.doubleAction = #selector(ScheduleTable.openSelection)
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let table = scroll.documentView as? ScheduleTable else { return }
    table.open = { selection = $0 }
    guard table.rows != rows else { return }
    let old =
      table.rows.indices.contains(table.selectedRow) ? table.rows[table.selectedRow].key : nil
    table.rows = rows
    table.reloadData()
    if let index = rows.firstIndex(where: { $0.key == old }) ?? rows.indices.first {
      table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
      table.scrollRowToVisible(index)
    }
  }
}

private final class AppointmentCell: NSButtonCell {
  override func accessibilityPerformPress() -> Bool {
    guard let button = controlView as? NSButton, button.isEnabled else { return false }
    button.performClick(nil)
    return true
  }
}

final class ScheduleTable: NSTableView, NSTableViewDelegate, NSTableViewDataSource {
  var rows: [Item] = []
  var open: ((Item) -> Void)?
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil {
      DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(self) }
    }
  }
  func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting?
  {
    guard rows.indices.contains(row), rows[row].remote == nil else { return nil }
    return rows[row].key as NSString
  }
  func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView?
  {
    guard rows.indices.contains(row) else { return nil }
    let id = NSUserInterfaceItemIdentifier("agenda.appointment")
    let button = (makeView(withIdentifier: id, owner: nil) as? NSButton) ?? NSButton()
    let item = rows[row]
    let name = (item.task ? "Tarea · " : "Cita · ") + item.title + " · " + item.group
    let time =
      item.allDay
      ? item.start.formatted(date: .long, time: .omitted) + " · Todo el día"
      : item.start.formatted() + " – " + item.end.formatted()
    if !(button.cell is AppointmentCell) { button.cell = AppointmentCell(textCell: "") }
    button.identifier = id
    button.isBordered = false
    button.alignment = .left
    button.lineBreakMode = .byTruncatingTail
    button.title = time + "   " + name
    button.cell?.setAccessibilityLabel(button.title)
    button.cell?.setAccessibilityHelp("Abrir el inspector")
    button.toolTip = button.title
    button.target = self
    button.action = #selector(openButton(_:))
    return button
  }
  @objc private func openButton(_ sender: NSButton) {
    let i = row(for: sender)
    if rows.indices.contains(i) { open?(rows[i]) }
  }
  @objc func openSelection() {
    if rows.indices.contains(selectedRow) { open?(rows[selectedRow]) }
  }
  override func keyDown(with event: NSEvent) {
    if [36, 76, 49].contains(event.keyCode) { openSelection() } else { super.keyDown(with: event) }
  }
}
