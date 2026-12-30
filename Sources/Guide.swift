import SwiftUI

enum GuideTopic: String, CaseIterable, Identifiable {
    case intro = "软件介绍"
    case start = "快速上手"
    case ai = "AI 与隐私"
    case files = "导入资料"
    case review = "核对结果"
    case saving = "保存与恢复"
    case tips = "常见问题"
    case keys = "快捷键"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .intro: return "info.circle"
        case .start: return "play.circle"
        case .ai: return "lock.shield"
        case .files: return "tray.and.arrow.down"
        case .review: return "checklist"
        case .saving: return "square.and.arrow.down"
        case .tips: return "questionmark.circle"
        case .keys: return "keyboard"
        }
    }
    var heading: String {
        switch self {
        case .intro: return "普尔查能帮你做什么？"
        case .start: return "从一个关键词开始"
        case .ai: return "连接自己的云端 AI"
        case .files: return "把已有资料放进同一张清单"
        case .review: return "先看报告，再标记归属"
        case .saving: return "保存进度，下次接着核对"
        case .tips: return "遇到问题时"
        case .keys: return "常用快捷键"
        }
    }
    var entries: [(String, String)] {
        switch self {
        case .intro:
            return [
                ("搜索和预览", "输入关键词并回车。默认使用必应、DuckDuckGo、OpenAlex、百度和 360 搜索。可勾选 GitHub 或 Google 搜索，Google 在右侧打开官方结果页。左侧点选结果会在右侧访问原网站，对方可能记录访问。也能直接输入公开 HTTPS 网址。"),
                AccountBuild.active ? ("个人隐私查询", "登录后仅可查本人信息。确认同意后，负责人可按账号查看时间、类型、脱敏号码或 IP 和状态。清空页面不删除备案，注销账号会一并删除。") : ("个人隐私查询", "请先阅读免责声明并确认仅查本人。在本机核对号段，查询 IP 时由 ipify 获取出口，再自动交给 ipwho.is 分析。生成报告前请预览脱敏提示词并单独同意 AI 发送。可导出遮盖后的 Word 报告。"),
                ("本机资料自查", "阅读并勾选隐私保护协议后，可在本机检查本人手机号、邮箱、用户名或 IPv4 是否出现在当前项目、粘贴的文字或一份不超过 1 MB 的 UTF-8 TXT/CSV 文件中。按位置核对并勾选整改清单，切换板块或撤回同意会清空。"),
                ("学术检索", "输入题名、作者、主题或 DOI，查询 Crossref 和 OpenAlex。对照作者、年份、期刊和撤稿标记，选择要加入项目的文献。书目信息不能代替论文原文。"),
                ("研究项目", "临时检索默认不写入资料库。打开工作台，点「保存为项目」后，后续研究改动会保存在本机。可导出项目 JSON 迁移，导入后需重新复核。"),
                ("核对原文", "从公开结果选一段原文，预览上下文后保存。也可逐页提取正文，再从本机预览里选段。为结论标注依据和适用时间，人工确认后导出带链接的 Word。"),
                ("订阅变化", "保存项目后可订阅原文选段或 GitHub 正式版本。选择每日、每周或手动。自动检查仅在应用运行时进行，遇到变化后请在订阅页查看差异。"),
                ("优先核对主页", "Sherlock 用本地网址模板匹配公开结果。同名不能证明归属。「核对已知主页」在本机对照你提供的网址，未找到时先检查哪些来源已响应。"),
                ("按线索筛选", "辅助框可留空，也可填已知细节、优先方向和排除项。直接回车只在本机按线索排序。点「AI 提炼」可生成并修改补充检索词。"),
                ("整理和留存", "勾选要保留的结果并加入清单。导入报告、书签和核对标记留在本机。清单不会自动保存，退出前请按 ⌘S。"),
                AccountBuild.cloud ? ("普尔查账号","验证邮箱后，可在 Mac、Windows 和 Linux 登录同一账号。按 ⌘U 管理设备或退出。项目保存在本机。访客仅可检索公开关键词。可从应用菜单检查更新。") :
                AccountBuild.active ? ("普尔查账号","本机收件箱可填入验证码。登录后会在这台 Mac 上保持登录。按 ⌘U 管理订阅、生成恢复码或退出。访客仅能检索公开关键词。测试版不接收在线升级。") :
                ("更新和反馈", "点「检查更新」或按 ⌘U，向 GitHub 查询稳定版。选择下载后会校验安装包，经你确认再安装。意见反馈只预览和导出。")
            ]
        case .start:
            return [
                ("直接查", "在上框输入 swiftlang，回车会把关键词发给勾选的来源。点「关联词」还能加两个词。分别查询后会合并网址，点词语切换结果。「精确短语」只影响网页搜索。"),
                ("给点方向", "可在下框写「优先找 Swift 编程语言的官方组织和源码，排除教程」。回车直接查，⇧↩ 换行。结果页按 ⇧⌘L 修改方向。"),
                ("地区和机构", "展开「地区、机构等」。地区、机构及排除词仅在本机对照公开标题和摘要。不要把私人内容写进上方关键词或发送给 AI。"),
                ("需要 AI 时再提炼", "点击「AI 提炼」核对发送给云端的内容。拿到方案后，可改网页和学术补充词、排除项，或加查同名 GitHub 组织的仓库。核对后点「按此方案搜索」。"),
                ("核对结果", "点标题看原网页。只勾选复选框不会访问原页。点「Sherlock」只看主页匹配。「显示全部」可找回被默认隐藏的结果。"),
                ("试用离线示例", "在空白清单中打开合并示例。14 条虚构输入合并成 8 条，点击「结果冲突」再点 Canvas 可查看不同报告的判断。")
            ]
        case .ai:
            return [
                ("选择连接", "点「接入 AI」或按 ⌘,。按指引在服务商处登录，验证成功后可从顶部选择。豆包通过火山方舟 API 接入。客户端登录与 API 可能单独计费。"),
                ("切换服务", "验证只发送固定短句。密钥仅在本次运行保留，重启后须重新填写。切换连接会关闭自动分析。其他兼容服务和快捷指令可在高级设置配置。"),
                ("提炼和报告分开授权", "提炼只把预览中的关键词和说明交给所选 AI。搜索时只向所选来源发送核对过的检索词。勾选「让本次自动报告也参考…」可让报告沿用这些短语。"),
                ("自动分析", "可在连接成功后或顶部 AI 菜单中授权本次运行自动分析。每次新查询完成后，最多发送 20 条公开匹配。直接输入的网址、清单、私人结果和网页正文不参与。退出后授权失效。"),
                ("自己选材料", "先勾选结果，再点「摘要速览」。确认发送范围，生成后可导出 Word。报告只读索引材料，使用前请按来源编号核对。"),
                ("原文单独授权", "在研究工作台可勾选 1 至 10 个公开选段，每段不超过 600 字。先核对服务商和脱敏后的内容，再逐批确认。AI 初稿需逐条人工核对。"),
                ("私人来源与脱敏", "在「检索与隐私」按需接入自己的 Khoj、Monica 或 Presidio。私人来源会收到原关键词，结果只在本机显示。Presidio 可处理公开标题与摘要，原文选段需另行同意。脱敏有局限，请勿输入敏感内容。")
            ]
        case .files:
            return [
                ("有文件时", "拖入窗口，或按 ⌘O 多选。后续导入会追加到清单。首次导入自己的资料时，示例会被替换。"),
                ("只有主页链接时", "按 ⇧⌘V 打开粘贴框，再按 ⌘V 粘贴。每行一个完整的 http 或 https 网址，最后点「整理链接」。不要粘贴带密码或登录凭证的链接。"),
                ("支持的报告和书签", "Sherlock 支持 CSV 和 TXT。Maigret 支持 CSV、JSON、NDJSON 和 JSONL。DetectDee 支持按用户名、站点、网址排列的三列 TXT。浏览器书签请导出为 HTML。"),
                ("文件限制", "使用 UTF-8 编码。每份文件最多 10 MB，每批最多 40 MB、30,000 条候选记录。合并后最多保留 10,000 条。")
            ]
        case .review:
            return [
                ("检测到、未发现、结果未知", "这些词描述原报告的判断。「结果未知」表示缺少可识别的结论。「检测到」也不能证明账号属于你。"),
                ("结果冲突", "同一链接同时有检测到和未发现的记录。点平台名称查看来源，拿不准时保留「待核对」。"),
                ("本地链接与目录匹配", "纯链接或书签没有检测结论。「项目概览」里的目录匹配只用于识别平台，例如 WhatsMyName 的归档分类。项目筛选会同时包含报告和目录匹配。"),
                ("搜索和标记", "按 ⌘F 搜索平台、用户名或网址。用右侧菜单选择「我的账号」「已排除」或「待核对」。人工标记会保留原报告的结论。点「全部记录」清除筛选。")
            ]
        case .saving:
            return [
                ("保留完整进度", "按 ⌘S，或点「保存」里的「保存全部记录」。即使正看着筛选结果，完整 CSV 也会保留全部记录、来源判断和核对标记。"),
                ("只导出当前结果", "先筛选，再点「保存」里的「仅导出筛选结果」。这个文件只包含当前可见的记录。若要下次继续全部工作，请另存完整清单。"),
                ("下次继续", "打开普尔查，在空白首页导入上次保存的完整 CSV。若已有其他资料，请先保存并新建清单，避免合并到一起。"),
                ("妥善保管文件", "清单不会自动保存。导出的 CSV 没有加密，可能包含用户名和主页地址。请保存在只有你能访问的位置，并保留原始报告。")
            ]
        case .tips:
            return [
                ("检索不完整怎么办？", "点「来源」按词查看状态。遇到安全验证，点检索词在浏览器打开原站。连接失败时可点「重试失败项」。勾选「显示全部」可查看被排除或没有直接匹配的网页。OpenAlex 如提示额度受限，可在「检索与隐私」填入本次密钥。"),
                ("为什么导入后行数变少了？", "相同主页会合并。普尔查会去掉网址片段和非常用查询参数，只靠这些部分区分的链接可能合并。请查看底部的新增、合并和跳过数量。"),
                ("没有找到想看的记录？", "先点「全部记录」清除筛选。HTML 书签只保留能匹配本地目录的链接。遗漏的公开主页可以用「粘贴链接」单独添加。"),
                ("为什么标记后冲突还在？", "冲突来自原报告。标记记录的是你的判断。要继续核对剩余项目，请在「全部标记」里选择「待核对」。"),
                ("离线测试失败怎么办？", "独立版使用内置报告和 Sherlock 模板，不需要另装 Python。请检查应用资源是否完整。仍可使用「合并示例」练习。")
            ]
        case .keys:
            return [
                ("聚焦关键词", "⌘L"), ("填写辅助说明", "⇧⌘L"), ("搜索 / 说明换行", "↩ / ⇧↩"),
                ("切换结果", "⌥↑ / ⌥↓"), ("上次 / 下次搜索", "⌘[ / ⌘]"), ("搜索首页", "⇧⌘H"),
                ("AI 连接", "⌘,"), ("AI 报告", "⇧⌘R"), ("导入文件", "⌘O"), ("打开粘贴链接窗口", "⇧⌘V"),
                ("联网搜索", "⇧⌘F"), ("搜索清单", "⌘F"), ("保存全部记录", "⌘S"),
                ("新建清单", "⌘N"), ("打开使用指南", "⌘/"),
                ("关闭指南", "Esc")
            ]
        }
    }
}

