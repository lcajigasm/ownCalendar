// SPDX-License-Identifier: MPL-2.0
import AppKit
import Automation
import Domain
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class SelectionService: NSObject {
  static let shared = SelectionService()
  @objc func captureSelection(
    _ pasteboard: NSPasteboard, userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString?>
  ) {
    guard
      let text = pasteboard.string(forType: .string)?.trimmingCharacters(
        in: .whitespacesAndNewlines),
      !text.isEmpty, text.utf8.count <= 8192
    else {
      error.pointee = "Selecciona un texto breve"
      return
    }
    do {
      try AgendaState.shared.receiveShared(capture(text))
      if !smoke { NSApp.activate(ignoringOtherApps: true) }
    } catch let problem { error.pointee = problem.localizedDescription as NSString }
  }
}

struct MessageTarget: ViewModifier {
  @Binding var draft: Draft?
  @EnvironmentObject var state: AgendaState
  @LocalState private var hovering = false
  func body(content: Content) -> some View {
    content.overlay(
      RoundedRectangle(cornerRadius: 5).stroke(hovering ? Color.accentColor : .clear, lineWidth: 2)
    )
    .onDrop(of: [UTType.emailMessage, UTType.fileURL, UTType.url], isTargeted: $hovering) {
      providers in
      guard let provider = providers.first else { return false }
      if provider.hasItemConformingToTypeIdentifier(UTType.emailMessage.identifier) {
        provider.loadDataRepresentation(forTypeIdentifier: UTType.emailMessage.identifier) {
          data, _ in
          Task { @MainActor in
            do { draft = Draft(row: try MailDrop.draft(data ?? Data())) } catch {
              state.error = error.localizedDescription
            }
          }
        }
      } else {
        provider.loadObject(ofClass: NSURL.self) { value, _ in
          guard let url = value as? URL else { return }
          Task { @MainActor in
            do {
              if url.isFileURL, url.pathExtension.lowercased() == "eml" {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size <= 10_000_000
                else { throw Failure("Mensaje demasiado grande") }
                draft = Draft(row: try MailDrop.draft(Data(contentsOf: url)))
              } else if ["message", "https", "http"].contains(url.scheme?.lowercased() ?? ""),
                url.absoluteString.count <= 8192
              {
                var row = Item(url.scheme == "message" ? "Mensaje de correo" : url.host ?? "Enlace")
                row.link = url.absoluteString
                row.confidential = url.scheme == "message"
                draft = Draft(row: row)
              } else {
                throw Failure("Arrastra un mensaje EML o un enlace")
              }
            } catch { state.error = error.localizedDescription }
          }
        }
      }
      return true
    }.help("Arrastra un mensaje de Mail, un EML o un enlace para revisar el borrador")
  }
}

struct NoteLink: ViewModifier {
  static let type = "dev.owncalendar.mac.event"
  @EnvironmentObject var state: AgendaState
  @Binding var selected: Item?
  @Binding var date: Date
  @Binding var period: Period
  static func allows(_ row: Item) -> Bool {
    !row.hidden && !row.confidential && row.remote == nil && row.identity == nil
  }
  static func configure(_ activity: NSUserActivity, row: Item) {
    activity.title = row.title
    activity.persistentIdentifier = row.id.uuidString
    activity.targetContentIdentifier = row.id.uuidString
    activity.isEligibleForSearch = false
    activity.isEligibleForPublicIndexing = false
    activity.isEligibleForHandoff = false
    activity.userInfo = ["item": row.id.uuidString]
  }
  func body(content: Content) -> some View {
    let candidate = selected.flatMap { value in
      state.agenda.items.first { $0.id == value.id && Self.allows($0) }
    }
    return content.userActivity(Self.type, element: smoke ? nil : candidate) { item, activity in
      Self.configure(activity, row: item)
    }.onContinueUserActivity(Self.type) { activity in
      guard let key = activity.userInfo?["item"] as? String ?? activity.targetContentIdentifier,
        let id = UUID(uuidString: key),
        let row = state.agenda.items.first(where: { $0.id == id && Self.allows($0) })
      else {
        state.error = "La cita ya no está disponible para Notas rápidas"
        return
      }
      date = row.start
      period = .day
      selected = row
    }
  }
}
