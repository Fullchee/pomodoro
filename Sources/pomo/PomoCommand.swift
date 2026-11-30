import Darwin
import Foundation
import PomoCLI
import PomodoroCore

/// `pomo`: the command line client for the daemon.
@main
internal enum PomoCommand {
  /// Longer than any password anyone types.
  private static let passwordBufferSize = 1_024

  internal static func main() async {
    let io = Pomo.Console(
      readFile: { path in
        path == "-"
          ? FileHandle.standardInput.readDataToEndOfFile() : try Data(contentsOf: URL(fileURLWithPath: path))
      },
      readPassword: readPassword,
      out: { print($0) },
      err: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }
    )
    exit(
      await Pomo.run(
        Array(CommandLine.arguments.dropFirst()),
        client: DaemonClient(transport: XPCTransport.daemon()),
        io: io
      )
    )
  }

  /// Shows the prompt and reads a line without echo. nil when no terminal is attached.
  private static func readPassword(_ prompt: String) -> String? {
    var buffer = [CChar](repeating: 0, count: passwordBufferSize)
    // readpassphrase writes at most buffer.count bytes and returns a pointer into the buffer.
    guard let line = unsafe readpassphrase(prompt, &buffer, buffer.count, RPP_REQUIRE_TTY) else {
      return nil
    }
    return unsafe String(cString: line)
  }
}
