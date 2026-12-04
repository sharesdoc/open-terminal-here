# Open Terminal Here

[English](#overview) · [简体中文](#简体中文)

![macOS 12.4+ build target](https://img.shields.io/badge/macOS-12.4%2B-000000?logo=apple)
![Swift](https://img.shields.io/badge/Swift-native-F05138?logo=swift&logoColor=white)
![iTerm2](https://img.shields.io/badge/Terminal-iTerm2-1E1E1E)

**Open a new iTerm2 window in any accessible Finder folder — directly from the toolbar or context menu.**

## Overview

Open Terminal Here is a lightweight, native macOS utility for developers and anyone who frequently switches between Finder and the command line. It integrates with Finder through a Finder Sync extension and opens iTerm2 in the directory you are working with, without manually copying paths or typing `cd`.

The current source version is **1.3.0** (build 6).

## Features

- **Finder toolbar:** click the terminal icon to open the first selected directory, or the current Finder directory if no valid directory is selected.
- **Folder context menu:** right-click a single directory and select **Open Terminal Here**.
- **Window background context menu:** right-click empty space in a directory window to open that directory.
- **New iTerm2 window:** starts in the target directory using the default iTerm2 profile when automation is available.
- **Multi-display-aware sizing:** targets 60% of the width and 60% of the height of the display under the pointer, centered within its usable area.
- **Graceful fallback:** if macOS denies automation or the window script cannot be compiled, the utility can use the iTerm2 system service instead. Window sizing is not guaranteed in this mode.
- **User-level installation:** no administrator privileges are required for the supplied installer. Upgrades validate bundle identifiers and signatures and attempt to restore the previous application if deployment fails.
- **Native implementation:** Swift, AppKit and Finder Sync; no third-party Swift package dependencies.

## Requirements

| Component | Requirement |
| --- | --- |
| Operating system | Minimum build target: macOS 12.4 (Monterey) |
| Terminal | [iTerm2](https://iterm2.com/downloads.html) for your version of macOS. macOS 12.4 can use iTerm2 3.6.7. |
| Source build | Apple Command Line Tools with Swift and macOS SDK |
| CPU architecture | Universal app and Finder extension with Apple silicon (`arm64`) and Intel (`x86_64`) binaries |
| Permissions | Finder extension enabled; iTerm2 automation authorization for window placement |

The automated tests passed on Apple silicon and under Rosetta for Intel. Older macOS versions and Intel hardware still need hands-on validation. The utility opens iTerm2.

## Quick start

### 1. Install prerequisites

Install iTerm2. If Apple Command Line Tools are not installed, run:

```sh
xcode-select --install
```

### 2. Install from source

```sh
git clone https://github.com/sharesdoc/open-terminal-here.git
cd open-terminal-here
./install
./install --status
```

The installer builds and ad-hoc signs the app and its Finder extension, installs the app to `~/Applications/Open Terminal Here.app`, registers the extension and checks that the installed copy is enabled.

### 3. Use in Finder

Open a normal Finder directory window.

| Action | Target directory |
| --- | --- |
| Click the terminal toolbar icon | First valid selected directory; otherwise the current directory |
| Right-click a single folder → Open Terminal Here | Selected folder |
| Right-click empty space → Open Terminal Here | Current directory, regardless of selected items |

If the toolbar icon is not visible, open Finder's **View → Customize Toolbar…** and look for **Open Terminal Here**. If the extension is missing, see [Troubleshooting](#troubleshooting).

On first use, macOS may ask whether Open Terminal Here can control iTerm2. Allow this only if you want automatic window placement. Without permission, opening the target directory can still work via the iTerm2 system service.

## Build a distributable app

```sh
./install --build
```

The script generates a versioned application bundle in the repository root, for example `Open Terminal Here 1.3.0.app`. Double-click the complete app bundle to deploy it for the current user. The installer refuses to overwrite an existing same-named build output.

The package is locally ad-hoc signed; it is not Developer ID signed or notarized by this build script. If distributing binaries, preserve the entire bundle (including the embedded extension) and use an appropriate signing and notarization process for your distribution channel. No prebuilt download is assumed by these instructions.

Generated app bundles are intentionally excluded from Git. Build from source or obtain a trusted published release if one is made available.

### Installer commands

| Command | Description |
| --- | --- |
| `./install` or `./install --install` | Install or register the current-user app |
| `./install --build` | Build a versioned, double-clickable app package |
| `./install --status` | Verify installed signature, extension registration, version and path |
| `./install --help` | Display supported options |
| `./test` | Compile and run automated source tests without installing the app |

### Upgrade

Update your source checkout and run `./install` again, or double-click a newly built versioned app. Deployment compares numeric bundle build versions: a newer build replaces a verified older installation; the same or a newer installed build is retained and its extension is registered again. If an old local versioned package exists for the current source version, remove or move that generated package before rebuilding so that the installer does not reuse stale output.

### Uninstall

Quit any running Open Terminal Here app. Disable its Finder extension, unregister the installed extension, then move **Open Terminal Here.app** from your user Applications folder to Trash using Finder.

```sh
pluginkit -e ignore -i com.johnson.open-terminal-here.findersync
pluginkit -r "$HOME/Applications/Open Terminal Here.app/Contents/PlugIns/FinderExtension.appex"
```

These commands apply to the standard installation path. There is no dedicated uninstall option in the current installer. You may also revoke the app's iTerm2 automation permission in System Settings.

## How it works

```mermaid
flowchart TD
    A["Finder toolbar / context menu"] --> B["Finder Sync extension"]
    B --> C["Validate target directory"]
    C --> D["One-time request to app host"]
    D --> E["Calculate display bounds"]
    E --> F["Create iTerm2 window via AppleScript"]
    E --> G["iTerm2 system service if no display bounds"]
    F --> H["New window in target folder"]
    F -->|"Automation denied or script unavailable"| G
    G --> H
```

The Finder extension monitors the startup volume and visible mounted volumes. It uses a short-lived, one-time request identifier to pass directory data to the app host through a dedicated named pasteboard. The host validates the directory, then invokes iTerm2. For the AppleScript launch path, the directory and login shell are encoded and passed as separate arguments to a fixed bootstrap command rather than interpolated as raw shell code.

The host adjusts only the newly created window. If placement fails after creation, the app reports that the terminal opened but window geometry was not applied. Existing windows are not intentionally resized.

## Project structure

```text
open-terminal-here/
├── Sources/
│   ├── OpenTerminalHere.swift   # App host and deployment entry point
│   ├── FinderExtension.swift    # Finder toolbar and context menus
│   ├── TerminalLauncher.swift   # Directory selection and request handling
│   ├── WindowAutomation.swift   # iTerm2 launch and window placement
│   └── BuildIcon.swift          # Icon generation
├── Resources/
│   ├── App-Info.plist
│   ├── FinderExtension-Info.plist
│   ├── FinderExtension.entitlements
│   └── deploy                   # User-level deployment and registration
├── Tests/
│   └── DirectorySelectionTests.swift
├── doc/                         # Historical requirements and review/test records
├── install                      # Build, package, install and status commands
├── test                         # Automated test runner
├── .gitignore
└── README.md
```

## Development and testing

```sh
./test
./install --build
```

The test runner compiles the Swift tests in a temporary directory and does not install the app or change Finder registration. For integration validation on macOS, install the app, check `./install --status`, and manually exercise all three Finder entry points. Include paths with spaces, Unicode and quotes, unavailable directories, multiple displays, and the automation-denied fallback. Verify the terminal working directory with `pwd`.

Test and review records are in [doc/](doc/), including the [1.3.0 compatibility tests](doc/tst-report-20261204215849342.md).

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| No Finder menu or toolbar icon | Run `./install --status`. Enable the Finder extension in System Settings (search for Extensions or Finder Extensions; location varies by macOS version), then customize the Finder toolbar. Reopen Finder windows if needed. |
| iTerm2 does not open | Confirm iTerm2 is installed, the directory is accessible, and the **New iTerm2 Window Here** service is enabled in macOS Services settings. |
| Window opens but is not centered | Check the app's iTerm2 permission under Privacy & Security → Automation. System-service fallback does not set window bounds. |
| Permission error when opening a folder | Ensure the target is an accessible real directory; check macOS privacy permissions for that location. |
| Build fails | Run `xcrun --find swiftc`; check macOS version and Apple Command Line Tools installation. |
| Same-named build output already exists | Move or remove the old generated app bundle before building again. |
| Installation reports an invalid same-named app | Do not overwrite an unrelated application. Inspect the existing item in `~/Applications` first. |

## Contributing

Bug reports and pull requests are welcome. Include macOS version, CPU architecture, iTerm2 version, reproduction steps and expected/actual behavior. Before submitting code changes, run the relevant tests on macOS and keep generated bundles and local artifacts out of Git. Do not include private paths, credentials or unrelated local configuration in reports.

- [Report an issue](https://github.com/sharesdoc/open-terminal-here/issues)
- [Submit a pull request](https://github.com/sharesdoc/open-terminal-here/pulls)

## License

No explicit license file is currently provided by this repository. Public source availability alone does not grant an open-source license. Contact the maintainer before redistributing or reusing the code beyond permissions otherwise granted by law or applicable platform terms.

---

## 简体中文

**Open Terminal Here 是一个原生 macOS 访达扩展工具，可以在选中的文件夹或当前目录中直接打开新的 iTerm2 窗口。**

### 主要功能

- 点击访达工具栏终端图标：优先打开第一个有效的选中文件夹，否则打开当前目录。
- 右键单击一个文件夹或窗口空白处，选择 **Open Terminal Here**。
- 在鼠标所在显示器打开新窗口，目标宽度和高度分别为屏幕的 60%，在可用区域居中。
- 自动化授权被拒绝时，可回退至 iTerm2 系统服务；回退方式不保证窗口大小和位置。
- 当前用户级安装，无需管理员权限；支持版本化应用包、升级及安装状态检查。

### 安装和使用

最低构建目标为 macOS 12.4。应用包和访达扩展同时包含 Apple 芯片与英特尔芯片的原生程序。从源码构建需要 Apple 命令行工具。请安装与系统匹配的 iTerm2，macOS 12.4 可使用 iTerm2 3.6.7。 [iTerm2 下载](https://iterm2.com/downloads.html)

自动化测试已在 Apple 芯片和 Rosetta 转译环境中通过，旧版 macOS 与英特尔真机仍待实测。

```sh
# 尚未安装命令行工具时执行
xcode-select --install

git clone https://github.com/sharesdoc/open-terminal-here.git
cd open-terminal-here
./install
./install --status
```

安装位置为 `~/Applications/Open Terminal Here.app`。如果工具栏未显示图标，请在访达中选择“显示 → 自定义工具栏”，并确认系统设置中的访达扩展已启用。首次打开终端时，可按需允许应用控制 iTerm2。

### 构建、测试与升级

```sh
./test              # 运行自动化测试
./install --build   # 生成版本化应用包
./install --status  # 查看安装及扩展状态
```

构建结果示例为 `Open Terminal Here 1.3.0.app`。双击应用包即可执行部署。应用使用本地临时签名，构建脚本未执行 Developer ID 签名或公证。升级时应使用更新的构建版本；同版本及更高版本的已有安装会被保留。如存在旧的同名构建包，先移走后重新构建。

卸载时先禁用访达扩展，按上文 [Uninstall](#uninstall) 注销已安装的扩展，再将用户应用目录中的应用移到废纸篓。

更多技术实现、故障排查、贡献方式与许可状态见上面的英文说明。当前仓库未提供明确的开源许可证。
