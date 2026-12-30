import SwiftUI

/// The two network actions are intentionally independent. Only the first calls AI.
/// The second uses a checked, user-editable list of queries, never the raw note.
struct FocusSheet: View {
    @ObservedObject var model: SearchModel
    let connection: AIConnection
    let automatic: Bool
    let search: (SearchFocus)->Void
    let configure: ()->Void
    var connectedKey:String=""
    var connected:((AIConnection,String)->Void)?=nil
    private var activeSecret:String {secret.isEmpty ? connectedKey:secret}
    @Environment(\.dismiss) private var dismiss
    @State private var review=false
    @State private var web=""
    @State private var academic=""
    @State private var prefer=""
    @State private var exclude=""
    @State private var projects:RepositoryScope?
    @State private var guideReport=false
    @State private var secret=""
    @State private var issue=""
    @State private var job:Task<Void,Never>?
    @State private var runner:CloudRun?
    @State private var generation=UUID()

    private var busy:Bool {job != nil}
    private var usesWeb:Bool {model.engines.contains(where:\.isWeb)}
    private var canQueryOwner:Bool {model.engines.contains(.github) && RepositoryScope.validOwner(model.addressInput)}
    private func split(_ value:String)->[String] {
        value.components(separatedBy:CharacterSet(charactersIn:",，、;；\n")).filter{!$0.isEmpty}
    }
    private func readyPlan()throws->SearchFocus {
        var result=try SearchFocus.reviewed(web:usesWeb ? web:"",academic:model.engines.contains(.alex) ? academic:"",
                                            prefer:split(prefer),exclude:split(exclude))
        result.repositories=canQueryOwner ? projects:nil
        result.guideReport=guideReport && automatic
        return result
    }
    private var planError:String? {
        do {_=try readyPlan();return nil} catch {return error.localizedDescription}
    }
    private func load(_ focus:SearchFocus, suggest:Bool) {
        web=focus.web
        academic=focus.academic
        prefer=focus.prefer.joined(separator:"、")
        exclude=focus.exclude.joined(separator:"、")
        projects=focus.repositories
        guideReport=focus.guideReport
        if suggest && canQueryOwner {
            let clue=NameMatch.fold(model.notes)
            if ["源码","源代码","仓库","repository","source code"].contains(where:{clue.contains($0)}) {
                projects=clue.contains("组织") || clue.contains("organization") ? .organization:.user
            }
        }
        review=true
    }
    private func refine() {
        guard job==nil,model.guided,model.valid,connection.ready else {return}
        let brief=model.brief, run=CloudRun(), id=UUID()
        let token=activeSecret
        generation=id; runner=run; secret=""; issue=""
        job=Task { @MainActor in
            defer {if generation==id {job=nil;runner=nil}}
            do {
                let response=try await run.generate(connection,prompt:brief.prompt,secret:token)
                guard !Task.isCancelled,generation==id,brief==model.brief else {return}
                load(try SearchFocus.decode(response),suggest:true)
                connected?(connection,token)
            } catch {
                guard !Task.isCancelled,generation==id else {return}
                issue=(error as? AIError)?.message ?? tr("提炼未完成。请检查服务和网络，或直接搜索。")
            }
        }
    }
    private func stop() {
        generation=UUID()
        runner?.cancel();job?.cancel();job=nil;runner=nil;secret=""
    }
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack {
                Label(review ? tr("核对检索方案"):tr("AI 辅助搜索"),systemImage:"sparkles")
                    .font(.title2.weight(.semibold))
                Spacer()
                Button(tr("返回编辑")){stop();dismiss()}.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,24).frame(height:60)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    if busy {
                        DetectiveProgress(label:tr("正在提炼检索方向"),detail:connection.destination)
                            .frame(maxWidth:.infinity,minHeight:260).background(DetectiveTheme.slate,in:RoundedRectangle(cornerRadius:12))
                        Text(tr("检索词生成后，可以修改再搜索。")).foregroundStyle(.secondary)
                    } else if review {planEditor.transition(.opacity.combined(with:.offset(y:8)))}
                    else {sendPreview}
                }.frame(maxWidth:.infinity,alignment:.leading).padding(24)
            }
            .animation(.easeOut(duration:0.28),value:busy)
            if !issue.isEmpty {Text(tr(issue)).foregroundStyle(.orange).padding(.horizontal,24).padding(.bottom,12)}
            Divider()
            HStack(spacing:12) {
                if busy {
                    Text(tr("停止等待无法撤回已发出的内容。")).foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("停止等待")){stop()}
                } else if review {
                    Button(tr("重新提炼…")){review=false;issue=""}
                    Spacer()
                    if let planError {Text(planError).foregroundStyle(.orange).font(.callout)}
                    Button(tr("按此方案搜索")) {
                        guard let plan=try? readyPlan() else {return}
                        dismiss();search(plan)
                    }.buttonStyle(.borderedProminent).disabled(planError != nil || !model.valid)
                } else {
                    Button(tr("直接搜索")){dismiss();search(SearchFocus.local(model.notes))}
                        .help(tr("只向搜索来源发送原关键词，在本机按线索排序。"))
                    Spacer()
                    Button(tr("发送给 AI 提炼")){refine()}.buttonStyle(.borderedProminent)
                        .disabled(!connection.ready || (connection.kind == .api && activeSecret.isEmpty))
                }
            }.padding(.horizontal,24).frame(height:64).controlSize(.large)
        }.frame(width:680,height:554).tint(teal)
            .background(Color(nsColor:.controlBackgroundColor))
            .onAppear {
                if model.focus.fromAI && !model.edited {load(model.focus,suggest:false)}
            }
            .onDisappear {stop()}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) {_ in stop()}
    }
    private var sendPreview:some View {
        Group {
            HStack {
                Text(tr("发送给")).foregroundStyle(.secondary)
                Text(verbatim:connection.destination).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button(tr("更换连接…")){dismiss();configure()}
            }
            if connection.kind == .api && connectedKey.isEmpty {
                SecureField(tr("本次连接的 API 密钥，退出即清除"),text:$secret).controlSize(.large)
            }
            if !connection.ready {
                Text(tr("请先到「AI 连接」选择已登录的配套工具、云端接口或快捷指令。")).foregroundStyle(.orange)
            }
            Divider()
            VStack(alignment:.leading,spacing:6) {
                Text(tr("关键词")).font(.headline)
                Text(verbatim:model.brief.keyword).textSelection(.enabled)
            }
            VStack(alignment:.leading,spacing:6) {
                Text(tr("已知细节和方向")).font(.headline)
                Text(verbatim:model.brief.direction).lineSpacing(4).textSelection(.enabled)
            }
            Divider()
            Text(tr("只发送上面两项和生成检索词的要求。不会附带清单、已知主页、关联词、本机线索或私人来源。提炼可能消耗云端额度。"))
            Text(tr("已遮盖部分常见敏感信息，请在发送前再次核对。")+(connection.kind == .shortcut ? tr("快捷指令还会执行你配置的其他操作。"):""))
                .foregroundStyle(.secondary)
        }.fixedSize(horizontal:false,vertical:true)
    }
    private var planEditor:some View {
        VStack(alignment:.leading,spacing:12) {
            Text(localized("关键词保留为「\(model.addressInput)」。可修改补充词，用顿号分隔优先项与排除项。","Keeping “\(model.addressInput)”. Edit the extra terms, then separate preferences and exclusions with a list separator."))
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Grid(alignment:.leading,horizontalSpacing:12,verticalSpacing:10) {
                if usesWeb { GridRow {Text(tr("网页补充词"));TextField(tr("留空只查原关键词"),text:$web)} }
                if model.engines.contains(.alex) {GridRow {Text(tr("学术补充词"));TextField(tr("留空只查原关键词"),text:$academic)}}
                GridRow {Text(tr("优先显示"));TextField(tr("优先项"),text:$prefer,axis:.vertical).lineLimit(1...4)}
                GridRow {Text(tr("默认排除"));TextField(tr("排除项"),text:$exclude,axis:.vertical).lineLimit(1...3)}
                if canQueryOwner {
                    GridRow {
                        Text("GitHub")
                        Picker(tr("补充查找"),selection:$projects) {
                            Text(tr("仅查登录名或显示名")).tag(nil as RepositoryScope?)
                            ForEach(RepositoryScope.allCases,id:\.self) { value in Text(tr("另查")+tr(value.label)).tag(Optional(value)) }
                        }.labelsHidden().frame(width:265)
                    }
                }
            }.controlSize(.large)
            Divider()
            if let plan=try? readyPlan() {
                if automatic {
                    Toggle(tr("让本次自动报告也参考上方补充词、优先项和排除项"),isOn:$guideReport)
                    Text(localized("只发送核对后的短语和公开匹配给 \(connection.destination)，不附带整段辅助说明。","Only reviewed phrases and public matches go to \(connection.destination). The full instructions stay local."))
                        .font(.callout).foregroundStyle(.secondary)
                }
                if !plan.prefer.isEmpty {
                    Text(tr("可选两个关联词，与主词分别查询")).font(.headline)
                    HStack {
                        ForEach(plan.prefer.filter{NameMatch.fold($0) != NameMatch.fold(model.addressInput)}.prefix(5),id:\.self) { word in
                            let included=model.relatedSlot(word) != nil
                            Button {model.toggleRelated(word)} label:{
                                Label(word,systemImage:included ? "checkmark.circle.fill":"plus.circle").lineLimit(1)
                            }.disabled(!included && model.terms.count>=3).help(word)
                        }
                    }
                    ExtraTermFields(model:model,send:{})
                }
                Text(tr("将发送给各来源的检索词")).font(.headline)
                ForEach(model.requests(for:plan),id:\.self) { item in
                    HStack(alignment:.top) {
                        Text(tr(item.label)).frame(width:104,alignment:.leading).foregroundStyle(.secondary)
                        Text(verbatim:item.query).textSelection(.enabled)
                    }
                }
                if !model.extras.enabled.isEmpty {
                    Text(tr("已启用的私人来源只收到关键词与关联词。")).foregroundStyle(.secondary)
                }

            }
        }
    }
}
