import AgentWire
import Foundation

// A Claude Code hook (2026-10-23): stdin to Ledge's socket, one line, and
// exit 0 whatever happens — Claude must never see an error from Ledge.
//
// The chain seen on this Mac: this helper's parent is `claude` itself (comm
// "claude"; headless runs show args like `claude -p …`). Ledge's real hook
// command is `[ -x '<helper>' ] && '<helper>' || true`, so in practice one
// shell sits between: helper -> sh -> claude. `pids` carries the whole chain.
let me = getpid()
let stamp = AgentProcess.startTime(of: me) ?? Int64(Date().timeIntervalSince1970 * 1_000_000)

// The zsh block's mode (2026-10-23): a finished command, from arguments.
if CommandLine.arguments.count > 1, CommandLine.arguments[1] == "command" {
    if let message = CommandHook.message(arguments: CommandLine.arguments,
                                         cwd: FileManager.default.currentDirectoryPath,
                                         pids: AgentProcess.parentChain(from: me), stamp: stamp),
       let line = try? JSONEncoder().encode(message) {
        _ = AgentSocket.send(line + Data([0x0A]), to: AgentSocket.commandsSocketURL(), timeout: 0.5)
    }
    exit(0)
}

// The zsh block's other mode (2027-01-02): a command that has just started.
if CommandLine.arguments.count > 1, CommandLine.arguments[1] == "running" {
    let shell = getppid()
    let message = RunningCommand.message(line: ProcessInfo.processInfo.environment["LEDGE_LINE"] ?? "", cwd: FileManager.default.currentDirectoryPath,
                                         pids: AgentProcess.parentChain(from: me), stamp: stamp)
    RunningCommand.wait(for: shell) {
        if let message, let line = try? JSONEncoder().encode(message) {
            AgentSocket.hold(line + Data([0x0A]), on: AgentSocket.commandsSocketURL(), timeout: 0.5)
        }
    }
    exit(0)
}

// `ledge progress …` from a script (2027-01-02). With Ledge not there it still
// succeeds: a script must not fail over its progress.
if CommandLine.arguments.count > 1, CommandLine.arguments[1] == "progress" {
    guard let message = ProgressMessage(arguments: Array(CommandLine.arguments.dropFirst(2))) else {
        FileHandle.standardError.write(Data(ProgressMessage.usage.utf8))
        exit(64)
    }
    if let line = try? JSONEncoder().encode(message) {
        _ = AgentSocket.send(line + Data([0x0A]), to: AgentSocket.progressSocketURL(), timeout: 0.5)
    }
    exit(0)
}
// Run by hand as `ledge`, it would wait for a hook's input that never comes.
if (CommandLine.arguments[0] as NSString).lastPathComponent == "ledge" {
    FileHandle.standardError.write(Data(ProgressMessage.usage.utf8))
    exit(64)
}

// The permission hook's mode (2027-01-02): Ledge may answer, so the helper
// stays on the line. Claude shows its own dialog meanwhile, and whichever is
// answered first counts. No answer prints nothing, which decides nothing.
let asks = CommandLine.arguments.count > 1 && CommandLine.arguments[1] == "ask"
// Codex's hooks (2027-01-02) send the same JSON and say whose it is.
let kind = CommandLine.arguments.count > 1 ? AgentKind(rawValue: CommandLine.arguments[1]) ?? .claude : .claude

let input = FileHandle.standardInput.readDataToEndOfFile()
if let message = AgentTrim.message(hookJSON: input, environment: ProcessInfo.processInfo.environment,
                                   stamp: stamp, pids: AgentProcess.parentChain(from: me), asks: asks, kind: kind),
   let line = AgentTrim.line(message) {
    if message.ask != nil {
        let parent = getppid()
        let answer = AgentSocket.ask(line, of: AgentSocket.socketURL(), timeout: 0.5, patience: AgentAsk.patience,
                                     isWanted: { getppid() == parent })
        if let decision = answer.flatMap(AgentDecision.init(rawValue:)) { print(decision.hookOutput) }
    } else {
        _ = AgentSocket.send(line, to: AgentSocket.socketURL(), timeout: 0.5)
    }
}
exit(0)
