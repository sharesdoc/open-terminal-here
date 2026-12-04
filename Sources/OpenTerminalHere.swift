import AppKit

/// 双击应用时完成用户级安装，并显示访达里的使用入口。
@main
final class OpenTerminalHere: NSObject, NSApplicationDelegate {
    private var receivedWindowRequest = false

    static func main() {
        let application = NSApplication.shared
        let delegate = OpenTerminalHere()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    /// 普通双击会收到打开空白文稿的回调，用它区分首次安装与唤起窗口。
    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        DispatchQueue.main.async { [self] in
            guard !receivedWindowRequest else { return }
            showDeploymentResult()
            NSApp.terminate(nil)
        }
        return true
    }

    /// 只消费带有一次性凭据的访达请求。
    func application(_ sender: NSApplication, open urls: [URL]) {
        receivedWindowRequest = true
        DispatchQueue.main.async {
            defer { NSApp.terminate(nil) }
            guard let folder = TerminalLauncher.takeFirstWindowRequest(urls) else { return }
            let opened: Bool
            if let bounds = TerminalLauncher.currentDisplayBounds() {
                opened = WindowAutomation.open(folder: folder, bounds: bounds)
            } else {
                opened = TerminalLauncher.open(folder: folder)
            }
            if !opened {
                NSApp.activate(ignoringOtherApps: true)
                TerminalLauncher.showLaunchError()
            }
        }
    }

    /// 展示双击部署的结果。
    private func showDeploymentResult() {
        let result = Result { try deploy() }
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        switch result {
        case .success:
            alert.messageText = "Open Terminal Here 已部署"
            alert.informativeText = "打开访达，点击顶部的终端图标，或右键单击文件夹或窗口空白处，选择 Open Terminal Here。两种方式都会在 iTerm2 打开目标目录。"
        case .failure(let error):
            alert.alertStyle = .warning
            alert.messageText = "Open Terminal Here 部署失败"
            alert.informativeText = error.localizedDescription
        }
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    /// 调用应用包内的安装入口，以便和命令行使用相同的部署与校验流程。
    private func deploy() throws {
        guard let installer = Bundle.main.url(forResource: "deploy", withExtension: nil) else {
            throw DeploymentError(detail: "应用包缺少部署脚本，请重新取得完整的应用包。")
        }
        let process = Process()
        let errors = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-p", installer.path, "--install", Bundle.main.bundleURL.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        try process.run()
        let diagnostic = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let detail = String(decoding: diagnostic, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw DeploymentError(detail: detail.isEmpty ? "无法启用访达扩展，请重新打开应用重试。" : detail)
        }
    }
}

private struct DeploymentError: LocalizedError {
    let detail: String
    var errorDescription: String? { detail }
}
