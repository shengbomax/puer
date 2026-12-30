import SwiftUI
import UniformTypeIdentifiers

struct ReportSheet: View {
    @ObservedObject var session:ReportSession
    @State private var secret=""
    @State private var confirm=false
    @State private var autoConfirm=false
    @State private var checkConfirm=false
    @StateObject private var verification=ConnectionCheck()
    @State private var reveal=false
    @State private var copied=false
    @State private var saved=false
    @Environment(\.dismiss) private var dismiss

    private var connection:AIConnection {session.config}
    private var activeSecret:String {secret.isEmpty ? session.key(for:connection):secret}
    private var hasVerifiedKey:Bool {
        session.known(connection) && (connection.kind != .api || session.key(for:connection)==activeSecret)
    }
    private var preferences:Bool {session.settingsOnly}
    private var summary:AnalysisReport? {session.viewing && !preferences ? session.latest:nil}
    private var evidence:EvidenceSet {session.evidence}

    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:10) {
                Label(preferences ? tr("AI 连接"):tr("AI 报告"),systemImage:preferences ? "point.3.connected.trianglepath.dotted":"doc.text.magnifyingglass")
                    .font(.title2.weight(.semibold))
                Spacer()
                if session.hasReport && !session.busy && !preferences && !evidence.items.isEmpty {
                    Button(summary == nil ? tr("查看上次报告"):tr("重新分析")) { session.viewing.toggle();session.error="" }
                }
                Button(verification.busy ? tr("停止验证"):session.busy ? tr("后台运行"):tr("关闭")) {
                    if verification.busy {verification.reset()} else {dismiss()}
                }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,24).frame(height:62)
            Divider()
            if verification.busy {
                DetectiveProgress(label:tr("正在验证连接"),detail:connection.destination)
                    .frame(maxWidth:.infinity,maxHeight:.infinity).background(DetectiveTheme.slate)
            } else if let report=summary {
                ReportReading(report:report).transition(.opacity.combined(with:.offset(y:8)))
            } else if session.busy {
                VStack(spacing:16) {
                    DetectiveProgress(label:session.stage,detail:connection.destination,started:session.started)
                    Text(tr("可以先返回搜索。新结果不会改变这份报告。")).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity,maxHeight:.infinity).background(DetectiveTheme.slate).transition(.opacity)
            } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:15) {
                        controls
                        if preferences {
                            Divider()
                            HStack {
                                Label(hasVerifiedKey ? tr("本次已验证"):tr("尚未验证本次连接"),systemImage:hasVerifiedKey ? "checkmark.seal":"circle")
                                    .foregroundStyle(hasVerifiedKey ? DetectiveTheme.brass:DetectiveTheme.mist)
                                Spacer()
                                Button(hasVerifiedKey ? tr("再次验证…"):tr("验证并连接…")){checkConfirm=true}
                                    .disabled(!connection.ready || (connection.kind == .api && activeSecret.isEmpty))
                            }
                            HStack {
                                Text(tr("搜索后自动分析")).font(.headline)
                                Spacer()
                                if session.automatic != nil {
                                    Button(tr("停止自动分析")) {session.disableAutomatic()}
                                } else {
                                    Button(tr("本次运行中启用…")) {autoConfirm=true}
                                        .disabled(!hasVerifiedKey || !connection.ready)
                                        .help(tr("先验证当前连接，再选择是否自动分析。"))
                                }
                            }
                            Text(tr("每次新检索完成后，最多发送 20 条公开匹配。排除直接输入的网址、清单、Khoj 和 Monica 结果。退出后自动关闭。"))
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                        if session.privacy.enabled {
                            Text(tr("已启用 Presidio，公开标题与摘要将先发至 ")+(session.privacy.address?.host ?? "")+tr("，失败时停止分析。"))
                                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                        if !preferences {
                            Divider()
                            HStack {
                                Text(tr("本次材料")).font(.headline)
                                Text(localized("\(evidence.items.count) 条","\(evidence.items.count) items")).foregroundStyle(.secondary)
                                Spacer()
                                Button(reveal ? tr("收起原文"):tr("查看发送原文")) {reveal.toggle()}.buttonStyle(.link)
                            }
                            if evidence.partial {Text(tr("部分来源未完整响应，报告将注明局限。")).foregroundStyle(.secondary)}
                            if evidence.items.isEmpty {
                                Text(tr("仅支持分析公开搜索结果。先搜索关键词，再选择要分析的记录。"))
                            } else if reveal {
                                Text(verbatim:evidence.prompt(goal:session.taskGoal)).font(.callout)
                                    .lineSpacing(3).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                            } else {
                                ForEach(evidence.items,id:\.number) {item in
                                    HStack {
                                        Text("[\(item.number)]").foregroundStyle(teal).monospacedDigit().frame(width:30,alignment:.leading)
                                        Text(verbatim:item.title).lineLimit(1)
                                        Spacer()
                                        Text(item.source).foregroundStyle(.secondary).lineLimit(1)
                                    }.help(item.url+"\n"+item.summary)
                                }
                            }
                            if evidence.count > evidence.items.count {
                                Text(tr("每次最多 20 条。已过滤直接输入的网址、临时跳转链接、命中本机线索的网址和电话匹配项。")).foregroundStyle(.secondary)
                            }
                            TextField(tr("希望重点分析什么？（可选，最多 240 字）"),text:$session.taskGoal)
                                .controlSize(.large).onChange(of:session.taskGoal){_,v in
                                    if v.count>240 {session.taskGoal=String(v.prefix(240))}
                                }
                        }
                    }.padding(24).frame(maxWidth:.infinity,alignment:.leading)
                }
            }
            if !verification.issue.isEmpty {
                Text(verification.issue).foregroundStyle(.orange).padding(.horizontal,24).padding(.bottom,10)
            }
            if !session.error.isEmpty {
                Text(tr(session.error)).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,24).padding(.vertical,8)
            }
            Divider()
            HStack(spacing:12) {
                if let report=summary {
                    Text(tr("报告仅保留在本次会话中")).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button(copied ? "已复制":"复制报告"){copyURL(report.text);copied=true}
                    Button(saved ? tr("再次导出 Word"):tr("导出 Word")) {save(report)}.buttonStyle(.borderedProminent)
                } else if session.busy {
                    Text(tr("停止后无法撤回已发出的内容。")).foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("停止等待")) {session.stop()}
                } else if verification.busy {
                    Text(tr("已发出的请求无法撤回。")).foregroundStyle(.secondary)
                    Spacer()
                } else if preferences {
                    Text(tr("只保存连接设置，不保存密钥。")).foregroundStyle(.secondary)
                    Spacer()
                    Button(hasVerifiedKey ? tr("完成"):tr("只保存设置")) {session.config.remember();dismiss()}
                        .disabled(!connection.ready).buttonStyle(.borderedProminent)
                } else {
                    Text(tr("只发送列出的资料和分析要求，可能消耗云端额度。"))
                        .font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("生成报告…")) {confirm=true}
                        .buttonStyle(.borderedProminent)
                        .disabled(evidence.items.isEmpty || !connection.ready || (connection.kind == .api && activeSecret.isEmpty))
                }
            }.padding(.horizontal,24).frame(height:62).controlSize(.large)
        }.frame(width:714,height:590)
            .animation(.easeOut(duration:0.28),value:session.busy)
            .background(Color(nsColor:.controlBackgroundColor)).tint(teal)
            .onChange(of:session.config){_,_ in secret="";session.error="";if !verification.busy {verification.reset()}}
            .onChange(of:verification.success){_,result in if result != nil {secret=""}}
            .alert(localized("验证连接到 \(connection.destination)？","Test the connection to \(connection.destination)?"),isPresented:$checkConfirm) {
                Button(tr("取消"),role:.cancel){}
                Button(tr("发送测试短句")){verification.check(connection,key:activeSecret,session:session,advanced:true)}
            } message:{
                Text(tr("只发送要求回复 WUDENGCHA_OK 的固定短句，可能消耗云端额度。请先核对目标服务。")+(connection.kind == .shortcut ? tr("快捷指令会执行其中配置的所有操作。"):""))
            }
            .alert(localized("自动发送公开结果到 \(connection.destination)？","Send public results automatically to \(connection.destination)?"),isPresented:$autoConfirm) {
                Button(tr("取消"),role:.cancel){}
                Button(tr("启用并保存连接")){session.enableAutomatic(secret:activeSecret);secret="";dismiss()}
            } message:{
                Text(tr("本次运行期间，每次新搜索完成后，将公开标题、来源、短编号、匹配说明和摘要交给所选服务，可能消耗额度。内置规则不能保证去除所有敏感信息。")+(connection.kind == .shortcut ? tr("这会自动执行该快捷指令内的全部操作，请核对内容。"):""))
            }
            .onDisappear {verification.reset();secret=""}
            .alert(localized("发送 \(evidence.items.count) 条资料到 \(connection.destination)？","Send \(evidence.items.count) items to \(connection.destination)?"),isPresented:$confirm) {
                Button(tr("取消"),role:.cancel){}
                Button(tr("发送并分析")){session.start(secret:activeSecret);secret="";copied=false;saved=false}
            } message:{
                Text(tr("发送标题、短编号、来源、匹配说明、摘要和分析要求。不会附带清单、已知主页样本或网页正文。请确认服务可信且你有权分享。")+(connection.kind == .shortcut ? tr("快捷指令会运行你设置的全部操作。"):""))
            }
    }
    @ViewBuilder private var controls: some View {
        Picker(tr("连接方式"),selection:$session.config.kind) {
            ForEach(ConnectionKind.allCases) { kind in Text(tr(kind.rawValue)).tag(kind) }
        }.pickerStyle(.segmented).labelsHidden().controlSize(.large)
        switch connection.kind {
        case .client:
            HStack {
                Picker(tr("选择工具"),selection:$session.config.client) {
                    ForEach(CloudClient.allCases) {entry in Text(tr(entry.rawValue)).tag(entry)}
                }.frame(width:315)
                Spacer()
                Label(connection.client.executable == nil ? tr("未找到配套工具"):tr("已找到工具"),
                      systemImage:connection.client.executable == nil ? "exclamationmark.circle":"checkmark.circle")
                    .foregroundStyle(connection.client.executable == nil ? Color.secondary:teal)
            }
            if let exe=connection.client.executable {
                Text(verbatim:exe.path).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    .truncationMode(.middle).textSelection(.enabled).help(exe.path)
            }
            Text(tr("使用配套工具已登录的云端账号，普尔查不读取登录密钥。检测到工具不代表已经登录。请只用你信任的配置，工具可能保留会话。"))
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if connection.client.executable == nil {
                Text(localized("需安装并登录 \(connection.client.rawValue) 的 \(connection.client.command) 命令行工具。也可以切换到「云端 API」或「快捷指令」。","Install \(connection.client.command) and sign in to \(connection.client.rawValue), or choose Cloud API or Shortcuts."))
                    .fixedSize(horizontal:false,vertical:true)
            }
        case .api:
            Picker(tr("云端服务"),selection:$session.config.service) {
                ForEach(CloudService.allCases) { service in Text(tr(service.rawValue)).tag(service) }
            }.frame(width:310).onChange(of:connection.service) {_,service in
                session.config.baseURL=service.base
                session.config.model=""
            }
            Grid(alignment:.leading,horizontalSpacing:14,verticalSpacing:10) {
                GridRow {
                    Text(tr("服务地址"))
                    TextField("https://…/v1",text:$session.config.baseURL)
                }
                GridRow {
                    Text(tr("模型名称"))
                    TextField(tr("服务商提供的模型或接入点 ID"),text:$session.config.model)
                }
                if !preferences || session.automatic == nil {
                    GridRow {
                        Text(tr("本次密钥"))
                        SecureField(session.key(for:connection).isEmpty ? tr("本次连接有效，退出即清除"):tr("已连接，留空使用本次密钥"),text:$secret)
                    }
                }
            }.controlSize(.large)
            if connection.service == .qwen {
                Text(tr("请用百炼控制台的工作空间 ID 替换 {WorkspaceId}，并核对地域。")).foregroundStyle(.secondary)
            }
            Text(tr("仅支持 HTTPS 的 Chat Completions 兼容服务。地址会保存在本机，切勿在网址里放密钥。API 额度与客户端会员可能分开计费。"))
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if let endpoint=connection.endpoint {
                Text(verbatim:tr("请求目标  ")+endpoint.absoluteString).font(.callout).textSelection(.enabled).foregroundStyle(teal)
            } else {Text(tr("请填写不含账号、参数或片段的 HTTPS 服务地址。")).foregroundStyle(.orange)}
        case .shortcut:
            TextField(tr("macOS 快捷指令名称"),text:$session.config.shortcut).controlSize(.large)
            Text(tr("选用你创建并信任的快捷指令。让它接收文本，将内容交给已登录的云端 AI，并在最后一步返回纯文本。运行前请确认它不会执行其他操作。"))
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Button(tr("打开快捷指令")) {
                if let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.shortcuts") {
                    NSWorkspace.shared.openApplication(at:url,configuration:.init())
                }
            }
        }
    }
    private func save(_ report:AnalysisReport) {
        let panel=NSSavePanel()
        if let type=UTType(filenameExtension:"docx") {panel.allowedContentTypes=[type]}
        let name=report.title.components(separatedBy:CharacterSet(charactersIn:"/\\:")).joined(separator:" ")
        panel.nameFieldStringValue=name+".docx"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {try ReportDocument.save(report,at:url);saved=true;session.error=""}
        catch {session.error=tr("无法保存 Word 文件。请换一个可写目录重试。")}
    }
}

