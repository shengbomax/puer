import SwiftUI
import AppKit
import UniformTypeIdentifiers

let teal=Color(nsColor:NSColor(name:nil){ a in
    a.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(red:0.877,green:0.755,blue:0.539,alpha:1):NSColor(red:0.015,green:0.40,blue:0.40,alpha:1)
})
extension Kind {
    var tint:Color {
        switch self {case .all,.found:return teal;case .absent:return .secondary;case .web,.local:return .blue;case .other:return .secondary;case .conflict:return Color(nsColor:NSColor(name:nil){$0.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? .systemOrange:NSColor(red:0.65,green:0.25,blue:0.015,alpha:1)})}
    }
}

func companionPython() -> URL? {
    // Optional development replay. A standalone build never auto-runs a neighbouring executable.
    guard ProcessInfo.processInfo.environment["WUDENGCHA_DEVELOPER_SHERLOCK"]=="1" else {return nil}
    let root=Bundle.main.bundleURL.resolvingSymlinksInPath().deletingLastPathComponent()
    guard ["outputs",".build"].contains(root.lastPathComponent) else {return nil}
    let target=root.deletingLastPathComponent().appendingPathComponent("work/sherlock312/bin/python")
    return FileManager.default.isExecutableFile(atPath:target.path) ? target:nil
}
func runEngine()->[Entry] {
    let proc=Process(),pipe=Pipe()
    guard let cwd=companionPython() else {
        // The standalone installation verifies the bundled Sherlock report and
        // matcher without locating, installing or executing third-party tools.
        guard let url=Bundle.main.url(forResource:"sample",withExtension:"csv"),
              SherlockIndex.match(URL(string:"https://github.com/sample")!,term:"sample") == "GitHub"
        else {return []}
        return Batch.files([url]).rows
    }
    guard let script=Bundle.main.url(forResource:"offline",withExtension:"py") else{return []}
    proc.executableURL=cwd
    proc.arguments=["-IB",script.path]
    proc.currentDirectoryURL=FileManager.default.temporaryDirectory
    proc.standardOutput=pipe
    proc.standardError=FileHandle.nullDevice
    proc.standardInput=FileHandle.nullDevice
    do {try proc.run()} catch {return []}
    let data=pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    return proc.terminationStatus == 0 ? Report.read(String(decoding:data,as:UTF8.self)):[]
}
final class Desk:ObservableObject {
    weak var accounts:PuerAccounts?
    @Published var accountLabel=""
    @Published var accountUnread=0
    @Published var accountExpired=false
    var guestOnly:Bool {AccountBuild.active && accountLabel.isEmpty}
    var stopWorkspace:(()->Void)?
    var hasTemporaryWork:(()->Bool)?
    @Published var rows=[Entry]()
    @Published var query=""
    @Published var kind=Kind.all
    @Published var review:Review?
    @Published var dragging=false
    @Published var busy=false
    @Published var demo=false
    @Published var title="账号清单"
    @Published var message=""
    @Published var error=""
    @Published var web=true
    @Published var focusRequest=0
    @Published var filterRequest=0
    func focusWeb() { web=true; focusRequest += 1 }
    func reviewList() { if !guestOnly {web=false} }
    func saveHits(_ hits: [WebHit]) {
        guard !guestOnly,!busy, !hits.isEmpty else {return}
        ingest(WebHit.batch(hits))
    }
    @Published var paste=false
    @Published var help=false
    @Published var guideTopic = GuideTopic.intro
    @Published var input=""
    @Published var dirty=false
    @Published var origin:Origin?
    @Published var detail:Entry?
    @Published var library=false
    @Published var lastMark:(UUID,Review)?
    func example() {
        guard !guestOnly,!busy,canReplace() else {return}
        web=false;reset();lastMark=nil;dirty=false;demo=true
        rows=Batch.sample()
        title="合并示例"
        message="14 条模拟输入，合并为 \(rows.count) 条记录"
    }
    var visible:[Entry] {
        let q=query.trimmingCharacters(in:.whitespacesAndNewlines)
        return rows.filter { r in
            (kind == .all || kind == r.kind) && (review == nil || r.review == review) &&
            (origin.map{r.matches($0)} ?? true) &&
            (q.isEmpty || [r.name,r.user,r.link,r.site.category,r.summary].contains{$0.localizedCaseInsensitiveContains(q)})
        }
    }
    func reset() {query="";kind = .all;review=nil;origin=nil}
    func canReplace()->Bool {
        if !dirty {return true}
        let alert=NSAlert()
        alert.messageText=tr("有尚未导出的记录或标记")
        alert.informativeText=tr("可以保存为 CSV，下次导入即可继续核对。")
        alert.addButton(withTitle:tr("保存清单…"))
        alert.addButton(withTitle:tr("取消")).keyEquivalent="\u{1b}"
        alert.addButton(withTitle:tr("放弃更改")).hasDestructiveAction=true
        switch alert.runModal(){
        case .alertFirstButtonReturn:export(true);return !dirty
        case .alertThirdButtonReturn:return true
        default:return false
        }
    }
    func clear(){
        guard !busy,canReplace() else{return}
        rows=[];lastMark=nil;reset();dirty=false;demo=false;title="账号清单";message=tr("已新建空白清单")
    }
    func ingest(_ batch:Batch) {
        guard !guestOnly else{return}
        let notices=batch.failures.prefix(5).joined(separator:"\n")
        guard !batch.rows.isEmpty else {
            message=tr("未更改当前清单")
            error=notices.isEmpty ? tr("没有找到可以导入的记录。"):notices
            return
        }
        let sample=batch.rows.allSatisfy(\.isSample)
        if !sample && batch.rows.contains(where:\.isSample) {error=tr("示例和实际资料请分开导入，当前清单未改变。");message=tr("未导入");return}
        if sample && !demo && !rows.isEmpty {error=tr("示例不会追加到实际清单。请先保存并新建清单。");message=tr("未导入");return}
        if demo && !canReplace() {message=tr("已取消导入");return}
        let result=batch.merged(with:demo ? []:rows)
        let changed=demo || rows.count != result.list.count || zip(rows,result.list).contains { a,b in
            a.evidence != b.evidence || a.review != b.review || a.user != b.user || a.name != b.name
        }
        reset(); lastMark=nil;rows=result.list;demo=sample;title=sample ? "示例报告":"账号清单"
        dirty=(!sample && changed) || (!sample && dirty)
        message="新增 \(result.added) 条，合并 \(result.combined) 条，跳过 \(result.rejected) 条"

        if !notices.isEmpty {error="以下文件未导入（共 \(batch.failures.count) 份）\n"+notices}
    }
    func loadFile() {
        guard !guestOnly,!busy else{return}
        let p=NSOpenPanel()
        p.allowsMultipleSelection=true
        p.allowedContentTypes=[.commaSeparatedText,.plainText,.html,.json]+["ndjson","jsonl"].compactMap{UTType(filenameExtension:$0)}
        p.message=tr("可多选 CSV、TXT、JSON、NDJSON、JSONL 或 HTML 书签。单个文件上限 10 MB，每批 40 MB。")
        guard p.runModal() == .OK else{return}
        loadURLs(p.urls)
    }
    func loadURLs(_ urls:[URL]) {
        guard !guestOnly,!busy,!urls.isEmpty,urls.allSatisfy({$0.isFileURL}) else{return}
        let allowed=["json","jsonl","ndjson","csv","txt","html","htm"]
        guard urls.allSatisfy({allowed.contains($0.pathExtension.lowercased())}) else {error=tr("请只选择 CSV、TXT、JSON、NDJSON、JSONL 或 HTML 文件。");return}
        busy=true;message="正在本机读取 \(urls.count) 份文件…"
        DispatchQueue.global(qos:.userInitiated).async {
            let batch=Batch.files(urls)
            DispatchQueue.main.async {self.busy=false;self.ingest(batch);self.web=false}
        }
    }
    func run() {
        guard !guestOnly,!busy else{return}
        busy=true;message=tr("正在核对 Sherlock 报告、网址模板和合并结果…")
        DispatchQueue.global(qos:.userInitiated).async {
            let data=runEngine()
            let example=Batch.sample()
            let ok=data.count==8 && data.filter{$0.kind == .found}.count==5 && example.count==8 && example.contains{$0.kind == .conflict} && Index.catalog["github.com"]?.origins.contains(.wmn)==true
            DispatchQueue.main.async {
                self.busy=false
                if !ok {self.message="";self.error=tr("本机测试未通过。请检查应用资源。报告整理功能可独立运行。")}
                else {
                    self.message=tr("测试通过 · 14 条模拟输入合并为 8 条，发现 1 处冲突")
                    if self.rows.isEmpty {self.example();self.message=companionPython() == nil ? tr("内置报告与匹配测试通过 · 已打开合并示例"):tr("Sherlock 离线测试通过 · 已打开合并示例")}
                }
            }
        }
    }
    func export(_ all:Bool) {
        guard !guestOnly else {return}
        let list=all ? rows:visible
        guard !list.isEmpty else{return}
        let p=NSSavePanel()
        p.allowedContentTypes=[.commaSeparatedText];p.nameFieldStringValue=demo ? "普尔查-示例.csv":"普尔查-账号清单.csv"
        p.message="导出 \(list.count) 条记录，包含链接和核对标记。"
        if p.runModal() == .OK,let url=p.url {
            do {try Report.csv(list).write(to:url,atomically:true,encoding:.utf8)
                if list.count==rows.count {dirty=false;lastMark=nil}
                message="已导出 \(list.count) 条记录"
            } catch {self.error=tr("无法保存文件，请换一个文件夹重试。")}
        }
    }
    func mark(_ id:UUID,_ review:Review) {
        if let i=rows.firstIndex(where:{$0.id==id}),rows[i].review != review {
            lastMark=(id,rows[i].review)
            rows[i].review=review;dirty=true;message=tr("已标记为“")+tr(review.rawValue)+"”"
        }
    }
    func undoMark() {
        guard let (id,previous)=lastMark,let i=rows.firstIndex(where:{$0.id==id}) else{return}
        rows[i].review=previous;dirty=true;lastMark=nil;message=tr("已撤销上次标记")
    }
}

