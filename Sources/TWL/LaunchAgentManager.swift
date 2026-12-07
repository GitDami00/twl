import Foundation

enum LaunchAgentManager {
    static let label = "com.damiano.twl"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var installedBinaryPath: String {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/TWL.app/Contents/MacOS/TWL")
            .path
    }

    static func writePlistIfNeeded(runAtLoad: Bool = true) throws {
        let fm = FileManager.default
        let launchAgentsDir = plistURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: launchAgentsDir.path) {
            try fm.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true)
        }

        let runAtLoadTag = runAtLoad ? "<true/>" : "<false/>"
        let plistContent = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(label)</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(installedBinaryPath)</string>
                <string>--background</string>
            </array>
            <key>RunAtLoad</key>
            \(runAtLoadTag)
            <key>KeepAlive</key>
            <dict>
                <key>SuccessfulExit</key>
                <false/>
            </dict>
        </dict>
        </plist>
        """
        try plistContent.write(to: plistURL, atomically: true, encoding: .utf8)
    }

    static func setStartAtLogin(enabled: Bool) {
        let uid = getuid()
        let domain = "gui/\(uid)"
        let serviceTarget = "\(domain)/\(label)"
        let path = plistURL.path

        if enabled {
            try? writePlistIfNeeded(runAtLoad: true)
            runLaunchctl(arguments: ["enable", serviceTarget])
            runLaunchctl(arguments: ["bootstrap", domain, path])
        } else {
            try? writePlistIfNeeded(runAtLoad: false)
            runLaunchctl(arguments: ["disable", serviceTarget])
            // Unload the launchd job and ensure the app continues running in the current session
            // if launchd terminates its managed instance during bootout.
            let binary = installedBinaryPath
            let script = "/bin/launchctl bootout '\(domain)' '\(path)' >/dev/null 2>&1 || true; sleep 0.15; '\(binary)' --background >/dev/null 2>&1 &"
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", script]
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            try? process.run()
        }
    }

    @discardableResult
    private static func runLaunchctl(arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        } catch {
            return -1
        }
    }
}
