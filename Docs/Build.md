# 从源码构建普尔查 0.6.7

[返回下载入口](../README.md) · [验证范围](Validation.md) · [安装包清单](desktop.json)

本仓库提供桌面用户端源码。第三方组件按各自许可使用，见[来源说明](Credits.md)。正式账号服务的部署配置不随源码分发。默认开发构建使用本地测试参数，禁止向示例账号地址发起请求。进入访客模式即可检索公开信息，检索和原文预览需要联网。请勿用真实邮箱和密码测试。

## 已有本地仓库

请先确认远端地址。以下命令适用于使用 HTTPS 且远端名为 origin 的工作副本。

    git remote get-url origin
    git remote set-url origin https://github.com/shengbomax/puer.git
    git fetch origin --tags

## Mac

构建脚本和 Xcode 都会用系统 Python 3 运行 [BuildScripts.py](../Tools/BuildScripts.py)，把工作台和网页摘录脚本、界面翻译编入 Mac 程序。修改这些资源后请重新构建。电话号段文件会在本机验证完整性，并且只按 JSON 数据读取。

需要 Xcode、macOS 14 以上系统，以及可运行 `node:sqlite` 的通用版 Node.js。正式打包使用 Node.js 26.15.0。先用 `lipo -archs "$(command -v node)"` 确认同时有 arm64 与 x86_64。Xcode 打开仓库根目录的 `普尔查.xcodeproj` 可以编译原生工作台。验证账号窗口与内置运行时，请在根目录使用下列命令。

```sh
./build.sh .build/desktop
app=".build/desktop/普尔查.app"
exe="$(plutil -extract CFBundleExecutable raw -o - "$app/Contents/Info.plist")"
"$app/Contents/MacOS/$exe" --verify-accounts --background-check
"$app/Contents/MacOS/$exe" --verify --background-check
```

再次构建请指定另一个空目录。主程序和菜单均为「普尔查」，应用标识为 `top.shengbomax.puer.mac`。手动安装使用 `universal2` 通用版。

## Windows

在相应系统的干净工作区使用 Node.js 24 和 npm。下例构建 x64，ARM64 请将两处 `x64` 改为 `arm64`。32 位兼容构建请改为 `ia32`，准备步骤会在该工作区切换到兼容锁文件，请用独立副本。

```powershell
cd Windows
node build-desktop.cjs x64 --prepare
npm ci --ignore-scripts --no-audit --no-fund
node prepare.cjs --fixture-ui
npm test
node build-desktop.cjs x64
```

