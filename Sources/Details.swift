import SwiftUI

struct Details: View {
    let r:Entry
    @ObservedObject var d:Desk
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(r.name).font(.title.bold()).lineLimit(1)
                Spacer()
                Label(r.kind.rawValue,systemImage:r.kind.symbol).foregroundStyle(r.kind.tint)
            }
            Text(r.link).foregroundStyle(.secondary).lineLimit(3).textSelection(.enabled)
            Divider()
            Text("报告与资料").font(.headline)
            ForEach(r.evidence.sorted{$0.code<$1.code},id:\.self){ e in
                HStack {Text(e.origin.rawValue);Spacer();Label(e.kind.rawValue,systemImage:e.kind.symbol).foregroundStyle(e.kind.tint)}
            }
            if r.kind == .conflict {Text("报告中既有检测到的结果，也有未发现的结果。核对后请在下方标记。").foregroundStyle(.orange)}
            Divider()
            Text("本地目录匹配").font(.headline)
            Text(r.site.origins.isEmpty ? "没有匹配的平台条目":Origin.tools.filter{r.site.origins.contains($0)}.map(\.rawValue).joined(separator:"  ·  "))
            if !r.site.category.isEmpty {Text(r.site.category).foregroundStyle(teal)}
            Text("目录匹配只说明网址符合平台记录，不参与报告判断。").font(.callout).foregroundStyle(.secondary)
            Divider()
            HStack {
                Picker("核对标记",selection:Binding(get:{d.rows.first{$0.id==r.id}?.review ?? r.review},set:{d.mark(r.id,$0)})){
                    ForEach(Review.allCases,id:\.self){v in Text(v.rawValue).tag(v)}
                }.frame(width:186)
                Spacer()
                Button("完成"){d.detail=nil}.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width:490)
    }
}
struct Library:View {
    @ObservedObject var d:Desk
    var body:some View {
        VStack(alignment:.leading,spacing:15){
            Text("项目概览").font(.title2.bold())
            Text("报告列统计原始结果，目录列统计网址匹配。两列可能包含同一条记录。").foregroundStyle(.secondary)
            HStack {
                Text("项目与用途");Spacer()
                Text("报告").frame(width:55)
                Text("目录").frame(width:55)
                Text("筛选").frame(width:58)
            }.font(.callout).foregroundStyle(.secondary)
            ForEach(Origin.tools,id:\.self){o in
                let reports=d.rows.filter{$0.origins.contains(o)}.count
                let catalog=d.rows.filter{$0.site.origins.contains(o)}.count
                Divider()
                HStack {
                    VStack(alignment:.leading,spacing:4){
                        Text(o.rawValue).font(.headline)
                        Text(o.introduction).foregroundStyle(.secondary).font(.callout)
                    }
                    Spacer()
                    Text("\(reports)").monospacedDigit().frame(width:55)
                    Text("\(catalog)").monospacedDigit().frame(width:55)
                    Button("查看"){d.reset();d.origin=o;d.library=false}.frame(width:58).disabled(reports+catalog==0)
                }
            }
            Divider()
            Text("WhatsMyName 的归档数据采用 CC BY-SA 4.0 许可。已提取固定域名与类别，所有目录都只在本机使用。").font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("查看许可"){if let url=Bundle.main.url(forResource:"WhatsMyName-LICENSE",withExtension:"txt"){NSWorkspace.shared.activateFileViewerSelecting([url])}}
                Spacer()
                Button("完成"){d.library=false}.keyboardShortcut(.defaultAction)
            }
        }.padding(28).frame(width:530)
    }
}

struct Welcome:View {
    @ObservedObject var d:Desk
    private static let defaultSources = SearchEngine.allCases
        .filter { SearchEngine.standard.contains($0) }
        .map(\.rawValue).joined(separator:"、")

    var body:some View {
        VStack(spacing:0){
            Spacer()
            Image(systemName:"tray").font(.system(size:44,weight:.light)).foregroundStyle(teal)
            Text("我的清单").font(.system(size:24,weight:.bold)).padding(.top,16)
            Text("在搜索结果中点「加入清单」，也可以拖入已有报告或书签。")
                .foregroundStyle(.secondary).padding(.top,9)
            HStack(spacing:12){
                Button {d.focusWeb()} label:{Label("返回搜索",systemImage:"arrow.left")}.buttonStyle(.borderedProminent).help("⌘L")
                Button {d.loadFile()} label:{Label("选择文件",systemImage:"folder")}.help("⌘O")
                Button {d.input="";d.paste=true} label:{Label("粘贴链接",systemImage:"doc.on.clipboard")}
            }.controlSize(.large).padding(.top,24).disabled(d.busy)
            HStack(spacing: 14) {
                Button("软件介绍与使用指南"){d.openGuide(.intro)}
                Divider().frame(height: 13)
                Button("查看合并示例"){d.example()}.disabled(d.busy)
            }.buttonStyle(.link).padding(.top,16)
            VStack(spacing:12) {
                Divider()
                HStack{Label("搜索",systemImage:"globe");Spacer();Text(Self.defaultSources)}
                HStack{Label("报告",systemImage:"doc.text");Spacer();Text("Sherlock、Maigret、DetectDee")}
                HStack{Label("书签",systemImage:"bookmark");Spacer();Text("浏览器导出的 HTML 文件")}
                HStack{Label("归类",systemImage:"tag");Spacer();Text("使用 WhatsMyName 等本地目录")}
            }.foregroundStyle(.secondary).font(.callout).frame(maxWidth:405).padding(.top,36)
            Spacer()
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
