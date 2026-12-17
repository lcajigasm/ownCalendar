// SPDX-License-Identifier: MPL-2.0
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
    // AppKit sets the fullScreen style mask before the Space exists.
    private let transitioning = NSHashTable<NSWindow>.weakObjects()

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      let center = NotificationCenter.default
      let spaces = NSWorkspace.shared.notificationCenter
      spaces.removeObserver(self, name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
      if window != nil {
        spaces.addObserver(
          self, selector: #selector(refresh(_:)),
          name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
      }
      for name in [
        NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
        NSWindow.willEnterFullScreenNotification, NSWindow.willExitFullScreenNotification,
        NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification,
        NSWindow.didChangeOcclusionStateNotification,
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
      if let parent = note.object as? NSWindow, parent !== window {
        switch note.name {
        case NSWindow.willEnterFullScreenNotification, NSWindow.willExitFullScreenNotification:
          transitioning.add(parent)
        case NSWindow.didExitFullScreenNotification, NSWindow.didEnterFullScreenNotification:
          transitioning.remove(parent)
          if !parent.styleMask.contains(.fullScreen), let mini = window, mini.isVisible,
            mini.parent === parent
          {
            parent.removeChildWindow(mini)
            mini.orderFront(nil)
          }
        default: break
        }
      }
      schedule()
    }
    private func schedule() {
      DispatchQueue.main.async { [weak self] in
        guard let self, let mini = self.window else { return }
        self.configure()
        guard mini.isVisible else { return }
        // Split View can finish moving both calendars after didEnterFullScreen.
        // Re-evaluate the active Space when WindowServer updates occlusion.
        if let parent = mini.parent, !self.transitioning.contains(parent),
          !parent.isOnActiveSpace || !parent.styleMask.contains(.fullScreen)
        {
          parent.removeChildWindow(mini)
        }
        guard !mini.isOnActiveSpace, mini.parent == nil,
          let calendar = NSApp.windows.first(where: {
            !self.transitioning.contains($0) && $0 !== mini && $0.isVisible && $0.isOnActiveSpace
              && $0.styleMask.contains(.fullScreen)
              && $0.toolbar?.allowsUserCustomization == true
          })
        else { return }
        calendar.addChildWindow(mini, ordered: .above)
        mini.orderFront(nil)
      }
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

@MainActor private final class FullScreenProbe: NSObject {
  var entered = false
  var exited = false
  init(_ window: NSWindow) {
    super.init()
    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(observe(_:)), name: NSWindow.didEnterFullScreenNotification,
      object: window)
    center.addObserver(
      self, selector: #selector(observe(_:)), name: NSWindow.didExitFullScreenNotification,
      object: window)
  }
  @objc private func observe(_ note: Notification) {
    if note.name == NSWindow.didEnterFullScreenNotification { entered = true }
    if note.name == NSWindow.didExitFullScreenNotification { exited = true }
    print("Window transition", note.name.rawValue)
  }
}

@MainActor func auditWindowModes(_ primary: NSWindow, open: OpenWindowAction) async throws {
  func waitFor(_ line: Int = #line, _ predicate: () -> Bool) async throws {
    for _ in 0..<100 {
      if predicate() { return }
      try await Task.sleep(for: .milliseconds(100))
    }
    print(
      "Window timeout", NSStringFromRect(primary.frame), primary.isOnActiveSpace,
      primary.styleMask.contains(.fullScreen), "app active", NSApp.isActive)
    if let mini = WindowCheck.mini {
      print(
        "Mini timeout", mini.isOnActiveSpace, mini.isVisible, mini.parent != nil,
        mini.occlusionState.contains(.visible))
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
  NSApp.activate(ignoringOtherApps: true)
  try await waitFor { NSApp.isActive }
  try await Task.sleep(for: .milliseconds(500))
  let frame = primary.frame
  print("Normal frame", NSStringFromRect(frame))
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
  let transitions = FullScreenProbe(primary)
  primary.toggleFullScreen(nil)
  try await waitFor {
    transitions.entered && primary.styleMask.contains(.fullScreen) && primary.isOnActiveSpace
      && mini.isOnActiveSpace
      && mini.isVisible && mini.occlusionState.contains(.visible)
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
    transitions.exited && !primary.styleMask.contains(.fullScreen) && primary.isOnActiveSpace
      && mini.isOnActiveSpace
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

@MainActor enum RelaunchAudit {
  static let enabled =
    smoke && CommandLine.arguments.contains("--audit-relaunch")
    && (Bundle.main.bundleIdentifier == "dev.owncalendar.mac.RelaunchCheck"
      || ProcessInfo.processInfo.environment["OWNCAL_RUNNER"] == "github-hosted")
  static let seed = CommandLine.arguments.contains("--seed-scenes")
  static let baseDate = Double.random(in: 700_000_000..<800_000_000).rounded()
  static var scenes: [() -> [String]] = []
  static var configure: [() -> Void] = []
  static func run(open: OpenWindowAction) async {
    try? await Task.sleep(for: .seconds(1))
    print("Inicio de la prueba de ventanas", seed ? "guardar" : "restaurar", scenes.count)
    fflush(stdout)
    if seed && scenes.count == 1 { open(id: "main") }
    for _ in 0..<50 where scenes.count < 2 { try? await Task.sleep(for: .milliseconds(100)) }
    try? await Task.sleep(for: .seconds(1))
    let windows = NSApp.windows.filter {
      $0.isVisible && $0.toolbar?.allowsUserCustomization == true
    }
    guard scenes.count == 2, windows.count == 2 else { exit(27) }
    if seed {
      // SceneStorage can finish restoring the previous session after the view task starts.
      for apply in configure { apply() }
      try? await Task.sleep(for: .seconds(1))
      for (index, window) in windows.enumerated() {
        let bounds = NSScreen.screens[index % NSScreen.screens.count].visibleFrame
        let width = min(bounds.width, CGFloat(950 + index * 60))
        let height = min(bounds.height, CGFloat(680 + index * 50))
        let x = min(bounds.maxX - width, bounds.minX + CGFloat(20 + index * 64))
        let y = min(bounds.maxY - height, bounds.minY + CGFloat(30 + index * 60))
        window.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
      }
      try? await Task.sleep(for: .seconds(1))
    }
    for (index, scene) in scenes.enumerated() {
      let fields = scene()
      print("SCENE", fields.joined(separator: "|"))
      if seed && fields.last != String(Int(baseDate) + index * 90_000_000) {
        print("No se aplicó la fecha nueva de la prueba")
        exit(32)
      }
    }
    for window in windows {
      guard let toolbar = window.toolbar else { exit(28) }
      print("FRAME", toolbar.identifier, NSStringFromRect(window.frame))
    }
    fflush(stdout)
    let pair = CommandLine.arguments.contains("--audit-split")
    if pair || CommandLine.arguments.contains("--audit-tiles") {
      guard
        let screen = NSScreen.screens.max(by: { $0.visibleFrame.width < $1.visibleFrame.width }),
        screen.visibleFrame.width >= 1820
      else {
        print("Se necesita una pantalla con espacio para dos ventanas de 900 puntos")
        exit(30)
      }
      let halves = screen.visibleFrame.divided(
        atDistance: screen.visibleFrame.width / 2, from: .minXEdge)
      windows[0].setFrame(halves.slice.insetBy(dx: 4, dy: 8), display: true)
      windows[1].setFrame(halves.remainder.insetBy(dx: 4, dy: 8), display: true)
      windows[0].makeKeyAndOrderFront(nil)
      open(id: "mini")
      try? await Task.sleep(for: .seconds(1))
      guard windows.allSatisfy({ $0.isVisible && $0.screen == screen }),
        windows[0].frame.maxX <= windows[1].frame.minX,
        !splitVisible(windows), WindowCheck.mini?.isVisible == true
      else { exit(31) }
      print("Mosaico normal con miniagenda verificado por separado de Split View")
      fflush(stdout)
      if !pair {
        NSApp.terminate(nil)
        return
      }
      var previous = ""
      for _ in 0..<600 {
        try? await Task.sleep(for: .milliseconds(200))
        let status = (windows + [WindowCheck.mini].compactMap { $0 }).map { window in
          let display = window.screen.map { NSStringFromRect($0.frame) } ?? "none"
          return "frame=\(NSStringFromRect(window.frame)) screen=\(display)"
            + " active=\(window.isOnActiveSpace) full=\(window.styleMask.contains(.fullScreen))"
            + " visible=\(window.isVisible) exposed=\(window.occlusionState.contains(.visible))"
            + " child=\(window.parent != nil)"
        }.joined(separator: "\n")
        if status != previous {
          print("Split View status", status, separator: "\n")
          fflush(stdout)
          previous = status
        }
        if splitVisible(windows) {
          try? await Task.sleep(for: .seconds(1))
          if splitVisible(windows) {
            print("Split View y miniagenda visibles en el mismo espacio")
            fflush(stdout)
            NSApp.terminate(nil)
            return
          }
        }
      }
      print("No se pudo confirmar Split View en dos minutos")
      exit(29)
    }
    NSApp.terminate(nil)
  }

  private static func splitVisible(_ windows: [NSWindow]) -> Bool {
    guard windows.count == 2, let screen = windows.first?.screen,
      let mini = WindowCheck.mini, mini.isOnActiveSpace, mini.occlusionState.contains(.visible),
      windows.allSatisfy({
        $0.screen == screen && $0.isOnActiveSpace && $0.styleMask.contains(.fullScreen)
          && $0.occlusionState.contains(.visible)
      })
    else { return false }
    let frames = windows.map(\.frame).sorted { $0.minX < $1.minX }
    let left = frames[0]
    let right = frames[1]
    let display = screen.frame
    return abs(left.maxX - right.minX) < 40 && left.width > 0 && right.width > 0
      && abs(left.minX - display.minX) < 40 && abs(right.maxX - display.maxX) < 40
      && min(left.height, right.height) > display.height * 0.85
  }
}

// Some WindowServer configurations restore SwiftUI scenes at their minimum size.
// Keep normal geometry with the scene, without accumulating per-window defaults.
struct SceneFrame: NSViewRepresentable {
  @SceneStorage("ownCalendar.normalFrame") private var saved = ""
  final class Marker: NSView {
    var descriptor: Binding<String>?
    private var ready = false
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      let center = NotificationCenter.default
      for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
        center.removeObserver(self, name: name, object: nil)
        if let window {
          center.addObserver(self, selector: #selector(record), name: name, object: window)
        }
      }
      ready = false
      guard let window else { return }
      DispatchQueue.main.async { [weak self, weak window] in
        guard let self, let window, self.window === window else { return }
        if let value = self.descriptor?.wrappedValue, !value.isEmpty,
          !window.styleMask.contains(.fullScreen), !window.inLiveResize
        {
          // AppKit adjusts this descriptor if the original display was disconnected.
          window.setFrame(from: value)
        }
        self.ready = true
      }
    }
    @objc private func record() {
      guard ready, let window, window.isVisible, !window.isMiniaturized,
        !window.styleMask.contains(.fullScreen)
      else { return }
      DispatchQueue.main.async { [weak self, weak window] in
        guard let self, let window, self.window === window, self.ready,
          !window.styleMask.contains(.fullScreen)
        else { return }
        if self.descriptor?.wrappedValue != window.frameDescriptor {
          self.descriptor?.wrappedValue = window.frameDescriptor
        }
      }
    }
  }
  func makeNSView(context: Context) -> Marker { Marker() }
  func updateNSView(_ nsView: Marker, context: Context) { nsView.descriptor = $saved }
}