可在 `Windows/dist` 查看 EXE。x64 和 ARM64 使用 Electron 45，x86 使用 Electron 43。根据 [Electron 兼容变更](https://www.electronjs.org/docs/latest/breaking-changes/) 和 [维护日程](https://releases.electronjs.org/schedule)，43 是最后支持 32 位 Windows 的系列。仅在确实使用 32 位系统时选 x86，优先使用受支持的 64 位系统。

## Linux

在本机原生架构上运行 [Linux/build.sh](../Linux/build.sh)。构建依赖和安装步骤见 [Linux 说明](../Linux/README.md)。DEB、RPM 和便携包均从同一客户端目录制成。Linux 使用系统密钥环，没有安全后端时仅在本次会话中保留登录。

## 核对下载

从[官网](https://shengbomax.top/puer/)或[发布页](https://github.com/shengbomax/puer/releases)取得安装包和同版校验文件。在下载目录运行适用于系统的命令。将输出的 64 位摘要逐字与同名文件的校验值核对，不一致时停止安装。

```sh
shasum -a 256 Puer-0.6.7-macOS-universal2.dmg
```

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\Puer-0.6.7-Windows-x64.exe
```

```sh
sha256sum Puer-0.6.7-Linux-x64.deb
```

ARM64、x86、RPM 或便携版请改用实际文件名。Mac 使用本机临时签名，未经 Apple 公证。Windows 安装包未做代码签名。不要关闭系统防护。哈希可以检查文件是否与清单一致。

## 离线回归

在仓库根目录运行 `python3 Tools/VerifyDesktop.py`。在 Windows 目录安装上述依赖后执行 `node --test ../Tests/Account/*.test.cjs ../Tests/*.test.cjs tests/*.test.cjs` 可检查更新选择、账号隔离和工作台。带安装、卸载和密钥环的集成测试只在一次性云端桌面里执行。

使用 `node --test tests/markup.test.cjs` 单独回归网页解析。依赖检查需要联网，请对常规版与 x86 兼容版各自的锁文件执行 `npm audit --package-lock-only`，按实际公告和受影响的路径评估结果。

## 名称检查

运行 `python3 Tools/CheckBrand.py`，逐项核对主程序、Xcode 构建配置、Windows 与 Linux 包名、语言文件、AI 验证短句和说明。所有正式下载和检查更新请求均指向 `shengbomax/puer`。桌面用户端使用独立的凭据、项目与应用标识。

### 在 Mac 上运行离线集成检查

使用 Xcode 和 Python 3，在仓库根目录执行以下命令。第一条检查欢迎页、账号隔离和模拟服务。后两条准备独立目录并运行研究工作台测试。

```sh
python3 Tests/Integration/check_services.py
(umask 077 && mkdir -p .build/verification/research)
python3 Tests/Integration/check_services.py --research research
```

带文件参数的测试只接受 `.build/verification/` 下一级的普通文件或目录。请使用自己拥有的目录，确保其他账号无写入权限。要测试跨平台项目，可将合成的 `WindowsProjects.json` 放在该目录内，与 `research` 并列，再把文件名作为最后一个参数。测试拒绝符号链接。请勿将个人项目、账号数据或真实凭据放入测试目录。

## 发布一致性

以[桌面安装包清单](desktop.json)为准。文件清单包含 Mac 通用版、三种 Windows 架构和两种 Linux 架构各三种格式。发布附件仅包含这 10 个安装包和一份校验清单。

- 发布前运行 `python3 Tools/VerifyDesktop.py`，离线核对版本、工程成员、当前文档、工作流和 10 份安装包的目标架构。
- 发布到 GitHub 后运行 `python3 Tools/VerifyDesktop.py --published`，检查默认分支、About、Latest、10 个正式安装包和校验文件。
- 两个官网入口更新后运行 `python3 Tools/VerifyDesktop.py --website`，比对官网页面、教程、脚本版本、下载链接和分段清单。此检查只读取网页和元数据。
- 在完整的主分支检出中运行 `python3 Tools/VerifyDesktop.py --audit`，或手动运行 [核对 GitHub 与两个官网的版本](../.github/workflows/win-repack-check.yml)。它会检查两个网站和三份安装指南 PDF，核对 GitHub 当前启用的工作流名称，并比对主分支与最新发布标签的客户端代码和安装包清单。检查不改动发行版。
- 在 GitHub Actions 中选择 [下载入口验证](../.github/workflows/windows.yml) 的 `website` 模式。云端浏览器会从公开页面下载真实文件，核对全部安装包，并在独立的 Windows 桌面安装 x64 版。其他 Windows 架构和 Linux 版可分别运行 [Windows 各架构](../.github/workflows/distribute.yml) 的 `release` 模式和 [Linux 桌面验证](../.github/workflows/linux.yml)。[Mac 验证](../.github/workflows/mac-desktop.yml) 在两种处理器上分别运行。

## 应用标识和数据目录

| 范围 | 本版使用的标识 |
| --- | --- |
| Mac 应用与登录服务 | `top.shengbomax.puer.mac` 和 `top.shengbomax.puer.mac.session` |
| Windows 应用 ID 与 Linux 桌面 ID | `top.shengbomax.puer.client` |
| 桌面包名 | `puer-client` |
| Linux 系统包启动命令 | `/opt/puer-client/puer` |
| 本机项目格式 | `puer.research` |

Mac 在当前用户的 Application Support 下使用 `Puer/Client`。Windows 和 Linux 在系统应用数据目录中使用 `Puer/Client`，浏览器配置和账号文件分别放在 `Profile` 和 `Accounts` 下。应用不会自动查找或复制其他安装的项目。测试请使用临时目录和合成数据。
