// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import dnssd

/// DNS-SD only proposes a URL. Sending an account key always requires a separate user action.
@MainActor public final class LocalDiscovery {
  public static let service = "_owncalendar._tcp"
  private struct Instance: Hashable { let interface: UInt32, name: String }
  private var browser: DNSServiceRef?
  private var resolving: [Instance: DNSServiceRef] = [:]
  private var found: [Instance: URL] = [:]
  private var timeout: Task<Void, Never>?
  private static var callbacks: [DNSServiceRef: LocalDiscovery] = [:]
  private var update: ([URL], Bool) -> Void = { _, _ in }
  public init() {}

  public static func endpoint(host: String, port: UInt16) -> URL? {
    let name = host.lowercased()
    guard port > 0, name.hasSuffix(".local."), name.utf8.count <= 70 else { return nil }
    let label = name.dropLast(7)
    guard !label.isEmpty, label.first != "-", label.last != "-",
      label.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 })
    else { return nil }
    return URL(string: "https://" + label + ".local:" + String(port))
  }
  private func schedule(_ ref: DNSServiceRef) throws {
    guard DNSServiceSetDispatchQueue(ref, .main) == 0 else {
      DNSServiceRefDeallocate(ref)
      throw Failure("No se pudo iniciar Bonjour")
    }
    Self.callbacks[ref] = self
  }
  private func release(_ ref: DNSServiceRef) {
    Self.callbacks[ref] = nil
    DNSServiceRefDeallocate(ref)
  }
  private func publish(_ failed: Bool = false) {
    update(Set(found.values).sorted { $0.absoluteString < $1.absoluteString }, failed)
  }
  public func start(localOnly: Bool = false, update: @escaping ([URL], Bool) -> Void) throws {
    stop()
    var ref: DNSServiceRef?
    let status = DNSServiceBrowse(
      &ref, 0, localOnly ? kDNSServiceInterfaceIndexLocalOnly : 0, Self.service, "local.",
      { ref, flags, index, error, name, _, _, _ in
        MainActor.assumeIsolated {
          guard let ref, let owner = LocalDiscovery.callbacks[ref] else { return }
          guard error == 0, let name else {
            owner.publish(true)
            owner.stop()
            return
          }
          owner.change(
            Instance(interface: index, name: String(cString: name)),
            added: flags & UInt32(kDNSServiceFlagsAdd) != 0)
        }
      }, nil)
    guard status == 0, let ref else { throw Failure("Bonjour no está disponible") }
    try schedule(ref)
    browser = ref
    self.update = update
    timeout = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(20)) } catch { return }
      self?.stop()
    }
  }
  private func change(_ key: Instance, added: Bool) {
    if let previous = resolving.removeValue(forKey: key) { release(previous) }
    found[key] = nil
    publish()
    guard added, resolving.count < 64 else { return }
    var ref: DNSServiceRef?
    let status = DNSServiceResolve(
      &ref, 0, key.interface, key.name, Self.service, "local.",
      { ref, _, _, error, _, target, port, _, _, _ in
        MainActor.assumeIsolated {
          guard let ref, let owner = LocalDiscovery.callbacks[ref],
            let instance = owner.resolving.first(where: { $0.value == ref })?.key
          else { return }
          if error == 0, let target {
            owner.found[instance] = LocalDiscovery.endpoint(
              host: String(cString: target), port: UInt16(bigEndian: port))
          } else {
            owner.found[instance] = nil
          }
          owner.publish()
        }
      }, nil)
    guard status == 0, let ref else { return }
    do {
      try schedule(ref)
      resolving[key] = ref
    } catch { publish(true) }
  }
  public func stop() {
    timeout?.cancel()
    timeout = nil
    if let browser { release(browser) }
    browser = nil
    for ref in resolving.values { release(ref) }
    resolving.removeAll()
    found.removeAll()
    update = { _, _ in }
  }
}
