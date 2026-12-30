import SwiftUI

extension CloudService {
    static let featured:[Self]=[.openai,.gemini,.qwen,.doubao,.deepSeek]
    var title:String {
        switch self {
        case .openai:return "ChatGPT"
        case .qwen:return "千问"
        case .doubao:return "豆包"
        default:return rawValue
        }
    }
    var symbol:String {
        switch self {
        case .openai:return "circle.hexagongrid"
        case .gemini:return "sparkles"
        case .qwen:return "cloud"
        case .doubao:return "bubble.left.and.bubble.right"
        case .deepSeek:return "water.waves"
        case .custom:return "slider.horizontal.3"
        }
    }
    var subtitle:String {
        switch self {
        case .openai:return "Codex 或 OpenAI API"
        case .gemini:return "Antigravity CLI 或 API"
        case .qwen:return "百炼或 Qwen Code"
        case .doubao:return "火山方舟 API"
        case .deepSeek:return "Harness 或 API"
        case .custom:return "兼容接口或快捷指令"
        }
    }
    var client:CloudClient? {
        switch self {
        case .openai:return .chatGPT
        case .gemini:return .antigravity
        case .qwen:return .qwen
        case .deepSeek:return .deepSeek
        default:return nil
        }
    }
    var portal:URL? {
        switch self {
        case .openai:return URL(string:"https://platform.openai.com/api-keys")
        case .gemini:return URL(string:"https://aistudio.google.com/apikey")
        case .qwen:return URL(string:"https://bailian.console.aliyun.com/")
        case .doubao:return URL(string:"https://console.volcengine.com/ark/region:ark+cn-beijing/apiKey")
        case .deepSeek:return URL(string:"https://platform.deepseek.com/api_keys")
        case .custom:return nil
        }
    }
    var apiGuide:URL? {
        switch self {
        case .openai:return URL(string:"https://developers.openai.com/api/docs/quickstart")
        case .gemini:return URL(string:"https://ai.google.dev/gemini-api/docs/openai")
        case .qwen:return URL(string:"https://help.aliyun.com/zh/model-studio/compatibility-of-openai-with-dashscope/")
        case .doubao:return URL(string:"https://docs.volcengine.com/docs/ark/quick-start-beginner?lang=zh")
        case .deepSeek:return URL(string:"https://api-docs.deepseek.com/zh-cn/")
        case .custom:return nil
        }
    }
    var apiInstructions:String {
        switch self {
        case .openai:return "登录 OpenAI 开发者平台，在有额度的项目创建 API 密钥。选择支持 Chat Completions 的模型，复制模型 ID。"
        case .gemini:return "用 Google 账号登录 AI Studio，选择项目并创建 Gemini API 密钥。填写该项目可用的文本模型 ID。"
        case .qwen:return "登录阿里云百炼，选择工作空间和地域。复制工作空间 ID、该空间的 API 密钥和可用的千问模型 ID。"
        case .doubao:return "登录火山方舟北京区，选择已开通的豆包文本模型。复制模型 ID 或推理接入点 ID（ep- 开头），再复制同一账号的 API 密钥。"
        case .deepSeek:return "登录 DeepSeek 开放平台，在 API keys 页面创建密钥。核对可用额度，填写模型 ID，例如 deepseek-flash。"
        case .custom:return "选择一个你信任的兼容服务。"
        }
    }
    func api(model:String,workspace:String="",region:String="cn-beijing")->AIConnection? {
        guard self != .custom else {return nil}
        var url=base
        if self == .qwen {
            let value=workspace.trimmingCharacters(in:.whitespacesAndNewlines)
            guard value.range(of:#"^[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[A-Za-z0-9]$"#,options:.regularExpression) != nil,
                  !value.lowercased().hasPrefix("sk-"),Self.regions.contains(where:{$0.0==region}) else {return nil}
            url=url.replacingOccurrences(of:"{WorkspaceId}",with:value).replacingOccurrences(of:"cn-beijing",with:region)
        }
        return AIConnection(kind:.api,service:self,baseURL:url,model:model.trimmingCharacters(in:.whitespacesAndNewlines))
    }
    static let regions=[("cn-beijing","北京"),("ap-southeast-1","新加坡"),("us-east-1","弗吉尼亚"),("ap-northeast-1","东京")]
}

extension CloudClient {
    var guide:URL {
        switch self {
        case .chatGPT:return URL(string:"https://developers.openai.com/codex/cli/")!
        case .antigravity:return URL(string:"https://antigravity.google/docs/cli/")!
        case .qwen:return URL(string:"https://qwenlm.github.io/qwen-code-docs/en/users/configuration/auth/")!
        case .deepSeek:return URL(string:"https://github.com/deepseek-ai/deepseek-harness")!
        }
    }
    var instructions:String {
        switch self {
        case .chatGPT:return "在 Codex 中使用 ChatGPT 账号登录。也可将下方命令粘贴到终端并回车，按浏览器提示授权。已有 Codex 登录可直接验证。"
        case .antigravity:return "已登录 Antigravity CLI 可直接验证。首次使用时，在终端运行 agy login，按浏览器提示登录 Google 账号。验证和分析会使用 agy 当前选中的云端模型。"
        case .qwen:return "在终端启动 Qwen Code，输入 /auth，按提示选择 Qwen 账号或 QwenCloud，完成云端服务授权。"
        case .deepSeek:return "在 DeepSeek Harness 的模型设置中配置并选中云端服务，按官方提示完成授权。只登录聊天网页不会连接普尔查。"
        }
    }
    var loginCommand:String? {
        guard self != .deepSeek,let executable else {return nil}
        let path="'"+executable.path.replacingOccurrences(of:"'",with:"'\\''")+"'"
        switch self {
        case .chatGPT,.antigravity:return path+" login"
        case .qwen:return path
        case .deepSeek:return nil
        }
    }
}

extension AIConnection {
    var brand:CloudService? {
        switch kind {
        case .client:return CloudService.featured.first{$0.client==client}
        case .api:
            let pieces=endpoint?.host?.split(separator:".").map(String.init) ?? []
            let workspace=service == .qwen ? pieces.first ?? "":""
            let region=service == .qwen && pieces.count>1 ? pieces[1]:"cn-beijing"
            guard let preset=service.api(model:model,workspace:workspace,region:region),
                  preset.endpoint==endpoint else {return nil}
            return service
        case .shortcut:return nil
        }
    }
    var shortTitle:String {brand?.title ?? (kind == .shortcut ? "快捷指令":"自定义 API")}
    var menuLabel:String {kind == .api && brand != nil ? shortTitle+" · "+model:destination}
}

/// A website visit and a local executable are both insufficient to prove a working session.
@MainActor final class ConnectionCheck:ObservableObject {
    static let message="不要调用工具或读取文件。仅回复一行 WUDENGCHA_OK"
    @Published private(set) var busy=false
    @Published private(set) var issue=""
    @Published private(set) var success:AIConnection?
    private var job:Task<Void,Never>?
    private var current:CloudRun?
    private var generation=UUID()
    typealias Probe = (AIConnection,String,String) async throws -> String
    func reset() {
        generation=UUID()
        job?.cancel();current?.cancel()
        job=nil;current=nil;busy=false;issue="";success=nil
    }
    func check(_ plan:AIConnection,key:String,session:ReportSession,advanced:Bool=false,probe:Probe?=nil) {
        guard !busy,!session.busy else {return}
        reset()
        guard plan.ready,advanced || plan.brand != nil else {issue="请核对工具、工作空间与模型 ID。";return}
        let secret=plan.kind == .api ? key.trimmingCharacters(in:.whitespacesAndNewlines):""
        if plan.kind == .api && (secret.isEmpty || secret.contains(where:\.isWhitespace)) {
            issue="请填写完整的 API 密钥，不含空格或换行。";return
        }
        let id=generation,runner=CloudRun()
        busy=true;current=runner
        job=Task {
            defer {if id==generation {busy=false;job=nil;current=nil}}
            do {
                let answer:String
                if let probe {answer=try await probe(plan,Self.message,secret)}
                else {answer=try await runner.generate(plan,prompt:Self.message,secret:secret)}
                guard !Task.isCancelled,generation==id else {return}
                guard answer.trimmingCharacters(in:.whitespacesAndNewlines)=="WUDENGCHA_OK" else {
                    issue="收到了回复，但校验文字不匹配。请检查所选模型和输出格式后重试。";return
                }
                guard !session.busy,session.register(plan,secret:secret,save:probe==nil) else {
                    issue="请等待当前分析完成后再验证。";return
                }
                success=plan.normalized
            } catch {
                guard !Task.isCancelled,generation==id else {return}
                issue=(error as? AIError)?.message ?? "无法完成验证。请检查登录状态、服务地域和网络，或更换连接方式。"
            }
        }
    }
}
