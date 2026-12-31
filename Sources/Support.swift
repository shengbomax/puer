import SwiftUI
import Security
import UniformTypeIdentifiers

enum SupportPage:String,Identifiable {
    case update="检查更新",feedback="意见反馈"
    var id:String {rawValue}
}
struct AppRelease: Codable, Equatable {
    let version:String
    let build:Int
    var webAgent:String {"Puer/"+version}
    var label:String {"\(version) (\(build))"}
    var valid:Bool {
        version.range(of:#"^[0-9]{1,6}(\.[0-9]{1,6}){0,3}$"#,options:.regularExpression) != nil && build > 0
    }
    static var current:AppRelease {
        AppRelease(version:Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0",
                   build:Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0)
    }
    func newer(than previous:AppRelease) -> Bool {
        guard valid,previous.valid else {return false}
        let a=version.split(separator:".").compactMap{Int($0)}+[0,0,0,0]
        let b=previous.version.split(separator:".").compactMap{Int($0)}+[0,0,0,0]
        for i in 0..<4 where a[i] != b[i] {return a[i]>b[i]}
        return build > previous.build
    }
}
enum Distribution {
    static func configured(_ key:String)->URL? {
        guard let value=Bundle.main.infoDictionary?[key] as? String,
              let url=URL(string:value),PreviewURL.permits(url),url.query == nil, url.fragment == nil else {return nil}
        return url
    }
}

struct LocalUpgrade: Equatable {
    // Prior updaters require the old internal filename. Keep it only for compatibility.
    static let legacyExecutable = "雾灯查"
    static func validExecutable(_ info:[String:Any]) -> Bool {
        guard let name=info["CFBundleExecutable"] as? String else {return false}
        if name == legacyExecutable {return true}
        return name == "普尔查" && info["CFBundleName"] as? String == name
            && info["CFBundleDisplayName"] as? String == name
    }
    let source:URL
    let release:AppRelease
    let team:String?
    let signature:Data
    static func inspect(_ app:URL) throws -> LocalUpgrade {
        let files=FileManager.default
        guard app.isFileURL,app.pathExtension.lowercased()=="app",
              (try app.resourceValues(forKeys:[.isSymbolicLinkKey])).isSymbolicLink != true,
              let data=files.contents(atPath:app.appendingPathComponent("Contents/Info.plist").path),
              let info=try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
              info["CFBundleIdentifier"] as? String == "app.wudengcha.mac",
              info["CFBundlePackageType"] as? String == "APPL",
              validExecutable(info),
              let version=info["CFBundleShortVersionString"] as? String,
              let raw=info["CFBundleVersion"] as? String,let build=Int(raw) else {
            throw AIError("请选择普尔查应用本体，不能使用快捷方式或其他软件。")
        }
        let release=AppRelease(version:version,build:build)
        guard release.valid else {throw AIError("无法识别版本号。")}
        if let required=info["LSMinimumSystemVersion"] as? String {
            let v=ProcessInfo.processInfo.operatingSystemVersion
            let host="\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
            guard required.compare(host,options:.numeric) != .orderedDescending else {throw AIError("此版本需要 macOS \(required) 或更高版本。")}
        }
        var code:SecStaticCode?
        var dictionary:CFDictionary?
        let flags=SecCSFlags(rawValue:kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(app as CFURL,[],&code)==errSecSuccess,let code,
              SecStaticCodeCheckValidity(code,flags,nil)==errSecSuccess,
              SecCodeCopySigningInformation(code,SecCSFlags(rawValue:kSecCSSigningInformation),&dictionary)==errSecSuccess,
              let infoCode=dictionary as? [String:Any],
              infoCode[kSecCodeInfoIdentifier as String] as? String == "app.wudengcha.mac",
              let signature=infoCode[kSecCodeInfoUnique as String] as? Data else {throw AIError("应用签名无效，不能安装。")}
        return LocalUpgrade(source:app,release:release,team:infoCode[kSecCodeInfoTeamIdentifier as String] as? String,
                            signature:signature)
    }
    func validate(against old:LocalUpgrade) throws {
        guard release.newer(than:old.release) else {throw AIError("所选版本 \(release.label) 不高于当前版本。")}
        guard old.team == nil || team == old.team else {throw AIError("新旧版本的开发团队不一致。")}
    }
    // Atomic, on-volume replacement. No downloaded code is ever auto-launched.
    func install(over app:URL) throws -> URL {
        let files=FileManager.default
        let old=try Self.inspect(app)
        try validate(against:old)
        let base=app.deletingLastPathComponent()
        let holder=base.appendingPathComponent(".puer-update-"+UUID().uuidString,isDirectory:true)
        try files.createDirectory(at:holder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        let copy=holder.appendingPathComponent("普尔查.app")
        var swapped=false
        defer {
            if !swapped {try? files.removeItem(at:holder)}
        }
        try files.copyItem(at:source,to:copy)
        let staged=try Self.inspect(copy)
        guard staged.signature == signature,staged.release==release,staged.team==team,
              try Self.inspect(app)==old else {throw AIError("文件已改变，请重新选择。")}
        // Preserve the installation directory and its keychain binding during
        // a verified upgrade. A new installation has a different directory.
        let current=app.appendingPathComponent("Contents")
        let replacement=copy.appendingPathComponent("Contents")
        guard (try current.resourceValues(forKeys:[.isSymbolicLinkKey])).isSymbolicLink != true,
              (try replacement.resourceValues(forKeys:[.isSymbolicLinkKey])).isSymbolicLink != true,
              renameatx_np(AT_FDCWD,current.path,AT_FDCWD,replacement.path,UInt32(RENAME_SWAP))==0 else {
            throw AIError("不能替换此位置的应用，旧版本保持不变。")
        }
        swapped=true
        do {
            let installed=try Self.inspect(app)
            guard installed.signature == signature else {throw AIError("更新后校验失败。")}
        } catch {
            if renameatx_np(AT_FDCWD,current.path,AT_FDCWD,replacement.path,UInt32(RENAME_SWAP)) == 0 {
                swapped=false
                throw AIError("校验失败，已经恢复旧版本。")
            }
            throw AIError("请从 \(copy.path) 恢复旧版本。")
        }
        let archive=base.appendingPathComponent(".普尔查备份",isDirectory:true)
        let backup=archive.appendingPathComponent("普尔查-\(old.release.version)-\(UUID().uuidString.prefix(8)).app")
        do {
            try files.createDirectory(at:archive,withIntermediateDirectories:true)
            try files.moveItem(at:copy,to:backup)
            try? files.removeItem(at:holder)
            return backup
        } catch {return copy}
    }
}

@MainActor private final class UpdateModel:ObservableObject {
    @Published var offer:PublishedUpdate?
    @Published var selected:LocalUpgrade?
    @Published var backup:URL?
    @Published var message=""
    @Published var action=""
    @Published var progress=0.0
    @Published var ready=false
    private var staged:StagedUpdate?
    private var job:Task<Void,Never>?
    var busy:Bool {!action.isEmpty}
    var downloaded:Bool {staged != nil}
    func stop() {
        job?.cancel()
        job=nil
        action=""
        staged=nil
        selected=nil
    }
    func check() {
        guard !busy,backup==nil else {return}
        stop();offer=nil;ready=false;message="";action="正在检查 GitHub 稳定版…"
        job=Task {
            do {
                let published=try await PublishedUpdate.latest()
                try Task.checkCancellation()
                if published.newer {offer=published}
                else {ready=true;message="当前已是最新版本。"}
            } catch {
                guard !Task.isCancelled else {return}
                message=(error as? AIError)?.message ?? "未能连接 GitHub，请稍后重试。也可以选择本地应用。"
            }
            action="";job=nil
        }
    }
    func download() {
        guard !busy,let offer else {return}
        message="";progress=0;action="正在下载 \(offer.version)"
        job=Task {
            do {
                let data=try await offer.download { [self] value in
                    Task {@MainActor in self.progress=value}
                }
                try Task.checkCancellation()
                action="正在核验安装包与应用签名…"
                let stage=Task.detached(priority:.userInitiated) {
                    try StagedUpdate.unpack(data,from:offer,over:Bundle.main.bundleURL)
                }
                let result=try await withTaskCancellationHandler(operation:{try await stage.value},onCancel:{stage.cancel()})
                try Task.checkCancellation()
                staged=result;selected=result.candidate
            } catch {
                guard !Task.isCancelled else {return}
                message=(error as? AIError)?.message ?? "下载或验证失败，当前应用未变。请重试或打开发布页。"
            }
            action="";job=nil
        }
    }
    func choose() {
        let p=NSOpenPanel()
        p.allowedContentTypes=[.applicationBundle]
        p.allowsMultipleSelection=false;p.canChooseDirectories=false
        guard !busy,p.runModal() == .OK,let url=p.url else {return}
        stop();ready=false
        do {
            let value=try LocalUpgrade.inspect(url)
            try value.validate(against:LocalUpgrade.inspect(Bundle.main.bundleURL))
            selected=value;message=""
        } catch {message=error.localizedDescription}
    }
    func install() {
        guard let selected,!busy,backup==nil else {return}
        do {
            backup=try selected.install(over:Bundle.main.bundleURL)
            stop();message=""
        } catch {
            message=(error as? AIError)?.message ?? "无法替换当前位置的应用。请在可写的「应用程序」目录中安装。"
        }
    }
}

struct UpdateSheet:View {
    var allowRestart=true
    var online=true
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model=UpdateModel()
    @State private var confirm=false
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:14) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:64,height:64)
                VStack(alignment:.leading,spacing:6) {
                    Text(model.backup==nil ? "检查更新":"更新已安装").font(.title2.weight(.semibold))
                    Text("普尔查  \(AppRelease.current.version)  ·  Mac 版").foregroundStyle(DetectiveTheme.mist)
                }
                Spacer()
                if model.ready || model.backup != nil {
                    Image(systemName:"checkmark.seal").font(.title).foregroundStyle(DetectiveTheme.brass)
                }
            }
            Divider()
            if let backup=model.backup {
                Text(allowRestart ? "重新启动普尔查，即可使用新版。":"请先保存清单或报告，退出并重新打开普尔查即可使用新版。")
                Button("显示旧版备份"){NSWorkspace.shared.activateFileViewerSelecting([backup])}
            } else if model.busy {
                HStack(spacing:12) {
                    ProgressView().controlSize(.small)
                    Text(model.action)
                    Spacer()
                    if model.offer != nil {Text(model.progress,format:.percent.precision(.fractionLength(0))).monospacedDigit()}
                }
                if model.offer != nil {ProgressView(value:model.progress)}
            } else if let item=model.selected {
                Text("可以安装普尔查 "+item.release.version).font(.headline)
                if model.downloaded {
                    Label("文件大小、SHA-256、版本与应用签名已核对",systemImage:"checkmark.shield")
                } else {
                    Text(verbatim:item.source.path).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                }
                if item.team==nil {Text("此版本使用临时签名，只能校验完整性，无法验证作者。请确认来源可信。").foregroundStyle(DetectiveTheme.brass)}
            } else if let offer=model.offer {
                Text("发现新版本  "+offer.version).font(.headline)
                Text("Mac 通用版  ·  "+ByteCountFormatter.string(fromByteCount:Int64(offer.size),countStyle:.file)+"  ·  安装前会再次请你确认。")
            }
            if !model.message.isEmpty {
                Text(model.message).fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
            }
            if model.backup==nil {
                Text("只在你主动检查时连接 GitHub。不会发送搜索记录、清单或 AI 设置。")
                    .font(.callout).foregroundStyle(DetectiveTheme.mist).fixedSize(horizontal:false,vertical:true)
                HStack(spacing:18) {
                    Link("GitHub 发布页 ↗",destination:PublishedUpdate.page)
                    Button("选择本地应用…"){model.choose()}.buttonStyle(.link).disabled(model.busy)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(model.busy ? "取消":"关闭"){model.stop();dismiss()}.keyboardShortcut(.cancelAction)
                if model.backup != nil {
                    if allowRestart {Button("重新启动"){restart()}.buttonStyle(.borderedProminent)}
                } else if !model.busy {
                    if model.selected != nil {
                        Button("安装更新…"){confirm=true}.buttonStyle(.borderedProminent)
                    } else if model.offer != nil {
                        Button("下载并校验"){model.download()}.buttonStyle(.borderedProminent)
                    } else {
                        Button("重新检查"){model.check()}
                    }
                }
            }.controlSize(.large)
        }.padding(26).frame(width:510).background(DetectiveTheme.ink).foregroundStyle(DetectiveTheme.paper)
            .environment(\.colorScheme,.dark).tint(DetectiveTheme.brass)
            .onAppear {if online {model.check()}}
            .onDisappear {model.stop()}
            .alert("确认安装普尔查 \(model.selected?.release.version ?? "")？",isPresented:$confirm) {
                Button("取消",role:.cancel){}
                Button("确认安装"){model.install()}
            } message:{Text("将替换 \(Bundle.main.bundlePath)，并保留当前版本的备份。重新打开应用后生效。")}
    }
    private func restart() {
        let configuration=NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance=true
        NSWorkspace.shared.openApplication(at:Bundle.main.bundleURL,configuration:configuration) {app,error in
            DispatchQueue.main.async {
                if error==nil,let app,app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                    NSApp.terminate(nil)
                } else {model.message="请退出后手动重新打开普尔查。"}
            }
        }
    }
}


