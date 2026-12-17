// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public enum ContactLinks {
  public static func busyContacts(_ address: String) -> URL? {
    let trimmed = address.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty, trimmed.count <= 512, !trimmed.contains(where: { $0.isNewline }),
      let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    else { return nil }
    return URL(string: "busycontacts://show/" + encoded)
  }
  public static func normalized(_ address: String) -> String {
    address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }
}
extension Item {
  public mutating func linkContact(_ id: String) {
    var value = details ?? LocalDetails()
    var ids = value.contactIDs ?? []
    if !ids.contains(id) { ids.append(id) }
    value.contactIDs = ids
    details = value
  }
  public func relates(to id: String, emails: [String]) -> Bool {
    if details?.contactIDs?.contains(id) == true { return true }
    let addresses = Set(emails.map(ContactLinks.normalized)).subtracting([""])
    return ((guests ?? []) + (participants ?? []).map(\.address)).contains {
      addresses.contains(ContactLinks.normalized($0))
    }
  }
}
