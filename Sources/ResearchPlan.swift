import SwiftUI

struct ResearchPlan:View {
    @ObservedObject var model:SearchModel
    let search:()->Void
    @Environment(\.dismiss) private var dismiss
    @State private var task:String
    @State private var owner:String
    @State private var words:[String]
    @State private var engines:Set<SearchEngine>
    @State private var exact:Bool
    init(_ model:SearchModel,search:@escaping ()->Void){
        self.model=model;self.search=search
        _task=State(initialValue:model.taskType)
        _owner=State(initialValue:model.owner)
        _words=State(initialValue:[model.input,model.alias,model.third])
        _engines=State(initialValue:model.engines)
        _exact=State(initialValue:model.exact)
    }
    private var terms:[String]{
        var seen=Set<String>()
        return words.map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
            .filter{!$0.isEmpty && seen.insert(NameMatch.fold($0)).inserted}
    }
    private var valid:Bool {
        !engines.isEmpty && !terms.isEmpty && model.details.error==nil && model.validDirection &&
        (owner.isEmpty || RepositoryScope.validOwner(owner)) &&
        terms.allSatisfy{ !$0.contains("://") && !$0.contains("\"") && !$0.hasPrefix("/") && !$0.hasPrefix("~/") &&
            $0.count<=80 && $0.utf8.count<=320 && $0.rangeOfCharacter(from:.controlCharacters)==nil &&
            PrivacyMask.local($0)==$0 && !LocalClues.resemblesNumber($0) }
    }
    private func sent(_ engine:SearchEngine)->String {
        terms.map{word in
            if engine == .github {return task=="repository" ? RepositoryScope.keyword.query(word):"\"\(word)\" in:login,name"}
            return exact && engine.isWeb ? "\"\(word)\"":word
        }.joined(separator:"    ·    ")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Label(tr("检索计划"),systemImage:"list.bullet.rectangle").font(.title2.bold())
                Spacer()
                Text(localized("\(terms.count) 个词 · \(engines.count) 个来源","\(terms.count) terms · \(engines.count) sources")).foregroundStyle(.secondary)
            }
            Picker(tr("任务"),selection:$task){
                Text(tr("综合检索")).tag("general");Text(tr("查组织")).tag("organization")
                Text(tr("找仓库")).tag("repository");Text(tr("学术作品")).tag("academic")
            }.pickerStyle(.segmented)
            HStack {
                ForEach(0..<3,id:\.self){index in
                    TextField(index==0 ? tr("主关键词"):"关联词 \(index+1)",text:$words[index])
                }
            }.textFieldStyle(.roundedBorder)
            HStack {
                TextField(tr("优先匹配的组织名（仅本机排序）"),text:$owner).textFieldStyle(.roundedBorder)
                Toggle(tr("精确短语"),isOn:$exact)
            }
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:13){
                    ForEach(SearchEngine.allCases,id:\.self){engine in
                        HStack(alignment:.top){
                            Toggle(engine.rawValue,isOn:Binding(get:{engines.contains(engine)},set:{on in
                                if on {engines.insert(engine)}else{engines.remove(engine)}
                            })).frame(width:145,alignment:.leading)
                            Text(verbatim:!engines.contains(engine) ? tr("不发送"):sent(engine))
                                .frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(engines.contains(engine) ? .primary:.secondary)
                                .textSelection(.enabled)
                        }
                    }
                    if !model.extras.enabled.isEmpty {
                        Text(tr("已连接的个人服务也会查询相同关键词。可在检索与隐私设置中关闭。"))
                    }
                }.padding(.vertical,5)
            }
            Text(engines.contains(.google) ? tr("Google 在右侧打开官方结果页。只会按上表发送，辅助说明仅在本机排序。"):tr("在本机选择任务和排序方式，每个词单独检索。辅助说明仅在本机使用。"))
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Button(tr("恢复默认")){engines=SearchEngine.standard;task="general";owner="";exact=false}
                Spacer()
                Button(tr("取消")){dismiss()}.keyboardShortcut(.cancelAction)
                Button(tr("确认并检索")){
                    let active=terms
                    model.input=active.first ?? ""
                    model.alias=active.dropFirst().first ?? ""
                    model.third=active.dropFirst(2).first ?? ""
                    model.taskType=task;model.owner=owner;model.engines=engines;model.exact=exact
                    dismiss();search()
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(!valid)
            }
        }.padding(26).frame(width:670,height:550).foregroundStyle(DetectiveTheme.paper)
            .background(DetectiveTheme.ink).tint(DetectiveTheme.brass).environment(\.colorScheme,.dark)
    }
}
