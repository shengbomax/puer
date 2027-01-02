import AppKit
import SwiftUI

/// Interface copy only. Queries, account data and displayed source text keep
/// their own language. No external translation service or OS language change.
final class AppLanguage: ObservableObject {
    static let current = AppLanguage()
    private let preferences: UserDefaults?
    @Published private(set) var code: String
    var english: Bool { code == "en" }
    var locale: Locale { Locale(identifier: english ? "en_US" : "zh_Hans_CN") }
    var changed: (() -> Void)?
    static func table(_ resource: String) -> [String:String] {
        guard let url = Bundle.main.url(forResource:resource,withExtension:"pairs"),
              let text = try? String(contentsOf:url,encoding:.utf8) else {return [:]}
        var entries = [String:String]()
        for row in text.split(separator:"\n") where !row.hasPrefix("#") {
            let pair = row.split(separator:"|",maxSplits:1)
            if pair.count==2 {
                entries[String(pair[0]).replacingOccurrences(of:"\\n",with:"\n")] = String(pair[1]).replacingOccurrences(of:"\\n",with:"\n")
            }
        }
        return entries
    }
    let translations = table("Interface")
    private init() {
        let id=Bundle.main.bundleIdentifier ?? ""
        let local=["top.shengbomax.puer.local","top.shengbomax.puer.admin.local","top.shengbomax.puer.mac"].contains(id)
        let qa=CommandLine.arguments.contains("--verify-accounts") || CommandLine.arguments.contains("--verify")
        preferences=local && !qa ? .standard:nil
        code=preferences?.string(forKey:"PuerDisplayLanguage")=="en" ? "en":"zh"
    }
    func set(_ value:String) {
        guard ["zh","en"].contains(value),value != code else{return}
        code=value
        preferences?.set(value,forKey:"PuerDisplayLanguage")
        changed?()
    }
    func toggle() {set(english ? "zh":"en")}
    func translateMenu(_ menu:NSMenu) {
        guard english else{return}
        menu.title=tr(menu.title)
        for item in menu.items {
            item.title=tr(item.title)
            if let child=item.submenu {translateMenu(child)}
        }
    }
}
func tr(_ source:String)->String {
    let app=AppLanguage.current
    return app.english ? app.translations[source] ?? source:source
}
func localized(_ chinese:String,_ english:String)->String {AppLanguage.current.english ? english:chinese}

struct LanguageButton: View {
    @ObservedObject private var language=AppLanguage.current
    var compact=false
    var body: some View {
        Button {language.toggle()} label: {
            HStack(spacing:5) {
                Image(systemName:"globe").font(.system(size:13,weight:.medium))
                Text(language.english ? "中文" : (compact ? "EN":"English")).font(.system(size:12.5,weight:.medium))
            }.padding(.horizontal,9).frame(height:28)
                .overlay(RoundedRectangle(cornerRadius:7).stroke(Color.secondary.opacity(0.34)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).fixedSize()
            .help(language.english ? "切换为简体中文":"Switch to English")
            .accessibilityLabel(language.english ? "切换为简体中文":"Switch to English")
    }
}
