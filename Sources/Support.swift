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
    struct Manifest: Decodable {
        let release:AppRelease
        let page:URL
        let notes:String
    }
    static func check(_ address:URL) async throws -> Manifest {
        guard PreviewURL.permits(address) else {throw AIError("更新地址无效。")}
        let config=URLSessionConfiguration.ephemeral
        config.urlCache=nil;config.urlCredentialStorage=nil;config.httpCookieStorage=nil
        config.timeoutIntervalForResource=16
        let session=URLSession(configuration:config,delegate:NoRedirect(),delegateQueue:nil)
        defer {session.invalidateAndCancel()}
        let (stream,response)=try await session.bytes(from:address)
        guard (response as? HTTPURLResponse)?.statusCode==200 else {throw AIError("无法连接到更新服务。")}
        var body=Data()
        for try await byte in stream {
            if body.count>=64_000 {throw AIError("版本清单过大。")}
            body.append(byte)
        }
        let value=try JSONDecoder().decode(Manifest.self,from:body)
        guard value.release.valid,PreviewURL.permits(value.page),value.notes.count<4000 else {
            throw AIError("版本清单无效。")
        }
        return value
    }
}

struct LocalUpgrade: Equatable {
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
              info["CFBundleExecutable"] as? String == "雾灯查",
              let version=info["CFBundleShortVersionString"] as? String,
              let raw=info["CFBundleVersion"] as? String,let build=Int(raw) else {
            throw AIError("请选择雾灯查应用本体，不能使用快捷方式或其他软件。")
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
        let holder=base.appendingPathComponent(".wudengcha-update-"+UUID().uuidString,isDirectory:true)
        try files.createDirectory(at:holder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        let copy=holder.appendingPathComponent("雾灯查.app")
        var swapped=false
        defer {
            if !swapped {try? files.removeItem(at:holder)}
        }
        try files.copyItem(at:source,to:copy)
        let staged=try Self.inspect(copy)
        guard staged.signature == signature,staged.release==release,staged.team==team,
              try Self.inspect(app)==old else {throw AIError("文件已改变，请重新选择。")}
        guard renameatx_np(AT_FDCWD,app.path,AT_FDCWD,copy.path,UInt32(RENAME_SWAP))==0 else {
            throw AIError("不能替换此位置的应用，旧版本保持不变。")
        }
        swapped=true
        do {
            let installed=try Self.inspect(app)
            guard installed.signature == signature else {throw AIError("更新后校验失败。")}
        } catch {
            if renameatx_np(AT_FDCWD,app.path,AT_FDCWD,copy.path,UInt32(RENAME_SWAP)) == 0 {
                swapped=false
                throw AIError("校验失败，已经恢复旧版本。")
            }
            throw AIError("请从 \(copy.path) 恢复旧版本。")
        }
        let archive=base.appendingPathComponent(".雾灯查备份",isDirectory:true)
        let backup=archive.appendingPathComponent("雾灯查-\(old.release.version)-\(UUID().uuidString.prefix(8)).app")
        do {
            try files.createDirectory(at:archive,withIntermediateDirectories:true)
            try files.moveItem(at:copy,to:backup)
            try? files.removeItem(at:holder)
            return backup
        } catch {return copy}
    }
}

struct UpdateSheet:View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected:LocalUpgrade?
    @State private var note=""
    @State private var confirm=false
    @State private var backup:URL?
    @State private var offer: Distribution.Manifest?
    @State private var checking=false
    private let remote=Distribution.configured("WudengchaUpdateManifest")
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack(spacing:12) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:62,height:62)
                VStack(alignment:.leading,spacing:4) {
                    Text("检查更新").font(.title2.bold())
                    Text("雾灯查  \(AppRelease.current.label)").foregroundStyle(.secondary)
                }
            }
            Divider()
            if let backup {
                Text("新版已安装。保存清单后退出，再次打开雾灯查即可使用。")
                Button("显示旧版备份"){NSWorkspace.shared.activateFileViewerSelecting([backup])}
            } else {
                if let remote {
                    Button(checking ? "正在检查…":"检查在线版本") {
                        checking=true
                        Task {
                            defer {checking=false}
                            do {
                                let result=try await Distribution.check(remote)
                                if result.release.newer(than:.current) {offer=result;note=""}
                                else {offer=nil;note="当前已是最新版本。"}
                            } catch {note="无法检查在线版本，可使用本地更新包。"}
                        }
                    }.disabled(checking)
                    if let offer {
                        Link("前往 \(offer.release.label) 发布页",destination:offer.page)
                        Text(verbatim:offer.notes).lineLimit(5)
                    }
                } else {
                    Text("本地更新").font(.headline)
                    Text("选择新版「雾灯查.app」。安装前会检查版本和签名，并保留旧版备份。此处只安装本地文件。")
                        .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
                    Link("在 GitHub 查看已发布版本 ↗",destination:URL(string:"https://github.com/shengbomax/wudengcha/releases")!)
                }
                if let selected {
                    Text("可更新至 \(selected.release.label)").font(.headline)
                    Text(verbatim:selected.source.path).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                    if selected.team==nil {Text("本机临时签名只能校验完整性，无法验证作者。请仅使用可信来源。").foregroundStyle(.orange)}
                }
            }
            if !note.isEmpty {Text(note).fixedSize(horizontal:false,vertical:true).textSelection(.enabled)}
            Divider()
            HStack {
                if backup == nil {Button("选择新版应用…"){choose()}}
                Spacer()
                Button("关闭"){dismiss()}.keyboardShortcut(.cancelAction)
                if selected != nil && backup==nil {Button("安装更新…"){confirm=true}.buttonStyle(.borderedProminent)}
            }.controlSize(.large)
        }.padding(26).frame(width:480).tint(teal)
            .alert("替换当前应用并备份旧版？",isPresented:$confirm) {
                Button("取消",role:.cancel){}
                Button("确认安装") {
                    do {backup=try selected?.install(over:Bundle.main.bundleURL);note=""}
                    catch {note=error.localizedDescription}
                }
            } message:{Text("将替换 \(Bundle.main.bundlePath)。请确认新版来自可信来源。更新后需手动重新打开。")}
    }
    private func choose() {
        let p=NSOpenPanel()
        p.allowedContentTypes=[.applicationBundle]
        p.allowsMultipleSelection=false
        p.canChooseDirectories=false
        guard p.runModal() == .OK,let url=p.url else {return}
        selected=nil
        do {
            let value=try LocalUpgrade.inspect(url)
            try value.validate(against:LocalUpgrade.inspect(Bundle.main.bundleURL))
            selected=value; note=""
        } catch {note=error.localizedDescription}
    }
}

