import AppKit
import SwiftUI

enum DetectiveTheme {
    static let ink=Color(red:0.065,green:0.098,blue:0.101)
    static let slate=Color(red:0.093,green:0.134,blue:0.136)
    static let card=Color(red:0.100,green:0.154,blue:0.150)
    static let paper=Color(red:0.957,green:0.940,blue:0.880)
    static let mist=Color(red:0.765,green:0.799,blue:0.778)
    static let brass=Color(red:0.877,green:0.755,blue:0.539)
    static let edge=paper.opacity(0.22)
    static let accent=LinearGradient(colors:[Color(red:0.927,green:0.823,blue:0.634),brass],
                                     startPoint:.top,endPoint:.bottom)
    static let scene: NSImage? = Bundle.main.url(forResource:"Westminster",withExtension:"png")
        .flatMap { NSImage(contentsOf:$0) }
}

struct SearchBackdrop: View {
    var body:some View {
        GeometryReader { frame in
            ZStack {
                DetectiveTheme.ink
                if let scene=DetectiveTheme.scene {
                    Image(nsImage:scene).resizable().interpolation(.high)
                        .frame(width:frame.size.width,height:max(frame.size.height,frame.size.width*0.60))
                }
                LinearGradient(stops:[
                    .init(color:.black.opacity(0.21),location:0),
                    .init(color:.clear,location:0.22),
                    .init(color:.clear,location:0.7),
                    .init(color:.black.opacity(0.55),location:1)
                ],startPoint:.top,endPoint:.bottom)
            }.frame(width:frame.size.width,height:frame.size.height).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

final class NotesView: NSTextView {
    var send:(()->Void)?
    var lostFocus:(()->Void)?
    var gainedFocus:(()->Void)?
    var previous:(()->Void)?
    func handleReturn(_ modifiers:NSEvent.ModifierFlags) {
        if modifiers.contains(.shift) || modifiers.contains(.option) {insertNewline(nil)}
        else {send?()}
    }
    override func becomeFirstResponder() -> Bool {
        let ok=super.becomeFirstResponder()
        if ok {gainedFocus?()}
        return ok
    }
    override func resignFirstResponder() -> Bool {
        let ok=super.resignFirstResponder()
        if ok {lostFocus?()}
        return ok
    }
    override func keyDown(with event:NSEvent) {
        if !hasMarkedText() {
            if event.keyCode==36 || event.keyCode==76 {
                handleReturn(event.modifierFlags)
                return
            }
            if event.keyCode==48 {
                if event.modifierFlags.contains(.shift) {previous?()}
                else {window?.selectNextKeyView(self)}
                return
            }
        }
        super.keyDown(with:event)
    }
}

private final class BriefScroll:NSScrollView {
    override func layout() {
        super.layout()
        // Keep the full blank area clickable before the first character is typed.
        guard let view=documentView as? NotesView,contentSize.height>0 else {return}
        if abs(view.minSize.height-contentSize.height)>0.5 {
            view.minSize=NSSize(width:0,height:contentSize.height)
        }
        if view.frame.height < contentSize.height || abs(view.frame.width-contentSize.width)>0.5 {
            view.setFrameSize(NSSize(width:contentSize.width,height:max(contentSize.height,view.frame.height)))
        }
    }
}

private struct BriefEditor:NSViewRepresentable {
    @Binding var text:String
    @Binding var focused:Bool
    let request:Int
    let send:()->Void
    let previous:()->Void
    class Handler:NSObject,NSTextViewDelegate {
        var parent:BriefEditor
        var last:Int?
        init(_ parent:BriefEditor) {self.parent=parent}
        func textDidChange(_ note:Notification) {
            if let editor=note.object as? NSTextView {parent.text=editor.string}
        }
    }
    func makeCoordinator()->Handler {Handler(self)}
    func makeNSView(context:Context)->NSScrollView {
        let host=BriefScroll()
        host.borderType = .noBorder
        host.hasHorizontalScroller=false
        host.hasVerticalScroller=true
        host.autohidesScrollers=true
        host.scrollerStyle = .overlay
        host.drawsBackground=false
        let editor=NotesView(frame:NSRect(x:0,y:0,width:host.contentSize.width,height:host.contentSize.height))
        editor.isRichText=false
        editor.allowsUndo=true
        editor.importsGraphics=false
        editor.isAutomaticLinkDetectionEnabled=false
        editor.isAutomaticTextReplacementEnabled=false
        editor.isAutomaticSpellingCorrectionEnabled=false
        editor.isAutomaticQuoteSubstitutionEnabled=false
        editor.isAutomaticDashSubstitutionEnabled=false
        editor.isContinuousSpellCheckingEnabled=false
        editor.isVerticallyResizable=true
        editor.isHorizontallyResizable=false
        editor.minSize=NSSize(width:0,height:0)
        editor.maxSize=NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        editor.autoresizingMask = [.width]
        editor.textContainer?.containerSize=NSSize(width:host.contentSize.width,height:CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView=true
        editor.textContainer?.lineFragmentPadding=0
        editor.drawsBackground=false
        editor.textColor=NSColor(DetectiveTheme.paper)
        editor.insertionPointColor=NSColor(DetectiveTheme.brass)
        editor.font = .systemFont(ofSize:14)
        let style=NSMutableParagraphStyle()
        style.lineSpacing=4
        editor.defaultParagraphStyle=style
        editor.setAccessibilityLabel(tr("AI 辅助搜索，选填。输入已知细节、检索方向或需要排除的内容"))
        editor.delegate=context.coordinator
        editor.gainedFocus={ [weak handler=context.coordinator] in handler?.parent.focused=true }
        editor.lostFocus={ [weak handler=context.coordinator] in handler?.parent.focused=false }
        host.documentView=editor
        return host
    }
    func updateNSView(_ host:NSScrollView,context:Context) {
        guard let editor=host.documentView as? NotesView else {return}
        let handler=context.coordinator
        handler.parent=self
        editor.send=send
        editor.previous=previous
        if editor.string != text && !editor.hasMarkedText() {
            editor.string=text
            editor.scrollToBeginningOfDocument(nil)
        }
        if handler.last != request {
            handler.last=request
            if request>0 {
                DispatchQueue.main.async { [weak editor] in
                    guard let view=editor,let w=view.window,w.attachedSheet==nil else {return}
                    w.makeFirstResponder(view)
                }
            }
        }
    }
}

struct DirectionEditor:View {
    @ObservedObject private var interfaceLanguage=AppLanguage.current
    @ObservedObject var model:SearchModel
    var compact=false
    let request:Int
    let send:()->Void
    let previous:()->Void
    let refine:()->Void
    @State private var focused=false
    var body:some View {
        VStack(alignment:.leading,spacing:compact ? 6:10) {
            HStack(spacing:8) {
                Image(systemName:"sparkles").font(.system(size:14,weight:.medium)).foregroundStyle(DetectiveTheme.brass)
                Text(tr("AI 辅助搜索")).font(.system(size:14,weight:.semibold)).foregroundStyle(DetectiveTheme.paper)
                Text(tr("选填")).font(.callout).foregroundStyle(DetectiveTheme.mist.opacity(0.8))
                Spacer()
                if !model.direction.isEmpty {
                    Text("\(model.direction.count) / 1000").monospacedDigit().font(.caption)
                        .foregroundStyle(model.validDirection ? DetectiveTheme.mist:Color.orange)
                    Button(tr("清空")){model.direction=""}.buttonStyle(.plain).font(.callout)
                }
            }
            BriefEditor(text:$model.direction,focused:$focused,request:request,send:send,previous:previous)
                .frame(height:compact ? 43:62)
                .overlay(alignment:.topLeading) {
                    if model.direction.isEmpty {
                        Text(tr("写下已知细节或想查的方向，例如「优先找官方组织和源码，排除入门教程」。"))
                            .font(.system(size:14)).lineSpacing(4).foregroundStyle(DetectiveTheme.mist.opacity(0.84))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            HStack(spacing:7) {
                Button {model.showClues.toggle()} label:{
                    HStack(spacing:5) {
                        Image(systemName:model.showClues ? "chevron.up":"chevron.down").font(.caption.bold())
                        Text(model.details.count>0 ? localized("本机线索 \(model.details.count)","\(model.details.count) local clues") : tr("地区、机构等"))
                    }.padding(.vertical,4)
                }.buttonStyle(.plain).foregroundStyle(DetectiveTheme.brass)
                    .help(tr("展开或收起仅在本机使用的辅助线索"))
                Divider().frame(height:12)
                Label(tr("直接搜索时，说明仅在本机筛选"),systemImage:"lock")
                    .font(.callout).foregroundStyle(DetectiveTheme.mist)
                Spacer(minLength:4)
                if focused {Text(tr("⇧↩ 换行")).font(.caption).foregroundStyle(DetectiveTheme.mist)}
                Button(action:refine) {
                    HStack(spacing:6) {
                        Text(model.focus.fromAI && !model.edited ? tr("查看检索方案") : tr("AI 提炼"))
                        Image(systemName:"arrow.up.right").font(.system(size:10,weight:.bold))
                    }.font(.system(size:13,weight:.medium))
                        .foregroundStyle(DetectiveTheme.brass)
                        .padding(.horizontal,11).frame(height:26)
                        .background(DetectiveTheme.brass.opacity(0.1),in:RoundedRectangle(cornerRadius:6))
                        .overlay(RoundedRectangle(cornerRadius:6).stroke(DetectiveTheme.brass.opacity(0.32)))
                }.buttonStyle(.plain).disabled(!model.guided || !model.valid || model.engines.isEmpty || model.running)
                    .help(tr("填写关键词和方向后，可交给已连接的云端 AI 提炼检索词。发送前可以核对内容。"))
            }
            if model.showClues {
                Divider()
                ClueFields(clues:$model.details,send:send)
            }
        }.padding(.horizontal,18).padding(.vertical,compact ? 10:15)
            .background(DetectiveTheme.ink.opacity(compact ? 1:0.87),in:RoundedRectangle(cornerRadius:12))
            .overlay(RoundedRectangle(cornerRadius:12).stroke(focused ? DetectiveTheme.brass:DetectiveTheme.edge,
                                                             lineWidth:focused ? 1.4:1))
    }
}
