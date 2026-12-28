import SwiftUI

struct CallingCode:Identifiable {
    let id:String
    let code:String
    let country:String
    var flag:String {String(String.UnicodeScalarView(id.unicodeScalars.compactMap{UnicodeScalar(127397+$0.value)}))}
    var label:String {flag+"  "+country+"  +"+code}
    static let list:[CallingCode] = {
        let locale=Locale(identifier:"zh_Hans_CN")
        guard let file=Bundle.main.url(forResource:"CallingCodes",withExtension:"json"),
              let data=try? Data(contentsOf:file),let dictionary=try? JSONDecoder().decode([String:String].self,from:data)
        else {return [.init(id:"CN",code:"86",country:"中国")]}
        let common=["CN","HK","MO","TW","US","GB","CA","SG","JP","KR","AU","DE","FR","MY"]
        return dictionary.map {CallingCode(id:$0.key,code:$0.value,country:locale.localizedString(forRegionCode:$0.key) ?? $0.key)}
            .sorted { l,r in
                let i=common.firstIndex(of:l.id) ?? common.count, j=common.firstIndex(of:r.id) ?? common.count
                return i==j ? l.country.localizedStandardCompare(r.country) == .orderedAscending:i<j
            }
    }()
    static func find(_ id:String) -> Self {list.first{$0.id==id} ?? list[0]}
    func matches(_ filter:String)->Bool {
        filter.isEmpty || label.localizedCaseInsensitiveContains(filter) || id.localizedCaseInsensitiveContains(filter) ||
        (Locale(identifier:"en_US").localizedString(forRegionCode:id) ?? "").localizedCaseInsensitiveContains(filter)
    }
}

