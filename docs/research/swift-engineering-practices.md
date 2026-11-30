# Swift engineering practices for Cronbar

> Written for Cronbar, a sibling SwiftPM menu bar app. The same setup applies here; read `CronbarCore` as `PomodoroCore` and `launchctl` as any process the app shells out to.

Researched 2026-11-29 for Cronbar: a SwiftPM-only `MenuBarExtra` app in Swift 6 language mode, tested with Swift Testing, shelling out to `launchctl`.
Machine: Xcode 27.2 (27B52), Swift 6.4.2, SwiftPM 6.4 (`swift --version`).
Sources are primary only: swift.org, Swift Evolution, Apple docs, and the tool repos.

## Recommendation

| # | Area | Do this | Why |
|---|---|---|---|
| 1 | Lint and format | **`swift format` (format + lint) plus SwiftLint (lint only).** Skip nicklockwood/SwiftFormat. | `swift format` ships in the toolchain, so formatting needs no install. SwiftLint adds ~250 smell rules that swift-format's 44 rules lack. Two formatters fight. |
| 2 | Compiler | **`swift-tools-version: 6.2`+, `.treatAllWarnings(as: .error)`, and every Swift 7 upcoming feature** on all three targets. | All six upcoming features are slated for the next language mode; adopting now is cheap in a small package. |
| 3 | Testing | **Swift Testing with parameterized tests, `#require` for preconditions, and a protocol seam around `launchctl`.** Gate coverage in CI with `swift test --enable-code-coverage`. | The `Process` call is the only untested I/O. A seam makes the store testable without touching `launchd`. |
| 4 | Architecture | **Keep logic in `CronbarCore`; keep the app target a thin SwiftUI shell.** Structs and enums by default, untyped `throws`, explicit `Sendable`. | Matches Apple's "use structures by default" and SE-0413's advice on typed throws. |
| 5 | Docs | **Doc comments on every `public` symbol in `CronbarCore`, following the API Design Guidelines.** Add DocC only if the docs will be published. | swift-format's `AllPublicDeclarationsHaveDocumentation` enforces the first part for free. |
| 6 | CI | **`runs-on: xcode-27`, pin `DEVELOPER_DIR` to Xcode 27.2, cache `.build` keyed on `Package.resolved` and `Package.swift`.** Lint and test on every PR. | `macos-latest` defaults to Xcode 26.6, an older toolchain than the local Swift 6.4. |

- **Biggest gap today**: CI uses `macos-latest`, so it builds with a different compiler than the one on this machine.
- **Second gap**: `Launchctl.run` lives in the app target with no test. Move it behind a protocol in `CronbarCore`.

## 1. Linting and formatting