struct FeedbackDraft {
    var kind="使用建议"
    var content=""
    var system=false
    var valid:Bool {!content.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && content.count<=5000}
    var formatted:String {
        var text="普尔查 · \(kind)\n应用版本  \(AppRelease.current.label)"
        if system {
            let os=ProcessInfo.processInfo.operatingSystemVersion
            text+="\n系统版本  macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        }
        return text+"\n\n"+content.trimmingCharacters(in:.whitespacesAndNewlines)+"\n"
    }
}
struct FeedbackSheet:View {
    @Environment(\.dismiss) private var dismiss
    @Binding var draft:FeedbackDraft
    @State private var note=""
    @State private var preview=false
    private let url=Distribution.configured("PuerFeedbackURL")
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(tr("意见反馈")).font(.title2.bold())
                Spacer()
                Picker(tr("类型"),selection:$draft.kind) {
                    ForEach(["使用建议","功能需求","搜索质量","故障报告"],id:\.self){Text(tr($0))}
                }.frame(width:206).disabled(preview)
            }
            Text(tr("请说明遇到的情况、操作步骤或希望的改进。不要填写密码、密钥或个人隐私。")).foregroundStyle(.secondary)
            if preview {
                ScrollView {Text(verbatim:draft.formatted).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}
                    .frame(height:165)
            } else {
                TextEditor(text:$draft.content).font(.body).padding(7).frame(height:165)
                    .overlay(RoundedRectangle(cornerRadius:7).stroke(Color.secondary.opacity(0.3)))
                    .accessibilityLabel(tr("反馈内容"))
            }
            HStack {
                Toggle(tr("附上 macOS 版本"),isOn:$draft.system).disabled(preview)
                Spacer()
                Text("\(draft.content.count) / 5000").foregroundStyle(draft.content.count>5000 ? Color.orange:Color.secondary)
                Button(preview ? tr("返回编辑"):tr("预览")){preview.toggle()}.buttonStyle(.link)
            }
            Text(tr("文件只含反馈内容、类型和版本信息。不会自动发送，也不包含搜索记录或 AI 报告。"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !note.isEmpty {Text(note).foregroundStyle(teal)}
            Divider()
            HStack {
                Button(tr("关闭")){dismiss()}.keyboardShortcut(.cancelAction)
                Spacer()
                if let url {Link(tr("打开反馈页面"),destination:url)}
                Button("复制反馈"){copyURL(draft.formatted);note="已复制到剪贴板"}.disabled(!draft.valid)
                Button(tr("导出反馈…")){
                    let p=NSSavePanel()
                    p.allowedContentTypes=[.plainText]
                    p.nameFieldStringValue=tr("普尔查反馈-")+draft.kind+".txt"
                    if p.runModal() == .OK,let file=p.url {
                        do {try draft.formatted.write(to:file,atomically:true,encoding:.utf8);note=tr("已导出到 ")+file.lastPathComponent}
                        catch {note=tr("无法写入，请选择其他目录。")}
                    }
                }.buttonStyle(.borderedProminent).disabled(!draft.valid)
            }.controlSize(.large)
        }.padding(26).frame(width:535).tint(teal)
    }
}