extension Desk {
    func openGuide(_ topic: GuideTopic) {
        guideTopic = topic
        help = true
    }
    func tryExampleFromGuide() {
        guard rows.isEmpty, !busy else { return }
        help = false
        example()
    }
}

struct UserGuide: View {
    @ObservedObject var d: Desk
    private var topic: GuideTopic { d.guideTopic }
    private var topics: [GuideTopic] { GuideTopic.allCases }
    private var position: Int { topics.firstIndex(of: topic) ?? 0 }
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tr("普尔查")).font(.title3.bold())
                        Text(tr("使用指南")).font(.callout).foregroundStyle(.secondary)
                    }
                }.padding(.bottom, 16)
                ForEach(topics) { item in
                    Button { d.guideTopic = item } label: {
                        HStack(spacing: 9) {
                            Image(systemName: item.symbol).frame(width: 18)
                            Text(tr(item.rawValue))
                            Spacer()
                        }
                        .padding(.horizontal, 10).frame(height: 35)
                        .background(item == topic ? teal.opacity(0.13) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(item == topic ? teal : Color.primary)
                        .fontWeight(item == topic ? .semibold : .regular)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(item == topic ? .isSelected : [])
                }
                Spacer()
                Text(localized("版本 \(version)","Version \(version)")).font(.callout).foregroundStyle(.secondary).padding(.leading, 10)
            }.padding(.horizontal, 14).padding(.vertical, 22).frame(width: AppLanguage.current.english ? 184:166)
                .background(Color(nsColor: .windowBackgroundColor))
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(tr(topic.heading)).font(.system(size: 21, weight: .bold)).accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 26).padding(.top, 25).padding(.bottom, 6)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(topic.entries, id: \.0) { title, text in
                            if topic == .keys {
                                HStack {
                                    Text(tr(title))
                                    Spacer()
                                    Text(tr(text)).font(.system(size: 14, weight: .medium, design: .monospaced)).foregroundStyle(teal)
                                }
                            } else {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(tr(title)).font(.headline)
                                    Text(tr(text)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        if (topic == .intro || topic == .start) && d.rows.isEmpty {
                            Button { d.tryExampleFromGuide() } label: {
                                Label(tr("打开合并示例"), systemImage: "play.circle")
                            }.disabled(d.busy).controlSize(.large)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                    .padding(.horizontal, 26).padding(.vertical, 16)
                }.id(topic)
                Divider()
                HStack(spacing: 12) {
                    if position > 0 {
                        Button { d.guideTopic = topics[position - 1] } label: {
                            Label(tr("上一页"), systemImage: "chevron.left")
                        }
                    }
                    if position + 1 < topics.count {
                        Button { d.guideTopic = topics[position + 1] } label: {
                            HStack(spacing: 5) {
                                Text(tr(topics[position + 1].rawValue))
                                Image(systemName: "chevron.right")
                            }
                        }
                    }
                    Spacer()
                    Button(tr("完成")) { d.help = false }.keyboardShortcut(.cancelAction)
                        .buttonStyle(.borderedProminent)
                }.padding(.horizontal, 24).frame(height: 58)
            }.background(Color(nsColor: .controlBackgroundColor))
        }.frame(width: 716, height: 506).tint(teal)
    }
}
