import Darwin
import Foundation
import PomoCLI
import PomodoroCore

let io = Pomo.IO(
  readFile: { path in
    path == "-" ? FileHandle.standardInput.readDataToEndOfFile() : try Data(contentsOf: URL(fileURLWithPath: path))
  },
  readPassword: { prompt in
    var buffer = [CChar](repeating: 0, count: 1024)
    // readpassphrase writes at most buffer.count bytes and returns a pointer into the buffer.
    guard let line = unsafe readpassphrase(prompt, &buffer, buffer.count, RPP_REQUIRE_TTY) else { return nil }
    return unsafe String(cString: line)
  },
  out: { print($0) },
  err: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) })

exit(await Pomo.run(Array(CommandLine.arguments.dropFirst()), client: DaemonClient(transport: XPCTransport.daemon()), io: io))
