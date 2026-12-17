// SPDX-License-Identifier: MPL-2.0
import Carbon
import ServiceManagement
import SwiftUI

extension Notification.Name {
  static let showMini = Notification.Name("dev.owncalendar.mini")
}
final class HotKey {
  static let shared = HotKey()
  private var key: EventHotKeyRef?
  private var listener: EventHandlerRef?
  private init() {
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var identifier = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &identifier) == noErr,
          identifier.signature == 0x4F43_414C
        else { return OSStatus(eventNotHandledErr) }
        NotificationCenter.default.post(name: .showMini, object: nil)
        return noErr
      }, 1, &type, nil, &listener)
  }
  func install(_ code: Int) -> Bool {
    if let key {
      UnregisterEventHotKey(key)
      self.key = nil
    }
    guard code >= 0 else { return true }
    return RegisterEventHotKey(
      UInt32(code), UInt32(cmdKey | optionKey), EventHotKeyID(signature: 0x4F43_414C, id: 1),
      GetApplicationEventTarget(), 0, &key) == noErr
  }
}
struct MenuSettings: View {
  @AppStorage("hotkey") var shortcut = -1
  @LocalState var issue = ""
  @LocalState var login = SMAppService.mainApp.status == .enabled
  var body: some View {
    Form {
      DockToggle()
      Picker("Abrir miniagenda", selection: $shortcut) {
        Text("Sin atajo global").tag(-1)
        Text("⌥⌘C").tag(kVK_ANSI_C)
        Text("⌥⌘M").tag(kVK_ANSI_M)
        Text("⌥⌘J").tag(kVK_ANSI_J)
      }.onChange(of: shortcut) { _, new in
        issue = HotKey.shared.install(new) ? "" : "Atajo no disponible"
      }
      Toggle(
        "Iniciar sesión con ownCalendar",
        isOn: Binding(
          get: { login },
          set: { enabled in
            do {
              if enabled {
                try SMAppService.mainApp.register()
              } else {
                try SMAppService.mainApp.unregister()
              }
              login = SMAppService.mainApp.status == .enabled
              issue =
                SMAppService.mainApp.status == .requiresApproval
                ? "Revisa los ítems de inicio en Ajustes del Sistema." : ""
            } catch { issue = error.localizedDescription }
          }))
      Text(
        "Al cerrar las ventanas la miniagenda sigue activa. Salir con ⌘Q detiene la actualización en segundo plano."
      )
      Text(issue).foregroundStyle(.orange)
    }.padding(24).frame(width: 450)
  }
}