| Tool | What it does | Ships with | Config | CI command | Use here? |
|---|---|---|---|---|---|
| **swift-format** (swiftlang) | Formatter plus linter. 44 rules, some auto-fixable. Run as `swift format` (with a space) on Swift 6+ toolchains. [README](https://github.com/swiftlang/swift-format/blob/main/README.md), [rules](https://github.com/swiftlang/swift-format/blob/main/Documentation/RuleDocumentation.md) | Toolchain (`xcrun --find swift-format`). Versioned with Swift (604.0.0 = Swift 6.4). | `.swift-format` JSON; dump defaults with `swift format dump-configuration`. [Configuration](https://github.com/swiftlang/swift-format/blob/main/Documentation/Configuration.md) | `swift format lint --strict --recursive --parallel Sources Tests Package.swift` (`--strict` makes warnings fail). | **Yes: the formatter.** Zero install; version always matches the compiler. |
| **SwiftLint** (realm) | Linter built on SwiftSyntax. About 250 rules, many opt-in; `--fix` autocorrects some. Separate `analyze` command for type-aware rules. [README](https://github.com/realm/SwiftLint/blob/main/README.md) | Homebrew (`brew install swiftlint`), SwiftPM plugin via [SwiftLintPlugins](https://github.com/SimplyDanny/SwiftLintPlugins), Docker. **Not** on the GitHub macOS images. Latest 0.65.1. | `.swiftlint.yml` with `opt_in_rules`, `disabled_rules`, `analyzer_rules`. | `swiftlint lint --strict --reporter github-actions-logging` | **Yes: the linter.** Catches smells swift-format has no rule for (complexity, length, unused code). |
| **SwiftFormat** (nicklockwood) | Formatter with ~170 rules and a `--lint` mode. [README](https://github.com/nicklockwood/SwiftFormat/blob/main/README.md) | Homebrew; **preinstalled on GitHub macOS runners** (0.64.7). | `.swiftformat` | `swiftformat --lint . --reporter github-actions-log` | **No.** Overlaps swift-format. Pick one formatter. |

### Overlap

- **Two formatters conflict**: swift-format and SwiftFormat both rewrite whitespace, wrapping and import order. Running both causes churn.
- **SwiftFormat and SwiftLint pair well**, per SwiftFormat's FAQ: "SwiftLint is primarily designed to find and report code smells… SwiftFormat is designed to fix them." [FAQ](https://github.com/nicklockwood/SwiftFormat/blob/main/README.md#faq) The same split holds for swift-format.
- **swift-format also lints**: rules like `NeverForceUnwrap`, `NeverUseForceTry` and `AllPublicDeclarationsHaveDocumentation` duplicate SwiftLint's `force_unwrapping`, `force_try` and `missing_docs`. Enable each check in one tool only.
- **Style-only SwiftLint rules** (`line_length`, `trailing_comma`, `opening_brace`, `vertical_whitespace`) overlap the formatter. Disable them in `.swiftlint.yml`.

### Recommendation

1. **Format with `swift format`**. Run `swift format --in-place --recursive Sources Tests Package.swift` in the lefthook pre-commit hook.
2. **Lint with SwiftLint**, layout rules off. Install it in CI with `brew install swiftlint`, or pin it as a SwiftPM command plugin (`swift package plugin swiftlint`).
3. **Keep swift-format's lint rules** that SwiftLint lacks, such as `AllPublicDeclarationsHaveDocumentation` and `BeginDocumentationCommentWithOneLineSummary`.

## 2. Compiler strictness

### Warnings as errors

| Setting | Effect | Since | Source |
|---|---|---|---|
| `.treatAllWarnings(as: .error)` | Same as `-warnings-as-errors`. | tools-version 6.2 | [SE-0480](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0480-swiftpm-warning-control.md) |
| `.treatWarning("DeprecatedDeclaration", as: .warning)` | Downgrades one diagnostic group back to a warning. | tools-version 6.2 | [SE-0480](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0480-swiftpm-warning-control.md) |

- **Safe for dependencies**: SwiftPM strips warning-control flags from remote targets and builds them with `-suppress-warnings`. A dependency's new warning can't break Cronbar's build. [SE-0480, "Remote targets behavior"](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0480-swiftpm-warning-control.md#remote-targets-behavior)
- **Order matters**: settings apply in order, so put `treatAllWarnings` first and exceptions after.

### Features

The Swift 6.4 compiler lists these as `upcoming`, enabled by default in language mode 7 (`swift -frontend -print-supported-features`). Swift 6 mode already implies complete strict concurrency (`StrictConcurrency` "enabled_in": "6").

| Feature | What it changes | Proposal | Enable? |
|---|---|---|---|
| `ExistentialAny` | Requires `any P` for existential types; makes boxing visible. | [SE-0335](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0335-existential-any.md) | **Yes.** Mechanical; migratable. |
| `InternalImportsByDefault` | A bare `import` becomes `internal`; `public import` must be explicit. Stops dependency creep. | [SE-0409](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0409-access-level-on-imports.md) | **Yes.** `CronbarCore` re-exports nothing. |
| `MemberImportVisibility` | Members from a module are visible only if that file imports it directly. | [SE-0444](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0444-member-import-visibility.md) | **Yes.** Expect a few "missing import of defining module" errors (e.g. `URL.path` needs `import Foundation`). |
| `NonisolatedNonsendingByDefault` | Nonisolated `async` functions run on the caller's actor; `@concurrent` opts into the global executor. | [SE-0461](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md) | **Yes.** Fewer `Sendable` errors. Mark blocking work (`Process.waitUntilExit`) `@concurrent` or keep it in `Task.detached`. |
| `InferIsolatedConformances` | A `@MainActor` type's protocol conformances are main-actor-isolated by default. | [SE-0470](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0470-isolated-conformances.md) | **Yes.** Fits SwiftUI types. |
| `ImmutableWeakCaptures` | `[weak self]` captures become `weak let`, so they can cross into `Sendable` closures. | [SE-0481](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0481-weak-let.md) | **Yes.** Harmless; helps the store's refresh `Task`. |
| `.strictMemorySafety()` | Warns on unsafe constructs (`Unsafe*Pointer`, `nonisolated(unsafe)`, unsafe C interop); requires an `unsafe` marker. An optional mode, not slated for Swift 7. | [SE-0458](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0458-strict-memory-safety.md) | **Optional.** Cronbar uses no unsafe APIs, so it costs nothing now and flags any later. |
| `.defaultIsolation(MainActor.self)` | Makes everything in a target `@MainActor` unless marked `nonisolated`. Built for "effectively single-threaded" app code. | [SE-0466](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0466-control-default-actor-isolation.md) | **App target only.** Never on `CronbarCore`. In a trial build, `Launchctl` then needed `nonisolated` because the store calls it from `Task.detached`. |
| Experimental features | Unstable, may change or vanish. | [SE-0362](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0362-piecemeal-future-features.md) | **No.** |

- **Migrate first, then enforce**: `swift package migrate --to-feature ExistentialAny,MemberImportVisibility,…` applies fix-its (Swift 6.2+). [PackageMigrate](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/Package/PackageMigrate.md), [SE-0486](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0486-adoption-tooling-for-swift-features.md). In a trial, migrate aborted once `treatAllWarnings` and the features were already on, because the errors stop the build. Run it before turning on warnings-as-errors.
- **Share one array**: define `let strictSettings: [SwiftSetting]` once and pass it to every target, tests included.

## 3. Testing

| Practice | How | Source |
|---|---|---|
| **`#expect` vs `#require`** | `#expect` records a failure and keeps going. `try #require` stops the test; use it to unwrap optionals and check preconditions. | [Expectations](https://developer.apple.com/documentation/testing/expectations) |
| **Parameterized tests** | `@Test(arguments: [...])` instead of a `for` loop. Each argument becomes its own case, runs in parallel, and can be re-run alone. Use `zip(a, b)` for pairs; two collections give a Cartesian product. | [Parameterized testing](https://developer.apple.com/documentation/testing/parameterizedtesting) |
| **Suites and fixtures** | Use a `struct` suite. Each test gets a fresh instance, so `init()` is the setup. Use a `class` or `actor` only when you need `deinit` teardown. | [Organizing tests](https://developer.apple.com/documentation/testing/organizingtests), [Migrating from XCTest](https://developer.apple.com/documentation/testing/migratingfromxctest) |
| **Traits** | `.tags(...)`, `.disabled("why")`, `.enabled(if:)`, `.timeLimit(...)`, `.serialized`, `.bug(...)`. Write custom setup as a `TestScoping` trait. | [Traits](https://developer.apple.com/documentation/testing/traits) |
| **Known issues** | Wrap a known failure in `withKnownIssue {}` instead of disabling the test. | [Known issues](https://developer.apple.com/documentation/testing/known-issues) |
| **Exit tests** | `#expect(processExitsWith: .failure) { … }` checks a `fatalError` path (Swift 6.2+). | [Exit testing](https://developer.apple.com/documentation/testing/exit-testing) |
| **Fixture files** | Keep `resources: [.copy("Fixtures")]` and load through `Bundle.module`. | [Bundling resources](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/BundlingResources.md) |

### Code coverage

1. `swift test --enable-code-coverage`
2. `swift test --show-codecov-path` prints the exported JSON report. Parse it in CI to enforce a floor on `CronbarCore`.
3. For an HTML report today, call `xcrun llvm-cov show --format=html --instr-profile=<…/codecov/default.profdata> <test binary>`. SwiftPM 6.5 adds a built-in HTML report. [SE-0501](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0501-swiftpm-html-coverage-report.md), [SwiftPM 6.5 notes](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/ReleaseNotes/6.5.md)

- **Paths moved in 6.4**: Swift Build is the default build system and puts products under `.build/out/…`. Ask `swift build --show-bin-path` instead of hard-coding paths. [SwiftPM 6.4 notes](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/ReleaseNotes/6.4.md)

### Testing code that shells out

- **Seam**: put a protocol in `CronbarCore`, e.g. `protocol LaunchctlRunning: Sendable { func run(_ arguments: [String]) async -> LaunchctlResult }`. The app passes the real `Process`-backed type; tests pass a fake that records arguments and returns canned output.
- **Already half there**: `JobLoader` takes a `label -> String` closure. A closure seam works too; switch to a protocol once a second operation needs faking.
- **Test the pure parts directly**: argument building (`JobAction.launchctlArguments`) and output parsing need no fake at all. Feed them fixture strings captured from real `launchctl print`.
- **Don't call real `launchctl` in unit tests**: results depend on the machine's agents. Tag any such test `.tags(.integration)` and `.disabled(if:)` on CI.
- **Optional**: [swift-subprocess](https://github.com/swiftlang/swift-subprocess) 1.0 is an async-native, cancellable replacement for `Process`. Worth it if `launchctl` calls ever need timeouts.

## 4. Architecture

| Topic | Guidance | Source |
|---|---|---|
| **Pure core target** | All parsing, scheduling and state logic lives in `CronbarCore`, which imports Foundation only. The `Cronbar` target holds SwiftUI views, the `@Observable` store and the `Process` adapter. Only the core is unit-tested; keep the shell thin. | Package layout; [SwiftPM docs](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/CreatingSwiftPackage.md) |
| **Access control** | Default is `internal`. Mark core API `public` only where the app target calls it. Prefer `package` over `public` when no outside consumer exists. Avoid `@testable import`; test through the public API. | [TSPL: Access Control](https://github.com/swiftlang/swift-book/blob/main/TSPL.docc/LanguageGuide/AccessControl.md) |
| **Value types** | "Use structures by default." Use a class only for identity or shared mutable state (the `@Observable` store). | [Choosing between structures and classes](https://developer.apple.com/documentation/swift/choosing-between-structures-and-classes) |
| **Sendable** | Non-public structs and enums with `Sendable` members conform implicitly; `public` ones need an explicit `: Sendable`. `@MainActor` classes and actors are implicitly `Sendable`. | [Sendable](https://developer.apple.com/documentation/swift/sendable) |
| **Typed throws** | "Untyped `throws` is better for most scenarios." Use `throws(E)` only for errors handled inside the module, pass-through generic code, or Embedded Swift. Not because only one error type exists today. | [SE-0413, "When to use typed throws"](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0413-typed-throws.md#when-to-use-typed-throws) |
| **Errors at the edge** | Return a result struct (status + output) from `launchctl`, then map it to a user-facing message in the store. Don't let raw `Process` errors reach the view. | Current `Launchctl.Result` design |

## 5. Docs and API design

| Item | Guidance | Source |
|---|---|---|
| **API Design Guidelines** | "Clarity at the point of use is your most important goal." Name by role, read as English phrases, use `-ed`/`-ing` for non-mutating pairs, label arguments for clarity. | [API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/) |
| **Doc comments** | "Write a documentation comment for every declaration." Start with a one-line summary, then `- Parameter`, `- Returns`, `- Throws`. | [API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/#fundamentals) |
| **Enforce** | swift-format rules `AllPublicDeclarationsHaveDocumentation`, `BeginDocumentationCommentWithOneLineSummary`, `ValidateDocumentationComments`. | [swift-format rules](https://github.com/swiftlang/swift-format/blob/main/Documentation/RuleDocumentation.md) |
| **DocC** | `swift package generate-documentation --target CronbarCore` via [swift-docc-plugin](https://github.com/swiftlang/swift-docc-plugin) (1.5.0). `docc convert --warnings-as-errors` catches broken symbol links. | [swift-docc-plugin README](https://github.com/swiftlang/swift-docc-plugin/blob/main/README.md) |

- **Recommendation**: skip DocC for now. Cronbar is an app, not a library, and Xcode's Quick Help already reads doc comments. Add it if `CronbarCore` is ever published.

## 6. CI on GitHub Actions

| Choice | Recommendation | Source |
|---|---|---|
| **Runner** | `runs-on: xcode-27`. `macos-latest` is macOS 26 with Xcode 26.6 as default, which ships an older Swift than the local 6.4. | [runner-images README](https://github.com/actions/runner-images/blob/main/README.md), [macos-26-arm64](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md), [Xcode 27 GA](https://github.com/actions/runner-images/issues/15397) |
| **Xcode version** | The `xcode-27` image defaults to 27.1; 27.2 (27B52, same build as local) is installed. Set `env: DEVELOPER_DIR: /Applications/Xcode_27.2.app/Contents/Developer`. Images keep only the latest patch, so expect to bump this. | [xcode-27-arm64](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) |
| **Cache** | `actions/cache` on `.build`, key `${{ runner.os }}-xcode27.2-${{ hashFiles('Package.resolved', 'Package.swift') }}`, with a `restore-keys` prefix. Include the Xcode version: a different compiler invalidates module caches. | [actions/cache](https://github.com/actions/cache/blob/main/README.md) |
| **Build cache (future)** | SwiftPM `main` documents content-based compilation caching (`swift package build-cache configure`). Not in SwiftPM 6.4 (`Unknown subcommand`). | [BuildCaching](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/BuildCaching.md) |
| **Triggers** | `pull_request` (no path filter) plus `push` to `main`. Already in place. Make the job a required check. | `.github/workflows/ci.yml` |
| **Steps** | 1. `swift format lint --strict -r -p Sources Tests Package.swift` 2. `swiftlint lint --strict --reporter github-actions-logging` 3. `swift build --build-tests` 4. `swift test --enable-code-coverage` | Areas 1 and 3 |
| **Release job** | Use the same runner and `DEVELOPER_DIR` as CI, so the shipped binary matches what was tested. | `.github/workflows/release.yml` |

- **Commit `Package.resolved`** once Cronbar takes a dependency, so CI resolves the same versions. [Continuous Integration](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/PackageManagerDocs/Documentation.docc/ContinuousIntegration.md)

## Sources checked locally

- `swift --version`, `xcodebuild -version`, `swift format --version`, `swiftlint version`, `swiftformat --version`.
- `swift -frontend -print-supported-features` for the upcoming-feature list.
- The `SwiftSetting` availability annotations in Xcode 27.2's `PackageDescription.swiftinterface`.
- `swift test --help` and `swift package build-cache --help` (SwiftPM 6.4).
- A trial build of a scratch copy with every strict setting on, to find which errors appear.
- GitHub metadata via `gh api` on 2026-11-29.
