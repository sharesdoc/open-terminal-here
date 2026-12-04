import AppKit
import OSLog

enum TerminalLauncher {
    private static let service = "New iTerm2 Window Here"
    private static let iTermBundleID = "com.googlecode.iterm2"
    private static let pathsType = NSPasteboard.PasteboardType("NSFilenamesPboardType")
    private static let log = Logger(subsystem: "com.johnson.open-terminal-here", category: "launch")

    /// 确认 URL 能用作终端工作目录，同时保留访问符号链接时的路径。
    static func isDirectory(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    /// 从可用选中项和当前窗口目录中选出工具栏操作的目标。
    static func toolbarFolder(selection: [URL], currentFolder: URL?) -> URL? {
        if let folder = selection.first(where: isDirectory) { return folder }
        guard let currentFolder, isDirectory(currentFolder) else { return nil }
        return currentFolder
    }

    /// 以显示器总宽、高各六成为目标尺寸，在去掉菜单栏和 Dock 的区域居中。
    /// 返回从主显示器左上角计量的 AppleScript 窗口边界。
    static func centeredBounds(screen: CGRect, usable: CGRect, desktopTop: CGFloat) -> [Int32] {
        let width = min((screen.width * 0.6).rounded(), usable.width)
        let height = min((screen.height * 0.6).rounded(), usable.height)
        let left = (usable.midX - width / 2).rounded()
        let top = (desktopTop - usable.midY - height / 2).rounded()
        return [left, top, left + width, top + height].map { Int32($0.rounded()) }
    }

    /// 使用鼠标所在显示器计算本次点击的窗口边界。
    static func currentDisplayBounds() -> [Int32]? {
        let pointer = NSEvent.mouseLocation
        guard let primary = NSScreen.screens.first,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else {
            return nil
        }
        return centeredBounds(screen: screen.frame, usable: screen.visibleFrame, desktopTop: primary.frame.maxY)
    }

    /// 用随机凭据唤起应用宿主，目录路径通过单独命名的剪贴板传递。
    static func openWindow(folder: URL, host: URL) -> Bool {
        guard isDirectory(folder) else { return false }
        guard let request = WindowRequest(folder: folder) else { return open(folder: folder) }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = false
        configuration.addsToRecentItems = false
        configuration.promptsUserIfNeeded = false
        NSWorkspace.shared.open([request.url], withApplicationAt: host, configuration: configuration) { _, error in
            if error != nil {
                DispatchQueue.main.async {
                    if request.cancel(), !open(folder: folder) { showLaunchError() }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + WindowRequest.lifetime) {
            if request.cancel(), !open(folder: folder) { showLaunchError() }
        }
        return true
    }

    /// 每个链接只尝试领取一次，遇到首个有效的请求即停止。
    static func takeFirstWindowRequest(_ urls: [URL]) -> URL? {
        for url in urls {
            if let folder = WindowRequest.take(url) { return folder }
        }
        return nil
    }

    /// 将目录作为文件列表传给 iTerm2 的新窗口服务。路径不会作为 shell 命令执行。
    @discardableResult
    static func open(folder: URL) -> Bool {
        guard isDirectory(folder) else {
            log.error("The target folder is unavailable.")
            return false
        }
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: iTermBundleID) != nil else {
            log.error("iTerm2 is not installed.")
            return false
        }

        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.declareTypes([pathsType], owner: nil)
        guard pasteboard.setPropertyList([folder.path], forType: pathsType),
              NSPerformService(service, pasteboard) else {
            log.error("The iTerm2 window service could not be invoked.")
            return false
        }
        return true
    }

    /// 在启动失败时提供与两个访达入口一致的反馈。
    static func showLaunchError() {
        showError(
            "无法打开 iTerm2",
            detail: "请确认目标文件夹仍可访问、iTerm2 已安装，并启用其“New iTerm2 Window Here”系统服务。"
        )
    }

    /// 在 Finder 执行操作的扩展实例中显示说明。
    static func showError(_ title: String, detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: "好")
        alert.runModal()
    }
}

struct WindowRequest {
    static let lifetime: TimeInterval = 30
    private static let scheme = "open-terminal-here-window"
    private static let requestType = NSPasteboard.PasteboardType("com.johnson.open-terminal-here.request")

    private struct Payload: Codable {
        let path: String
        let created: Date
    }

    let url: URL
    private let token: UUID
    private let changeCount: Int

    init?(folder: URL) {
        let token = UUID()
        guard let url = URL(string: "\(Self.scheme)://\(token.uuidString)"),
              let data = try? JSONEncoder().encode(Payload(path: folder.path, created: Date())) else { return nil }
        let board = Self.pasteboard(for: token)
        board.declareTypes([Self.requestType], owner: nil)
        guard board.setData(data, forType: Self.requestType) else {
            board.releaseGlobally()
            return nil
        }
        self.url = url
        self.token = token
        self.changeCount = board.changeCount
    }

    /// 仅在宿主还未领取该凭据时撤销请求。
    func cancel() -> Bool {
        let board = Self.pasteboard(for: token)
        guard board.changeCount == changeCount, board.types?.contains(Self.requestType) == true,
              board.clearContents() == changeCount + 1 else { return false }
        board.releaseGlobally()
        return true
    }

    /// 核查短时有效的凭据并清空其专用剪贴板，防止重复打开窗口。
    static func take(_ url: URL) -> URL? {
        guard url.scheme == scheme, let host = url.host, let token = UUID(uuidString: host),
              url.absoluteString.caseInsensitiveCompare("\(scheme)://\(token.uuidString)") == .orderedSame else { return nil }
        let board = pasteboard(for: token)
        let count = board.changeCount
        guard let data = board.data(forType: requestType),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              abs(payload.created.timeIntervalSinceNow) <= lifetime,
              payload.path.hasPrefix("/"), !payload.path.utf8.contains(0),
              board.clearContents() == count + 1 else { return nil }
        board.releaseGlobally()
        return URL(fileURLWithPath: payload.path, isDirectory: true)
    }

    private static func pasteboard(for token: UUID) -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("com.johnson.open-terminal-here.request.\(token.uuidString)"))
    }
}
