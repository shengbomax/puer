# 普尔查 0.5.2 发布与验证

使用 [普尔查官网](https://puer.shengbomax.top/) 或 [官网下载页](https://shengbomax.top/puer/) 的系统按钮。两份分步教程分别适用于 [Mac](https://shengbomax.top/puer/mac/) 和 [Windows](https://shengbomax.top/puer/windows/)。请按实际文件名核对 [校验清单](https://shengbomax.top/puer/files/SHA256SUMS.txt)。

当前桌面端由私有源码构建。这个仓库负责公开分发、校验和安装验证。旧版更新使用兼容附件，文件名可能和新装包不同。安装前先保存项目，更新完成后检查版本号和已有资料。

维护者可手动运行 `verify-download.yml`。选择 `website` 可以验证官网入口、匿名下载、文件校验、无脚本直链和 Windows 安装。选择 `release` 可核对公开附件和更新通道。两种模式采用独立的云端 Windows 环境，均需填入已经验证的 Mac、Windows SHA-256。

## 早期版本的构建记录

以下开发记录只适用于对应历史代码，无法用来生成当前正式版。

### 构建与离线验证

在 Apple 芯片 Mac 上使用 Xcode 的 macOS SDK，部署目标为 macOS 14。命令行构建在 Swift 5 语言模式下启用优化，生成本机临时签名的应用。也可以直接打开源码根目录里的 Xcode 工程。

```sh
./build.sh
# APP 指向这次生成的 .app 包
codesign --verify --deep --strict "$APP"
binary=$(plutil -extract CFBundleExecutable raw "$APP/Contents/Info.plist")
"$APP/Contents/MacOS/$binary" --verify
```

自检在本机启动短暂的测试窗口，使用虚构的报告、搜索页面、服务响应和示例链接。界面截图与示例 CSV 只写到系统临时目录，按进程号区分。出现 `PASS` 即为完成。本流程不访问示例中的第三方网站，不登录 AI。

安装 Python 3 后，还可运行以下集成检查。

```sh
python3 Tests/Integration/check_services.py
```

该脚本建立独立测试应用，确认首次启动、跳过向导和下次打开的行为。随后在随机回环端口模拟 Khoj、Monica 和 Presidio，检查私人结果的隔离、脱敏服务失败处理和请求内容。不会使用用户的真实账号、知识库或联系人。

## 两个专用板块

离线执行 `node --test Tests/*.test.cjs`。测试涵盖两稿复查、四类本人报告、逐源返回、限流和结果遮盖。旧项目样本 `Tests/Fixtures/Upgrade04.json` 由 0.4（`9e13506`）生成，两端会将其写入独立数据库，用 0.5 保存再重开。Mac 的 `--research` 还会在隔离 WebKit 工作台检查未同意时的拦截、文件同一行多项匹配、撤回、学术请求隔离、双源去重、筛选和资料收录。

仅在需要联机复核时执行 `python3 Tests/Integration/check_services.py --scholar-public`，按两篇公开 DOI 和一个公开主题查询两家学术索引，不使用个人账号或密钥。

## 研究项目验证

在项目根目录运行离线测试，输出目录使用单独的空文件夹。Swift 和 Windows 共用 `Tests/Fixtures/` 的公开或合成数据。不要在测试文件中放入个人项目。

```sh
python3 Tests/Integration/check_services.py --research .build/qa
```

这会检查 16 个回归样例、来源状态、排序、项目保存与恢复、20 个 WebKit 页面和工作台桥接。生成 10 份 Mac 合成项目。Windows 测试读取仓库内的 Mac 样例，再由独立的内存数据库写出 10 份 Windows 样例。只需下载 `research-exchange` 数据产物，在原命令末尾追加 `WindowsProjects.json` 的路径即可验证反向导入。

只有以下显式选项会在集成测试中访问真实公开来源。运行前请确认网络权限和请求范围。它们均不登录 AI，也不使用真实私人来源。

- `--search-matrix` 以公开项目名查询五个默认来源和 GitHub。遇到验证、授权或限流提示则停用对应来源，直到本轮结束。
- `--retest-public` 单独验证 React 和 PyTorch 在 GitHub 和 OpenAlex 的返回。
- `--public-pages .build/qa` 在独立测试项目中核对 Swift 公告及 GitHub 公开发布记录。
- `--google-once .build/qa` 只在内嵌预览中打开一次 Google 的 swiftlang 结果页，同一输出目录不会重复尝试。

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

离线门槛通过后，可选 `public_check` 测试固定的公开示例。单独检查时运行公开检索和订阅样例。和 `attach` 同时开启时只复测两道修正过的题。请查阅各来源日志，流程结束本身不能证明网站返回了有效结果。

候选分支 `release/0.5` 可在不启用附件或替换模式时执行只读构建和安装测试。维护者先在主分支对应的完整提交上建立 0.5 发布草稿，再手动选择 `attach`。只有校验通过的安装包可以上传到相同提交的草稿。构建任务只有仓库读取权限，上传任务不执行仓库代码，不会自动发布草稿。升级版本时同步修改应用版本、安装包文件名、测试和工作流中的目标标签。

对现有 0.5 进行同版本更新时，维护者可单独选择 `stage_refresh`。工作流先备份公开的三份附件，核对原摘要，再使用独立上传任务暂存已通过安装验证的 Windows 包。正式替换需另外完成，不移动原标签。保留原文件名和校验清单格式，确认网站与发布页提供同一组文件。已安装 0.5 的用户需手动下载安装。

## 更新与反馈

两个平台仅在用户主动检查时访问本仓库的 [GitHub Releases 最新稳定版接口](https://docs.github.com/en/rest/releases/releases#get-the-latest-release)。仅接受数字版本标签、正确的仓库与文件名、匹配的大小和 GitHub 提供的 SHA-256 摘要。哈希来自同一发布渠道，不能独立认证作者。Windows 由用户确认后启动安装向导。Mac 只读挂载磁盘映像，校验应用标识、版本和代码签名，复制并推出安装卷后提示确认安装，保留上版备份。

Mac 可在构建前向 Info.plist 添加 HTTPS 字符串 `WudengchaFeedbackURL` 作为额外反馈页面。默认仅导出本机文件。Mac 临时签名不能认证发布者身份，参见 [Apple 的分发和公证说明](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)。

在 Apple 芯片 Mac 上设置 `APP_COPY` 和 `DMG`，分别指向旧版副本和新安装包，执行集成检查，源应用保持原样。若用 `--published` 替换 `--package`，会额外下载线上 Mac 安装包，与本地 DMG 进行逐字节比对。

```sh
python3 Tests/Integration/check_services.py --package "$APP_COPY" "$DMG"
```
