# 构建与离线验证

在 Apple 芯片 Mac 上使用 Xcode 的 macOS SDK，部署目标为 macOS 14。命令行构建在 Swift 5 语言模式下启用优化，生成本机临时签名的应用。也可以直接打开 `雾灯查.xcodeproj`。

```sh
./build.sh
codesign --verify --deep --strict .build/雾灯查.app
.build/雾灯查.app/Contents/MacOS/雾灯查 --verify
```

自检在本机启动短暂的测试窗口，使用虚构的报告、搜索页面、服务响应和示例链接。界面截图与示例 CSV 只写到系统临时目录，以 `Wudengcha-进程号-` 开头。出现 `PASS` 即为完成。本流程不访问示例中的第三方网站，不登录 AI。

安装 Python 3 后，还可运行以下集成检查。

```sh
python3 Tests/Integration/check_services.py
```

该脚本建立独立测试应用，确认首次启动、跳过向导和下次打开的行为。随后在随机回环端口模拟 Khoj、Monica 和 Presidio，检查私人结果的隔离、脱敏服务失败处理和请求内容。不会使用用户的真实账号、知识库或联系人。

## 资源

- 图标母版在 `Tools/Artwork/Detective.png`。在项目根目录执行 `swift Tools/Icon.swift` 可重新生成 `Resources/Desk.icns`，随后重新构建并签名。
- 进度角色由 `Sources/DetectiveProgress.swift` 使用 SwiftUI Canvas 绘制。示例动图和界面截图仅用于项目说明。
- 普通构建包含 Sherlock 模板和离线样本，不依赖 Python。只有开发者主动设置 `WUDENGCHA_DEVELOPER_SHERLOCK=1` 并自行准备可信的 `work/sherlock312` 环境时，开发目录下的离线测试才会调用额外的 Sherlock CLI。

## Windows x64

仓库的 Windows x64 工作流仅在手动触发时运行。它使用 GitHub 标准 Windows 运行器和 Node 24，按锁文件安装依赖，测试检索解析、AI 隔离、Word 文档和更新校验，再用 Electron Builder 生成当前用户安装包。测试会在临时目录安装成品、验证 x64 并启动桌面程序。界面检查使用隔离目录与合成数据，不连接真实 AI。

```powershell
cd Windows
npm ci
npm run prepare-assets
npm test
npm run dist
```

维护者先在主分支对应的完整提交上建立 0.2 发布草稿，再手动选择 `attach`。只有校验通过的安装包可以上传到相同提交的草稿。构建任务只有仓库读取权限，上传任务不执行仓库代码，不会自动发布草稿。升级版本时同步修改应用版本、安装包文件名、测试和工作流中的目标标签。

## 更新与反馈

两个平台仅在用户主动检查时访问本仓库的 [GitHub Releases 最新稳定版接口](https://docs.github.com/en/rest/releases/releases#get-the-latest-release)。仅接受数字版本标签、正确的仓库与文件名、匹配的大小和 GitHub 提供的 SHA-256 摘要。哈希来自同一发布渠道，不能独立认证作者。Windows 由用户确认后启动安装向导。Mac 只读挂载磁盘映像，校验应用标识、版本和代码签名，复制并推出安装卷后提示确认安装，保留上版备份。

Mac 可在构建前向 Info.plist 添加 HTTPS 字符串 `WudengchaFeedbackURL` 作为额外反馈页面。默认仅导出本机文件。Mac 临时签名不能认证发布者身份，参见 [Apple 的分发和公证说明](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)。

在 Apple 芯片 Mac 上可以对一个旧版副本和新安装包执行集成检查，源应用保持原样。若用 `--published` 替换 `--package`，会额外下载线上 Mac 安装包，与本地 DMG 进行逐字节比对。

```sh
python3 Tests/Integration/check_services.py --package "/path/to/old/雾灯查.app" "/path/to/Wudengcha-0.2-macOS-arm64.dmg"
```
