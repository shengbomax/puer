# 数据来源与许可

普尔查的 Mac 版以原生 Swift 处理公开检索、网址匹配和报告导入。下列数据分别保存，项目之间可能有相同的域名。条目数不能相加作为可查询的网站数量。

| 来源 | 采用的内容 | 随附许可 |
| --- | --- | --- |
| [Sherlock 0.16.2](https://github.com/sherlock-project/sherlock/tree/v0.16.2) | 从主页规则保留 418 条站点名、固定域名与路径格式，供本机匹配。另支持导入报告 | [MIT](../Resources/Sherlock-LICENSE.txt) |
| [Maigret](https://github.com/soxoj/maigret/tree/14062a4cebe60e125ec95ff2d361a3b45c5774b2) | 16,742 条固定域名与平台标签，用于本机识别报告和书签 | [MIT](../Resources/Maigret-LICENSE.txt) |
| [DetectDee](https://github.com/Yvesssn/DetectDee/tree/551817c911ddf3a25eba9d4addb56df1e15b8f2b) | 修正百分号转义后，保留 379 条平台标签和域名，支持三列报告 | [Apache 2.0](../Resources/DetectDee-LICENSE.txt) |
| [WhatsMyName](https://github.com/WebBreacher/WhatsMyName/tree/abcb19d6809f0e963e353819c571133b45b6a106) | 从归档目录提取 664 条固定域名、名称与类别，去掉路径、探测字段和样例账号。© 2015–2026 Micah Hoffman 及贡献者。改编数据 `WhatsMyName.json` 继续按 CC BY-SA 4.0 提供 | [署名和许可](../Resources/WhatsMyName-LICENSE.txt) · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| [Google libphonenumber](https://github.com/google/libphonenumber) | 将元数据的两字母地区代码、国际拨号代码提取为 `CallingCodes.json`，共 245 项。名称由系统本地化，旗帜为 Unicode 字符 | [来源及修改记录](../Resources/SearchCredits.txt) · [Apache 2.0](../Resources/DetectDee-LICENSE.txt) |
| [Presidio](https://github.com/data-privacy-stack/presidio) 和 [PyAlex](https://github.com/J535D165/pyalex) | 将部分识别规则适配为本机正则表达式，实现可选的 Analyzer 接口与原生 OpenAlex 作品查询 | [MIT 署名及许可](../Resources/SearchCredits.txt) |

[Khoj](https://github.com/khoj-ai/khoj) 和 [Monica](https://github.com/monicahq/monica) 由用户独立部署或使用已有服务。项目仅实现相应的客户端调用，不包含这些服务的服务器代码。

搜索引擎、云端 AI、命令行工具和网站由各自服务商提供。服务商名称用于说明兼容性。请遵守各服务的使用条款和额度限制。

## AI 服务图标

连接面板使用各服务的原版图标，方便用户区分服务和连接方式。商标与图标归各自权利人所有。普尔查独立开发，展示图标不代表服务商的认可或赞助。

| 服务 | 图标来源 |
| --- | --- |
| ChatGPT | [OpenAI 官网图标](https://openai.com/apple-icon.png) · [品牌使用说明](https://openai.com/brand/) |
| Gemini | [Google Gemini](https://gemini.google.com/) 的 Mac 应用图标，取自 `AppIcon.icns` 中的 256 × 256 像素 PNG |
| Antigravity CLI | [Google Antigravity 官网图标](https://antigravity.google/assets/image/antigravity-logo.png) |
| 千问 | [千问官网浅色背景图标](https://img.alicdn.com/imgextra/i2/O1CN01taBbMS1CfyJoOt0lB_!!6000000000109-2-tps-80-80.png) |
| 豆包 | [豆包官网头像](https://lf-flow-web-cdn.doubao.com/obj/flow-doubao/doubao/doubao_avatar_red_v2.png) |
| DeepSeek | [DeepSeek 官方聊天图标](https://cdn.deepseek.com/chat/icon.png) |

## Windows 与 Linux 组件

桌面壳与预览使用 [Electron](https://github.com/electron/electron)，由 [electron-builder](https://github.com/electron-userland/electron-builder) 构建桌面程序。Windows 使用 NSIS，Linux 生成 DEB、RPM 和 tar.xz。[htmlparser2](https://github.com/fb55/htmlparser2) 用于读取公开索引的 HTML 和 RSS，[docx](https://github.com/dolanmiu/docx) 用于导出 Word 文件。Windows 和 Linux 区号选择器采用 [flag-icons](https://github.com/lipis/flag-icons) 旗帜，名称由系统语言库提供。上述项目采用 MIT 许可。解析与节点选择还使用 [css-select](https://github.com/fb55/css-select) 和 [domutils](https://github.com/fb55/domutils)，均采用 BSD-2-Clause 许可。安装包保留解析组件的许可声明。版本与依赖校验值见 [锁文件](../Windows/package-lock.json)。打包时将所用旗帜许可、Sherlock 和号码数据的声明一起保留。

## 原文与研究项目

项目使用系统 SQLite，Windows 通过 Node.js 的内置 SQLite 访问本机数据。选段保存参考 [W3C 文本引用与位置选择器](https://www.w3.org/TR/annotation-model/#text-quote-selector)。正文读取使用本项目的 DOM 过滤和纯文本预览。Windows 端使用 [fflate](https://github.com/101arrowz/fflate) 打包工作台导出的 Word 文件，许可证随组件提供。演示短引来自 [Swift 官方公告](https://www.swift.org/blog/swiftlang-github/)。

## 专用检索

隐私自查参考了 [GhostTrack 实测](https://www.youtube.com/watch?v=tyf-Gjp2Y7I) 所讨论的公开信息边界，独立实现本机核对，没有嵌入 GhostTrack 代码或数据。学术检索使用 [Crossref REST API](https://www.crossref.org/documentation/retrieve-metadata/rest-api/)、[更正与撤稿元数据](https://www.crossref.org/documentation/retrieve-metadata/retraction-watch/) 以及 [OpenAlex Works](https://help.openalex.org/data/works/)。只展示索引返回的书目信息与状态，论文版权和访问条件由权利人或原站决定。

## 本人报告和来源状态

本人报告使用现有 Maigret 平台目录，Mac 和 Windows 安装包都随附目录许可。来源状态、进程统计和复查界面为普尔查独立实现，不包含 Sniffnet、gping、MyIP 或 macmon 的程序。可选出口检测连接 [ipify](https://www.ipify.org/)，默认不启用，不需要 API 密钥。

## 个人隐私查询

号段查询使用本机 phonenumbers 元数据，应用随附相应许可。用户主动查询本人公网 IP 时，先访问 ipify，再将同一地址发给 ipwho.is。号段和本机文稿均不会发送给这些网络服务。个人隐私报告可以只在本机导出，选择 AI 解读时需要单独预览并确认。

## 邮箱与登录服务

[腾讯云 CloudBase](https://docs.cloudbase.net/) 提供邮箱验证、身份认证与数据库服务。客户端按操作范围提交账号、设备会话和经同意的脱敏查询备案。详见[账号和数据说明](Account.md)。

Mac 的账号辅助进程使用 Node.js，随包附带[运行时与第三方声明](../Service/Node-LICENSE.txt)。
