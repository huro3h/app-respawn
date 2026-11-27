import Foundation

let command = Array(CommandLine.arguments.dropFirst())
guard !command.isEmpty else {
  FileHandle.standardError.write("usage: app-respawn-launcher <command> [args...]\n".data(using: .utf8)!)
  exit(2)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: command[0])
process.arguments = Array(command.dropFirst())
process.terminationHandler = { p in
  exit(p.terminationReason == .uncaughtSignal ? 128 + p.terminationStatus : p.terminationStatus)
}

do {
  try process.run()
} catch {
  FileHandle.standardError.write("app-respawn-launcher: \(command[0]) を実行できません: \(error)\n".data(using: .utf8)!)
  exit(2)
}

var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT, SIGHUP] {
  signal(sig, SIG_IGN)
  let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
  source.setEventHandler { if process.isRunning { kill(process.processIdentifier, sig) } }
  source.resume()
  signalSources.append(source)
}

dispatchMain()