struct MainView:View {
    @ObservedObject var d:Desk
    @ObservedObject private var language=AppLanguage.current
    @FocusState var searching:Bool
    @StateObject private var model = SearchModel()
    var body:some View {
        ZStack {
            SearchBrowser(desk:d, model:model)
                .opacity(d.web ? 1 : 0).allowsHitTesting(d.web).accessibilityHidden(!d.web)
            if !d.web && !d.guestOnly { localList }
        }.frame(minWidth:950,minHeight:640).tint(teal)
        .environment(\.locale,language.locale)
        .overlay {if d.dragging {RoundedRectangle(cornerRadius:12).stroke(teal,lineWidth:3).padding(5).allowsHitTesting(false)}}
        .dropDestination(for:URL.self) {urls,_ in
            guard !d.guestOnly,!d.busy,!urls.isEmpty,urls.allSatisfy({$0.isFileURL}) else{return false}
            d.loadURLs(urls);return true
        } isTargeted:{d.dragging = !d.guestOnly && $0}
        .sheet(isPresented:$d.paste){pastePanel}
        .sheet(isPresented:$d.help){UserGuide(d:d)}
        .sheet(item:$d.detail){r in Details(r:r,d:d)}
        .sheet(isPresented:$d.library){Library(d:d)}
        .alert(tr("提示"),isPresented:Binding(get:{!d.error.isEmpty},set:{if !$0 {d.error=""}})){Button(tr("好")){d.error=""}} message:{Text(d.error)}
        .onChange(of:d.filterRequest) { _,_ in DispatchQueue.main.async {searching=true} }
    }
    var localList:some View {
        HStack(spacing:0){
            side
            Divider()
            VStack(spacing:0) {
                if d.rows.isEmpty {Welcome(d:d)} else {header;list}
                Divider()
                HStack(spacing:8) {
                    if d.busy {ProgressView().controlSize(.small)}
                    Text(d.message.isEmpty ? tr("文件在本机处理，不自动保存。") : d.message).lineLimit(1)
                    if d.lastMark != nil {Button(tr("撤销标记")){d.undoMark()}.buttonStyle(.link).disabled(d.busy)}
                    Spacer()
                    if d.dirty {Button(tr("保存清单  ⌘S")){d.export(true)}.buttonStyle(.link).disabled(d.busy)}
                    if !d.rows.isEmpty {Text(localized("\(d.visible.count) / \(d.rows.count) 条","\(d.visible.count) / \(d.rows.count) items")).monospacedDigit()}
                }.font(.callout).foregroundStyle(.secondary).padding(.horizontal,24).frame(height:40)
            }.background(Color(nsColor:.controlBackgroundColor))
        }
    }
    var side:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack(spacing:8){
                Image(nsImage:NSApplication.shared.applicationIconImage).resizable().frame(width:43,height:43)
                VStack(alignment:.leading,spacing:2){
                    Text(tr("普尔查")).font(.system(size:20,weight:.bold)).tracking(2)
                    Text(tr("账号资料整理")).foregroundStyle(.secondary).font(.callout)
                }
            }.padding(.top,20).padding(.bottom,24)
            Button {d.focusWeb()} label:{
                Label(tr("返回搜索"),systemImage:"arrow.left").frame(maxWidth:.infinity,alignment:.leading)
            }.controlSize(.large).buttonStyle(.borderedProminent).disabled(d.busy).padding(.bottom,10)
            if d.rows.isEmpty {
                Text(tr("快捷操作")).font(.callout.weight(.medium)).foregroundStyle(.secondary).padding(.leading,12).padding(.bottom,5)
                ForEach([("folder",tr("导入文件"),"⌘O"),("doc.on.clipboard",tr("粘贴链接"),"⇧⌘V"),("rectangle.stack",tr("查看示例"),"")],id:\.1){icon,title,key in
                    Button {
                        switch icon {
                        case "folder": d.loadFile()
                        case "doc.on.clipboard": d.input=""; d.paste=true
                        default:d.example()
                        }
                    } label:{
                        HStack(spacing:10){Image(systemName:icon).foregroundStyle(teal).frame(width:17);Text(title);Spacer();Text(key).foregroundStyle(.secondary).font(.callout)}
                            .padding(.horizontal,12).frame(height:36).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(d.busy)
                }
            } else {
            Text(tr("按结果筛选")).font(.callout.weight(.medium)).foregroundStyle(.secondary).padding(.leading,12).padding(.bottom,5)
            ForEach(Kind.allCases,id:\.self){ k in
                let chosen=d.kind==k
                Button {if k == .all {d.reset()} else {d.kind=k}} label:{
                    HStack(spacing:10){
                        Image(systemName:k.symbol).frame(width:17).foregroundStyle(chosen ? teal:Color.secondary)
                        Text(tr(k.rawValue)).fontWeight(chosen ? .semibold:.regular)
                        Spacer()
                        Text("\(k == .all ? d.rows.count : d.rows.filter{$0.kind==k}.count)").monospacedDigit().foregroundStyle(chosen ? teal:Color.secondary)
                    }.padding(.horizontal,12).frame(height:36).background(chosen ? teal.opacity(0.13):Color.clear,in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            }
            Spacer()
            if !d.rows.isEmpty {
                Button {d.clear()} label:{Label(tr("新建清单"),systemImage:"square.and.pencil").frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())}.buttonStyle(.plain).padding(10).disabled(d.busy)
            }
            Button {d.library=true} label:{Label(tr("项目概览"),systemImage:"square.grid.2x2").frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())}.buttonStyle(.plain).padding(10)
            Button {d.run()} label:{Label(tr("运行离线测试"),systemImage:"play.circle").frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())}.buttonStyle(.plain).padding(10).disabled(d.busy)
            Button {d.openGuide(.intro)} label:{Label(tr("介绍与使用指南"),systemImage:"questionmark.circle").frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())}.buttonStyle(.plain).padding(10)
            Divider().padding(.vertical,8)
            Label(tr("清单保存在本机内存"),systemImage:"lock.fill").font(.callout).foregroundStyle(.secondary).padding(.leading,10).padding(.bottom,18)
        }.padding(.horizontal,14).frame(width:205).background(Color(nsColor:.windowBackgroundColor))
    }
    var header:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:10) {
                Text(tr(d.title)).font(.system(size:24,weight:.bold)).lineLimit(1).truncationMode(.middle).help(tr(d.title))
                Spacer()
                Group {
                    Button {d.input="";d.paste=true} label:{Label(tr("粘贴链接"),systemImage:"doc.on.clipboard")}
                    Menu {
                        Button(tr("保存全部记录…")){d.export(true)}
                        Button(tr("仅导出筛选结果")){d.export(false)}.disabled(d.visible.isEmpty)
                    } label:{Label(tr("保存"),systemImage:"square.and.arrow.up")}.fixedSize().disabled(d.rows.isEmpty)
                    Button {d.loadFile()} label:{Label(tr("导入文件"),systemImage:"folder")}.buttonStyle(.borderedProminent)
                }.controlSize(.large).disabled(d.busy)
            }
            Text(d.demo ? tr("虚构示例 · 点击平台查看合并依据。拖入自己的文件即可替换示例。") : tr("拖入文件可继续追加，点击平台查看来源和分类。")).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:14){
                HStack(spacing:8) {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField(tr("筛选本地平台、用户名或网址"),text:$d.query).textFieldStyle(.plain).focused($searching)
                    if !d.query.isEmpty {Button{d.query=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}.buttonStyle(.plain)}
                }.padding(.horizontal,11).frame(height:34).background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:8))
                Picker(tr("关联项目"),selection:$d.origin) {
                    Text(tr("全部项目")).tag(nil as Origin?)
                    ForEach(Origin.tools + SearchEngine.allCases.map(\.origin),id:\.self){o in Text(tr(o.rawValue)).tag(Optional(o))}
                }.labelsHidden().frame(width:157).controlSize(.large).help(tr("按报告来源或匹配的本地目录筛选"))
                Picker(tr("核对标记"),selection:$d.review) {
                    Text(tr("全部标记")).tag(nil as Review?)
                    ForEach(Review.allCases,id:\.self){r in Text(tr(r.rawValue)).tag(Optional(r))}
                }.labelsHidden().frame(width:122).controlSize(.large)
            }.padding(.top,6)
        }.padding(.horizontal,26).padding(.top,23).padding(.bottom,18)
    }
    var list:some View {
        let shown=d.visible
        return VStack(spacing:0){
            HStack(spacing:14){
                Text(tr("平台 / 链接")).frame(maxWidth:.infinity,alignment:.leading)
                Text(tr("用户名 / 资料来源")).frame(width:158,alignment:.leading)
                Text(tr("结果")).frame(width:92,alignment:.leading)
                Text(tr("核对标记")).frame(width:103,alignment:.leading)
                Color.clear.frame(width:22,height:1)
            }.font(.callout.weight(.medium)).foregroundStyle(.secondary).padding(.horizontal,26).frame(height:33).background(Color.primary.opacity(0.035))
            Divider()
            if shown.isEmpty {
                VStack(spacing:12){
                    Image(systemName:"magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                    Text(d.rows.isEmpty ? tr("从已有报告或主页链接开始"):tr("没有符合条件的记录")).font(.headline)
                    if d.rows.isEmpty {Button(tr("导入文件")){d.loadFile()}.buttonStyle(.borderedProminent).disabled(d.busy)}
                    else {Button(tr("清除筛选")){d.reset()}}
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView{
                    LazyVStack(spacing:0){
                        ForEach(shown) {r in
                            EntryView(r:r,d:d)
                            Divider().padding(.leading,26)
                        }
                    }
                }
            }
        }
    }
    var pastePanel:some View {
        VStack(alignment:.leading,spacing:15){
            Text(tr("粘贴主页链接")).font(.title2.bold())
            Text(tr("每行一个 http 或 https 网址。仅保留常用账号标识参数。")).foregroundStyle(.secondary)
            TextEditor(text:$d.input).font(.body).padding(6).frame(height:163).overlay(RoundedRectangle(cornerRadius:6).stroke(.secondary.opacity(0.35)))
            HStack{
                Text(tr("仅粘贴公开主页地址。")).foregroundStyle(.secondary)
                Spacer()
                Button(tr("取消")){d.paste=false;d.input=""}.keyboardShortcut(.cancelAction)
                Button(tr("整理链接")){
                    var data=Batch();data.parse(d.input)
                    if data.rows.isEmpty {
                        let a=NSAlert()
                        a.messageText=tr("没有识别到有效链接")
                        a.informativeText=tr("请输入以 https:// 或 http:// 开头的主页网址。")
                        a.runModal()
                        return
                    }
                    d.paste=false;d.input=""
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.25) {d.ingest(data); d.web=false}
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(d.input.isEmpty || d.input.utf8.count>1000000)
            }
        }.padding(26).frame(width:535)
    }
}
struct EntryView:View {
    let r:Entry
    @ObservedObject var d:Desk
    var body:some View {
        HStack(spacing:14) {
            Button {d.detail=r} label:{ HStack(spacing:11) {
                Text(String(r.name.prefix(1)).uppercased()).font(.system(size:15,weight:.semibold,design:.rounded)).foregroundStyle(teal).frame(width:33,height:33).background(teal.opacity(0.09),in:RoundedRectangle(cornerRadius:9))
                VStack(alignment:.leading,spacing:3){
                    HStack(spacing:7) {Text(r.name).font(.body.weight(.medium)).lineLimit(1);Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.tertiary)}
                    Text(r.link.replacingOccurrences(of:#"^https?://"#,with:"",options:.regularExpression)).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())}.buttonStyle(.plain).help(tr("查看来源与明细 · ")+r.link).disabled(d.busy)
            VStack(alignment:.leading,spacing:3) {
                Text(r.user.isEmpty ? "—":r.user).lineLimit(1).truncationMode(.middle)
                Text(r.origins.count>2 ? localized("\(r.origins[0].rawValue) 等 \(r.origins.count) 个来源","\(tr(r.origins[0].rawValue)) + \(r.origins.count-1) more"):r.summary).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }.frame(width:158,alignment:.leading).help(r.summary)
            HStack(spacing:5) {Image(systemName:r.kind.symbol);Text(tr(r.kind.rawValue))}.foregroundStyle(r.kind.tint).frame(width:92,alignment:.leading)
            Menu {
                ForEach(Review.allCases,id:\.self){v in Button(tr(v.rawValue)){d.mark(r.id,v)}}
            } label:{Text(tr(r.review.rawValue))}.frame(width:103).disabled(d.busy)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(r.link,forType:.string)
                d.message="已复制 \(r.name) 的链接"
            } label:{Image(systemName:"doc.on.doc").frame(width:22,height:26).foregroundStyle(.secondary)}.buttonStyle(.plain).help(tr("复制链接")).accessibilityLabel(tr("复制链接"))
        }.padding(.horizontal,26).frame(height:59)
    }
}

@main
@MainActor
final class Delegate:NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window:NSWindow!
    var model:Desk!
    var accounts:PuerAccounts?
    private static var backgroundAccountTest:Bool {
        (CommandLine.arguments.contains("--verify") ||
            (AccountBuild.active && CommandLine.arguments.contains("--verify-accounts"))) &&
            CommandLine.arguments.contains("--background-check")
    }
    static func main() {
        let app=NSApplication.shared
        let delegate=Delegate()
        app.delegate=delegate
        app.setActivationPolicy(backgroundAccountTest ? .accessory:.regular)
        withExtendedLifetime(delegate){app.run()}
    }
    var available:Bool {accounts?.signingIn != true && window.attachedSheet == nil && !model.busy && !model.paste && !model.help && !model.library && model.detail==nil}
    @objc func navigate(_ sender:NSMenuItem) {
        guard available,let action=sender.representedObject as? String else {return}
        guard !model.guestOnly || ["next","prev","forward","back","home"].contains(action) else{return}
        if !model.web {model.web=true}
        NotificationCenter.default.post(name:Notification.Name("WudengchaNavigate"),object:action)
    }
    func command(_ menu:NSMenu,_ title:String,_ name:String,_ key:String="",_ flags:NSEvent.ModifierFlags = .command) {
        let item=menu.addItem(withTitle:title,action:#selector(navigate(_:)),keyEquivalent:key)
        item.representedObject=name;item.target=self;item.keyEquivalentModifierMask=flags
    }
    @objc func showAccount(){if available {accounts?.present()}}
    @objc func webSearch(){if available {model.focusWeb()}}
    private var fullAccess:Bool {available && !model.guestOnly}
    @objc func pasteLinks(){if fullAccess {model.input="";model.paste=true}}
    @objc func showGuide(){if fullAccess {model.openGuide(.intro)}}
    @objc func showStart(){if fullAccess {model.openGuide(.start)}}
    @objc func showShortcuts(){if fullAccess {model.openGuide(.keys)}}
    @objc func importFile(){if fullAccess {model.loadFile()}}
    @objc func newList(){if fullAccess {model.reviewList();model.clear()}}
    @objc func saveAll(){if fullAccess && !model.rows.isEmpty {model.export(true)}}
    @objc func search(){if fullAccess {model.reviewList();model.filterRequest += 1}}
    func setLanguage(_ code:String) {
        AppLanguage.current.set(code)
    }
    func installMenu(){
        let limited=AccountBuild.active && model?.guestOnly != false
        let main=NSMenu()
        let appMenu=NSMenu()
        if !limited {
        appMenu.addItem(withTitle:"关于普尔查",action:#selector(showGuide),keyEquivalent:"").target=self
        command(appMenu,"AI 连接…","settings",",")
        command(appMenu,"检索与隐私…","sources")
        }
        if AccountBuild.active {
            appMenu.addItem(withTitle:"普尔查账号…",action:#selector(showAccount),keyEquivalent:"u").target=self
        } else {command(appMenu,"检查更新…","update","u")}
        if AccountBuild.cloud && !limited {command(appMenu,"检查更新…","update")}
        if !limited {command(appMenu,"意见反馈…","feedback")}
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"隐藏 普尔查",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        appMenu.addItem(withTitle:"退出 普尔查",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        main.addItem(withTitle:"普尔查",action:nil,keyEquivalent:"").submenu=appMenu
        if !limited {
        let file=NSMenu(title:"文件")
        file.addItem(withTitle:"新建清单",action:#selector(newList),keyEquivalent:"n").target=self
        file.addItem(withTitle:"导入文件…",action:#selector(importFile),keyEquivalent:"o").target=self
        let paste=file.addItem(withTitle:"粘贴链接…",action:#selector(pasteLinks),keyEquivalent:"v")
        paste.keyEquivalentModifierMask=[.command,.shift]
        paste.target=self
        file.addItem(withTitle:"保存全部记录…",action:#selector(saveAll),keyEquivalent:"s").target=self
        main.addItem(withTitle:"文件",action:nil,keyEquivalent:"").submenu=file
        }
        let edit=NSMenu(title:"编辑")
        edit.addItem(withTitle:"聚焦搜索栏",action:#selector(webSearch),keyEquivalent:"l").target=self
        if !limited {command(edit,"编辑 AI 辅助搜索","direction","l",[.command,.shift])}
        let web=edit.addItem(withTitle:"联网搜索",action:#selector(webSearch),keyEquivalent:"f")
        web.keyEquivalentModifierMask=[.command,.shift]
        web.target=self
        if !limited {edit.addItem(withTitle:"搜索记录",action:#selector(search),keyEquivalent:"f").target=self}
        edit.addItem(.separator())
        for (name,sel,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle:name,action:NSSelectorFromString(sel),keyEquivalent:key)
        }
        main.addItem(withTitle:"编辑",action:nil,keyEquivalent:"").submenu=edit
        let navigation=NSMenu(title:"浏览")
        command(navigation,"搜索首页","home","h",[.command,.shift])
        command(navigation,"上次搜索","back","[")
        command(navigation,"下次搜索","forward","]")
        navigation.addItem(.separator())
        command(navigation,"上一个结果","prev",String(UnicodeScalar(NSUpArrowFunctionKey)!),.option)
        command(navigation,"下一个结果","next",String(UnicodeScalar(NSDownArrowFunctionKey)!),.option)
        if !limited {
            command(navigation,"研究工作台…","research","p",[.command,.shift])
            command(navigation,"摘要速览…","report","r",[.command,.shift])
        }
        main.addItem(withTitle:"浏览",action:nil,keyEquivalent:"").submenu=navigation
        let w=NSMenu(title:"窗口")
        w.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        w.addItem(withTitle:"关闭",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        main.addItem(withTitle:"窗口",action:nil,keyEquivalent:"").submenu=w
        if !limited {
        let guide=NSMenu(title:"帮助")
        let manual=guide.addItem(withTitle:"普尔查使用指南",action:#selector(showGuide),keyEquivalent:"/")
        manual.target=self
        manual.keyEquivalentModifierMask=[.command]
        guide.addItem(withTitle:"快速上手",action:#selector(showStart),keyEquivalent:"").target=self
        guide.addItem(withTitle:"快捷键",action:#selector(showShortcuts),keyEquivalent:"").target=self
        main.addItem(withTitle:"帮助",action:nil,keyEquivalent:"").submenu=guide
        NSApp.helpMenu=guide
        } else {NSApp.helpMenu=nil}
        AppLanguage.current.translateMenu(main)
        NSApp.mainMenu=main
    }
    func applicationDidFinishLaunching(_ note:Notification){
        AppLanguage.current.changed = { [weak self] in
            guard let self else{return}
            self.installMenu()
            self.window.title=AccountBuild.title(guest:self.accounts?.signingIn==false && self.model.guestOnly)
        }
        installMenu()
        model=Desk()
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1190,height:760),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.appearance=NSAppearance(named:.darkAqua)
        window.backgroundColor=NSColor(DetectiveTheme.ink)
        window.title="普尔查"
        window.delegate=self
        if AccountBuild.active {
            let qa=CommandLine.arguments.contains("--verify-accounts")
            let root=qa ? FileManager.default.temporaryDirectory.appendingPathComponent("PuerAccountQA-"+UUID().uuidString):AccountBuild.root
            let service=PuerAccounts(owner:self,root:root)
            accounts=service
            service.showLogin()
            if qa {Task { @MainActor in if AccountBuild.cloud {await verifyCloudWindow(self,directory:root)} else {await verifyAccountWindow(self,directory:root)} }}
        } else {
            window.contentView=NSHostingView(rootView:MainView(d:model))
        }
        window.setContentSize(NSSize(width:1190,height:760))
        window.contentMinSize=NSSize(width:950,height:640)
        window.center()
        if Self.backgroundAccountTest || CommandLine.arguments.contains("--verify") {
            window.alphaValue=0
            window.orderBack(nil)
        } else {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps:true)
        }
        if CommandLine.arguments.contains("--verify") {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.7){Task { @MainActor in await checkSearchState(); await checkDirectedSearch(); await checkWudengcha(); checkCoverage(); self.verify() }}
        }
    }
    func verify(){
        let view=window.contentView!
        func capture(_ name:String) {
            view.layoutSubtreeIfNeeded()
            let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:FileManager.default.temporaryDirectory.appendingPathComponent("Wudengcha-"+String(ProcessInfo.processInfo.processIdentifier)+"-"+name+".png"))
        }
        print("OK offline engine mode:",companionPython() == nil ? "standalone report and templates":"Sherlock 0.16.2 CLI")
        capture("preview")
        model.example()
        let engine=runEngine()
        guard engine.count==8,engine.filter({$0.kind == .found}).count==5,model.rows.count==8 else {print("engine failed");exit(2)}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.4){[self] in
        capture("demo")
        runChecks(model)
        checkGuide()
        checkWebSearch()
        checkBrowserRelease()
        window.setContentSize(NSSize(width:950,height:640))
        window.appearance=NSAppearance(named:.darkAqua)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
            capture("small")
            print("PID",ProcessInfo.processInfo.processIdentifier)
            print("PASS engine 5/8, CSV export + review round trip, filters, bookmarks, text, dedup, invalid input, URL cleanup")
            exit(0)
        }
        }
    }
    func applicationWillTerminate(_ notification:Notification){accounts?.stop()}
    func windowShouldClose(_ sender:NSWindow)->Bool {
        if !model.canReplace(){return false}
        model.dirty=false
        return true
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        model.canReplace() ? .terminateNow : .terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
}
