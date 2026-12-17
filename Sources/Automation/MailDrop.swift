// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public enum MailDrop {
  public static func draft(_ data: Data) throws -> Item {
    guard !data.isEmpty, data.count <= 10_000_000 else { throw Failure("Mensaje demasiado grande") }
    let lines = String(decoding: data.prefix(65536), as: UTF8.self).replacingOccurrences(
      of: "\r\n", with: "\n")
    guard let boundary = lines.range(of: "\n\n") else { throw Failure("Cabeceras incompletas") }
    let headers = lines[..<boundary.lowerBound].replacingOccurrences(
      of: "\n[ \t]+", with: " ", options: .regularExpression)
    var subject = ""
    var ids = [String]()
    for line in headers.split(separator: "\n") {
      let pair = line.split(separator: ":", maxSplits: 1)
      guard pair.count == 2 else { continue }
      let value = pair[1].trimmingCharacters(in: .whitespacesAndNewlines)
      switch pair[0].lowercased() {
      case "subject": subject = String(value.prefix(512))
      case "message-id": ids.append(value)
      default: break
      }
    }
    guard !subject.isEmpty || !ids.isEmpty else {
      throw Failure("Mensaje sin asunto ni identificador")
    }
    if subject.lowercased().hasPrefix("=?utf-8?b?"), subject.hasSuffix("?="),
      let payload = Data(base64Encoded: String(subject.dropFirst(10).dropLast(2))),
      let decoded = String(data: payload, encoding: .utf8)
    {
      subject = decoded
    }
    let title = subject.components(separatedBy: .controlCharacters).joined(separator: " ")
    var item = Item(title.isEmpty ? "Mensaje de correo" : title)
    item.confidential = true
    if ids.count == 1, ids[0].utf8.count <= 998,
      ids[0].range(of: #"^<[^<>\s@]+@[^<>\s@]+>$"#, options: .regularExpression) != nil,
      let escaped = ids[0].addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    {
      item.link = "message://" + escaped
    }
    return item
  }
}
