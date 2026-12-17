// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import SQLite3

public final class Store {
  private var db: OpaquePointer?
  private let lock = NSRecursiveLock()
  public let readOnly: Bool
  public var didChange: ((Set<UUID>) -> Void)?
  public convenience init(_ url: URL, readOnly: Bool = false) throws {
    try self.init(url, readOnly: readOnly, frozen: false)
  }
  // Only for a private, complete snapshot. Immutable mode ignores the WAL.
  private init(_ url: URL, readOnly: Bool, frozen: Bool) throws {
    self.readOnly = readOnly
    let exists = FileManager.default.fileExists(atPath: url.path)
    let flags = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
    let name =
      frozen
      ? url.appending(queryItems: [URLQueryItem(name: "immutable", value: "1")]).absoluteString
      : url.path
    guard
      sqlite3_open_v2(
        name, &db, flags | SQLITE_OPEN_FULLMUTEX | (frozen ? SQLITE_OPEN_URI : 0), nil) == SQLITE_OK
    else {
      throw Failure("No se pudo abrir la agenda")
    }
    sqlite3_busy_timeout(db, 3000)
    try run("PRAGMA foreign_keys=ON")
    guard try scalar("PRAGMA quick_check") == "ok" else { throw Failure("Base de datos dañada") }
    if readOnly { return }
    let version = try scalar("PRAGMA user_version")
    guard version == "0" || version == "1" else {
      throw Failure("La base requiere una versión posterior")
    }
    if version == "0" {
      if exists {
        try backup(
          to: url.deletingLastPathComponent().appending(
            path: "pre-v1-" + UUID().uuidString + ".sqlite"))
      }
      try transaction {
        try run(
          """
          CREATE TABLE IF NOT EXISTS revisions(id INTEGER PRIMARY KEY,payload BLOB NOT NULL);
          CREATE TABLE collections(name TEXT PRIMARY KEY NOT NULL);
          CREATE TABLE entries(id TEXT PRIMARY KEY,collection TEXT NOT NULL REFERENCES collections(name),starts REAL,ends REAL,repeats INTEGER);
          CREATE INDEX period ON entries(starts,ends);
          CREATE INDEX byCollection ON entries(collection,starts);
          CREATE VIRTUAL TABLE search USING fts5(id UNINDEXED,body,tokenize='unicode61 remove_diacritics 2');
          CREATE TABLE queue(seq INTEGER PRIMARY KEY AUTOINCREMENT,object TEXT NOT NULL,action TEXT NOT NULL,payload TEXT NOT NULL);
          CREATE TABLE drafts(id TEXT PRIMARY KEY,payload TEXT NOT NULL);
          PRAGMA user_version=1;
          """)
        for row in try load().items { try index(row) }
      }
    }
    try run(
      "CREATE TABLE IF NOT EXISTS replicas(id INTEGER PRIMARY KEY CHECK(id=1),payload TEXT NOT NULL)"
    )
    try run("PRAGMA journal_mode=WAL")
  }
  deinit { sqlite3_close(db) }
  private var error: Failure {
    if sqlite3_errcode(db) == SQLITE_FULL {
      return Failure(
        "No hay espacio suficiente para guardar la agenda. Libera espacio y vuelve a intentarlo.")
    }
    return Failure(String(cString: sqlite3_errmsg(db)))
  }
  private func transaction(_ body: () throws -> Void) throws {
    guard !readOnly else { throw Failure("Recuperación de solo lectura") }
    try run("BEGIN IMMEDIATE")
    do {
      try body()
      try run("COMMIT")
    } catch {
      try? run("ROLLBACK")
      throw error
    }
  }
  private func run(_ sql: String) throws {
    guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw error }
  }
  private func values(_ sql: String, _ args: [String] = []) throws -> [String] {
    lock.lock()
    defer { lock.unlock() }
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw error }
    defer { sqlite3_finalize(statement) }
    for (i, s) in args.enumerated() {
      guard
        sqlite3_bind_text(
          statement, Int32(i + 1), s, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
          == SQLITE_OK
      else { throw error }
    }
    var result: [String] = []
    while true {
      let code = sqlite3_step(statement)
      if code == SQLITE_DONE { return result }
      guard code == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { throw error }
      result.append(String(cString: text))
    }
  }
  private func scalar(_ sql: String) throws -> String? { try values(sql).first }
  public func backup(to url: URL) throws {
    lock.lock()
    defer { lock.unlock() }
    guard !FileManager.default.fileExists(atPath: url.path) else {
      throw Failure("La copia ya existe")
    }
    var target: OpaquePointer?
    guard sqlite3_open(url.path, &target) == SQLITE_OK else {
      throw Failure("No se puede crear la copia")
    }
    defer { sqlite3_close(target) }
    guard let task = sqlite3_backup_init(target, "main", db, "main") else { throw error }
    let status = sqlite3_backup_step(task, -1)
    guard sqlite3_backup_finish(task) == SQLITE_OK, status == SQLITE_DONE else {
      throw Failure("No se pudo completar la copia")
    }
  }
  public static func validateRestore(_ url: URL) throws -> Agenda {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let temporary = directory.appending(path: "restore.sqlite")
    if let source = try? Store(url, readOnly: true) {
      // The backup API includes committed changes still in the live WAL.
      try source.backup(to: temporary)
    } else {
      // A detached WAL-mode backup can lack the auxiliary files required by
      // macOS SQLite. Never fall back to the main file for a live journal.
      func detached() -> Bool {
        !["-wal", "-shm", "-journal"].contains {
          FileManager.default.fileExists(atPath: url.path + $0)
        }
      }
      guard detached(), try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
      else {
        throw Failure("No se pudo verificar el diario de la copia")
      }
      try FileManager.default.copyItem(at: url, to: temporary)
      guard detached() else { throw Failure("La copia está en uso") }
    }
    let copy = try Store(temporary, readOnly: true, frozen: true)
    guard let version = try copy.scalar("PRAGMA user_version"), ["0", "1"].contains(version),
      let payload = try copy.scalar("SELECT payload FROM revisions ORDER BY id DESC LIMIT 1"),
      let bytes = Data(base64Encoded: payload)
    else { throw Failure("La copia no contiene una revisión compatible") }
    return try Backup.decode(bytes)
  }
  public func load(previous: Bool = false) throws -> Agenda {
    guard
      let value = try scalar(
        "SELECT payload FROM revisions ORDER BY id DESC LIMIT 1 OFFSET \(previous ? 1:0)")
    else { return Agenda() }
    guard let data = Data(base64Encoded: value) else { throw Failure("Copia ilegible") }
    return try JSONDecoder().decode(Agenda.self, from: data)
  }
  private func index(_ row: Item) throws {
    let id = row.id.uuidString
    _ = try values("INSERT OR IGNORE INTO collections VALUES(?)", [row.group])
    _ = try values(
      "INSERT OR REPLACE INTO entries VALUES(?,?,?,?,?)",
      [
        id, row.group, String(row.start.timeIntervalSince1970),
        String(row.end.timeIntervalSince1970),
        row.frequency != .once || row.extraDates != nil ? "1" : "0",
      ])
    _ = try values(
      "INSERT INTO search VALUES(?,?)",
      [
        id,
        [row.title, row.group, row.notes, row.place, row.tags, row.link].joined(separator: " "),
      ])
  }
  public func lookup(_ range: Range<Date>, group: String? = nil, text: String = "") throws -> Set<
    UUID
  > {
    var sql = "SELECT id FROM entries WHERE (repeats=1 OR (starts<? AND ends>?))"
    var params = [
      String(range.upperBound.timeIntervalSince1970),
      String(range.lowerBound.timeIntervalSince1970),
    ]
    if let group {
      sql += " AND collection=?"
      params.append(group)
    }
    if !text.isEmpty {
      sql += " AND id IN (SELECT id FROM search WHERE search MATCH ?)"
      params.append("\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"*")
    }
    return Set(try values(sql, params).compactMap(UUID.init(uuidString:)))
  }
  public func rebuild() throws {
    lock.lock()
    defer { lock.unlock() }
    try transaction {
      try run("DELETE FROM entries; DELETE FROM search; DELETE FROM collections")
      for row in try load().items { try index(row) }
    }
  }
  public func saveDraft(_ row: Item) throws {
    lock.lock()
    defer { lock.unlock() }
    guard !readOnly else { throw Failure("Solo lectura") }
    _ = try values(
      "INSERT OR REPLACE INTO drafts VALUES(?,?)",
      [row.id.uuidString, try JSONEncoder().encode(row).base64EncodedString()])
  }
  public func drafts() throws -> [Item] {
    try values("SELECT payload FROM drafts").map {
      try JSONDecoder().decode(Item.self, from: Data(base64Encoded: $0) ?? Data())
    }
  }
  public func discardDraft(_ id: UUID) throws {
    _ = try values("DELETE FROM drafts WHERE id=?", [id.uuidString])
  }
  public func pending() throws -> [String] {
    try values("SELECT seq||':'||action||':'||object FROM queue ORDER BY seq")
  }
  public func acknowledge(_ sequence: Int) throws {
    _ = try values("DELETE FROM queue WHERE seq=?", [String(sequence)])
  }
  public func replicaData() throws -> Data? {
    guard let encoded = try scalar("SELECT payload FROM replicas WHERE id=1") else { return nil }
    guard let data = Data(base64Encoded: encoded) else {
      throw Failure("Estado de sincronización ilegible")
    }
    return data
  }
  private func writeReplicas(_ data: Data) throws {
    _ = try values(
      "INSERT OR REPLACE INTO replicas(id,payload) VALUES(1,?)", [data.base64EncodedString()])
  }
  public func saveReplicas(_ data: Data) throws {
    lock.lock()
    defer { lock.unlock() }
    try transaction { try writeReplicas(data) }
  }
  public func commit(_ agenda: Agenda, closing draft: UUID? = nil, replicas: Data? = nil) throws {
    lock.lock()
    defer { lock.unlock() }
    let value = try JSONEncoder().encode(agenda).base64EncodedString()
    var changes = Set<UUID>()
    try transaction {
      if let replicas { try writeReplicas(replicas) }
      let old = try load()
      let before = Dictionary(old.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
      let after = Dictionary(agenda.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
      guard after.count == agenda.items.count else { throw Failure("ID local repetido") }
      for id in Set(before.keys).union(after.keys) where before[id] != after[id] {
        changes.insert(id)
        if before[id] != nil {
          _ = try values("DELETE FROM entries WHERE id=?", [id.uuidString])
          _ = try values("DELETE FROM search WHERE id=?", [id.uuidString])
        }
        if let row = after[id] { try index(row) }
        if let row = after[id] ?? before[id], row.identity != nil {
          let change = after[id] == nil ? "delete" : before[id] == nil ? "create" : "update"
          _ = try values(
            "INSERT INTO queue(object,action,payload) VALUES(?,?,?)",
            [id.uuidString, change, try JSONEncoder().encode(row).base64EncodedString()])
        }
      }
      if let draft { try discardDraft(draft) }
      _ = try values("INSERT INTO revisions(payload) VALUES (?)", [value])
      try run("DELETE FROM revisions WHERE id <= (SELECT max(id)-20 FROM revisions)")
    }
    didChange?(changes)
  }
}
