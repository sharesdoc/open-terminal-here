import AppKit
import FinderSync

/// 为访达中的文件夹和窗口空白处提供右键菜单。
@objc(OpenTerminalHereFinderSync)
final class FinderExtension: FIFinderSync {
    private let controller = FIFinderSyncController.default()

    override var toolbarItemName: String { "Open Terminal Here" }
    override var toolbarItemToolTip: String { "Open Terminal Here in iTerm2" }
    override var toolbarItemImage: NSImage {
        let bundle = Bundle(for: FinderExtension.self)
        let size = NSSize(width: 16, height: 16)
        let thumbnail = NSImage(size: size)
        for resource in ["TerminalToolbar", "TerminalToolbar@2x"] {
            guard let url = bundle.url(forResource: resource, withExtension: "png"),
                  let data = try? Data(contentsOf: url), let bitmap = NSBitmapImageRep(data: data) else { continue }
            bitmap.size = size
            thumbnail.addRepresentation(bitmap)
        }
        if !thumbnail.representations.isEmpty { return thumbnail }
        return NSImage(systemSymbolName: "terminal", accessibilityDescription: toolbarItemName) ?? NSImage()
    }

    override init() {
        super.init()
        updateManagedDirectories()

        let notifications = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            notifications.addObserver(self, selector: #selector(volumesChanged(_:)), name: event, object: nil)
        }
    }

    /// 将启动卷与当前可见的挂载卷加入访达扩展的覆盖范围。
    private func updateManagedDirectories() {
        var roots = Set(FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: .skipHiddenVolumes
        ) ?? [])
        roots.insert(URL(fileURLWithPath: "/", isDirectory: true))
        controller.directoryURLs = roots
    }

    /// 收到挂载或卸载通知时，刷新扩展覆盖的目录。
    @objc private func volumesChanged(_ notification: Notification) {
        updateManagedDirectories()
    }

    /// 仅为单选文件夹或普通目录窗口的空白处提供命令。
    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        let candidate: URL?
        let action: Selector
        switch menuKind {
        case .contextualMenuForItems:
            candidate = selectedItem()
            action = #selector(openSelectedFolder)
        case .contextualMenuForContainer:
            candidate = controller.targetedURL()
            action = #selector(openCurrentFolder)
        case .toolbarItemMenu:
            // Finder 请求菜单时读取本次点击的上下文，再直接执行工具栏图标的动作。
            let folder = TerminalLauncher.toolbarFolder(
                selection: controller.selectedItemURLs() ?? [],
                currentFolder: controller.targetedURL()
            )
            // 返回空菜单，工具栏单击只执行打开动作。
            openFolder(folder)
            return NSMenu()
        default:
            return nil
        }

        guard actualFolder(candidate) != nil else { return nil }

        let item = NSMenuItem(title: "Open Terminal Here", action: action, keyEquivalent: "")
        item.target = self

        let menu = NSMenu()
        menu.addItem(item)
        return menu
    }

    /// 只有单选时才返回选中的项目。
    private func selectedItem() -> URL? {
        let selected = controller.selectedItemURLs() ?? []
        return selected.count == 1 ? selected.first : nil
    }

    /// 确认候选地址可用作终端工作目录。
    private func actualFolder(_ candidate: URL?) -> URL? {
        guard let candidate, TerminalLauncher.isDirectory(candidate) else { return nil }
        return candidate
    }

    /// 在项目菜单的操作上下文中，打开选中的目录。
    @objc private func openSelectedFolder() {
        openFolder(selectedItem())
    }

    /// 打开窗口当前目录，窗口中高亮的项目不影响目标。
    @objc private func openCurrentFolder() {
        openFolder(controller.targetedURL())
    }

    /// 文件夹在菜单弹出后可能消失，失败时给出提示。
    private func openFolder(_ candidate: URL?) {
        guard let folder = candidate else {
            DispatchQueue.main.async {
                TerminalLauncher.showError(
                    "没有可打开的文件夹", detail: "请在访达中打开或选中一个文件夹。"
                )
            }
            return
        }
        let host = Bundle(for: FinderExtension.self).bundleURL
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        if !TerminalLauncher.openWindow(folder: folder, host: host) {
            DispatchQueue.main.async { TerminalLauncher.showLaunchError() }
        }
    }
}
