// SPDX-License-Identifier: MPL-2.0
import Domain
import QuickLook
import SwiftUI

struct Attachments: View {
  @Binding var row: Item
  @LocalState private var reference = false
  @LocalState private var link = ""
  @LocalState private var issue = ""
  @LocalState private var preview: URL?
  @LocalState private var temporary: URL?
  @LocalState private var scope: URL?
  @LocalState private var sharing: Attachment?
  var body: some View {
    Section("Adjuntos") {
      Toggle("Enlazar el original con permiso persistente", isOn: $reference)
      Button("Seleccionar archivos o fotos…") {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { for url in panel.urls { attach(url) } }
      }.dropDestination(for: URL.self) { urls, _ in
        for url in urls { attach(url) }
        return !urls.isEmpty
      }
      HStack {
        TextField("Enlace remoto HTTPS", text: $link)
        Button("Añadir") {
          if let url = URL(string: link) {
            attach(url)
            link = ""
          }
        }.disabled(!link.hasPrefix("https://"))
      }
      ForEach(row.attachments ?? []) { entry in
        HStack {
          Button(entry.name) { show(entry) }.lineLimit(1)
          Spacer()
          switch entry.content {
          case .reference: Text("Referencia")
          case .remote: Text("Web")
          case .copy: Button("Exportar copia…") { sharing = entry }
          }
          Button("Quitar") { row.attachments?.removeAll { $0.id == entry.id } }
        }
      }
      if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
    }.quickLookPreview($preview).onChange(of: preview) { _, value in if value == nil { cleanup() } }
      .onDisappear { cleanup() }
      .confirmationDialog(
        "La copia puede contener información privada. ¿Exportarla?",
        isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } }),
        presenting: sharing
      ) { item in
        Button("Exportar") {
          guard case .copy(let data) = item.content else { return }
          let panel = NSSavePanel()
          panel.nameFieldStringValue = (item.name as NSString).lastPathComponent
          if panel.runModal() == .OK, let url = panel.url {
            do { try data.write(to: url, options: .atomic) } catch {
              issue = error.localizedDescription
            }
          }
        }
      }
  }
  func attach(_ url: URL) {
    do {
      let entry: Attachment
      if url.isFileURL {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        if reference {
          entry = Attachment(
            url.lastPathComponent,
            .reference(
              try url.bookmarkData(
                options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                includingResourceValuesForKeys: nil, relativeTo: nil)))
        } else {
          let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
          guard info.isRegularFile == true, (info.fileSize ?? Int.max) <= 5_000_000 else {
            throw Failure("Para archivos de más de 5 MB utiliza una referencia.")
          }
          entry = Attachment(url.lastPathComponent, .copy(try Data(contentsOf: url)))
        }
      } else {
        guard url.scheme == "https", let host = url.host else {
          throw Failure("Enlace HTTPS no válido")
        }
        entry = Attachment(host, .remote(url))
      }
      row.attachments = (row.attachments ?? []) + [entry]
      issue = ""
    } catch { issue = error.localizedDescription }
  }
  func cleanup() {
    scope?.stopAccessingSecurityScopedResource()
    scope = nil
    if let temporary {
      try? FileManager.default.removeItem(at: temporary)
      self.temporary = nil
    }
  }
  func show(_ entry: Attachment) {
    cleanup()
    do {
      switch entry.content {
      case .remote(let url): if url.scheme == "https" { NSWorkspace.shared.open(url) }
      case .reference(let data):
        var stale = false
        let url = try URL(
          resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI], relativeTo: nil,
          bookmarkDataIsStale: &stale)
        guard !stale, url.startAccessingSecurityScopedResource() else {
          throw Failure("Vuelve a seleccionar el original")
        }
        scope = url
        preview = url
      case .copy(let data):
        let ext = (entry.name as NSString).pathExtension.filter { $0.isLetter || $0.isNumber }
        let url = FileManager.default.temporaryDirectory.appending(
          path: UUID().uuidString + "." + ext)
        try data.write(to: url, options: .withoutOverwriting)
        temporary = url
        preview = url
      }
    } catch { issue = error.localizedDescription }
  }
}
