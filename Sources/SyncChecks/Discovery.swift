// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import Providers
import dnssd

@MainActor func verifyDiscovery() async throws {
  for invalid in [
    "host.local.example.", "host.example.", "-host.local.", "u@host.local.", "foo/bar.local.",
    "a.b.local.",
  ] {
    guard LocalDiscovery.endpoint(host: invalid, port: 443) == nil else {
      throw Failure("Se aceptó una dirección no local")
    }
  }
  let browser = LocalDiscovery()
  var seen = [URL]()
  var error = false
  try browser.start(localOnly: true) { urls, failed in
    seen = urls
    error = failed
  }
  defer { browser.stop() }
  var service: DNSServiceRef?
  let code = DNSServiceRegister(
    &service, 0, kDNSServiceInterfaceIndexLocalOnly, "Demo-" + UUID().uuidString,
    LocalDiscovery.service, "local.", "sample-mac.local.", UInt16(7443).bigEndian, 0, nil, nil, nil)
  guard code == 0, let service else { throw Failure("Registro DNS-SD local fallido") }

  let target = URL(string: "https://sample-mac.local:7443")!
  for _ in 0..<50 {
    if seen.contains(target) || error { break }
    try await Task.sleep(for: .milliseconds(100))
  }
  DNSServiceRefDeallocate(service)
  guard seen.contains(target), !error else { throw Failure("No se encontró el anuncio local") }
  for _ in 0..<50 {
    if !seen.contains(target) || error { break }
    try await Task.sleep(for: .milliseconds(100))
  }
  guard !error, !seen.contains(target) else { throw Failure("No se retiró el anuncio local") }
  print("Bonjour · registro, descubrimiento y retirada en este Mac OK")
}
