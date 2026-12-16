import Domain
import SwiftUI

@MainActor
enum WindowMode {
  static let key = "menuBarOnly"

  static func apply(_ enabled: Bool) -> Bool {
    let desired: NSApplication.ActivationPolicy = enabled ? .accessory : .regular
    if NSApp.activationPolicy() == desired { return true }
    let visible = NSApp.windows.filter { $0.isVisible && !$0.isMiniaturized && $0.canBecomeMain }
    guard NSApp.setActivationPolicy(desired) else { return false }
    for window in visible where !window.isVisible { window.orderFront(nil) }
    return true
  }
}

struct DockToggle: View {
  @AppStorage(WindowMode.key) private var hidden = false
  @LocalState private var failed = false
  var body: some View {
    Toggle(
      "Ocultar icono del Dock",
      isOn: Binding(
        get: { hidden },
        set: { value in
          if WindowMode.apply(value) { hidden = value } else { failed = true }
        })
    ).alert("No se pudo cambiar el modo del Dock", isPresented: $failed) { Button("Aceptar") {} }
      .disabled(smoke)
  }
}

struct MiniWindowMode: NSViewRepresentable {
  final class Marker: NSView {
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      let center = NotificationCenter.default
      for name in [
        NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
        NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification,
      ] {
        center.removeObserver(self, name: name, object: nil)
        if let window {
          let onlyMini =
            name == NSWindow.didBecomeKeyNotification || name == NSWindow.didResignKeyNotification
          center.addObserver(
            self, selector: #selector(refresh(_:)), name: name, object: onlyMini ? window : nil)
        }
      }
      schedule()
    }
    @objc func refresh(_ note: Notification) {
      schedule()
      guard let mini = window, mini.isVisible, let parent = note.object as? NSWindow,
        parent !== mini
      else { return }
      if note.name == NSWindow.didEnterFullScreenNotification {
        DispatchQueue.main.async { [weak self, weak parent] in
          guard let self, let mini = self.window, let parent,
            parent.styleMask.contains(.fullScreen), mini.isVisible
          else { return }
          self.configure()
          if !mini.isOnActiveSpace && mini.parent == nil {
            parent.addChildWindow(mini, ordered: .above)
            mini.orderFront(nil)
          }
        }
      } else if note.name == NSWindow.didExitFullScreenNotification && mini.parent === parent {
        parent.removeChildWindow(mini)
        mini.orderFront(nil)
      }
    }
    private func schedule() {
      DispatchQueue.main.async { [weak self] in self?.configure() }
    }
    private func configure() {
      guard let window else { return }
      var behavior = window.collectionBehavior
      behavior.subtract([
        .moveToActiveSpace, .fullScreenPrimary, .fullScreenNone, .primary, .auxiliary,
      ])
      behavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications])
      if window.collectionBehavior != behavior { window.collectionBehavior = behavior }
      if window.level != .floating { window.level = .floating }
      if smoke { WindowCheck.mini = window }
    }
  }
  func makeNSView(context: Context) -> Marker { Marker() }
  func updateNSView(_ nsView: Marker, context: Context) {}
}

@MainActor func auditWindowModes(_ primary: NSWindow, open: OpenWindowAction) async throws {
  func waitFor(_ line: Int = #line, _ predicate: () -> Bool) async throws {
    for _ in 0..<100 {
      if predicate() { return }
      try await Task.sleep(for: .milliseconds(100))
    }
    throw Failure("La ventana no completó la transición \(line)")
  }
  let original = NSApp.activationPolicy()
  defer { _ = NSApp.setActivationPolicy(original) }
  open(id: "mini")
  try await waitFor { WindowCheck.mini?.isVisible == true }
  guard let mini = WindowCheck.mini,
    mini.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary])
  else { throw Failure("Miniagenda no disponible") }
  let frame = primary.frame
  let savedFrame = primary.frameDescriptor
  defer { primary.setFrame(frame, display: true) }
  for screen in NSScreen.screens {
    let available = screen.visibleFrame
    let size = NSSize(
      width: min(available.width, max(900, available.width / 2)), height: min(available.height, 740)
    )
    primary.setFrame(NSRect(origin: available.origin, size: size), display: true)
    try await waitFor { primary.screen == screen && primary.isVisible }
  }
  print("Pantallas comprobadas", NSScreen.screens.count)
  primary.setFrame(from: savedFrame)
  try await waitFor {
    abs(primary.frame.width - frame.width) < 2 && abs(primary.frame.height - frame.height) < 2
      && abs(primary.frame.minX - frame.minX) < 2 && abs(primary.frame.minY - frame.minY) < 2
  }
  print("Tamaño y posición recuperados")
  primary.makeKeyAndOrderFront(nil)
  guard !primary.styleMask.contains(.fullScreen) else { throw Failure("Ventana ya ampliada") }
  defer { if primary.styleMask.contains(.fullScreen) { primary.toggleFullScreen(nil) } }
  primary.toggleFullScreen(nil)
  try await waitFor {
    primary.styleMask.contains(.fullScreen) && primary.isOnActiveSpace && mini.isOnActiveSpace
      && mini.isVisible
  }
  try await Task.sleep(for: .seconds(1))
  print(
    "Espacio activo", primary.isOnActiveSpace, mini.isOnActiveSpace, "Visible", mini.isVisible,
    "Modo", mini.collectionBehavior.rawValue)
  guard
    mini.isOnActiveSpace && primary.isOnActiveSpace && mini.isVisible
      && mini.occlusionState.contains(.visible)
  else {
    throw Failure("Miniagenda fuera del espacio activo")
  }
  primary.toggleFullScreen(nil)
  try await waitFor {
    !primary.styleMask.contains(.fullScreen) && primary.isOnActiveSpace && mini.isOnActiveSpace
  }
  try await Task.sleep(for: .seconds(1))
  guard mini.isOnActiveSpace && mini.isVisible && mini.parent == nil else {
    throw Failure("No se restauró la miniagenda")
  }
  print("Pantalla completa y miniagenda en el espacio activo OK")
  guard WindowMode.apply(true) else { throw Failure("No se pudo ocultar el Dock") }
  try await waitFor { NSApp.activationPolicy() == .accessory && mini.isVisible }
  guard WindowMode.apply(false) else { throw Failure("No se pudo recuperar el Dock") }
  try await waitFor { NSApp.activationPolicy() == .regular && primary.isVisible }
  print("Modo sin Dock y vuelta al modo normal OK")
}