struct ReportReading: View {
    let report:AnalysisReport
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Text(verbatim:report.title).font(.system(size:22,weight:.semibold))
                Text(verbatim:report.scope).foregroundStyle(.secondary).font(.callout).lineSpacing(3)
                if let alert=report.warning {Label(alert,systemImage:"exclamationmark.triangle").foregroundStyle(.orange)}
                Divider()
                ForEach(Array(report.body.split(whereSeparator:\.isNewline).enumerated()),id:\.offset) {_,line in
                    let title=line.hasPrefix("#")
                    Text(verbatim:ReportDocument.line(String(line))).font(title ? .title3.weight(.semibold):.body)
                        .lineSpacing(4).fixedSize(horizontal:false,vertical:true).padding(.top,title ? 6:0)
                }
                Divider()
                Text(tr("来源")).font(.headline)
                ForEach(report.evidence.items,id:\.number) {item in
                    VStack(alignment:.leading,spacing:4) {
                        Text(verbatim:"[\(item.number)]  \(item.title)  ·  \(item.source)").fontWeight(.medium)
                        if let url=URL(string:item.url),PreviewURL.permits(url) {
                            Link(destination:url){Text(verbatim:item.url).lineLimit(2).truncationMode(.middle)}
                        } else {Text(verbatim:item.url).foregroundStyle(.secondary)}
                    }
                }
            }.textSelection(.enabled).padding(26).frame(maxWidth:.infinity,alignment:.leading)
        }
    }
}
