//
//  sentry-ide.swift
//  Sentry
//
//  Created by Monu Kumar on 09/12/26.
//

import Foundation

func printHelp() {
    print("""
    sentry-ide - Notify Sentry lock screen of IDE build progress

    Usage:
      sentry-ide <phase> [options]
      sentry-ide run [options] -- <command> [args...]
      sentry-ide setup-xcode [directory]

    Phases:
      start        Mark build as running
      progress     Update build progress message (alias: update)
      success      Mark build as succeeded (alias: done)
      fail         Mark build as failed (aliases: failed, error)
      run          Execute a build command and stream output to Sentry
      setup-xcode  Generate executable .sh scripts for Xcode Behaviors

    Options:
      --ide <name>        IDE name (auto-detected for Xcode, VS Code, Cursor, JetBrains)
      --project <name>    Project name (defaults to Xcode PROJECT_NAME or current folder)
      --task <name>       Task/target name (defaults to Xcode TARGET_NAME or "Build")
      -i, --id <id>       Explicit session ID (defaults to ide:<ide>:<project>:<task>)
      -m, --message <msg> Status message line (can be repeated)
      -c, --clear         Auto-clear tab 3s after completion
      -h, --help          Show this help message
    """)
}

func resolveSentryCLI() -> String {
    let fm = FileManager.default
    let execURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    let siblingCLI = execURL.deletingLastPathComponent().appendingPathComponent("sentry-cli").path
    if fm.isExecutableFile(atPath: siblingCLI) {
        return siblingCLI
    }

    let env = ProcessInfo.processInfo.environment
    if let pathEnv = env["PATH"] {
        for dir in pathEnv.split(separator: ":") {
            let candidate = "\(dir)/sentry-cli"
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
    }

    let fallbacks = [
        fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/sentry-cli").path,
        "/usr/local/bin/sentry-cli",
        "/Applications/Sentry.app/Contents/Resources/sentry-cli"
    ]
    for path in fallbacks where fm.isExecutableFile(atPath: path) {
        return path
    }

    fputs("Error: sentry-cli not found. Install it from Sentry Settings > CLI Tool.\n", stderr)
    exit(1)
}

func detectIDE(env: [String: String]) -> String {
    if !(env["XCODE_VERSION_ACTUAL"] ?? "").isEmpty || !(env["XCODE_PRODUCT_BUILD_VERSION"] ?? "").isEmpty {
        return "Xcode"
    }
    if (env["__CFBundleIdentifier"] ?? "").contains("todesktop") || !(env["CURSOR_TRACE_ID"] ?? "").isEmpty {
        return "Cursor"
    }
    if env["TERM_PROGRAM"] == "vscode" || !(env["VSCODE_PID"] ?? "").isEmpty {
        return "VS Code"
    }
    if env["TERMINAL_EMULATOR"] == "JetBrains-JediTerm" || !(env["IDEA_INITIAL_DIRECTORY"] ?? "").isEmpty {
        return "JetBrains"
    }
    return "IDE"
}

func detectProject(env: [String: String]) -> String {
    if let projectName = env["PROJECT_NAME"], !projectName.isEmpty {
        return projectName
    }
    if let xcodeProject = env["XcodeProject"], !xcodeProject.isEmpty {
        return URL(fileURLWithPath: xcodeProject).deletingPathExtension().lastPathComponent
    }
    if let xcodeWorkspace = env["XcodeWorkspace"], !xcodeWorkspace.isEmpty {
        return URL(fileURLWithPath: xcodeWorkspace).deletingPathExtension().lastPathComponent
    }
    let cwd = FileManager.default.currentDirectoryPath
    if cwd != "/" {
        return URL(fileURLWithPath: cwd).lastPathComponent
    }
    return "Project"
}

func detectTask(env: [String: String]) -> String {
    if let target = env["TARGET_NAME"], !target.isEmpty {
        if let config = env["CONFIGURATION"], !config.isEmpty {
            return "\(target) (\(config))"
        }
        return target
    }
    if let action = env["ACTION"], !action.isEmpty, action != "build" {
        return action
    }
    return "Build"
}

func generateXcodeScripts(targetDirArg: String?) {
    let fm = FileManager.default
    let targetDir = (targetDirArg?.isEmpty == false)
        ? targetDirArg!
        : fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/sentry/xcode-behaviors").path

    do {
        try fm.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
        let selfPath = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().path

        for phase in ["start", "success", "fail"] {
            let scriptPath = "\(targetDir)/sentry-xcode-\(phase).sh"
            let content = "#!/bin/zsh\nexec \"\(selfPath)\" \(phase) --ide Xcode\n"
            try content.write(toFile: scriptPath, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)
        }

        print("""
        Generated Xcode Behavior scripts in: \(targetDir)
          Build Starts:   \(targetDir)/sentry-xcode-start.sh
          Build Succeeds: \(targetDir)/sentry-xcode-success.sh
          Build Fails:    \(targetDir)/sentry-xcode-fail.sh

        In Xcode > Settings > Behaviors, enable "Run" and select the matching script.
        """)
    } catch {
        fputs("Error generating Xcode scripts: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}

let invokedName = URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent
var args = Array(CommandLine.arguments.dropFirst())
var phase = ""
var ideName = ""

if invokedName.hasSuffix("-start") || invokedName.hasSuffix("-start.sh") {
    phase = "start"
    ideName = "Xcode"
} else if invokedName.hasSuffix("-success") || invokedName.hasSuffix("-success.sh") {
    phase = "success"
    ideName = "Xcode"
} else if invokedName.hasSuffix("-fail") || invokedName.hasSuffix("-fail.sh") {
    phase = "fail"
    ideName = "Xcode"
} else {
    guard let first = args.first else {
        printHelp()
        exit(0)
    }
    if first == "-h" || first == "--help" {
        printHelp()
        exit(0)
    }
    if first == "setup-xcode" {
        generateXcodeScripts(targetDirArg: args.dropFirst().first)
        exit(0)
    }
    phase = first
    args.removeFirst()
}

var projectName = ""
var taskName = ""
var sessionId = ""
var clearOnExit = false
var messages: [String] = []
var runCommand: [String] = []

var i = 0
while i < args.count {
    let arg = args[i]
    switch arg {
    case "-h", "--help":
        printHelp()
        exit(0)
    case "--ide":
        guard i + 1 < args.count else { fputs("Missing value for --ide\n", stderr); exit(1) }
        ideName = args[i + 1]
        i += 2
    case "--project":
        guard i + 1 < args.count else { fputs("Missing value for --project\n", stderr); exit(1) }
        projectName = args[i + 1]
        i += 2
    case "--task":
        guard i + 1 < args.count else { fputs("Missing value for --task\n", stderr); exit(1) }
        taskName = args[i + 1]
        i += 2
    case "-i", "--id":
        guard i + 1 < args.count else { fputs("Missing value for \(arg)\n", stderr); exit(1) }
        sessionId = args[i + 1]
        i += 2
    case "-m", "--message":
        guard i + 1 < args.count else { fputs("Missing value for \(arg)\n", stderr); exit(1) }
        messages.append(args[i + 1])
        i += 2
    case "-c", "--clear":
        clearOnExit = true
        i += 1
    case "--":
        runCommand = Array(args.dropFirst(i + 1))
        i = args.count
    default:
        fputs("Unknown option: \(arg)\n", stderr)
        printHelp()
        exit(1)
    }
}

let env = ProcessInfo.processInfo.environment
if ideName.isEmpty { ideName = detectIDE(env: env) }
if projectName.isEmpty { projectName = detectProject(env: env) }
if taskName.isEmpty { taskName = detectTask(env: env) }
if sessionId.isEmpty { sessionId = "ide:\(ideName):\(projectName):\(taskName)" }

let title = "[\(ideName)] \(projectName) - \(taskName)"
let cliPath = resolveSentryCLI()

var cliArgs = ["-i", sessionId, "-t", title]
if clearOnExit {
    cliArgs.append("-c")
}

switch phase {
case "start":
    cliArgs += ["-s", "running"]
    if messages.isEmpty { messages = ["Starting \(taskName)..."] }
case "progress", "update":
    cliArgs += ["-s", "running"]
    if messages.isEmpty { messages = ["Building \(taskName)..."] }
case "success", "done":
    cliArgs += ["-s", "success"]
    if messages.isEmpty { messages = ["\(taskName) succeeded"] }
case "fail", "failed", "error":
    cliArgs += ["-s", "failed"]
    if messages.isEmpty { messages = ["\(taskName) failed"] }
case "run":
    guard !runCommand.isEmpty else {
        fputs("Error: No command specified after --\n", stderr)
        exit(1)
    }
    cliArgs.append("--")
    cliArgs.append(contentsOf: runCommand)
default:
    fputs("Unknown phase: \(phase)\n", stderr)
    printHelp()
    exit(1)
}

if phase != "run" {
    for msg in messages {
        cliArgs += ["-m", msg]
    }
}

let process = Process()
process.executableURL = URL(fileURLWithPath: cliPath)
process.arguments = cliArgs

do {
    try process.run()
    process.waitUntilExit()
    exit(process.terminationStatus)
} catch {
    fputs("Failed to execute sentry-cli: \(error.localizedDescription)\n", stderr)
    exit(1)
}
