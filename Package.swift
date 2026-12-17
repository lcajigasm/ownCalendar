// swift-tools-version: 5.10
// SPDX-License-Identifier: MPL-2.0
import PackageDescription

let modules = ["Domain", "Storage", "Sync", "Providers", "CalendarUI", "Automation"]
let dependencies = modules.map { Target.Dependency.target(name: $0) }
let package = Package(
  name: "ownCalendar",
  platforms: [.macOS(.v14), .iOS(.v17), .tvOS(.v17)],
  products: [.library(name: "CalendarCore", targets: modules)]
    + modules.map { .library(name: $0, targets: [$0]) },
  targets: [
    .target(name: "Domain"),
    .target(name: "Storage", dependencies: ["Domain"]),
    .target(name: "Sync", dependencies: ["Domain"]),
    .target(name: "Providers", dependencies: ["Domain"]),
    .target(name: "CalendarUI", dependencies: ["Domain"]),
    .target(name: "Automation", dependencies: ["Domain"]),
    .executableTarget(name: "OwnCalendar", dependencies: dependencies),
    .executableTarget(name: "WidgetChecks", dependencies: ["Domain", "CalendarUI", "Automation"], path: "Extensions/Widgets"),
    .executableTarget(name: "Bench", dependencies: ["Domain","Storage","CalendarUI"]),
    .executableTarget(name: "Checks", dependencies: dependencies),
    .executableTarget(name: "ProfileChecks", dependencies: ["Domain", "Providers", "Storage", "Sync"]),
    .executableTarget(name: "SyncChecks", dependencies: ["Domain", "Providers", "Sync"]),
  ]
)
