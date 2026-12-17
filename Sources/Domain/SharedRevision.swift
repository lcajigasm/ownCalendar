// SPDX-License-Identifier: MPL-2.0
import Foundation

public struct SharedRevision: Codable, Equatable {
  public let version: Int
  public let token: UUID
  public let items: [Item]
  public init(items: [Item]) {
    version = 1
    token = UUID()
    self.items = items.map { item in
      var row = item
      row.attachments = nil
      row.details = nil
      row.hidden = false
      row.identity = nil
      row.remote = nil
      row.unmapped = nil
      return row
    }
  }
}
