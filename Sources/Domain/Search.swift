// SPDX-License-Identifier: MPL-2.0
import Foundation

extension Item {
  public func search(_ input: String) -> Bool {
    let tokens = input.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    let mode = tokens.first?.lowercased()
    let conditions =
      ["alguna", "ninguna", "todas"].contains(mode ?? "") ? Array(tokens.dropFirst()) : tokens
    let matches = conditions.map { term -> Bool in
      let parts = term.split(separator: ":", maxSplits: 1)
      guard parts.count == 2 else { return self.matches(term) }
      let field: String
      switch parts[0].lowercased() {
      case "cuenta": field = identity?.account ?? group
      case "cal": field = group
      case "tipo": field = task ? "tarea" : "evento"
      case "estado": field = done ? "completada" : status ?? "pendiente"
      case "persona":
        field = ((guests ?? []) + (participants ?? []).map(\.address)).joined(separator: " ")
      case "lugar": field = place
      case "nota": field = notes
      case "tag": field = tags
      case "fecha":
        let d = calendar.dateComponents([.year, .month, .day], from: start)
        field = String(format: "%04d-%02d-%02d", d.year ?? 0, d.month ?? 0, d.day ?? 0)
      default: return self.matches(term)
      }
      return field.localizedStandardContains(String(parts[1]))
    }
    switch mode {
    case "alguna": return matches.contains(true)
    case "ninguna": return !matches.contains(true)
    default: return !matches.contains(false)
    }
  }
  public func replacing(_ needle: String, with value: String) -> Item? {
    guard remote == nil, !needle.isEmpty else { return nil }
    var row = self
    for field in [\Item.title, \.notes, \.place, \.tags] {
      row[keyPath: field] = row[keyPath: field].replacingOccurrences(
        of: needle, with: value, options: .caseInsensitive)
    }
    return row != self && !row.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      ? row : nil
  }
}
