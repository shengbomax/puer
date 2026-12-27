# 雾灯查 0.2

适用于 macOS 和 Windows 的中文搜索工具。输入一个关键词就能查，也可以把最多三个词的结果放在一起，选中左侧条目，在右侧阅读原网页。接入自己的云端 AI 后，可以提炼检索词、核对引用，导出 Word 报告。

[官网下载页](https://shengbomax.top/wudengcha/) · [Mac 版](https://github.com/shengbomax/wudengcha/releases/download/0.2/Wudengcha-0.2-macOS-arm64.dmg) · [Windows x64 版](https://github.com/shengbomax/wudengcha/releases/download/0.2/Wudengcha-0.2-Windows-x64.exe) · [版本说明和校验文件](https://github.com/shengbomax/wudengcha/releases/tag/0.2) · [数据来源与许可](Docs/Credits.md)

![雾灯查首页，含关键词框、可选的 AI 辅助搜索和六个搜索来源](Docs/Home.jpg)

## 第一次使用

- **Mac** 需要 Apple 芯片与 macOS 14 或更高版本。打开 DMG，将「雾灯查」拖到「应用程序」再启动。
- **Windows** 面向 Windows 10 / 11 x64。运行 EXE 按向导安装，在开始菜单打开「雾灯查」。本版没有 Windows 代码签名证书，系统可能显示未知发布者提示，请核对来源及校验值。
- 首次启动可接入 AI，也可点「暂不接入，直接搜索」。文中图片展示 Mac 版，两个平台的操作有少量差别。

**Mac 版使用本机临时签名，未经过 Apple 公证。** 从网上下载时，macOS 可能阻止打开。请先核对下载来源和 SHA-256。也可以查看源码，自行构建。参阅 [Apple 的 Mac 应用安全说明](https://support.apple.com/zh-cn/102445)。

1. 在上框输入 `swiftlang`，按回车搜索。点击「关联词」可以再加 `Swift` 和 `SwiftUI`。每个词分别查询，重复网址合并，点结果栏顶部的词语可以筛选。
2. 下框可以留空。也可以写「优先找官方组织和源码，排除教程」。直接回车时，辅助说明仅参与本机排序。按 ⇧↩ 换行。
3. 展开「电话、地区等」可按国旗、名称或拨号代码选区号，补充电话、地区、机构和排除词。这些栏位只在本机比对返回的标题和摘要，不进行号码反查。
4. 点结果标题访问原网站。只勾选左侧方框可以挑选材料，不会打开原网页。「显示全部」会列出近似项和默认隐藏的条目。
5. 需要书面结果时，选择「AI 报告」，核对服务商和发送材料。生成后可查看编号来源、复制正文或导出 Word。

![三词合并与预览，画面采用模拟检索记录](Docs/Search.jpg)

上图使用模拟记录展示界面。不同来源的搜索范围、返回数量和响应速度会变化。

## 搜索与验证

默认勾选必应、DuckDuckGo、GitHub、OpenAlex。还可选择百度和 360 搜索。应用只在提交后查询，精确短语设置只影响网页搜索。点击「来源」或「来源状态」查看每项查询的结果。

- 遇到安全验证或限流会显示该来源的状态，其他来源继续返回。Mac 还支持手动重试临时失败的查询。
- [Sherlock](https://github.com/sherlock-project/sherlock) 的 418 条主页模板在本机核对公开索引返回的网址。点「Sherlock」或「仅主页」查看匹配的主页。软件不会逐站探测账号，也不会把同名当成身份确认。Mac 的「核对已知主页」可对照自己提供的样本。
- GitHub 可查公开组织、登录名和显示名。AI 方案可另选指定所有者的公开仓库。OpenAlex 按 [PyAlex](https://github.com/J535D165/pyalex) 的检索方式查询学术作品。额度受限时可在「检索与隐私」填入个人 OpenAlex 密钥。
- 查询进度按已处理任务计算，失败和受限也会结束任务。可用结果数量另行显示。云端 AI 未提供真实进度时，界面会标明「预估」。

![侦探拿放大镜搜索的进度示例](Docs/Lookout.gif)

## 接入云端 AI

点击顶部「接入 AI」或按 ⌘,（Windows 用 Ctrl+,）。按照所选服务的指引在官方工具中授权，或在官方平台取得 API 密钥及模型 ID。安装了聊天客户端不一定代表配套工具已经登录。客户端订阅与 API 用量可能分开计费。

**DeepSeek Harness** 直接打开官方客户端，在模型设置中配置云端服务并按提示授权，再回来点「验证并连接」。雾灯查先检查 [headless 支持](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/bundle/headless)，不需要复制命令到终端。Windows 会检测标准目录里的官方客户端。若独立调用没有可用模型，请切换到 DeepSeek API。

两个平台都支持以下五家云端 API 和自定义兼容接口。Mac 还可选 Codex、Gemini CLI、Qwen Code 和快捷指令。Windows 的客户端方式支持 DeepSeek Harness。

| 入口 | 可用方式 |
| --- | --- |
| ChatGPT | [Codex](https://developers.openai.com/codex/cli/) 使用 ChatGPT 账号，或使用 [OpenAI API](https://platform.openai.com/api-keys) |
| Gemini | [Gemini CLI](https://geminicli.com/docs/get-started/authentication/) 或 [Google AI Studio](https://aistudio.google.com/apikey) |
| 千问 | [阿里云百炼](https://help.aliyun.com/zh/model-studio/compatibility-of-openai-with-dashscope/) 的地域、工作空间 ID、模型 ID 和密钥，或 [Qwen Code](https://qwenlm.github.io/qwen-code-docs/en/users/configuration/auth/) |
| 豆包 | [火山方舟](https://docs.volcengine.com/docs/ark/quick-start-beginner?lang=zh) 北京区 API，填写已开通的模型 ID 或接入点 ID |
| DeepSeek | DeepSeek Harness 或 [DeepSeek 开放平台](https://api-docs.deepseek.com/zh-cn/) |
| 其他方式 | HTTPS Chat Completions 兼容服务，或自己信任的 macOS 快捷指令。指令要接收文本并返回纯文本 |

「验证并连接」只发送固定测试短句，可能消耗少量额度。确认成功后可继续添加其他服务。顶部菜单允许切换本次已连接的 AI。应用可记住上次的非敏感连接设置，API 密钥只在本次运行的内存中保留。官方工具自行管理登录和会话。

![首次启动的云端 AI 连接向导](Docs/Welcome.png)

**辅助提炼**需要单独点击「AI 提炼」。发送前可核对主关键词和说明。得到方案后可以修改补充词、优先项、排除项和仓库范围，或选两个关联词，确认后再搜索。

**自动分析**默认关闭。启用后每轮新搜索最多交给所选服务 20 条公开匹配，包括标题、摘要、来源、匹配方式和去参数网址。切换连接或退出会关闭自动分析。手动选定材料可以控制分析范围。模型不会从应用收到预览页的正文，报告内容仍需按引用逐项核对。

## 隐私与本机资料

- 勾选的搜索服务会收到检索词。预览原页会访问目标网站和网页依赖的服务，可能留下网络记录。直接输入的公开 HTTPS 网址不会作为查询或报告材料。
- 在「检索与隐私」中可按需连接自己的 [Khoj](https://github.com/khoj-ai/khoj) 知识库和 [Monica](https://github.com/monicahq/monica) 联系人服务。启用的私人服务会收到关键词与关联词。返回的私人资料、导入的报告和清单不交给 AI。
- 应用会遮盖部分常见敏感内容。可选连接 [Presidio](https://github.com/data-privacy-stack/presidio) 分析服务进一步处理公开标题和摘要。启用后如脱敏失败，将停止该次 AI 分析。任何规则都有遗漏的可能，请在发送前复核。不要在检索词、模型 ID、网址和辅助说明中填写密钥。
- Windows 可导入公开 HTTPS 链接、CSV 和 TXT。Mac 还支持导入 Sherlock、Maigret、DetectDee 报告和 HTML 书签。应用在本机识别网址、合并来源并保留核对标记。用 ⌘S 或 Ctrl+S 保存完整 CSV，文件未加密，请妥善保管。仅处理本人或有权使用的资料。
- 「检查更新」只在点击或按快捷键时访问 GitHub。发现更高的稳定版本后可下载匹配系统的安装包，核对大小和 SHA-256，经确认再安装。Mac 还会检查签名、备份旧版，并支持本地应用更新。0.1 用户请手动下载 0.2。
- 「意见反馈」可导出 TXT，不会自动发送搜索记录或报告。详见[构建说明](Docs/Build.md)。

## 快捷键

Windows 支持 Ctrl+L 聚焦，Ctrl+, 接入 AI，Ctrl+S 保存清单，Ctrl+U 检查更新。以下是 Mac 快捷键。

| 操作 | 快捷键 |
| --- | --- |
| 聚焦关键词 / 填写辅助说明 | ⌘L / ⇧⌘L |
| 搜索 / 辅助说明换行 | ↩ / ⇧↩ |
| 切换结果 | ⌥↑ / ⌥↓ |
| 上一页 / 下一页 / 搜索首页 | ⌘[ / ⌘] / ⇧⌘H |
| AI 连接 / AI 报告 | ⌘, / ⇧⌘R |
| 导入 / 保存完整清单 | ⌘O / ⌘S |
| 使用指南 | ⌘/ |
| 检查更新 | ⌘U |

## 从源码运行

在安装了 Xcode 或兼容 Swift 工具链的 Apple 芯片 Mac 上执行以下命令。

```sh
./build.sh
open .build/雾灯查.app
```

也可以打开 `雾灯查.xcodeproj`。原生应用使用 SwiftUI、AppKit 与 WebKit。独立安装不需要 Python 或本地大模型。[构建与离线验证](Docs/Build.md)列出了自检、模拟服务与图标生成方法。
