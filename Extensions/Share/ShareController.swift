// SPDX-License-Identifier: MPL-2.0
import AppKit
import UniformTypeIdentifiers

final class ShareController: NSViewController {
  let field = NSTextField(string: "")
  override func loadView() {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
    stack.addArrangedSubview(NSTextField(labelWithString: "Revisar texto para ownCalendar"))
    field.lineBreakMode = .byTruncatingTail
    stack.addArrangedSubview(field)
    stack.addArrangedSubview(
      NSButton(title: "Guardar borrador en el Mac", target: self, action: #selector(save)))
    stack.addArrangedSubview(NSButton(title: "Cancelar", target: self, action: #selector(cancel)))
    stack.frame = NSRect(x: 0, y: 0, width: 400, height: 170)
    view = stack
  }
  override func viewDidLoad() {
    super.viewDidLoad()
    guard let item = extensionContext?.inputItems.first as? NSExtensionItem else { return }
    field.stringValue = item.attributedContentText?.string ?? ""
    guard let provider = item.attachments?.first else { return }
    for type in [UTType.fileURL, UTType.url, UTType.plainText]
    where provider.hasItemConformingToTypeIdentifier(type.identifier) {
      provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { [weak self] value, _ in
        var text = value as? String
        if let data = value as? Data { text = String(data: data, encoding: .utf8) }
        if let url = value as? URL {
          text = url.isFileURL ? url.lastPathComponent : url.absoluteString
        }
        let display = text ?? ""
        DispatchQueue.main.async { if !display.isEmpty { self?.field.stringValue = display } }
      }
      break
    }
  }
  @objc func save() {
    guard !field.stringValue.isEmpty,
      let directory = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: "group.dev.owncalendar.mac")
    else {
      extensionContext?.cancelRequest(withError: CocoaError(.fileWriteNoPermission))
      return
    }
    do {
      let file = directory.appending(path: UUID().uuidString + ".capture")
      try Data(field.stringValue.prefix(2048).utf8).write(to: file, options: .atomic)
      extensionContext?.completeRequest(returningItems: nil)
    } catch { extensionContext?.cancelRequest(withError: error) }
  }
  @objc func cancel() { extensionContext?.cancelRequest(withError: CocoaError(.userCancelled)) }
}
