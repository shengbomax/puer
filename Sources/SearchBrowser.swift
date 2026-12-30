import AppKit
import SwiftUI

func copyURL(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType:.string)
}

struct ToolbarIcon: View {
    var image: String
    var label: String
    let action: () -> Void
    @State private var hover = false
    init(_ image: String, _ label: String, action: @escaping () -> Void) {
        self.image=image; self.label=label; self.action=action
    }
    var body: some View {
        Button(action:action) {
            Image(systemName:image).font(.system(size:14,weight:.medium))
                .frame(width:27,height:27)
                .background(hover ? Color.primary.opacity(0.07) : Color.clear,in:RoundedRectangle(cornerRadius:6))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label).onHover {hover=$0}
    }
}

// Use the field editor directly so ⌘L selects the query and Chinese IME composition
// keeps its own Return and arrow handling until marked text has been committed.
struct AddressField: NSViewRepresentable {
    var guestOnly=false
    var language="zh"
    @Binding var text: String
    @Binding var focused: Bool
    let request: Int
    let size: CGFloat
    let send: () -> Void
    let nextField: () -> Void
    let move: (Int) -> Void
    let stop: () -> Void

    final class Handler: NSObject, NSTextFieldDelegate {
        var parent: AddressField
        var last: Int?
        init(_ value: AddressField) { parent=value }
        func controlTextDidBeginEditing(_ obj: Notification) { parent.focused=true }
        func controlTextDidEndEditing(_ obj: Notification) { parent.focused=false }
        func controlTextDidChange(_ obj: Notification) {
            guard let field=obj.object as? NSTextField else {return}
            parent.text=field.stringValue
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            if textView.hasMarkedText() {return false}
            switch command {
            case #selector(NSResponder.insertTab(_:)):parent.nextField()
            case #selector(NSResponder.insertNewline(_:)):
                parent.text=control.stringValue
                parent.send()
            case #selector(NSResponder.moveDown(_:)):parent.move(1)
            case #selector(NSResponder.moveUp(_:)):parent.move(-1)
            case #selector(NSResponder.cancelOperation(_:)):parent.stop()
            default:return false
            }
            return true
        }
    }
    func makeCoordinator() -> Handler {Handler(self)}
    func makeNSView(context: Context) -> NSTextField {
        let field=NSTextField()
        field.isBezeled=false
        field.isBordered=false
        field.drawsBackground=false
        field.focusRingType = .none
        field.usesSingleLineMode=true
        field.lineBreakMode = .byTruncatingTail
        field.placeholderAttributedString=NSAttributedString(string:tr("输入关键词、用户名或 HTTPS 网址"),
            attributes:[.font:NSFont.systemFont(ofSize:size-1),.foregroundColor:NSColor(DetectiveTheme.mist).withAlphaComponent(0.85)])
        field.setAccessibilityLabel(tr("关键词或公开网址"))
        field.textColor=NSColor(DetectiveTheme.paper)
        field.font = .systemFont(ofSize:size)
        field.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        field.delegate=context.coordinator
        return field
    }
    func updateNSView(_ field: NSTextField, context: Context) {
        let handler=context.coordinator
        handler.parent=self
        let prompt=tr(guestOnly ? "输入关键词或公开用户名":"输入关键词、用户名或 HTTPS 网址")
        if field.placeholderString != prompt {
            field.placeholderAttributedString=NSAttributedString(string:prompt,
                attributes:[.font:NSFont.systemFont(ofSize:size-1),.foregroundColor:NSColor(DetectiveTheme.mist).withAlphaComponent(0.85)])
            field.setAccessibilityLabel(prompt)
        }
        if field.stringValue != text && (field.currentEditor() as? NSTextView)?.hasMarkedText() != true {
            field.stringValue=text
        }
        if handler.last != request {
            handler.last=request
            DispatchQueue.main.async { [weak field] in
                if let field, let w=field.window, w.attachedSheet == nil {
                    w.makeFirstResponder(field)
                    if request > 0 { field.selectText(nil) }
                    handler.parent.focused=true
                }
            }
        }
    }
}

struct SearchBrowser: View {
    @ObservedObject private var language=AppLanguage.current
    @ObservedObject var desk: Desk
    @ObservedObject var model: SearchModel
    @State private var focused=false
    @State private var options=false
    @State private var details=false
    @State private var summary=false
    @State private var reportOpen=false
    @State private var aiOpen=false
    @State private var advancedAfterHub=false
    @AppStorage("wudengcha.welcome.01") private var welcomed=false
    @StateObject private var analysis=ReportSession()
    @StateObject private var research=ResearchController()
    @State private var inspectPlan=false
    @State private var extraRequest:SearchRequest?
    @State private var checkedMessage=""
    @State private var sourceSettings=false
    @State private var support:SupportPage?
    @State private var feedback=FeedbackDraft()
    @State private var privatePanel=false
    @State private var profileOnly=false
    @State private var expandDirection=false
    @State private var directionRequest=0
    @State private var planOpen=false
    @State private var changeConnection=false
    @State private var justFinished=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var transition:Animation? {reduceMotion ? nil:.easeOut(duration:0.28)}
    private var localReports:[Entry] {SherlockIndex.reportMatches(desk.rows,terms:model.submittedTerms)}
    private var profiles:[WebHit] {model.visible.filter{$0.sherlockSite != nil}}
    private var shown:[WebHit] {profileOnly ? profiles:model.visible}
    private var lead:WebHit? {model.active ?? shown.first}
    private var privateCount:Int {localReports.count+model.privateHits.count}
    private func showAI() {
        guard !analysis.busy else {reportOpen=true;return}
        aiOpen=true
    }
    private func configureAI() {
        if analysis.busy {reportOpen=true;return}
        analysis.privacy=model.extras.presidio
        analysis.language=model.extras.language
        analysis.settingsOnly=true
        analysis.error=""
        reportOpen=true
    }
    @FocusState private var keys: Bool

