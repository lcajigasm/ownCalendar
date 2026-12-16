// swift-tools-version: 5.10
import PackageDescription
let package = Package(name: "ownCalendar", platforms: [.macOS(.v14)], products: [.library(name: "CalendarCore", targets: ["Core"])], targets: [
    .target(name: "Core"),
    .executableTarget(name: "OwnCalendar", dependencies: ["Core"]),
    .executableTarget(name: "Checks", dependencies: ["Core"])
])
