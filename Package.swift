// swift-tools-version: 6.0
import PackageDescription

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
    .target(name: "PomodoroCore"),
    .target(name: "PomoCLI", dependencies: ["PomodoroCore"]),
    .executableTarget(name: "Pomodoro", dependencies: ["PomodoroCore"]),
    .executableTarget(name: "pomodorod", dependencies: ["PomodoroCore"]),
    .executableTarget(name: "pomo", dependencies: ["PomoCLI", "PomodoroCore"]),
    .testTarget(name: "PomodoroCoreTests", dependencies: ["PomodoroCore"]),
    .testTarget(name: "PomoCLITests", dependencies: ["PomoCLI", "PomodoroCore"]),
  ]
)
