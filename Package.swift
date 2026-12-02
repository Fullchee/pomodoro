// swift-tools-version:6.2
import PackageDescription

let strictSettings: [SwiftSetting] = [
  .treatAllWarnings(as: .error),
  .strictMemorySafety(),
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("InferIsolatedConformances"),
  .enableUpcomingFeature("ImmutableWeakCaptures"),
]

let package = Package(
  name: "Pomodoro",
  platforms: [.macOS(.v15)],
  products: [
    .library(name: "PomodoroCore", targets: ["PomodoroCore"]),
    .executable(name: "Pomodoro", targets: ["Pomodoro"]),
    .executable(name: "pomodorod", targets: ["pomodorod"]),
    .executable(name: "pomo", targets: ["pomo"]),
  ],
  targets: [
    .target(name: "PomodoroCore", swiftSettings: strictSettings),
    .target(name: "PomoCLI", dependencies: ["PomodoroCore"], swiftSettings: strictSettings),
    .executableTarget(name: "Pomodoro", dependencies: ["PomodoroCore"], swiftSettings: strictSettings),
    .executableTarget(name: "pomodorod", dependencies: ["PomodoroCore"], swiftSettings: strictSettings),
    .executableTarget(name: "pomo", dependencies: ["PomoCLI", "PomodoroCore"], swiftSettings: strictSettings),
    .testTarget(name: "PomodoroCoreTests", dependencies: ["PomodoroCore"], swiftSettings: strictSettings),
    .testTarget(name: "PomodoroTests", dependencies: ["Pomodoro"], swiftSettings: strictSettings),
    .testTarget(name: "PomoCLITests", dependencies: ["PomoCLI", "PomodoroCore"], swiftSettings: strictSettings),
  ]
)