struct FeedbackDraft {
    var kind="使用建议"
    var content=""
    var system=false
    var valid:Bool {!content.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && content.count<=5000}
    var formatted:String {
        var text="雾灯查 · \(kind)\n应用版本  \(AppRelease.current.label)"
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
    private let url=Distribution.configured("WudengchaFeedbackURL")
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("意见反馈").font(.title2.bold())
                Spacer()
                Picker("类型",selection:$draft.kind) {
                    ForEach(["使用建议","功能需求","搜索质量","故障报告"],id:\.self){Text($0)}
                }.frame(width:156).disabled(preview)
            }
            Text("请说明遇到的情况、操作步骤或希望的改进。不要填写密码、密钥或个人隐私。").foregroundStyle(.secondary)
            if preview {
                ScrollView {Text(verbatim:draft.formatted).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}
                    .frame(height:165)
            } else {
                TextEditor(text:$draft.content).font(.body).padding(7).frame(height:165)
                    .overlay(RoundedRectangle(cornerRadius:7).stroke(Color.secondary.opacity(0.3)))
                    .accessibilityLabel("反馈内容")
            }
            HStack {
                Toggle("附上 macOS 版本",isOn:$draft.system).disabled(preview)
                Spacer()
                Text("\(draft.content.count) / 5000").foregroundStyle(draft.content.count>5000 ? Color.orange:Color.secondary)
                Button(preview ? "返回编辑":"预览"){preview.toggle()}.buttonStyle(.link)
            }
            Text("文件只含反馈内容、类型和版本信息。不会自动发送，也不包含搜索记录或 AI 报告。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !note.isEmpty {Text(note).foregroundStyle(teal)}
            Divider()
            HStack {
                Button("关闭"){dismiss()}.keyboardShortcut(.cancelAction)
                Spacer()
                if let url {Link("打开反馈页面",destination:url)}
                Button("复制反馈"){copyURL(draft.formatted);note="已复制到剪贴板"}.disabled(!draft.valid)
                Button("导出反馈…"){
                    let p=NSSavePanel()
                    p.allowedContentTypes=[.plainText]
                    p.nameFieldStringValue="雾灯查反馈-"+draft.kind+".txt"
                    if p.runModal() == .OK,let file=p.url {
                        do {try draft.formatted.write(to:file,atomically:true,encoding:.utf8);note="已导出到 "+file.lastPathComponent}
                        catch {note="无法写入，请选择其他目录。"}
                    }
                }.buttonStyle(.borderedProminent).disabled(!draft.valid)
            }.controlSize(.large)
        }.padding(26).frame(width:535).tint(teal)
    }
}
