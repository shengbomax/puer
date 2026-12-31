# 从源码构建普尔查 0.6.4

[返回下载入口](../README.md) · [验证范围](Validation.md) · [安装包清单](desktop.json)

本仓库提供桌面用户端源码。第三方组件按各自许可使用，见[来源说明](Credits.md)。正式账号服务的部署配置不随源码分发。默认开发构建使用本地测试参数，禁止向示例账号地址发起请求。进入访客模式即可检索公开信息，检索和原文预览需要联网。请勿用真实邮箱和密码测试。

## Mac

需要 Xcode、macOS 14 以上系统，以及可运行 `node:sqlite` 的通用版 Node.js。正式打包使用 Node.js 26.15.0。先用 `lipo -archs "$(command -v node)"` 确认同时有 arm64 与 x86_64。Xcode 打开仓库根目录的 `普尔查.xcodeproj` 可以编译原生工作台。验证账号窗口与内置运行时，请在根目录使用下列命令。

```sh
./build.sh .build/desktop
app=".build/desktop/普尔查.app"
exe="$(plutil -extract CFBundleExecutable raw -o - "$app/Contents/Info.plist")"
"$app/Contents/MacOS/$exe" --verify-accounts --background-check
"$app/Contents/MacOS/$exe" --verify --background-check
```

再次构建请指定另一个空目录。新装版的应用、主程序和菜单均使用「普尔查」。保留已有应用标识与早期项目路径，供现有用户继续使用。旧版更新器通过兼容包升级。手动安装使用文件名带 universal2 的通用版。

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
shasum -a 256 Puer-0.6.4-macOS-universal2.dmg
```

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\Puer-0.6.4-Windows-x64.exe
```

```sh
sha256sum Puer-0.6.4-Linux-x64.deb
```

ARM64、x86、RPM 或便携版请改用实际文件名。Mac 使用本机临时签名，未经 Apple 公证。Windows 安装包未做代码签名。不要关闭系统防护。哈希可以检查文件是否与清单一致。

## 离线回归

在仓库根目录运行 `python3 Tools/VerifyDesktop.py`。在 Windows 目录安装上述依赖后执行 `node --test ../Tests/Account/*.test.cjs ../Tests/*.test.cjs tests/*.test.cjs` 可检查更新选择、账号隔离和工作台。带安装、卸载和密钥环的集成测试只在一次性云端桌面里执行。

使用 `node --test tests/markup.test.cjs` 单独回归网页解析。依赖检查需要联网，请对常规版与 x86 兼容版各自的锁文件执行 `npm audit --package-lock-only`，按实际公告和受影响的路径评估结果。

## 名称检查

运行 `python3 Tools/CheckBrand.py` 可独立核对 Mac 主程序、Xcode 构建配置、Windows 与 Linux 的包名、语言文件、AI 验证短句和说明。更新服务保留原入口、旧版应用标识、已保存项目的格式与旧数据目录，供已安装的客户端继续使用。新装和升级还需要检查打包后的名称及快捷方式。

## 发布一致性

以 [桌面安装包清单](desktop.json) 为准。Mac 主程序的文件名由应用元数据读取，保留旧客户端依赖的内部标识与更新别名。公开展示名称、安装教程、版本和普通下载统一使用普尔查。

- 发布前运行 `python3 Tools/VerifyDesktop.py`，离线核对版本、工程成员、当前文档、工作流和 10 份安装包的目标架构。
- 发布到 GitHub 后运行 `python3 Tools/VerifyDesktop.py --published`，检查默认分支、About、Latest、校验文件和旧版升级兼容包。
- 两个官网入口更新后运行 `python3 Tools/VerifyDesktop.py --website`，比对官网页面、教程、脚本版本、下载链接和分段清单。此检查只读取网页和元数据。
- 在完整的主分支检出中运行 `python3 Tools/VerifyDesktop.py --audit`，或手动运行 [核对 GitHub 与两个官网的版本](../.github/workflows/win-repack-check.yml)。它会检查两个网站和三份安装指南 PDF，核对 GitHub 当前启用的工作流名称，并比对主分支与最新发布标签的客户端代码和安装包清单。检查不改动发行版。
- 在 GitHub Actions 中选择 [下载入口验证](../.github/workflows/windows.yml) 的 `website` 模式。云端浏览器会从公开页面下载真实文件，核对全部安装包，并在独立的 Windows 桌面安装 x64 版。其他 Windows 架构和 Linux 版可分别运行 [Windows 各架构](../.github/workflows/distribute.yml) 的 `release` 模式和 [Linux 桌面验证](../.github/workflows/linux.yml)。[Mac 验证](../.github/workflows/mac-desktop.yml) 在两种处理器上分别运行。
