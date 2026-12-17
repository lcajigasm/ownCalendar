// SPDX-License-Identifier: MPL-2.0
import AppKit
import Domain

@MainActor final class MailComposer: NSObject, NSSharingServiceDelegate {
  static let shared = MailComposer()
  private var active: NSSharingService?
  private var attachment: URL?
  private var onFailure: ((String) -> Void)?
  func compose(_ meeting: OutgoingMeeting, failed: @escaping (String) -> Void) throws {
    guard active == nil, let service = NSSharingService(named: .composeEmail) else {
      throw Failure("El servicio de correo está ocupado o no está configurado")
    }
    let data = try meeting.notice.calendarData(to: meeting.recipients)
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".ics")
    try data.write(to: file, options: .withoutOverwriting)
    guard service.canPerform(withItems: [file]) else {
      try? FileManager.default.removeItem(at: file)
      throw Failure("Configura el cliente de correo o guarda el archivo EML")
    }
    service.recipients = meeting.recipients
    service.subject =
      (meeting.notice.method == .cancel ? "Cancelación · " : "") + meeting.notice.row.title
    service.delegate = self
    active = service
    attachment = file
    onFailure = failed
    service.perform(withItems: [file])
  }
  private func finish() {
    if let attachment { try? FileManager.default.removeItem(at: attachment) }
    active = nil
    attachment = nil
    onFailure = nil
  }
  func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) { finish() }
  func sharingService(
    _ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error
  ) {
    onFailure?(error.localizedDescription)
    finish()
  }
}
