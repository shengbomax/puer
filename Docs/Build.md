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

## 更新与反馈

0.1 仅提供手动打开发布页、选择本地更新包、复制和导出反馈。应用不会在启动时检查新版本，也不会自行上传反馈。

如需独立部署，可在构建前向 `Info.plist` 添加 HTTPS 字符串 `WudengchaUpdateManifest` 和 `WudengchaFeedbackURL`。前者只在用户点击在线检查时访问，后者只是进入反馈页的链接。版本清单按以下格式返回。

```json
{
  "release": { "version": "0.2", "build": 2 },
  "page": "https://example.org/releases/0.2",
  "notes": "此处填写更新内容"
}
```

示例中的版本号和地址仅说明格式。用户仍需自己下载、选择应用并确认安装。临时签名只校验包完整性，不能认证发布者身份。公开分发的签名和公证要求见 [Apple 开发者文档](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)。
