// SPDX-License-Identifier: MPL-2.0
import CalendarUI
import Darwin
import Domain
import Foundation
import Storage

let args = CommandLine.arguments
guard args.count == 3 else { throw Failure("Bench seed|run ruta.sqlite") }
let path = URL(fileURLWithPath: args[2])
let epoch = Date(timeIntervalSince1970: 1_767_571_200)
let count = 100_000
let names = ["Entrada", "Personal"] + (2..<20).map { "Grupo \($0)" }
if args[1] == "seed" {
  guard !FileManager.default.fileExists(atPath: path.path) else {
    throw Failure("Usa una ruta nueva")
  }
  var fixture = Agenda()
  fixture.items.reserveCapacity(count)
  for n in 0..<count {
    let date = epoch.addingTimeInterval(Double(n / 100) * 86400 + Double(n % 100) * 600)
    var row = Item((n % 7 == 0 ? "Ensayo " : "Cita ") + String(n), at: date)
    row.group = names[n % 20]
    fixture.items.append(row)
  }
  try Store(path).commit(fixture)
  exit(0)
}
guard args[1] == "run", FileManager.default.fileExists(atPath: path.path) else {
  throw Failure("Falta la muestra")
}
func timeMS() -> Double { ProcessInfo.processInfo.systemUptime * 1000 }
func percentile(_ list: [Double]) -> Double {
  list.sorted()[Int(ceil(Double(list.count) * 0.95)) - 1]
}
func usage() -> rusage {
  var value = rusage()
  getrusage(RUSAGE_SELF, &value)
  return value
}
func cpu(_ value: rusage) -> Double {
  Double(value.ru_utime.tv_sec + value.ru_stime.tv_sec) + Double(
    value.ru_utime.tv_usec + value.ru_stime.tv_usec) / 1e6
}
let begin = timeMS()
let store = try Store(path)
let agenda = try store.load()
let loadTime = timeMS() - begin
guard agenda.items.count == count, agenda.localGroups.count == 20 else {
  throw Failure("Muestra no válida")
}
var weeks = [Double]()
var searches = [Double]()
for index in -3..<30 {
  let day = epoch.addingTimeInterval(Double(index + 3) * 604800)
  let range = day..<day.addingTimeInterval(604800)
  let start = timeMS()
  let rows = agenda.displayRows(range, zone: .current)
  var placed = 0
  for d in 0..<7 {
    let first = day.addingTimeInterval(Double(d) * 86400)
    placed += Placement.layout(rows, in: first..<first.addingTimeInterval(86400)).count
  }
  let elapsed = timeMS() - start
  let query = timeMS()
  let ids = try store.lookup(range, text: "Ensayo")
  let results = agenda.displayRows(range, zone: .current).filter { ids.contains($0.id) }
  let lookup = timeMS() - query
  guard rows.count == 700, placed >= 700, results.count == 100 else {
    throw Failure("Datos incompletos")
  }
  if index >= 0 {
    weeks.append(elapsed)
    searches.append(lookup)
  }
}
let idle = usage()
Thread.sleep(forTimeInterval: 5)
let final = usage()
let output: [String: Double] = [
  "open_ms": loadTime, "week_p95_ms": percentile(weeks), "fts_p95_ms": percentile(searches),
  "peak_mib": Double(final.ru_maxrss) / 1_048_576, "idle_cpu_pct": (cpu(final) - cpu(idle)) * 20,
]
print(String(decoding: try JSONEncoder().encode(output), as: UTF8.self))
