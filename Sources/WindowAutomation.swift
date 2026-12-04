import AppKit
import Carbon
import OSLog

/// 通过 iTerm2 脚本接口调整刚创建的窗口。
enum WindowAutomation {
    private static let log = Logger(subsystem: "com.johnson.open-terminal-here", category: "window")

    static let scriptSource = """
    on openterminal(commandText, leftEdge, topEdge, rightEdge, bottomEdge)
        tell application id "com.googlecode.iterm2"
            set openedWindow to (create window with default profile command commandText)
            try
                set bounds of openedWindow to {leftEdge, topEdge, rightEdge, bottomEdge}
                set appliedBounds to bounds of openedWindow
                return {item 1 of appliedBounds, item 2 of appliedBounds, item 3 of appliedBounds, item 4 of appliedBounds}
            on error
                return missing value
            end try
        end tell
    end openterminal
    """

    /// 创建窗口后，只对 iTerm2 返回的该窗口设置位置和大小。
    static func open(folder: URL, bounds: [Int32]) -> Bool {
        guard TerminalLauncher.isDirectory(folder) else { return false }
        guard let script = NSAppleScript(source: scriptSource) else { return TerminalLauncher.open(folder: folder) }

        var error: NSDictionary?
        guard script.compileAndReturnError(&error) else {
            log.error("The iTerm2 window script could not be compiled.")
            return TerminalLauncher.open(folder: folder)
        }

        let shell = getpwuid(getuid()).flatMap { String(validatingUTF8: $0.pointee.pw_shell) } ?? "/bin/zsh"
        let parameters = NSAppleEventDescriptor.list()
        parameters.insert(NSAppleEventDescriptor(string: launchCommand(folder: folder, shell: shell)), at: 1)
        for (index, edge) in bounds.enumerated() {
            parameters.insert(NSAppleEventDescriptor(int32: edge), at: index + 2)
        }
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kASAppleScriptSuite), eventID: AEEventID(kASSubroutineEvent),
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(NSAppleEventDescriptor(string: "openterminal"), forKeyword: AEKeyword(keyASSubroutineName))
        event.setParam(parameters, forKeyword: AEKeyword(keyDirectObject))

        let reply = script.executeAppleEvent(event, error: &error)
        if let error {
            let code = (error[NSAppleScript.errorNumber] as? NSNumber)?.intValue ?? 0
            if code == -1743 || code == -1744 {
                return TerminalLauncher.open(folder: folder)
            }
            log.error("The iTerm2 window script failed with error \(code).")
            return false
        }
        if reply.numberOfItems == 4 {
            let observed = (1...4).compactMap { reply.atIndex($0)?.int32Value }
            log.notice("New iTerm2 window bounds: requested \(String(describing: bounds), privacy: .public), applied \(String(describing: observed), privacy: .public).")
        } else {
            log.error("The new iTerm2 window did not accept the requested bounds.")
            NSApp.activate(ignoringOtherApps: true)
            TerminalLauncher.showError("终端已打开", detail: "iTerm2 未能应用这次的窗口大小和位置。")
        }
        return true
    }

    /// 目录和登录 shell 各作独立参数交给固定的启动命令。
    static func launchCommand(folder: URL, shell: String) -> String {
        let bootstrap = [
            "directory=$(printf %s \"$1\" | /usr/bin/base64 -D; printf .)",
            "shell=$(printf %s \"$2\" | /usr/bin/base64 -D; printf .)",
            "CDPATH= cd -- \"${directory%.}\" && exec -l \"${shell%.}\"",
        ].joined(separator: "; ")
        let directory = Data(folder.path.utf8).base64EncodedString()
        let executable = Data(shell.utf8).base64EncodedString()
        return "/bin/bash -p -c '\(bootstrap)' open-terminal-here \(directory) \(executable)"
    }
}
