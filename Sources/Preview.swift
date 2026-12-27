import SwiftUI
import WebKit

/// The viewer is for public HTTPS results. Do not hand other schemes to Launch Services.
enum PreviewURL {
    static func permits(_ url: URL) -> Bool {
        guard url.absoluteString.utf8.count < 3000,
              url.scheme?.lowercased() == "https", (url.port ?? 443) == 443,
              url.user == nil, url.password == nil, let host = url.host?.lowercased(),
              host.contains("."), !host.hasSuffix("."), !host.contains(".."),
              host.range(of: #"^[a-z0-9.-]+\.[a-z][a-z0-9-]+$"#, options: .regularExpression) != nil,
              !["localhost", "local", "internal", "lan", "home", "arpa", "onion", "invalid", "test"]
                .contains(String(host.split(separator:".").last ?? "")) else { return false }
        return true
    }
}

@MainActor
final class PageReader: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published private(set) var url: URL
    @Published private(set) var error: String?
    @Published private(set) var busy = true
    @Published private(set) var back = false
    @Published private(set) var forward = false
    @Published private(set) var loaded = false
    @Published var zoom: Double = 1 { didSet { web.pageZoom = zoom } }
    let web: WKWebView
    private let initial: URL
    private var started = false
    private var currentNavigation: WKNavigation?

    init(_ target: URL) {
        url = target
        initial = target
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.applicationNameForUserAgent = "Wudengcha/0.1"
        web = WKWebView(frame:.zero, configuration:config)
        super.init()
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.allowsMagnification = true
        web.setAccessibilityLabel("网页预览")
    }
    func start() {
        guard !started else { return }
        started = true
        load(initial)
    }
    private func load(_ destination: URL) {
        guard PreviewURL.permits(destination) else {
            fail("仅预览公开的 HTTPS 网页。你仍可查看下方摘要。")
            return
        }
        busy = true
        error = nil
        loaded = false
        url = destination
        currentNavigation = web.load(URLRequest(url:destination, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:22))
    }
    func reload() { load(url) }
    func stop() {
        web.stopLoading()
        busy = false
        if !loaded { error = "已停止加载" }
    }
    func previous() { if back { currentNavigation = web.goBack() } }
    func next() { if forward { currentNavigation = web.goForward() } }
    private func update(_ view: WKWebView) {
        if let target = view.url, PreviewURL.permits(target) { url = target }
        back = view.canGoBack
        forward = view.canGoForward
    }
    private func fail(_ text: String) {
        error = text
        busy = false
        loaded = false
        back = web.canGoBack
        forward = web.canGoForward
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let target = action.request.url, PreviewURL.permits(target),
              !action.shouldPerformDownload, action.request.httpMethod == "GET" else {
            decisionHandler(.cancel)
            if action.targetFrame?.isMainFrame == true && !loaded {
                fail("该链接需要跳转或提交表单，请在浏览器中核对。")
            }
            return
        }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated { load(target) }
            return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let code = (response.response as? HTTPURLResponse)?.statusCode ?? 0
        guard response.canShowMIMEType, code < 400,
              response.response.url.map(PreviewURL.permits) == true else {
            decisionHandler(.cancel)
            if response.isForMainFrame {
                fail(code >= 400 ? "网站返回 HTTP \(code)，暂时无法预览。" : "此内容无法在预览中显示。")
            }
            return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        currentNavigation = navigation
        busy = true
        error = nil
        update(webView)
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard navigation === currentNavigation else { return }
        loaded = true
        update(webView)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard navigation === currentNavigation else { return }
        busy = false
        loaded = true
        update(webView)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard navigation === currentNavigation, (error as NSError).code != NSURLErrorCancelled else { return }
        fail("连接失败，请重试或在浏览器中打开。")
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard navigation === currentNavigation, (error as NSError).code != NSURLErrorCancelled else { return }
        fail("页面加载中断。")
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { fail("预览已中断，请重新载入。") }
    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                 completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
            completionHandler(.performDefaultHandling,nil)
        } else {
            completionHandler(.cancelAuthenticationChallenge,nil)
            fail("此页面需要登录，请在浏览器中打开。")
        }
    }
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        completionHandler(nil)
    }
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }
}

struct WebSurface: NSViewRepresentable {
    let reader: PageReader
    func makeNSView(context: Context) -> WKWebView { reader.web }
    func updateNSView(_ view: WKWebView, context: Context) {}
    static func dismantleNSView(_ view: WKWebView, coordinator: ()) {
        view.navigationDelegate = nil
        view.uiDelegate = nil
        view.stopLoading()
    }
}

struct PreviewPane: View {
    @ObservedObject var desk: Desk
    let hit: WebHit
    let showSummary: () -> Void
    @StateObject private var page: PageReader
    init(desk: Desk, hit: WebHit, showSummary: @escaping () -> Void) {
        self.desk = desk
        self.hit = hit
        self.showSummary = showSummary
        _page = StateObject(wrappedValue:PageReader(hit.url))
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                ToolbarIcon("chevron.left", "网页后退") { page.previous() }.disabled(!page.back)
                ToolbarIcon("chevron.right", "网页前进") { page.next() }.disabled(!page.forward)
                ToolbarIcon(page.busy ? "xmark" : "arrow.clockwise",page.busy ? "停止载入":"重新载入") {
                    if page.busy { page.stop() } else { page.reload() }
                }
                HStack(spacing:5) {
                    if page.busy { ProgressView().controlSize(.small) }
                    Text(verbatim:page.url.host ?? "").font(.callout.weight(.medium)).lineLimit(1)
                        .truncationMode(.middle).help(page.url.absoluteString).textSelection(.enabled)
                }.frame(maxWidth:.infinity,alignment:.leading)
                Button("摘要",action:showSummary).buttonStyle(.link)
                Menu {
                    Button("放大") {page.zoom += 0.1}.disabled(page.zoom > 1.49)
                    Button("实际大小") {page.zoom = 1}
                    Button("缩小") {page.zoom -= 0.1}.disabled(page.zoom < 0.71)
                    Divider()
                    Button("复制当前网址") { copyURL(page.url.absoluteString) }
                } label: {Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton)
                    .menuIndicator(.hidden).fixedSize().help("页面缩放与复制")
                ToolbarIcon("safari","在默认浏览器打开当前网页") { NSWorkspace.shared.open(page.url) }
                    .disabled(!PreviewURL.permits(page.url))
                SaveResult(desk:desk, hit:hit)
            }.padding(.horizontal,14).frame(height:48)
            Divider()
            ZStack {
                WebSurface(reader:page)
                if let issue = page.error {
                    ResultSummary(desk:desk,hit:hit,issue:issue) { page.reload() }
                        .background(Color(nsColor:.textBackgroundColor))
                } else if !page.loaded {
                    VStack(alignment:.leading,spacing:14) {
                        Label("正在载入网页",systemImage:"globe").foregroundStyle(.secondary)
                        Text(verbatim:hit.heading).font(.title2.weight(.semibold)).lineLimit(3)
                        if !hit.snippet.isEmpty { Text(verbatim:hit.snippet).lineSpacing(4).lineLimit(5) }
                        ProgressView().progressViewStyle(.linear)
                    }.padding(36).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                        .background(Color(nsColor:.textBackgroundColor))
                }
            }
        }.task {
            // Avoid starting an intermediate page while the user arrows rapidly through results.
            try? await Task.sleep(for:.milliseconds(130))
            guard !Task.isCancelled else {return}
            page.start()
        }
    }
}
