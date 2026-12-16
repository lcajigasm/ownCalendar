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