    private var page: Bool {model.showingResults}
    private var invalid: String? {
        if desk.guestOnly {
            if model.personalSearch {return tr("访客不能查询电话或 IP。请登录后使用个人隐私查询。")}
            if model.enteringAddress {return tr("访客仅能检索关键词或公开用户名，请勿直接输入网址。")}
        }
        if model.enteringAddress {
            return model.directURL == nil ? tr("请输入公开的 HTTPS 网址，不含登录凭证或特殊端口。") : nil
        }
        if let issue=model.details.error {return tr(issue)}
        if (AccountBuild.cloud && model.personalSearch) || model.terms.contains(where:LocalClues.resemblesNumber) {return tr("查询本人电话或 IP，请打开「个人隐私查询」。")}
        if model.engines.isEmpty && model.extras.enabled.isEmpty {return tr("请至少选择一个搜索来源。")}
        if !model.validDirection {return tr("辅助说明最多 1000 字，请精简后搜索。")}
        if model.addressInput.isEmpty && !model.notes.isEmpty {return tr("请在上方填写关键词。")}
        if !model.valid && !model.input.isEmpty {return tr("每个词最多 80 字，不含双引号或控制字符。关联词不能是网址。")}
        return nil
    }
    private func focusDirection() {
        if desk.guestOnly || model.enteringAddress {return}
        expandDirection=true
        directionRequest+=1
        focused=false
    }
    private func submit() {runSearch(nil)}
    private func runSearch(_ plan:SearchFocus?) {
        guard model.valid, !(model.running && !model.edited) else {return}
        options=false
        summary=false
        profileOnly=false
        expandDirection=false
        directionRequest=0
        model.start(plan:plan)
        keys=true
        focused=false
    }
    private func choose(_ hit: WebHit) {
        summary=false
        model.choose(hit)
        keys=true
        focused=false
    }
    private func move(_ step: Int) {
        guard desk.web, !model.visible.isEmpty else {return}
        summary=false
        if profileOnly {
            let items=shown
            guard !items.isEmpty else {return}
            let i=items.firstIndex{$0.key==model.activeKey} ?? (step>0 ? -1:items.count)
            model.choose(items[max(0,min(i+step,items.count-1))])
        } else {model.move(by:step)}
        keys=true
        focused=false
    }
    private func goHome() {
        model.home()
        desk.focusWeb()
    }
    var body: some View {
        VStack(spacing:0) {
            toolbar
            if page {
                Divider()
                if model.showRelated && !model.enteringAddress {
                    ExtraTermFields(model:model,send:submit).padding(.horizontal,22).padding(.top,8)
                }
                if expandDirection && !model.enteringAddress {
                    directions(compact:true).padding(.horizontal,22).padding(.top,8)
                }
                optionsRow
                Divider()
                results
            } else {
                home
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .background {if page {DetectiveTheme.ink} else {SearchBackdrop()}}
        .foregroundStyle(DetectiveTheme.paper).tint(DetectiveTheme.brass)
        .environment(\.colorScheme,.dark)
        .onAppear { [model,analysis,research] in
            model.guestOnly=desk.guestOnly
            if let accounts=desk.accounts {
                research.accounts=accounts
                if !desk.guestOnly {research.profileLocation=accounts.projects}
                accounts.research=research
                desk.stopWorkspace = { [weak model,weak analysis,weak research] in
                    model?.stop();analysis?.stop();analysis?.disableAutomatic();research?.stop()
                }
                desk.hasTemporaryWork = { [weak model,weak analysis,weak research] in
                    model?.showingResults == true || analysis?.hasReport == true || research?.hasTemporaryProject == true
                }
            }
            research.attach(model:model,analysis:analysis)
            if !AccountBuild.active && !welcomed && !CommandLine.arguments.contains("--verify") {aiOpen=true}
        }
        .sheet(isPresented:$aiOpen,onDismiss:{
            welcomed=true
            if advancedAfterHub {advancedAfterHub=false;configureAI()}
            else {desk.focusWeb()}
        }) {
            AIHub(session:analysis,welcome:!welcomed && !AccountBuild.active) {advancedAfterHub=true}
        }
        .sheet(isPresented:$planOpen,onDismiss:{
            if changeConnection {changeConnection=false;showAI()}
        }) {
            FocusSheet(model:model,connection:analysis.config,automatic:analysis.automatic==analysis.config,
                       search:{runSearch($0)},configure:{changeConnection=true},
                       connectedKey:analysis.key(for:analysis.config),connected:{choice,secret in
                           analysis.register(choice,secret:secret)
                       })
        }
        .sheet(isPresented:$research.presented,onDismiss:{research.dismiss()}) {
            let frame=NSScreen.main?.visibleFrame.size ?? CGSize(width:1280,height:810)
            ResearchSurface(controller:research)
                .frame(width:min(1350,max(900,frame.width-90)),height:min(850,max(540,frame.height-116)))
                .environment(\.colorScheme,.dark)
        }
        .sheet(isPresented:$inspectPlan) {ResearchPlan(model){runSearch(nil)}}
        .alert(tr("原文核对"),isPresented:Binding(get:{!research.problem.isEmpty},set:{if !$0 {research.problem=""}})) {
            Button(tr("知道了")){research.problem=""}
        } message:{Text(verbatim:tr(research.problem))}
        .alert(tr("确认补查"),isPresented:Binding(get:{extraRequest != nil},set:{if !$0 {extraRequest=nil}}),presenting:extraRequest){key in
            Button(tr("补查")){model.supplement(key)}
            Button(tr("取消"),role:.cancel){}
        }message:{key in Text(verbatim:localized("向 "+key.label+" 发送「"+key.query+"」。只补充这一项，保留已选资料。","Send “"+key.query+"” to "+tr(key.label)+" and keep the selected results."))}
        .sheet(isPresented:$reportOpen) {
            ReportSheet(session:analysis)
        }
        .sheet(isPresented:$sourceSettings) { SourceSettings(model:model) }
        .sheet(item:$support) { page in
            switch page {
            case .feedback:FeedbackSheet(draft:$feedback)
            case .update:UpdateSheet(allowRestart:!desk.dirty && !desk.busy && !analysis.busy && !analysis.hasReport && !model.running && !self.page)
            }
        }
        .onChange(of:model.revision) { _,value in
            checkedMessage="";summary=false;profileOnly=false;expandDirection=false;directionRequest=0;justFinished=false
            analysis.pageChanged(value)
        }
        .task(id:model.finished) {
            guard let done=model.finished,done==model.revision else {return}
            justFinished=true
            try? await Task.sleep(for:.milliseconds(780))
            if !Task.isCancelled {justFinished=false}
        }
        .onChange(of:model.finished) { _,value in
            guard !desk.guestOnly,let value,value==model.revision,model.address==nil,!model.submitted.isEmpty else {return}
            analysis.privacy=model.extras.presidio
            analysis.language=model.extras.language
            analysis.analyzePublic(model.hits,partial:coverage.partial,focus:model.focus)
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in
            model.stop();analysis.stop();analysis.disableAutomatic();research.stop()
        }
        .onChange(of:desk.web) { _,active in
            if !active { focused=false; keys=false }
        }
        .onReceive(NotificationCenter.default.publisher(for:Notification.Name("WudengchaNavigate"))) { event in
            guard !reportOpen, let action=event.object as? String else {return}
            if desk.guestOnly && !["next","prev","back","forward","home"].contains(action) {return}
            switch action {
            case "next":move(1)
            case "prev":move(-1)
            case "back":model.travel(back:true)
            case "forward":model.travel(back:false)
            case "home":goHome()
            case "report":openReport()
            case "research":research.open()
            case "direction":focusDirection()
            case "update":if !AccountBuild.local {support = .update}
            case "feedback":support = .feedback
            case "settings":showAI()
            case "sources":sourceSettings=true
            default:break
            }
        }
    }
    private var aiSelector:some View {
        Menu {
            if !analysis.verified.isEmpty {
                Section(tr("本次已连接")) {
                    ForEach(analysis.verified.indices,id:\.self) { index in
                        let choice=analysis.verified[index]
                        Button {
                            analysis.select(choice)
                        } label:{
                            if choice==analysis.config.normalized {
                                Label(choice.menuLabel,systemImage:"checkmark")
                            } else {Text(verbatim:choice.menuLabel)}
                        }.disabled(analysis.busy)
                    }
                }
                if analysis.known(analysis.config) {
                    Button(tr("断开当前连接")){analysis.forget(analysis.config)}.disabled(analysis.busy)
                }
                Divider()
            }
            Button(tr("登录或接入 AI…")){showAI()}.disabled(analysis.busy)
            Button(tr("自动分析与高级设置…")){configureAI()}.disabled(analysis.busy)
            if analysis.automatic != nil {Button(tr("停止自动分析")){analysis.disableAutomatic()}}
        } label:{
            HStack(spacing:5) {
                Image(systemName:analysis.automatic != nil ? "bolt.fill":"sparkles")
                Text(analysis.known(analysis.config) ? analysis.config.shortTitle:tr("接入 AI")).lineLimit(1)
                Image(systemName:"chevron.down").font(.system(size:9,weight:.medium))
            }.font(.system(size:13,weight:.medium)).foregroundStyle(DetectiveTheme.brass)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help(analysis.known(analysis.config) ? tr("当前使用 ")+analysis.config.destination+tr("，切换后需重新同意自动分析"):tr("登录、验证与切换 AI"))
    }
    private var accountButton:some View {
        let guest=desk.accountLabel.isEmpty
        let label=desk.accountExpired ? tr("重新登录") : guest ? tr("登录 / 注册"):tr("我的账号")
        return Button {desk.accounts?.present()} label:{
            HStack(spacing:6) {
                Image(systemName:guest ? "person.crop.circle":"person.crop.circle.fill").font(.system(size:17))
                if !page {Text(label).font(.system(size:13,weight:.medium))}
                if desk.accountUnread>0 {Text("\(desk.accountUnread)").font(.caption.bold()).foregroundStyle(DetectiveTheme.brass)}
            }
        }.buttonStyle(.plain).fixedSize().disabled(model.running || analysis.busy || desk.busy)
            .accessibilityLabel(label).help(guest ? tr("登录普尔查或注册账号"):desk.accountLabel+tr(" · 账号、订阅与安全"))
    }
    private var accountStatus:String {
        if desk.accountExpired {return tr("登录已过期。保存临时内容后，可点击「重新登录」。")}
        if desk.accountLabel.isEmpty {return tr("访客仅可检索公开关键词。登录后可查询本人的电话和 IP。")}
        let address=desk.accountLabel.split(separator:"@",maxSplits:1)
        let masked=address.count==2 ? String(address[0].prefix(2))+"•••@"+String(address[1]) : ""
        return tr("已登录　")+masked+tr("　·　项目仅保存在这台电脑")
    }
    private var toolbar: some View {
        HStack(spacing:10) {
            HStack(spacing:3) {
                ToolbarIcon("chevron.left",tr("上次搜索  ⌘[")) {model.travel(back:true)}.disabled(model.past.isEmpty)
                ToolbarIcon("chevron.right",tr("下次搜索  ⌘]")) {model.travel(back:false)}.disabled(model.future.isEmpty)
                ToolbarIcon("house",tr("搜索首页  ⇧⌘H")) {goHome()}
            }
            if page {
                searchBar(home:false).padding(.horizontal,6)
                if !desk.guestOnly {
                Button {if expandDirection {expandDirection=false}else{focusDirection()}} label:{
                    Label(model.guided || model.details.count>0 ? (model.edited ? tr("线索已改"):model.focus.fromAI ? tr("AI 方案"):tr("已填线索")):tr("AI 辅助"),
                          systemImage:"sparkles")
                }.buttonStyle(.plain).foregroundStyle(model.guided || expandDirection ? DetectiveTheme.brass:DetectiveTheme.mist)
                    .disabled(model.enteringAddress).help(tr("展开或收起辅助说明  ⇧⌘L")).fixedSize()
                }
            } else {
                Spacer()
                if !desk.guestOnly {
                Button {sourceSettings=true} label:{Label(tr("检索与隐私"),systemImage:"slider.horizontal.3")}
                    .buttonStyle(.plain).padding(.trailing,9).disabled(model.running)
                }
            }
            if !desk.guestOnly {
            if page {
                Button {research.open()} label:{
                    Label(research.alerts>0 ? localized("工作台 \(research.alerts)","Workspace \(research.alerts)"):tr("工作台"),systemImage:"books.vertical")
                }.fixedSize().controlSize(.large).disabled(model.running).help(tr("研究项目与原文核对  ⇧⌘P"))
            }
            if analysis.verified.isEmpty {
                Button {showAI()} label:{Label(tr("接入 AI"),systemImage:"sparkles")}
                    .buttonStyle(.plain).foregroundStyle(DetectiveTheme.brass).fixedSize().padding(.horizontal,5)
            } else {aiSelector.padding(.horizontal,5)}
            Button {desk.reviewList()} label: {
                HStack(spacing:6) {
                    Image(systemName:"tray")
                    Text(desk.rows.isEmpty ? tr("我的清单") : localized("清单 \(desk.rows.count)","List \(desk.rows.count)"))
                    if desk.dirty { Circle().fill(teal).frame(width:6,height:6).accessibilityLabel(tr("未保存")) }
                }.font(.body.weight(.medium)).padding(.horizontal,3)
            }.controlSize(.large).help(tr("打开我的清单  ⌘F"))
            if page || analysis.hasReport {
                Button {openReport()} label: {
                    Label(reportButtonTitle,systemImage:"doc.text.magnifyingglass")
                        .font(.body.weight(.medium))
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .help(tr("分析勾选项，未勾选时分析可见结果  ⇧⌘R"))
                    .disabled((model.visible.isEmpty || model.address != nil) && !analysis.hasReport && !analysis.busy)
            }
            }
            if AccountBuild.active {LanguageButton(compact:page);accountButton}
            else if page {
                ToolbarIcon("arrow.triangle.2.circlepath",tr("检查更新  ⌘U")){support = .update}
            }
            if !desk.guestOnly {
            Menu {
                Button(tr("个人隐私查询…")){research.open("identity")}.disabled(model.running)
                Button(tr("本机资料自查…")){research.open("privacy")}.disabled(model.running)
                Button(tr("学术检索…")){research.open("scholar")}.disabled(model.running)
                Button(tr("来源状态…")){research.open("connections")}.disabled(model.running)
                Divider()
                Button(tr("登录或接入 AI…")){showAI()}
                Button(tr("自动分析与高级设置…")){configureAI()}
                Button(tr("检索与隐私…")){sourceSettings=true}.disabled(model.running)
                Divider()
                if AccountBuild.active {
                    Button(tr("普尔查账号…")){desk.accounts?.present()}
                    if !desk.accountLabel.isEmpty {
                        Button(tr("账号与安全…")){desk.accounts?.present("security")}
                        Button(tr("提醒收件箱…")){desk.accounts?.present("notices")}
                    }
                }
                if !AccountBuild.local {Button(tr("检查更新…")){support = .update}}
                Button(tr("意见反馈…")){support = .feedback}
                Button(tr("使用指南")){desk.openGuide(.intro)}
            } label:{Image(systemName:"ellipsis.circle").font(.system(size:16))}
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(tr("更多选项")).accessibilityLabel(tr("更多选项"))
            }
        }.padding(.horizontal,18).frame(height:page ? 62:54)
    }
    private var reportButtonTitle:String {
        if analysis.busy {return tr("分析中")}
        if analysis.hasReport && (!page || model.address != nil || model.visible.isEmpty) {return tr("上次报告")}
        if !model.chosen.isEmpty {return tr("分析勾选项")}
        if analysis.automaticNotice == "报告已生成" && !profileOnly && !model.showOthers && model.termFilter==nil {return tr("查看报告")}
        return tr("摘要速览")
    }
    private func openReport() {
        if analysis.busy {reportOpen=true;return}
        let pool = model.chosen.isEmpty ? shown : model.chosen
        guard !pool.isEmpty || analysis.hasReport || analysis.busy else {return}
        analysis.privacy=model.extras.presidio
        analysis.language=model.extras.language
        let notice=analysis.error
        analysis.offer(pool, incomplete:coverage.partial && model.address == nil)
        if analysis.automaticNotice.contains("失败") {analysis.error=notice}
        if analysis.automaticNotice == "报告已生成" && model.chosen.isEmpty && !profileOnly && !model.showOthers && model.termFilter==nil {analysis.viewing=true}
        reportOpen=true
    }
    private func directions(compact:Bool)->some View {
        DirectionEditor(model:model,compact:compact,request:directionRequest,send:submit,
                        previous:{desk.focusWeb()},refine:{planOpen=true})
    }
    private var home: some View {
        GeometryReader { bounds in
            ScrollView(.vertical,showsIndicators:false) {
                homeForm(tight:bounds.size.height<650 && (model.showClues || model.showRelated))
                    .frame(minHeight:bounds.size.height)
            }
        }
    }
    private func homeForm(tight:Bool)->some View {
        VStack(spacing:0) {
            Spacer(minLength:10)
            HStack(spacing:16) {
                Image(nsImage:NSApp.applicationIconImage).resizable().interpolation(.high)
                    .frame(width:tight ? 58:84,height:tight ? 58:84).shadow(color:.black.opacity(0.28),radius:12,y:4)
                VStack(alignment:.leading,spacing:4) {
                    Text(tr("普尔查")).font(language.english ? .system(size:tight ? 36:48,weight:.semibold,design:.serif):.custom("Songti SC Bold",size:tight ? 31:42)).tracking(language.english ? 2:8)
                        .foregroundStyle(DetectiveTheme.paper)
                    if !language.english {Text("puer").font(.system(size:12,weight:.medium,design:.serif))
                        .tracking(4.9).padding(.leading,4).foregroundStyle(DetectiveTheme.brass)}
                }
            }.padding(.bottom,tight ? 8:18)
            HStack(spacing:22) {
                Label(tr("关键词查询"),systemImage:"magnifyingglass")
                    .foregroundStyle(DetectiveTheme.brass).fontWeight(.semibold)
                Divider().frame(height:15)
                if desk.guestOnly {
                    Label(tr("访客模式"),systemImage:"person.crop.circle").foregroundStyle(DetectiveTheme.mist)
                } else {
                Button {research.open("identity")} label:{
                    Label(tr("个人隐私查询"),systemImage:"lock.shield")
                }.help(tr("查询我的 IP 和电话号段，生成个人隐私报告或在本机自查资料")).disabled(desk.accountExpired)
                }
            }.buttonStyle(.plain).font(.system(size:14,weight:.medium))
                .foregroundStyle(DetectiveTheme.paper).padding(.vertical,6)
                .padding(.bottom,tight ? 6:12).disabled(model.running)
            HStack(spacing:10) {
                searchBar(home:true)
                if !desk.guestOnly {
                Button {research.open("manage")} label:{
                    Label(tr("打开研究项目"),systemImage:"folder")
                        .frame(width:142,height:56).font(.system(size:14,weight:.medium))
                        .foregroundStyle(DetectiveTheme.brass).background(DetectiveTheme.ink.opacity(0.90),in:RoundedRectangle(cornerRadius:12))
                        .overlay(RoundedRectangle(cornerRadius:12).stroke(DetectiveTheme.brass.opacity(0.42),lineWidth:1))
                }.buttonStyle(.plain)
                }
            }
            if model.showRelated && !model.enteringAddress {
                ExtraTermFields(model:model,send:submit).padding(.top,8)
            }
            if !desk.guestOnly {
                directions(compact:tight).padding(.top,tight ? 9:13)
                    .allowsHitTesting(!model.enteringAddress).disabled(model.enteringAddress).opacity(model.enteringAddress ? 0.5:1)
            }
            optionsRow.disabled(model.enteringAddress).opacity(model.enteringAddress ? 0.5:1)
            Group {
                if let invalid {Text(invalid).foregroundStyle(.orange)}
                else if model.enteringAddress {Text(tr("回车直接预览，不将网址发送给搜索服务。"))}
                else if model.engines.isEmpty {Text(tr("只向已连接的私人来源发送关键词，不生成云端报告。"))}
                else if research.alerts>0 {Button(localized("有 \(research.alerts) 条订阅提醒 · 打开项目库","\(research.alerts) alerts · Open projects")){research.open("manage")}.buttonStyle(.link)}
                else if !research.name.isEmpty {Button(tr("当前项目　")+research.name+tr("　·　打开工作台")){research.open()}.buttonStyle(.link)}
                else if AccountBuild.active {Text(accountStatus).lineLimit(1).truncationMode(.middle)}
                else {Text(tr("从零散线索中，找到值得相信的出处。"))}
            }.font(.callout).foregroundStyle(DetectiveTheme.mist).frame(height:22)
            Spacer(minLength:13)
            if !desk.guestOnly {
            HStack(spacing:24) {
                Button {research.open("scholar")} label:{Label(tr("学术检索"),systemImage:"graduationcap")}
                    .disabled(model.running).help(tr("按关键词或 DOI 查文献"))
                Button {desk.loadFile()} label:{Label(tr("导入文件"),systemImage:"folder")}
                Button {desk.input="";desk.paste=true} label:{Label(tr("粘贴链接"),systemImage:"doc.on.clipboard")}
                if desk.rows.isEmpty {Button {desk.example()} label:{Label(tr("合并示例"),systemImage:"rectangle.stack")}}
                Button {desk.openGuide(.intro)} label:{Label(tr("使用指南"),systemImage:"book")}
                Divider().frame(height:15)
                if AccountBuild.active {
                    Button {desk.accounts?.present(desk.accountUnread>0 ? "notices":"watches")} label:{
                        Label(desk.accountLabel.isEmpty ? tr("登录普尔查"):desk.accountUnread>0 ? localized("提醒 \(desk.accountUnread)","Alerts \(desk.accountUnread)"):tr("我的订阅"),systemImage:"bell")
                    }
                } else {
                    Button {support = .update} label:{Label(tr("检查更新"),systemImage:"arrow.triangle.2.circlepath")}
                }
                Button {support = .feedback} label:{Label(tr("意见反馈"),systemImage:"bubble.left")}
            }.foregroundStyle(DetectiveTheme.mist).buttonStyle(.plain).disabled(desk.busy)
                .padding(.bottom,tight ? 14:26)
            }
        }.frame(maxWidth:830).padding(.horizontal,42)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private func searchBar(home: Bool) -> some View {
        HStack(spacing:home ? 12:8) {
            Image(systemName:model.enteringAddress ? "globe" : "magnifyingglass")
                .font(.system(size:home ? 19:15,weight:.medium)).foregroundStyle(focused ? teal:Color.secondary)
            AddressField(guestOnly:desk.guestOnly,language:language.code,text:$model.input, focused:$focused, request:desk.focusRequest, size:home ? 17:15,
                         send:submit,nextField:focusDirection,move:move) {
                if model.running {model.stop()} else if model.edited {model.input=model.presentedQuery} else {model.input=""}
            }.frame(height:home ? 23:20)
            if !model.input.isEmpty {
                ToolbarIcon("xmark.circle.fill",tr("清空输入")) {model.input="";desk.focusWeb()}
                    .foregroundStyle(.secondary)
            }
            if !model.enteringAddress {
                Button { model.showRelated.toggle() } label:{
                    let count=model.terms.count
                    HStack(spacing:4) {
                        Image(systemName:model.showRelated ? "minus.circle":"plus.circle")
                        Text(count>1 ? localized("\(count) 词","\(count) terms"):home ? tr("关联词"):tr("加词"))
                    }.fixedSize().font(.system(size:home ? 13:12,weight:.medium))
                        .foregroundStyle(model.showRelated || count>1 ? DetectiveTheme.brass:DetectiveTheme.mist)
                }.buttonStyle(.plain).help(tr("同时检索最多三个词，分别查询并合并结果"))
            }
            let stop = model.running && !model.edited
            Button {
                if stop {model.stop()} else if model.valid {submit()} else {desk.focusWeb()}
            } label: {
                HStack(spacing:6) {
                    if stop { Image(systemName:"stop.fill").font(.caption) }
                    Text(stop ? tr("停止"):model.enteringAddress ? tr("打开"):home ? tr("开始检索"):tr("搜索"))
                    if home {Image(systemName:"return").font(.callout)}
                }.font(.system(size:home ? 15:13,weight:.semibold))
                  .frame(width:home ? 100:54,height:home ? 39:27)
                  .foregroundStyle(DetectiveTheme.ink)
                  .background(DetectiveTheme.accent,in:RoundedRectangle(cornerRadius:home ? 8:6))
                  .contentShape(Rectangle())
            }.buttonStyle(.plain)
        }.padding(.leading,home ? 18:12).padding(.trailing,home ? 8:5)
            .frame(maxWidth:.infinity).frame(height:home ? 58:37)
            .background(DetectiveTheme.ink.opacity(home ? 0.91:1),in:RoundedRectangle(cornerRadius:home ? 12:9))
            .overlay(RoundedRectangle(cornerRadius:home ? 12:9)
                .stroke(focused ? DetectiveTheme.brass:DetectiveTheme.edge,lineWidth:focused ? 1.45:1))
    }
    private var searchSources:some View {
        HStack(spacing:10) {
            ForEach([SearchEngine.bing,.duck,.alex,.baidu,.so,.github,.google],id:\.self) {engine in
                Toggle(tr(engine.rawValue),isOn:Binding(get:{model.engines.contains(engine)},set:{on in
                    if on {model.engines.insert(engine)} else {model.engines.remove(engine)}
                })).toggleStyle(.checkbox)
            }
        }
    }
    private var searchControls:some View {
        HStack(spacing:11) {
            if !desk.guestOnly {
            Button {inspectPlan=true} label:{Label(tr("检索计划"),systemImage:"list.bullet.rectangle")}
                .buttonStyle(.plain).foregroundStyle(DetectiveTheme.brass).disabled(model.running)
            }
            Button {options.toggle()} label:{
                Label(model.exact ? tr("精确短语"):tr("选项"),
                      systemImage:"slider.horizontal.3").lineLimit(1)
            }.buttonStyle(.plain).foregroundStyle(model.exact ? DetectiveTheme.brass : DetectiveTheme.mist)
                .popover(isPresented:$options) { moreOptions }
            if page {
                if !model.privateStatus.isEmpty || privateCount>0 {
                    Button {privatePanel.toggle()} label:{Label(localized("本机 \(privateCount)","Local \(privateCount)"),systemImage:"lock")}
                        .buttonStyle(.plain).popover(isPresented:$privatePanel){localMatches}
                }
                if !model.submitted.isEmpty {
                    Button {details.toggle()} label: {
                        Label(localized("来源 \(coverage.completed)/\(coverage.requests)","Sources \(coverage.completed)/\(coverage.requests)"),systemImage:"info.circle")
                    }.buttonStyle(.plain).popover(isPresented:$details) { sources }
                }
                if !model.retryable.isEmpty && !model.running && !model.edited {
                    Button(tr("重试失败项")) {model.retry()}.controlSize(.small)
                }
            }
            if !desk.guestOnly {
            Button {model.reviewing=true} label:{Label(coverage.summary,systemImage:"checklist")}
                .lineLimit(1).buttonStyle(.plain).foregroundStyle(DetectiveTheme.mist)
                .popover(isPresented:$model.reviewing) { referencePanel }
            }
        }
    }
    private var optionsRow: some View {
        ViewThatFits(in:.horizontal) {
            HStack(spacing:11) {
                searchSources
                Divider().frame(height:14)
                searchControls
            }.fixedSize(horizontal:true,vertical:false)
            VStack(alignment:.center,spacing:10) {
                searchSources.fixedSize()
                searchControls.fixedSize()
            }
        }
        .font(.callout).frame(maxWidth:.infinity,alignment:page ? .leading:.center)
        .padding(.horizontal,page ? 22:0).padding(.vertical,page ? 10:15)
    }
    private var moreOptions: some View {
        VStack(alignment:.leading,spacing:14) {
            Text(tr("搜索选项")).font(.headline)
            Button(tr("编辑关联词…")){options=false;model.showRelated=true}
            Toggle(tr("精确短语"),isOn:$model.exact)
            Text(tr("最多三个词，分别发给选中的来源。精确短语只影响网页搜索，不影响 GitHub 和 OpenAlex。"))
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !desk.guestOnly {Button(tr("检索与隐私…")){options=false;sourceSettings=true}.disabled(model.running)}
            HStack {
                Button(tr("恢复默认")){model.engines=SearchEngine.standard;model.exact=false;model.alias="";model.third=""}
                Spacer()
                Button(tr("完成")){options=false;desk.focusWeb()}
            }
        }.padding(18).frame(width:310)
    }
    private var localMatches:some View {
        VStack(alignment:.leading,spacing:12) {
            Label(tr("本机核对"),systemImage:"lock").font(.headline)
            Text(tr("以下资料仅在这里显示，不会交给 AI 或加入公开结果。")).foregroundStyle(.secondary)
            ForEach(PrivateSource.allCases) {src in
                if let status=model.privateStatus[src] {Text(src.rawValue+"  "+status)}
            }
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    ForEach(localReports.prefix(30)) { row in
                        Text(verbatim:"Sherlock · "+row.name+"  "+row.user+"  "+row.kind.rawValue)
                    }
                    ForEach(model.privateHits) { item in
                        Text(verbatim:item.source.rawValue+" · "+item.title).fontWeight(.medium)
                        Text(verbatim:item.excerpt).lineLimit(6).foregroundStyle(.secondary)
                        Divider()
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
            }.frame(height:210)
        }.padding(18).frame(width:395)
    }
    private var sources: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(tr("本次搜索 · 点检索词前往原站")).font(.headline)
                Spacer()
                if !desk.guestOnly {Button(tr("来源状态与耗时")){
                    details=false
                    research.open("connections")
                }.disabled(model.running)}
            }
            ScrollView {
            VStack(spacing:8) {
            ForEach(model.submitted,id:\.self) { key in
                HStack {
                    Text(tr(key.label)).frame(width:98,alignment:.leading)
                    Link(destination:key.browserURL) {
                        Text(verbatim:key.query+" ↗").lineLimit(1).truncationMode(.middle)
                    }.help(tr("在浏览器复查 ")+key.query)
                    Spacer()
                    Text(model.status[key]?.label(for:key) ?? "").foregroundStyle(.secondary)
                }
            }
            }
            }.frame(height:min(360,CGFloat(model.submitted.count)*30))
        }.padding(18).frame(width:490)
    }
    private var coverage: Coverage {
        Coverage(references: model.references, hits: model.hits, status: model.status)
    }

    private var referencePanel: some View {
        let report = coverage
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("核对已知主页")).font(.headline)
                Spacer()
                Button(tr("完成")) { model.reviewing = false }
            }
            Text(tr("每行粘贴一个已知主页。只在本机对照本轮结果，退出应用后清除。"))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $model.references).font(.body).frame(height: 78).padding(5)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.35)))
                .accessibilityLabel(tr("仅供本地比对的主页网址"))
            HStack {
                Button(tr("填入已标记的账号")) {
                    model.references = desk.rows.filter { $0.review == .mine }.map(\.link).joined(separator: "\n")
                }.disabled(desk.demo || !model.references.isEmpty || !desk.rows.contains { $0.review == .mine })
                Spacer()
                if report.invalid > 0 { Text(localized("已忽略 \(report.invalid) 行无效网址","\(report.invalid) invalid URLs skipped")).foregroundStyle(.secondary) }
            }
            if !report.items.isEmpty && report.requests > 0 {
                Divider()
                Text(report.summary).font(.headline)
                Text(localized("已收到 \(report.completed) / \(report.requests) 份响应，默认显示 \(report.displayed) 个已知主页。","\(report.completed) / \(report.requests) responses. \(report.displayed) known pages are visible by default."))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(report.items) { item in
                            HStack {
                                Text(verbatim: item.id).lineLimit(1).truncationMode(.middle).help(item.id)
                                Spacer()
                                Text(item.label).foregroundStyle(item.hit == nil ? Color.secondary : teal)
                            }
                        }
                    }
                }.frame(height: 90)
                Text(tr("只衡量本轮对这些网址的覆盖。重复网址只计一次，个人网站与平台账号分别计数。"))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(18).frame(width: 420)
    }

    private var blocked:[SearchRequest] {
        model.submitted.filter{model.status[$0] == .limited}
    }
    private var searchingFraction:Double {
        let p=model.progress
        return Double(p.complete)/Double(max(p.total,1))
    }
    @ViewBuilder private func searchProgress(compact:Bool) -> some View {
        let p=model.progress
        DetectiveProgress(label:model.running ? model.pendingLabel:localized("已整理 \(model.hits.count) 条结果","\(model.hits.count) results"),
                          detail:localized("已处理 \(p.complete) / \(p.total) 项  ·  \(coverage.completed) 项公开查询有效","\(p.complete) / \(p.total) complete  ·  \(coverage.completed) public responses"),
                          fraction:searchingFraction,compact:compact)
            .padding(.horizontal,compact ? 12:17)
    }
    @ViewBuilder private var activity:some View {
        if model.running && !shown.isEmpty {
            searchProgress(compact:true)
        } else if analysis.busy {
            DetectiveProgress(label:analysis.stage,detail:analysis.config.destination,compact:true,started:analysis.started)
        } else if justFinished && !model.running {
            searchProgress(compact:true)
        }
    }
    private var results: some View {
        VStack(spacing:0) {
            if let invalid {
                Text(invalid).foregroundStyle(.orange).font(.callout).padding(7)
            } else if model.edited {
                Text(localized("当前仍显示「\(model.presentedQuery)」的结果，按回车更新。","Showing results for “\(model.presentedQuery)”. Press Return to update."))
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1).padding(7)
            }
            if !blocked.isEmpty {
                HStack(spacing:10) {
                    Image(systemName:"exclamationmark.shield")
                    Text(tr("部分检索需要验证，可前往原站查看"))
                    ForEach(blocked.prefix(3),id:\.self) { key in
                        Link(destination:key.browserURL) {Text(verbatim:key.label+" · "+key.term+" ↗").lineLimit(1)}
                    }
                    Spacer()
                    Button(tr("全部来源")){details=true}.buttonStyle(.plain)
                }.foregroundStyle(DetectiveTheme.brass).font(.callout).padding(.horizontal,20).frame(height:31)
                    .background(DetectiveTheme.brass.opacity(0.06))
            }
            if (model.running && !shown.isEmpty) || analysis.busy || justFinished {
                activity.frame(height:62).transition(.opacity.combined(with:.offset(y:reduceMotion ? 0:-6)))
                Divider()
            }
            HSplitView {
                list.frame(minWidth:320,idealWidth:364,maxWidth:410,maxHeight:.infinity)
                ZStack {preview}
                    .animation(transition,value:lead?.key)
                    .animation(transition,value:model.running)
                    .frame(minWidth:500,maxWidth:.infinity,maxHeight:.infinity)
                    .background(DetectiveTheme.slate)
            }.animation(transition,value:model.running)
            Divider()
            HStack(spacing:14) {
                if desk.guestOnly {Text(tr("访客模式 · 仅限公开检索")).lineLimit(1)}
                else {
                if analysis.automatic != nil {
                    Button {
                        if analysis.automaticNotice=="报告已生成" || analysis.automaticNotice.contains("失败") {openReport()}
                        else {configureAI()}
                    } label: {Label(analysis.automaticNotice.isEmpty ? tr("自动分析已开") : analysis.automaticNotice,systemImage:"sparkles")}.buttonStyle(.link)
                }
                if !model.chosen.isEmpty {
                    Button(localized("加入清单（\(model.chosen.count)）","Save \(model.chosen.count) to list")) {
                        desk.saveHits(model.chosen)
                        checkedMessage=desk.message
                        model.selection=[]
                    }.buttonStyle(.link).disabled(desk.busy)
                    Button(tr("取消勾选")) {model.selection=[]}.buttonStyle(.link)
                } else if !checkedMessage.isEmpty {Text(checkedMessage).lineLimit(1)}
                else if model.status.contains(where:{$0.key.engine == .alex && $0.value == .quota}) { Button(tr("OpenAlex 额度受限，设置密钥…")){sourceSettings=true}.buttonStyle(.link).disabled(model.running) }
                else if model.submitted.isEmpty && model.address == nil {Button(tr("查看本机结果")){privatePanel=true}}
                else {Label(tr("选中网页后可提取原文"),systemImage:"hand.point.up.left").lineLimit(1)}
                if !model.supplements.isEmpty {
                    Menu(tr("补查建议")) {
                        ForEach(model.supplements,id:\.self) { request in
                            Button((request.engine == .github ? tr("查找同名组织的公开仓库"):tr("核对可能遗漏的官网"))+" · "+request.label){extraRequest=request}
                        }
                    }.menuStyle(.borderlessButton).fixedSize()
                }
                }
                Spacer()
                if desk.dirty { Button(tr("保存清单  ⌘S")){desk.export(true)}.buttonStyle(.link) }
                Text(tr("⌥↑  ⌥↓  切换结果")).fixedSize()
                Text(tr("⌘L  重新搜索")).fixedSize()
            }.foregroundStyle(.secondary).font(.callout).padding(.horizontal,20).frame(height:34)
        }
    }
    private func termButton(_ term:String?)->some View {
        let current=model.termFilter==term
        let count=model.allVisible.filter{hit in term.map{hit.matchedTerms.contains($0)} ?? true}.count
        return Button {
            profileOnly=false;summary=false
            model.filter(by:term)
        } label:{
            HStack(spacing:4) {
                Text(verbatim:term ?? tr("全部")).truncationMode(.middle).lineLimit(1)
                Text(String(count)).font(.caption).monospacedDigit().opacity(0.78)
            }.padding(.horizontal,7).frame(height:26)
                .background(DetectiveTheme.brass.opacity(current ? 0.16:0.025),in:RoundedRectangle(cornerRadius:6))
                .foregroundStyle(current ? DetectiveTheme.brass:DetectiveTheme.mist)
                .overlay(RoundedRectangle(cornerRadius:6).stroke(current ? DetectiveTheme.brass.opacity(0.45):DetectiveTheme.edge))
        }.buttonStyle(.plain).font(.callout.weight(.medium)).help((term ?? tr("全部"))+localized(" · \(count) 条"," · \(count) results"))
            .accessibilityAddTraits(current ? .isSelected:[])
    }
    private var list: some View {
        VStack(spacing:0) {
            HStack {
                Text(tr("结果")).font(.headline)
                Text("\(shown.count) / \(model.hits.count)").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                if !profiles.isEmpty || profileOnly {
                    Button("Sherlock \(profiles.count)") {
                        profileOnly.toggle()
                        if !shown.contains(where:{$0.key==model.activeKey}) {model.activeKey=nil}
                        model.selection.formIntersection(shown.map(\.key))
                    }
                        .buttonStyle(.plain).foregroundStyle(profileOnly ? teal:Color.primary).font(.callout.weight(.medium)).padding(.horizontal,7).padding(.vertical,4).background(teal.opacity(profileOnly ? 0.19:0.065),in:RoundedRectangle(cornerRadius:5))
                        .help(tr("只显示符合 Sherlock 主页模板的公开结果"))
                }
                if model.address == nil && model.hits.contains(where:{!$0.recommended}) {
                    Toggle(tr("显示全部"),isOn:Binding(get:{model.showOthers},set:{profileOnly=false;model.setOthers($0)}))
                        .toggleStyle(.checkbox).font(.callout)
                        .help(tr("包括近似名称、未匹配关键词的网页和命中排除项的结果。"))
                }
            }.padding(.horizontal,17).frame(height:48)
            Divider()
            if model.submittedTerms.count>1 {
                HStack(spacing:5) {
                    termButton(nil).fixedSize()
                    ForEach(model.submittedTerms,id:\.self) { term in termButton(term) }
                    Spacer(minLength:0)
                }.frame(height:42).padding(.horizontal,12)
                Divider()
            }
            if (!model.submittedDirection.isEmpty || model.appliedDetails.count>0) && !model.submitted.isEmpty {
                let count=model.hits.filter{$0.focus.rejected || $0.focus.approximateOwner}.count
                Button {focusDirection()} label:{
                    HStack(spacing:6) {
                        Image(systemName:"text.magnifyingglass")
                        Text(model.focus.fromAI ? tr("AI 检索方案"):tr("按线索排序")).fontWeight(.medium)
                        if count>0 { Text(localized("· 低相关或排除 \(count) 条","· \(count) low priority or excluded")) }
                        Spacer()
                        Image(systemName:"pencil")
                    }.font(.callout).foregroundStyle(DetectiveTheme.brass).padding(.horizontal,17)
                        .frame(height:33).contentShape(Rectangle())
                }.buttonStyle(.plain).help(tr("编辑本次方向和排除项"))
                Divider()
            }
            if shown.isEmpty {
                ScrollView {
                VStack(spacing:10) {
                    if model.running {
                        ForEach(0..<4,id:\.self) { _ in
                            VStack(alignment:.leading,spacing:8) {
                                RoundedRectangle(cornerRadius:3).frame(width:145,height:12)
                                RoundedRectangle(cornerRadius:3).frame(height:9)
                                RoundedRectangle(cornerRadius:3).frame(width:182,height:9)
                            }.foregroundStyle(.quaternary).padding(.bottom,20)
                        }
                    } else {
                        if model.termFilter != nil || profileOnly {
                            Button(tr("取消结果筛选")){profileOnly=false;model.filter(by:nil)}
                        }
                        ForEach(model.submitted.filter{model.termFilter==nil || $0.term==model.termFilter},id:\.self) { key in
                            HStack {
                                Link(destination:key.browserURL) {Text(verbatim:key.label+" · "+key.term+" ↗").lineLimit(1)}
                                Spacer()
                                Text(model.status[key]?.label(for:key) ?? "").foregroundStyle(.secondary)
                            }
                        }
                        if !model.hits.isEmpty {
                            Button(localized("查看全部 \(model.hits.count) 条网页","View all \(model.hits.count) pages")){profileOnly=false;model.filter(by:nil);model.setOthers(true)}.padding(.top,6)
                        }
                    }
                }.padding(22)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing:2) {
                            ForEach(shown,id:\.key) { hit in
                                SearchRow(guestOnly:desk.guestOnly,hit:hit, selected:hit.key == model.activeKey, multiple:model.submittedTerms.count>1, marked:Binding(
                                    get:{model.selection.contains(hit.key)},
                                    set:{if $0 {model.selection.insert(hit.key)} else {model.selection.remove(hit.key)}})) {
                                    choose(hit)
                                }.id(hit.key)
                            }
                        }.padding(7)
                    }.onChange(of:model.activeKey) {_,key in
                        if let key {proxy.scrollTo(key)}
                    }.onChange(of:model.revision) {_,_ in
                        if let k=model.activeKey ?? model.visible.first?.key {proxy.scrollTo(k,anchor:.top)}
                    }
                    .focusable().focusEffectDisabled().focused($keys)
                    .onKeyPress(.downArrow) {move(1);return .handled}
                    .onKeyPress(.upArrow) {move(-1);return .handled}
                    .onKeyPress(.return) {
                        if let hit=lead {choose(hit)}
                        return .handled
                    }
                }
            }
        }.background(DetectiveTheme.ink)
    }
    @ViewBuilder private var preview: some View {
        if let hit=model.active, !summary,!desk.guestOnly {
            PreviewPane(desk:desk,hit:hit,capture:research.extract) {summary=true}
                .id("\(model.revision)-"+hit.key)
        } else if let hit=lead {
            ResultSummary(desk:desk,hit:hit,issue:nil) {choose(hit)}
                .id(hit.key).transition(.opacity.combined(with:.offset(y:reduceMotion ? 0:10)))
        } else {
            VStack(spacing:12) {
                if !model.running {
                    Image(systemName:"doc.text.magnifyingglass").font(.system(size:37,weight:.light)).foregroundStyle(.secondary)
                }
                if model.running {
                    searchProgress(compact:false).transition(.opacity)
                } else if model.termFilter != nil || profileOnly {
                    Text(tr("当前筛选下没有结果")).font(.title3.weight(.medium))
                    Button(tr("查看合并结果")) {profileOnly=false;model.filter(by:nil)}
                } else if model.submitted.isEmpty {
                    Text(tr("已完成本机核对")).font(.title3.weight(.medium))
                    Button(localized("查看 \(privateCount) 条本机结果","View \(privateCount) local results")) {privatePanel=true}
                } else if coverage.completed == 0 {
                    Text(tr("没有收到有效响应")).font(.title3.weight(.medium))
                    Text(tr("请查看左侧的来源状态。可更换来源后重新搜索。")).foregroundStyle(.secondary)
                    if !model.retryable.isEmpty && !model.edited { Button(tr("重试失败项")){model.retry()} }
                } else {
                    Text(model.hits.isEmpty ? tr("暂时没有结果"):tr("没有直接匹配的结果")).font(.title3.weight(.medium))
                    Text(tr("试试更短的名称，或调整搜索选项。")).foregroundStyle(.secondary)
                    if !model.hits.isEmpty {Button(tr("显示其他网页")) {model.setOthers(true)}}
                }
            }.padding(32).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
}

struct SearchRow: View {
    @ObservedObject private var interfaceLanguage=AppLanguage.current
    var guestOnly=false
    let hit: WebHit
    let selected: Bool
    let multiple:Bool
    @Binding var marked: Bool
    let show: () -> Void
    @State private var hover=false
    var body: some View {
        HStack(alignment:.top,spacing:10) {
            if !guestOnly {Toggle(tr("勾选 ")+hit.heading,isOn:$marked).toggleStyle(.checkbox).labelsHidden()
                .disabled(hit.indirect || hit.browserOnly).help(hit.indirect ? tr("临时跳转链接仅供预览"):tr("勾选以加入清单或分析")).padding(.top,2)
            }
            Button(action:show) {
                VStack(alignment:.leading,spacing:5) {
                    HStack(spacing:6) {
                        Text(verbatim:hit.heading).font(.system(size:14,weight:.semibold)).lineLimit(2)
                        if let profile=hit.profile {
                            Text(tr(profile)).font(.caption).foregroundStyle(.secondary).fixedSize()
                        }
                        Spacer(minLength:2)
                        if selected { Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(teal) }
                    }
                    Text(verbatim:hit.id.replacingOccurrences(of:#"^https?://"#,with:"",options:.regularExpression))
                        .font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Text(verbatim:(hit.sherlockSite != nil ? "Sherlock · ":"")+hit.sourceLabel.components(separatedBy:"、").map(tr).joined(separator:localized("、",", "))+"  ·  "+tr(hit.matchLabel))
                        .font(.system(size:11.5)).foregroundStyle(hit.matches ? teal : Color.secondary).lineLimit(1)
                    if multiple && !hit.matchedTerms.isEmpty {
                        Text(verbatim:hit.matchedTerms.joined(separator:"  ·  "))
                            .foregroundStyle(DetectiveTheme.brass).font(.callout.weight(.medium)).lineLimit(1)
                            .help(hit.matchedTerms.joined(separator:"、"))
                    }
                    if !hit.rankReasons.isEmpty && !hit.browserOnly {
                        Text(verbatim:hit.rankReasons.map(tr).joined(separator:" · ")).font(.caption).foregroundStyle(DetectiveTheme.mist).lineLimit(1)
                    }
                    if hit.indirect {Text(tr("临时跳转链接 · 仅预览")).font(.caption).foregroundStyle(.secondary)}
                    if !hit.focus.label.isEmpty {
                        Text(verbatim:hit.focus.label).font(.callout)
                            .foregroundStyle(hit.focus.rejected ? Color.orange:DetectiveTheme.mist)
                            .lineLimit(1).help(hit.focus.label)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help(tr("在右侧预览 ")+hit.url.absoluteString)
                .accessibilityAddTraits(selected ? .isSelected:[])
                .contextMenu {
                    Button(tr("在右侧预览"),action:show)
                    Button(tr("复制网址")) {copyURL(hit.url.absoluteString)}
                    if PreviewURL.permits(hit.url) {Button(tr("在浏览器中打开")) {NSWorkspace.shared.open(hit.url)}}
                }
        }.padding(.horizontal,11).padding(.vertical,12)
            .background(selected ? teal.opacity(0.14) : (hover ? Color.primary.opacity(0.05):.clear),
                        in:RoundedRectangle(cornerRadius:9))
            .onHover {hover=$0}
    }
}

struct SaveResult: View {
    @ObservedObject private var interfaceLanguage=AppLanguage.current
    @ObservedObject var desk: Desk
    let hit: WebHit
    var body: some View {
        let saved = !desk.demo && desk.rows.contains {Coverage.key($0.link) == hit.key}
        Button {
            if saved {desk.reviewList()} else {desk.saveHits([hit])}
        } label: {
            Label(saved ? tr("已加入"):tr("加入清单"),systemImage:saved ? "checkmark":"plus")
                .lineLimit(1).fixedSize()
        }.disabled(desk.busy || hit.indirect || Report.clean(hit.id) == nil)
            .help(saved ? tr("打开我的清单"):tr("保存这条搜索结果的规范化网址 ")+hit.id)
    }
}

struct ResultSummary: View {
    @ObservedObject private var interfaceLanguage=AppLanguage.current
    @ObservedObject var desk: Desk
    let hit: WebHit
    let issue: String?
    let open: () -> Void
    @State private var copied=false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                HStack {
                    Label(issue == nil ? tr("结果预览"):tr("网页未能载入"),systemImage:issue == nil ? "doc.text":"exclamationmark.triangle")
                        .font(.headline).foregroundStyle(.secondary)
                    Spacer()
                    if issue == nil && !desk.guestOnly { SaveResult(desk:desk,hit:hit) }
                }
                if let issue {Text(tr(issue)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
                VStack(alignment:.leading,spacing:9) {
                    Text(verbatim:hit.heading).font(.system(size:25,weight:.semibold))
                        .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                    Text(verbatim:hit.url.absoluteString).font(.callout).foregroundStyle(teal)
                        .lineLimit(3).truncationMode(.middle).textSelection(.enabled)
                }
                if !hit.snippet.isEmpty {
                    Text(verbatim:hit.snippet).font(.system(size:15)).lineSpacing(5)
                        .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                }
                HStack(spacing:10) {
                    if PreviewURL.permits(hit.url) {
                        if !desk.guestOnly {
                        Button {open()} label:{Label(issue == nil ? tr("预览原网页"):tr("重新载入"),systemImage:"globe")}
                            .buttonStyle(.borderedProminent)
                        }
                        Button {NSWorkspace.shared.open(hit.url)} label:{Label(tr("在浏览器打开"),systemImage:"safari")}
                    }
                    Button {copyURL(hit.url.absoluteString);copied=true} label:{
                        Label(copied ? tr("已复制"):tr("复制网址"),systemImage:copied ? "checkmark":"doc.on.doc")
                    }
                }.controlSize(.large)
                Divider()
                if !hit.focus.label.isEmpty {
                    Label(hit.focus.label,systemImage:"text.magnifyingglass")
                        .foregroundStyle(hit.focus.rejected ? Color.orange:teal)
                }
                if let platform=hit.sherlockSite {
                    Label(tr("Sherlock 主页路径匹配  ·  ")+platform,systemImage:"person.text.rectangle").font(.headline)
                }
                if let profile=hit.profile {
                    Label("GitHub "+tr(profile)+(profile=="公开仓库" ? "":tr("主页")),
                          systemImage:profile == "公开仓库" ? "books.vertical":profile == "组织" ? "building.2":"person")
                        .font(.headline)
                }
                ForEach(hit.evidence,id:\.self) { item in
                    HStack(spacing:12) {
                        Text(tr(item.engine.rawValue)).fontWeight(.medium)
                        Text(verbatim:item.term).lineLimit(1).foregroundStyle(.secondary)
                        Spacer()
                        Text(item.engine == .alex ? tr("学术文献"):tr(item.level.label)).foregroundStyle(teal)
                    }
                }
                Text(hit.evidence.isEmpty ? tr("此网址由你直接输入。") : tr("摘要来自搜索服务。同名或名称相似无法证明账号归属。"))
                    .font(.callout).foregroundStyle(.secondary)
            }.padding(32).frame(maxWidth:780,alignment:.leading)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
