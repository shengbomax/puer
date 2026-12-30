import SwiftUI

enum ProviderLogo:String, CaseIterable {
    case chatGPT="ChatGPT", gemini="Gemini", antigravity="Antigravity"
    case qwen="Qwen", doubao="Doubao", deepSeek="DeepSeek"

    init?(_ service:CloudService, useClient:Bool=false) {
        switch service {
        case .openai: self = .chatGPT
        case .gemini: self = useClient ? .antigravity : .gemini
        case .qwen: self = .qwen
        case .doubao: self = .doubao
        case .deepSeek: self = .deepSeek
        case .custom: return nil
        }
    }

    @MainActor var image:NSImage? {
        Bundle.main.image(forResource:"Provider-"+rawValue)
    }
}

private struct ProviderIcon:View {
    let service:CloudService
    var useClient=false
    var size:CGFloat=32

    var body:some View {
        Group {
            if let logo=ProviderLogo(service,useClient:useClient),let image=logo.image, image.isValid {
                Image(nsImage:image).renderingMode(.original).resizable().interpolation(.high)
                    .scaledToFit()
                    .padding(logo == .qwen ? size*0.1 : logo == .doubao ? size*0.06 : 0)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius:size*0.24,style:.continuous))
            } else {
                Image(systemName:service.symbol).font(.system(size:size*0.78,weight:.medium))
                    .foregroundStyle(DetectiveTheme.brass)
            }
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}

