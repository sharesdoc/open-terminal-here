import AppKit

@main
enum DirectorySelectionTests {
    static func main() throws {
        let failures = try run()
        if failures > 0 { exit(EXIT_FAILURE) }
    }

    /// 用真实文件和目录验证工具栏的路径选择规则，退出后删除测试目录。
    private static func run() throws -> Int {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: root) }

        let selected = root.appendingPathComponent("选中 目录'\" #1", isDirectory: true)
        let second = root.appendingPathComponent("另一个目录", isDirectory: true)
        let file = root.appendingPathComponent("文档.txt", isDirectory: false)
        let link = root.appendingPathComponent("目录链接", isDirectory: true)
        let fileLink = root.appendingPathComponent("文件链接", isDirectory: false)
        let missing = root.appendingPathComponent("不存在", isDirectory: true)
        let virtual = URL(string: "https://example.com/folder/")!

        try files.createDirectory(at: selected, withIntermediateDirectories: false)
        try files.createDirectory(at: second, withIntermediateDirectories: false)
        try Data().write(to: file)
        try files.createSymbolicLink(at: link, withDestinationURL: selected)
        try files.createSymbolicLink(at: fileLink, withDestinationURL: file)

        let cases: [(name: String, selection: [URL], current: URL?, expected: URL?)] = [
            ("选中目录优先，中文、空格及引号保持原样", [selected], root, selected),
            ("选中目录可在没有当前目录时使用", [selected], nil, selected),
            ("未选中时使用当前目录", [], root, root),
            ("选中普通文件时使用当前目录", [file], root, root),
            ("混合选择中跳过文件并使用目录", [file, selected], root, selected),
            ("选择多个目录时使用首个目录", [second, selected], root, second),
            ("选中目录已删除时使用当前目录", [missing], root, root),
            ("当前目录已删除时没有可用目录", [], missing, nil),
            ("没有当前目录时普通文件无法打开", [file], nil, nil),
            ("非文件网址无法用作目录", [virtual], virtual, nil),
            ("目录符号链接保留链接路径", [link], root, link),
            ("文件符号链接按文件处理", [fileLink], root, root),
        ]

        var failures = 0
        for test in cases {
            let actual = TerminalLauncher.toolbarFolder(selection: test.selection, currentFolder: test.current)
            if actual == test.expected {
                print("通过 \(test.name)")
            } else {
                failures += 1
                print("失败 \(test.name)，预期 \(test.expected?.path ?? "无")，实际 \(actual?.path ?? "无")")
            }
        }

        let monitor = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let leftMonitor = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let upperMonitor = CGRect(x: 0, y: 900, width: 1920, height: 1080)
        let windowCases: [(String, CGRect, CGRect, [Int32])] = [
            ("主屏幕按 60% 缩放并避开菜单栏和 Dock", monitor,
             CGRect(x: 80, y: 50, width: 1360, height: 826), [328, 167, 1192, 707]),
            ("左侧显示器保留负坐标并居中", leftMonitor, leftMonitor, [-1536, 36, -384, 684]),
            ("上方显示器换算为左上角坐标并居中", upperMonitor, upperMonitor, [384, -864, 1536, -216]),
        ]
        for (name, screen, usable, expected) in windowCases {
            let bounds = TerminalLauncher.centeredBounds(screen: screen, usable: usable, desktopTop: monitor.maxY)
            if bounds == expected {
                print("通过 \(name)")
            } else {
                failures += 1
                print("失败 \(name)，预期 \(expected)，实际 \(bounds)")
            }
        }
        let automationChecks = [
            ("iTerm2 窗口脚本可编译", windowScriptCompiles()),
            ("启动命令安全处理含引号和换行的目录名", try bootstrapUsesDirectory(root)),
            ("访达目录请求只领取一次", windowRequestIsConsumedOnce(selected)),
        ]
        for (name, passed) in automationChecks {
            print("\(passed ? "通过" : "失败") \(name)")
            if !passed { failures += 1 }
        }
        let count = cases.count + windowCases.count + automationChecks.count
        print("通过 \(count - failures)，失败 \(failures)，跳过 0")
        return failures
    }

    /// 对照应用宿主使用的入口，确认无效链接和重复读取都不会打开目录。
    private static func windowRequestIsConsumedOnce(_ folder: URL) -> Bool {
        guard let request = WindowRequest(folder: folder) else { return false }
        defer { _ = request.cancel() }
        let malformed = request.url.appendingPathComponent("invalid")
        let received = TerminalLauncher.takeFirstWindowRequest([malformed, request.url])
        return received?.path == folder.path
            && TerminalLauncher.takeFirstWindowRequest([request.url]) == nil
            && !request.cancel()
    }

    /// 仅编译脚本以校验 iTerm2 术语和语法。
    private static func windowScriptCompiles() -> Bool {
        var error: NSDictionary?
        let compiled = NSAppleScript(source: WindowAutomation.scriptSource)?.compileAndReturnError(&error) == true
        if !compiled, let error { print(error) }
        return compiled
    }

    /// 用测试脚本代替交互式 shell，验证目录作为参数传递以及尾随换行。
    private static func bootstrapUsesDirectory(_ root: URL) throws -> Bool {
        let folder = root.appendingPathComponent("测试 ' \" $(printf wrong) \\\n", isDirectory: true)
        let shell = root.appendingPathComponent("打印目录.sh")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try Data("#!/bin/bash\nprintf %s \"$PWD\"\n".utf8).write(to: shell)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: shell.path)

        let task = Process()
        let output = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = ["-p", "-c", WindowAutomation.launchCommand(folder: folder, shell: shell.path)]
        task.standardOutput = output
        try task.run()
        let result = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        let path = String(decoding: result, as: UTF8.self)
        return task.terminationStatus == 0 && path == folder.path
    }
}
