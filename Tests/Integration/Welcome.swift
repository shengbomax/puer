import AppKit
import SwiftUI

/// Exercise a real first window and the native sheet without touching the installed app's defaults.
@MainActor func checkFirstWindow() {
    let app=NSApplication.shared
    precondition(Bundle.main.bundleIdentifier=="top.shengbomax.puer.mac.qa")
    let name="puer.welcome.01"
    UserDefaults.standard.set(false,forKey:name)
    app.setActivationPolicy(.accessory)
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:950,height:640),
                        styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
    window.isReleasedWhenClosed=false
    window.alphaValue=0.01
    window.appearance=NSAppearance(named:.darkAqua)
    window.contentView=NSHostingView(rootView:MainView(d:Desk()))
    window.orderFrontRegardless()
    func finish(_ message:String,_ code:Int32) -> Never {
        print(message);window.orderOut(nil);exit(code)
    }
    DispatchQueue.main.asyncAfter(deadline:.now()+1.1) {
        guard let sheet=window.attachedSheet,let view=sheet.contentView else {
            finish("FAIL first window did not present the AI picker",14)
        }
        guard view.bounds.width>=735 && view.bounds.height>=530 else {finish("FAIL clipped onboarding sheet",15)}
        print("OK first launch presents a full AI picker at minimum window size")
        let esc=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                 windowNumber:sheet.windowNumber,context:nil,characters:"\u{1B}",charactersIgnoringModifiers:"\u{1B}",
                 isARepeat:false,keyCode:53)!
        if !sheet.performKeyEquivalent(with:esc) {sheet.sendEvent(esc)}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.8) {
            guard window.attachedSheet==nil,UserDefaults.standard.bool(forKey:name) else {
                finish("FAIL skip did not return to search",16)
            }
            print("OK skip dismisses the login sheet and returns to search")
            window.contentView=NSHostingView(rootView:MainView(d:Desk()))
            DispatchQueue.main.asyncAfter(deadline:.now()+0.55) {
                guard window.attachedSheet==nil else {finish("FAIL repeated welcome",17)}
                finish("OK next window opens without onboarding",0)
            }
        }
    }
    app.run()
}