/// This type is not Codable, is not in snapshots and never enters search requests, AI or exports.
struct LocalClues:Equatable {
    var country="CN"
    var phone=""
    var phoneConsent=false
    var region=""
    var organization=""
    var avoid=""
    var count:Int {[phone,region,organization,avoid].filter{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}.count}
    var phoneDigits:String {Self.digits(phone)}
    private var localPhone:String? {
        guard phoneConsent else{return nil}
        let raw=phone.precomposedStringWithCompatibilityMapping.trimmingCharacters(in:.whitespacesAndNewlines)
        let code=CallingCode.find(country).code
        guard !raw.isEmpty,raw.range(of:#"^\+?[0-9 ().-]+$"#,options:.regularExpression) != nil else{return nil}
        let digits=Self.digits(raw)
        let full=raw.hasPrefix("+") ? digits : (digits.hasPrefix("00") ? String(digits.dropFirst(2)):code+digits)
        guard full.hasPrefix(code),full.count<=15,full.count>=code.count+5 else{return nil}
        return String(full.dropFirst(code.count))
    }
    static func digits(_ value:String)->String {
        value.compactMap{$0.wholeNumberValue}.map(String.init).joined()
    }
    static func resemblesNumber(_ text:String)->Bool {
        let value=digits(text)
        return (7...19).contains(value.count) && text.range(of:#"^[+\d.()（）\s-]+$"#,options:.regularExpression) != nil
    }
    var error:String? {
        if !phone.isEmpty {
            guard phoneConsent else {return "请先阅读并勾选隐私保护协议。"}
            if localPhone==nil {
                return "请检查区号和本地号码，或清空电话栏。"
            }
        }
        if [region,organization,avoid].contains(where:{$0.count>100}) {return "每项本机线索最多 100 字。"}
        return nil
    }
    private static let phonePattern=try! NSRegularExpression(pattern:#"\+?[ (]{0,5}\d(?:[ ().\t-]{0,5}\d)*"#)
    private static let ipv4=try! NSRegularExpression(pattern:#"(?<![A-Za-z0-9_.])(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?![A-Za-z0-9_.])"#)
    // Recognise complete repeated numbers only when the digit groups have
    // whitespace at every boundary. Never split a longer ID into substrings.
    private static func repeats(_ value:String,in part:String,digits:String)->Bool {
        let width=value.count
        guard digits.count>width,digits.count%width==0,
              digits==String(repeating:value,count:digits.count/width) else {return false}
        var count=0,space=false
        for c in part {
            if c==" " || c=="\t" {space=true}
            if c.wholeNumberValue != nil {
                if count>0 && count%width==0 && !space {return false}
                count+=1
                space=false
            }
        }
        return true
    }
    func containsPhone(_ text:String)->Bool {
        guard let local=localPhone else {return false}
        let normalized=text.precomposedStringWithCompatibilityMapping
        let text=Self.ipv4.stringByReplacingMatches(in:normalized,range:NSRange(normalized.startIndex...,in:normalized),withTemplate:",")
        let code=CallingCode.find(country).code
        let international=code+local
        for result in Self.phonePattern.matches(in:text,range:NSRange(text.startIndex...,in:text)) {
            guard let range=Range(result.range,in:text) else {continue}
            let part=String(text[range]).trimmingCharacters(in:.whitespaces), n=Self.digits(part)
            let candidates=part.hasPrefix("+") ? [international]:[local,international,"00"+international]
            if candidates.contains(where:{n==$0 || Self.repeats($0,in:part,digits:n)}) {return true}
        }
        return false
    }
    func apply(_ hit:inout WebHit) {
        guard count>0 else {return}
        let text=hit.heading+"\n"+hit.snippet
        func terms(_ field:String)->[String] {
            field.components(separatedBy:CharacterSet(charactersIn:",，、;；"))
                .map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}.filter{!$0.isEmpty}
        }
        let places=terms(region),orgs=terms(organization),skips=terms(avoid)
        if places.contains(where:text.localizedCaseInsensitiveContains) {hit.focus.score+=7;hit.focus.local.append("地区")}
        if orgs.contains(where:text.localizedCaseInsensitiveContains) {hit.focus.score+=9;hit.focus.local.append("机构")}
        if skips.contains(where:text.localizedCaseInsensitiveContains) {hit.focus.exclude.append("本机排除词")}
        // Keep original public text for reading. Strip exact local-clue words from
        // report material as well, in case the same value occurs in a returned snippet.
        let words=(places+orgs+skips).sorted{$0.count>$1.count}
        func redact(_ publicText:String)->String {
            words.reduce(publicText) {value,term in
                value.replacingOccurrences(of:term,with:"【已遮盖】",options:[.caseInsensitive,.widthInsensitive])
            }
        }
        if !words.isEmpty {
            hit.focus.safeHeading=redact(hit.heading)
            hit.focus.safeSummary=redact(hit.snippet)
        }
        let link=hit.id.removingPercentEncoding ?? hit.id
        hit.focus.privateURL=containsPhone(link) || words.contains(where:link.localizedCaseInsensitiveContains)
        if containsPhone(text) {
            hit.focus.score+=18
            hit.focus.local.append("电话")
            hit.focus.privatePhone=true
        }
    }
}

struct CallingCodeMenu:View {
    @Binding var id:String
    @State private var expanded=false
    @State private var filter=""
    var body: some View {
        let selected=CallingCode.find(id)
        Button {filter="";expanded=true} label:{
            HStack(spacing:6) {
                Text(selected.flag).font(.system(size:17))
                Text("+"+selected.code).monospacedDigit()
                Image(systemName:"chevron.down").font(.caption2)
            }.frame(minWidth:77)
        }.help(selected.label).accessibilityLabel("国家和地区区号 "+selected.label)
            .popover(isPresented:$expanded) {
                VStack(alignment:.leading,spacing:10) {
                    TextField("国家、地区或区号",text:$filter).textFieldStyle(.roundedBorder)
                    let choices=CallingCode.list.filter{$0.matches(filter)}
                    if choices.isEmpty {Text("没有匹配的区号").foregroundStyle(.secondary)}
                    ScrollView {
                        LazyVStack(spacing:3) {
                            ForEach(choices) { choice in
                                Button {id=choice.id;expanded=false} label:{
                                    HStack {
                                        Text(choice.label)
                                        Spacer()
                                        if choice.id==id {Image(systemName:"checkmark").foregroundStyle(DetectiveTheme.brass)}
                                    }.padding(6).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }
                    }.frame(height:250)
                }.padding(14).frame(width:295)
            }
    }
}

struct ClueFields:View {
    @Binding var clues:LocalClues
    let send:()->Void
    @State private var showPolicy=false
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:6) {
                Toggle("我已阅读并同意",isOn:Binding(get:{clues.phoneConsent},set:{value in
                    if !value {clues.phone=""}
                    clues.phoneConsent=value
                })).toggleStyle(.checkbox).accessibilityLabel("同意隐私保护协议，仅核对本人电话")
                Button("隐私保护协议"){showPolicy=true}.buttonStyle(.link)
                    .popover(isPresented:$showPolicy) {
                        VStack(alignment:.leading,spacing:12) {
                            Text("隐私保护协议").font(.headline)
                            Text("仅可核对本人的电话和有权处理的资料。禁止追踪他人、骚扰、冒用身份或用于其他违法活动。")
                            Text("电话栏只在本机匹配返回的标题和摘要。取消勾选会清空电话栏。先前的搜索结果和项目不受影响。")
                            Text("匹配不能证明身份或泄露。上方检索词会发送到选中的来源，请勿填写电话号码、密码或验证码。")
                            Button("关闭"){showPolicy=false}
                        }.frame(width:335,alignment:.leading).padding(18)
                    }
                Text("，仅核对本人电话").foregroundStyle(DetectiveTheme.mist)
            }.font(.callout).controlSize(.regular)
            HStack(spacing:8) {
                CallingCodeMenu(id:$clues.country).disabled(!clues.phoneConsent)
                TextField("电话（仅本机比对）",text:$clues.phone)
                    .textContentType(.telephoneNumber).accessibilityLabel("电话号码，仅在本机核对")
                    .disabled(!clues.phoneConsent)
                TextField("国家、城市或地区",text:$clues.region)
            }
            HStack(spacing:8) {
                TextField("机构、学校或公司",text:$clues.organization)
                TextField("排除词，用顿号分隔",text:$clues.avoid)
                if clues.count>0 {Button("清除细节"){clues=LocalClues()}.buttonStyle(.plain)}
            }
            Text("仅在本机对照公开标题和摘要，不外发这些栏位，也不做号码反查。")
                .font(.caption).foregroundStyle(DetectiveTheme.mist)
        }.controlSize(.large).textFieldStyle(.roundedBorder).onSubmit {send()}
    }
}

struct ExtraTermFields:View {
    @ObservedObject var model:SearchModel
    let send:()->Void
    var body:some View {
        HStack(spacing:10) {
            Image(systemName:"link").foregroundStyle(DetectiveTheme.brass)
            TextField("关联词 2（选填）",text:$model.alias)
            TextField("关联词 3（选填）",text:$model.third)
            if !model.alias.isEmpty || !model.third.isEmpty {
                Button("清除"){model.alias="";model.third=""}.buttonStyle(.plain)
            }
        }.controlSize(.large).textFieldStyle(.roundedBorder).onSubmit{send()}
            .padding(.horizontal,12).padding(.vertical,8)
            .background(DetectiveTheme.ink.opacity(0.9),in:RoundedRectangle(cornerRadius:10))
            .overlay(RoundedRectangle(cornerRadius:10).stroke(DetectiveTheme.edge))
    }
}
