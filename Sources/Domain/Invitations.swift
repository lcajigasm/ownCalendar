// SPDX-License-Identifier: MPL-2.0
import Foundation

public enum Method: String, Codable, CaseIterable {
  case request = "REQUEST"
  case cancel = "CANCEL"
  case reply = "REPLY"
  case counter = "COUNTER"
}
public struct Invitation: Codable, Equatable, Identifiable {
  public var id = UUID()
  public let method: Method
  public let row: Item
  public let sequence: Int
  public let stamp: String
  public var processed = false
  public var sender: String {
    let organizer = method == .request || method == .cancel
    return row.participants?.first(where: { ($0.role == .organizer) == organizer })?.address
      .lowercased() ?? ""
  }
  public var organizer: String {
    row.participants?.first(where: { $0.role == .organizer })?.address.lowercased() ?? ""
  }
  public init(_ method: Method, row: Item, sequence: Int, stamp: String) {
    self.method = method
    self.row = row
    self.sequence = sequence
    self.stamp = stamp
  }
  public static func parse(_ raw: String) throws -> Invitation {
    let lines = raw.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n").map(
      String.init)
    let items = try Exchange.parse(raw)
    guard items.count == 1, let row = items.first, !row.task,
      lines.filter({ $0.hasPrefix("UID:") && $0.count > 4 }).count == 1,
      lines.filter({ $0.hasPrefix("METHOD:") }).count == 1,
      row.participants?.filter({ $0.role == .organizer }).count == 1,
      let line = lines.first(where: { $0.hasPrefix("METHOD:") }),
      let method = Method(rawValue: String(line.dropFirst(7))),
      let stamp = lines.first(where: { $0.hasPrefix("DTSTAMP:") }), stamp.count == 24,
      stamp.last == "Z",
      Exchange.formatter(TimeZone(secondsFromGMT: 0)!, false).date(
        from: String(stamp.dropFirst(8).dropLast())) != nil
    else { throw Failure("Se esperaba una invitación iTIP con fecha") }
    let invitation = Invitation(
      method, row: row, sequence: row.sequence ?? 0, stamp: String(stamp.dropFirst(8)))
    guard !invitation.organizer.isEmpty, !invitation.sender.isEmpty else {
      throw Failure("Falta organizador o remitente")
    }
    return invitation
  }
  public func calendarData(to recipients: [String]) throws -> Data {
    let audience = (row.participants ?? []).filter { $0.role != .organizer }.map {
      $0.address.lowercased()
    }
    let allowed = (method == .request || method == .cancel) ? audience : [organizer]
    guard !recipients.isEmpty, Set(recipients.map { $0.lowercased() }).count == recipients.count,
      recipients.allSatisfy({ allowed.contains($0.lowercased()) }),
      !audience.contains(organizer), sequence >= 0, sequence < Int32.max,
      row.participants?.filter({ $0.role == .organizer }).count == 1,
      ([sender] + recipients + (row.participants ?? []).map(\.address)).allSatisfy({
        !$0.contains(where: { $0.isNewline })
          && $0.range(of: #"^[A-Za-z0-9._+%-]+@[A-Za-z0-9.-]+$"#, options: .regularExpression)
            != nil
      })
    else { throw Failure("Revisa las direcciones de correo") }
    var event = row
    event.unmapped = nil
    event.alert = -1
    event.alarms = nil
    event.sequence = sequence
    if method == .cancel { event.status = "CANCELLED" }
    let ics = Exchange.ics([event]).replacingOccurrences(
      of: "BEGIN:VCALENDAR\r\n", with: "BEGIN:VCALENDAR\r\nMETHOD:" + method.rawValue + "\r\n")
    return Data(ics.utf8)
  }
  public func message(to recipients: [String]) throws -> Data {
    let payload = try calendarData(to: recipients).base64EncodedString(options: [
      .lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed,
    ])
    let headers = [
      "From: " + sender, "To: " + recipients.joined(separator: ", "),
      "Subject: =?UTF-8?B?" + Data(row.title.utf8).base64EncodedString() + "?=", "X-Unsent: 1",
      "MIME-Version: 1.0", "Content-Type: text/calendar; charset=UTF-8; method=" + method.rawValue,
      "Content-Transfer-Encoding: base64", "", payload,
    ]
    return Data(headers.joined(separator: "\r\n").utf8)
  }
}
extension Agenda {
  public mutating func receive(_ notice: Invitation) throws {
    guard notice.sequence >= 0, notice.sequence < Int32.max, !notice.organizer.isEmpty else {
      throw Failure("Revisión inválida")
    }
    if notice.method == .reply || notice.method == .counter {
      guard
        let target = items.first(where: {
          $0.uid == notice.row.uid && $0.original == notice.row.original
        }),
        (target.sequence ?? 0) == notice.sequence,
        target.participants?.contains(where: {
          $0.role == .organizer && $0.address.lowercased() == notice.organizer
        }) == true,
        target.participants?.contains(where: {
          $0.role != .organizer && $0.address.lowercased() == notice.sender
        }) == true
      else { throw Failure("La respuesta no corresponde a una convocatoria vigente") }
    }
    let history = (inbox ?? []).filter {
      $0.row.uid == notice.row.uid
        && ($0.row.original == notice.row.original
          || $0.row.original == nil && $0.method == .cancel)
        && $0.organizer == notice.organizer
    }
    let relevant = history.filter {
      ($0.sender == notice.sender && $0.method == notice.method) || $0.method == .cancel
        || $0.method == .request
    }
    guard
      !relevant.contains(where: {
        $0.sequence > notice.sequence
          || ($0.sequence == notice.sequence
            && ($0.stamp >= notice.stamp && $0.sender == notice.sender || $0.method == .cancel))
      })
    else { throw Failure("Mensaje duplicado o antiguo") }
    var list = inbox ?? []
    for i in list.indices
    where relevant.contains(list[i]) && list[i].sender == notice.sender
      && list[i].row.original == notice.row.original
    {
      list[i].processed = true
    }
    list.append(notice)
    inbox = list
  }
  public mutating func apply(_ notice: Invitation, response: String) throws {
    guard let index = inbox?.firstIndex(where: { $0 == notice && !$0.processed }) else {
      throw Failure("Mensaje ya resuelto")
    }
    var row = notice.row
    row.sequence = notice.sequence
    let series = items.filter {
      $0.uid == row.uid && ($0.original == nil || row.original == nil && notice.method == .cancel)
    }
    guard
      series.allSatisfy({ entry in
        (entry.sequence ?? 0) <= notice.sequence
          && entry.participants?.contains(where: {
            $0.role == .organizer && $0.address.lowercased() == notice.organizer
          }) == true
      }),
      !(inbox ?? []).contains(where: {
        $0.row.uid == row.uid && $0.organizer == notice.organizer && $0.row.original == nil
          && $0.method == .cancel && $0.id != notice.id && $0.sequence >= notice.sequence
      })
    else { throw Failure("Serie distinta, cancelada o más reciente") }
    let existing = items.first { $0.uid == row.uid && $0.original == row.original }
    if let existing {
      guard
        existing.participants?.contains(where: {
          $0.role == .organizer && $0.address.lowercased() == notice.organizer
        }) == true, (existing.sequence ?? 0) <= notice.sequence
      else { throw Failure("Organizador distinto o revisión obsoleta") }
      row.id = existing.id
      row.details = existing.details
      row.group = existing.group
      row.attachments = existing.attachments
    }
    switch notice.method {
    case .cancel:
      if row.original == nil {
        items.removeAll { $0.uid == row.uid }
      } else if let existing {
        replace(existing, with: nil, single: false)
      }
      if let date = row.original,
        let i = items.firstIndex(where: {
          $0.uid == row.uid && $0.original == nil
            && $0.participants?.contains(where: {
              $0.address.lowercased() == notice.organizer && $0.role == .organizer
            }) == true
        })
      {
        items[i].excluded.append(date)
      }
    case .request:
      row.status = response
      row.busy = response != "DECLINED"
      Exchange.merge([row], into: &self)
    case .reply:
      guard var existing, (existing.sequence ?? 0) == notice.sequence,
        let i = existing.participants?.firstIndex(where: {
          $0.role != .organizer && $0.address.lowercased() == notice.sender
        }), let answer = row.participants?.first(where: { $0.role != .organizer })
      else { throw Failure("Respuesta de participante desconocido") }
      existing.participants?[i].response = answer.response
      existing.comment = row.comment
      save(existing)
    case .counter:
      guard var existing, (existing.sequence ?? 0) == notice.sequence,
        existing.participants?.contains(where: {
          $0.role != .organizer && $0.address.lowercased() == notice.sender
        }) == true
      else { throw Failure("Propuesta desconocida") }
      if response == "ACCEPTED" {
        existing.start = row.start
        existing.end = row.end
        existing.sequence = notice.sequence + 1
        save(existing)
      }
    }
    inbox?[index].processed = true
  }
}

public struct OutgoingMeeting {
  public let notice: Invitation
  public let recipients: [String]
  public init(_ row: Item, method: Method, affected: String = "", occurrence: Date? = nil) throws {
    guard !row.task, row.end > row.start, !row.title.isEmpty,
      method == .request || method == .cancel, (row.sequence ?? 0) >= 0,
      (row.sequence ?? 0) < Int32.max - 1
    else { throw Failure("Comprueba los datos de la convocatoria") }
    var event = row
    if let occurrence {
      event = row.standalone
      event.uid = row.uid
      event.original = occurrence
    }
    let people = (row.participants ?? []).filter { $0.role != .organizer }.map(\.address)
    let targets =
      affected.isEmpty
      ? people
      : affected.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    recipients = targets
    notice = Invitation(method, row: event, sequence: (row.sequence ?? 0) + 1, stamp: "")
    _ = try notice.calendarData(to: targets)
  }
}