private struct ProviderTile:View {
    let service:CloudService
    let verified:Bool
    let select:()->Void
    @State private var hovered=false
    var body:some View {
        Button(action:select) {
            VStack(alignment:.leading,spacing:7) {
                HStack {
                    ProviderIcon(service:service)
                    Spacer()
                    if verified {
                        Label(tr("已连接"),systemImage:"checkmark.circle.fill").font(.callout)
                            .foregroundStyle(DetectiveTheme.brass)
                    } else {
                        Image(systemName:"arrow.up.right").foregroundStyle(DetectiveTheme.mist)
                    }
                }
                Text(service == .custom ? tr("其他方式"):tr(service.title)).font(.system(size:19,weight:.semibold))
                Text(tr(service.subtitle)).font(.callout).foregroundStyle(DetectiveTheme.mist)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(17).contentShape(Rectangle())
                .background(hovered ? DetectiveTheme.card:DetectiveTheme.slate,in:RoundedRectangle(cornerRadius:13))
                .overlay(RoundedRectangle(cornerRadius:13).stroke(hovered || verified ? DetectiveTheme.brass:DetectiveTheme.edge))
        }.buttonStyle(.plain).onHover{hovered=$0}.accessibilityHint(tr("查看登录和连接步骤"))
    }
}

struct AIHub:View {
    @ObservedObject var session:ReportSession
    let welcome:Bool
    let advanced:()->Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @StateObject private var check=ConnectionCheck()
    @State private var service:CloudService?
    @State private var useClient=false
    @State private var model=""
    @State private var workspace=""
    @State private var region="cn-beijing"
    @State private var key=""
    @State private var copied=false
    @State private var openError=""
    @State private var refresh=0
    @State private var autoConfirm=false
    init(session:ReportSession,welcome:Bool=false,initial:CloudService?=nil,advanced:@escaping ()->Void) {
        self.session=session;self.welcome=welcome;self.advanced=advanced
        _service=State(initialValue:initial)
        _useClient=State(initialValue:initial?.client?.executable != nil)
    }
    private var current:AIConnection? {
        guard let service else {return nil}
        if useClient,let client=service.client {return AIConnection(kind:.client,client:client)}
        return service.api(model:model,workspace:workspace,region:region)
    }
    private var activeKey:String {
        guard let current,current.kind == .api else {return ""}
        return key.isEmpty ? session.key(for:current):key
    }
    private var ready:Bool {
        guard let current,current.ready,current.brand==service else {return false}
        return current.kind == .client || !activeKey.isEmpty
    }
    private func select(_ chosen:CloudService?) {
        check.reset()
        key="";copied=false;openError="";workspace="";model="";region="cn-beijing"
        if chosen == .custom {advanced();dismiss();return}
        service=chosen
        guard let chosen else {return}
        let previous=session.config
        let matched=previous.brand==chosen
        useClient=matched && previous.kind == .api ? false:chosen.client?.executable != nil
        if matched && previous.kind == .api {
            model=previous.model
            if chosen == .qwen,let parts=previous.endpoint?.host?.split(separator:"."),parts.count>1 {
                workspace=String(parts[0]);region=String(parts[1])
            }
        }
    }
    private func open(_ url:URL) {
        openError=NSWorkspace.shared.open(url) ? "":tr("无法打开，请检查默认浏览器或使用官方说明。")
    }
    private func openApp(_ app:URL) {
        NSWorkspace.shared.openApplication(at:app,configuration:.init()) {_,error in
            if error != nil {DispatchQueue.main.async {openError=tr("无法打开应用，请手动启动后返回。")}}
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            if let service {
                HStack(spacing:12) {
                    Button {select(nil)} label:{Label(tr("选择其他 AI"),systemImage:"chevron.left")}
                        .buttonStyle(.plain).disabled(check.busy)
                    Spacer()
                    HStack(spacing:8) {
                        ProviderIcon(service:service,useClient:useClient,size:26)
                        Text(tr(service.title)).font(.title3.weight(.semibold))
                    }
                    Spacer()
                    Button(check.busy ? tr("停止验证"):tr("关闭")) {
                        if check.busy {check.reset();key=""} else {dismiss()}
                    }.keyboardShortcut(.cancelAction)
                }.padding(.horizontal,26).frame(height:62)
                Divider()
                if let success=check.success {
                    connected(success)
                } else if check.busy {
                    DetectiveProgress(label:tr("正在验证 ")+service.title,detail:current?.destination ?? "")
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    ScrollView {
                        VStack(alignment:.leading,spacing:14) {
                            if let client=service.client {
                                Picker(tr("连接方式"),selection:$useClient) {
                                    Text(client.rawValue).tag(true)
                                    Text(tr(service.rawValue)+" API").tag(false)
                                }.pickerStyle(.segmented).labelsHidden().controlSize(.large)
                                    .onChange(of:useClient) {_,_ in key="";copied=false;openError="";check.reset()}
                            }
                            if useClient,service == .deepSeek {harnessSteps}
                            else if useClient,let client=service.client {clientSteps(client)}
                            else {apiSteps(service)}
                            if !openError.isEmpty {Text(openError).foregroundStyle(.orange)}

                        }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,30).padding(.vertical,19)
                    }
                }
                Divider()
                if let plan=check.success {
                    HStack {
                        Button(tr("继续接入其他 AI")){select(nil)}
                        Spacer()
                        Button(tr("使用 ")+plan.shortTitle+tr("，开始搜索")){dismiss()}.buttonStyle(.borderedProminent)
                    }.padding(.horizontal,26).frame(height:70).controlSize(.large)
                } else {
                    if !check.issue.isEmpty {
                        Text(tr(check.issue)).lineLimit(3).foregroundStyle(.orange).padding(.horizontal,26).padding(.top,8)
                    }
                    verifyBar
                }
            } else {
                picker
            }
        }.frame(width:748,height:548)
            .background(DetectiveTheme.ink).foregroundStyle(DetectiveTheme.paper)
            .environment(\.colorScheme,.dark).tint(DetectiveTheme.brass)
            .animation(reduce ? nil:.easeOut(duration:0.23),value:check.busy)
            .interactiveDismissDisabled(check.busy)
            .onChange(of:check.success) {_,result in if result != nil {key=""}}
            .onChange(of:workspace) {_,_ in key=""}
            .onChange(of:region) {_,_ in key=""}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) {_ in refresh+=1}
            .onDisappear {check.reset();key=""}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) {_ in check.reset();key=""}
    }
    private var picker:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:17) {
                Image(nsImage:NSApplication.shared.applicationIconImage).resizable().interpolation(.high)
                    .frame(width:75,height:75)
                VStack(alignment:.leading,spacing:7) {
                    Text(welcome ? tr("欢迎使用普尔查"):tr("连接云端 AI")).font(.custom("Songti SC Bold",size:31)).tracking(2)
                    Text(tr("选择已有的账号，按提示登录并验证。可接入多个 AI，搜索时随时切换。"))
                        .foregroundStyle(DetectiveTheme.mist)
                }
            }.padding(.top,29)
            HStack {
                Text(tr("选择 AI 助手")).font(.headline)
                Spacer()
                Text(tr("提炼检索词  ·  分析公开结果  ·  导出 Word")).font(.callout).foregroundStyle(DetectiveTheme.brass)
            }.padding(.top,24).padding(.bottom,13)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:3),spacing:12) {
                ForEach(CloudService.featured+[.custom]) { service in
                    ProviderTile(service:service,verified:session.verified.contains{($0.brand ?? .custom)==service}) {select(service)}
                }
            }
            Spacer(minLength:12)
            Divider()
            HStack {
                Label(tr("直接搜索无需 AI。自动分析需另行同意。"),systemImage:"lock")
                    .font(.callout).foregroundStyle(DetectiveTheme.mist)
                Spacer()
                Button(welcome && session.verified.isEmpty ? tr("暂不接入，直接搜索"):tr("完成")){dismiss()}
                    .controlSize(.large).keyboardShortcut(.cancelAction)
            }.frame(height:70)
        }.padding(.horizontal,32)
    }
    private func step(_ digit:Int,_ title:String)->some View {
        HStack(spacing:10) {
            Text(String(digit)).font(.callout.weight(.semibold)).foregroundStyle(DetectiveTheme.brass)
                .frame(width:22,height:22).background(DetectiveTheme.brass.opacity(0.12),in:Circle())
            Text(title).font(.system(size:15,weight:.semibold))
        }
    }
    @ViewBuilder private var harnessSteps:some View {
        let _=refresh
        let client=CloudClient.deepSeek
        let app=client.bundleID.flatMap{NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0)}
        let found=client.executable != nil
        step(1,app != nil ? tr("打开 DeepSeek Harness"):found ? tr("已找到独立命令行工具"):tr("未找到 DeepSeek Harness"))
        HStack(spacing:16) {
            if let app {
                Button {openApp(app)} label:{Label(tr("打开 DeepSeek Harness"),systemImage:"arrow.up.right.square")}
                    .controlSize(.large)
            } else {
                Link(tr("查看官方安装说明 ↗"),destination:client.guide)
            }
            Button(tr("重新检测")){refresh+=1}
            Button(tr("改用 DeepSeek API")){useClient=false}
        }
        if found {
            step(2,tr("核对云端模型"))
            Text(tr(client.instructions)).lineSpacing(4).foregroundStyle(DetectiveTheme.mist)
                .fixedSize(horizontal:false,vertical:true)
            step(3,tr("回到普尔查，点击「验证并连接」"))
            Text(tr("先检查工具兼容性，再通过只读模式验证。无需打开终端。若工具没有可用的模型，请改用上方 API。"))
                .lineSpacing(3).foregroundStyle(DetectiveTheme.mist).fixedSize(horizontal:false,vertical:true)
        } else {
            Text(tr("请安装或更新官方客户端，再点「重新检测」。已有开放平台密钥也可选择 API。"))
                .foregroundStyle(DetectiveTheme.mist).fixedSize(horizontal:false,vertical:true)
        }
    }
    @ViewBuilder private func clientSteps(_ client:CloudClient)->some View {
        let _=refresh
        let found=client.executable != nil
        step(1,found ? tr("已找到 ")+client.rawValue:tr("安装 ")+client.rawValue)
        HStack {
            Link(tr("官方安装与登录说明 ↗"),destination:client.guide)
            Button(tr("重新检测")){refresh+=1}
            Spacer()
            if !found {Button(tr("改用 API")){useClient=false}}
        }
        step(2,tr("在官方工具中完成登录"))
        Text(tr(client.instructions)).lineSpacing(4).foregroundStyle(DetectiveTheme.mist)
            .fixedSize(horizontal:false,vertical:true)
        HStack {
            if let id=client.bundleID,let app=NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) {
                Button(tr("打开 ")+app.deletingPathExtension().lastPathComponent){openApp(app)}
            }
            if let command=client.loginCommand {
                Button(copied ? tr("已复制，在终端按 ⌘V 并回车"):tr("复制登录命令并打开终端")) {
                    copyURL(command);copied=true
                    if let app=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.Terminal") {openApp(app)}
                    else {openError=tr("已复制命令，请手动打开终端。")}
                }.help(command)
            }
        }.controlSize(.large)
        if found {
            step(3,tr("回到普尔查，点击下方「验证并连接」"))
            Text(tr("沿用配套工具的云端登录和模型配置。请先核对其服务商，工具可能保留会话。"))
                .font(.callout).foregroundStyle(DetectiveTheme.mist)
        }
    }
    @ViewBuilder private func apiSteps(_ service:CloudService)->some View {
        step(1,tr("在官方平台登录，准备 API 密钥"))
        Text(tr(service.apiInstructions)).lineSpacing(3).foregroundStyle(DetectiveTheme.mist)
            .fixedSize(horizontal:false,vertical:true)
        HStack(spacing:18) {
            if let portal=service.portal {
                Button {open(portal)} label:{Label(tr("打开官方控制台"),systemImage:"arrow.up.right.square")}.controlSize(.large)
            }
            if let guide=service.apiGuide {Link(tr("官方接入说明 ↗"),destination:guide)}
            Text(tr("API 可能单独计费")).font(.callout).foregroundStyle(DetectiveTheme.mist)
        }
        step(2,tr("回到这里填写，点击「验证并连接」"))
        Grid(alignment:.leading,horizontalSpacing:14,verticalSpacing:9) {
            if service == .qwen {
                GridRow {
                    Text(tr("工作空间"))
                    HStack {
                        TextField(tr("工作空间 ID"),text:$workspace)
                        Picker(tr("地域"),selection:$region) {
                            ForEach(CloudService.regions,id:\.0) { entry in Text(tr(entry.1)).tag(entry.0) }
                        }.frame(width:160)
                    }
                }
            }
            GridRow {
                Text(tr("模型 ID"))
                TextField(service == .doubao ? tr("豆包模型或 ep- 接入点 ID"):tr("复制控制台提供的模型 ID"),text:$model)
            }
            GridRow {
                Text(tr("API 密钥"))
                SecureField(current.map{session.key(for:$0).isEmpty} == false ? tr("本次已连接，留空继续使用"):tr("仅本次运行保留，不填写账号密码"),text:$key)
            }
        }.controlSize(.large).textFieldStyle(.roundedBorder)
        Text(tr("请求目标  ")+(current?.endpoint?.host ?? tr("请核对工作空间 ID"))).font(.callout)
            .foregroundStyle(DetectiveTheme.mist).textSelection(.enabled)
    }
    private var verifyBar:some View {
        HStack(spacing:15) {
            Text(tr("仅向所选服务发送固定测试短句，可能消耗少量额度。\n不附带搜索内容。普尔查只在内存中保留 API 密钥。"))
                .font(.callout).lineSpacing(3).foregroundStyle(DetectiveTheme.mist)
            Spacer()
            Button(check.busy ? tr("验证中…"):check.issue.isEmpty ? tr("验证并连接"):tr("重新验证")) {
                guard let current else {return}
                check.check(current,key:activeKey,session:session)
            }.buttonStyle(.borderedProminent).controlSize(.large)
                .disabled(!ready || check.busy || session.busy)
        }.padding(.horizontal,26).frame(height:78)
    }
    private func connected(_ plan:AIConnection)->some View {
        VStack(spacing:15) {
            Image(systemName:"checkmark.seal").font(.system(size:46,weight:.light)).foregroundStyle(DetectiveTheme.brass)
            Text(tr("已连接 ")+plan.shortTitle).font(.title.weight(.medium))
            Text(verbatim:plan.destination).foregroundStyle(DetectiveTheme.mist)
            Text(tr("搜索时可从顶部 AI 菜单切换。")).foregroundStyle(DetectiveTheme.mist)
            if session.automatic?.normalized == plan {
                Button(tr("停止搜索后自动分析")){session.disableAutomatic()}
            } else {
                Button(tr("设置搜索后自动分析…")){autoConfirm=true}
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .alert(localized("本次运行中，将公开结果自动交给 \(plan.destination)？","Automatically send public results to \(plan.destination) for this session?"),isPresented:$autoConfirm) {
                Button(tr("取消"),role:.cancel){}
                Button(tr("同意并启用")){session.enableAutomatic(secret:session.key(for:plan))}
            } message:{
                Text(tr("每轮完成后自动发送最多 20 条公开结果的标题、摘要、短编号、来源和匹配说明。网址由本机回填。可能消耗额度。不会发送清单、私人来源或电话等本机栏位。切换服务或退出就会关闭。"))
            }
    }
}
