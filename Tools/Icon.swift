// Package the square master as a full macOS ICNS, including small and Retina sizes.
// From the project root: swift Tools/Icon.swift
import AppKit

let file = URL(fileURLWithPath:"Tools/Artwork/Detective.png")
let folder = URL(fileURLWithPath:".build/Desk.iconset")
try FileManager.default.createDirectory(at:folder, withIntermediateDirectories:true)
guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
      let art = CGImageSourceCreateImageAtIndex(source,0,nil), art.width == art.height else {
    fatalError("Expected a square PNG master")
}

func icon(_ pixels: Int) -> Data {
    let n = CGFloat(pixels)
    let ctx = CGContext(data:nil,width:pixels,height:pixels,bitsPerComponent:8,bytesPerRow:0,
                        space:CGColorSpace(name:CGColorSpace.sRGB)!,
                        bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.scaleBy(x:n/1024,y:n/1024)
    let bounds = CGRect(x:100,y:100,width:824,height:824)
    let shape = CGMutablePath()
    shape.move(to:CGPoint(x:512,y:924))
    for i in 0..<4 {
        let transform = CGAffineTransform(translationX:512,y:512)
            .rotated(by:-CGFloat(i) * .pi / 2).translatedBy(x:-512,y:-512)
        shape.addLine(to:CGPoint(x:624,y:924),transform:transform)
        shape.addCurve(to:CGPoint(x:868,y:868), control1:CGPoint(x:766,y:924),
                       control2:CGPoint(x:822,y:914),transform:transform)
        shape.addCurve(to:CGPoint(x:924,y:624), control1:CGPoint(x:914,y:822),
                       control2:CGPoint(x:924,y:766),transform:transform)
        shape.addLine(to:CGPoint(x:924,y:512),transform:transform)
    }
    shape.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset:CGSize(width:0,height:-9*n/1024),blur:20*n/1024,
                  color:CGColor(gray:0,alpha:0.28))
    ctx.addPath(shape)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(shape)
    ctx.clip()
    ctx.draw(art,in:bounds)
    let rep = NSBitmapImageRep(cgImage:ctx.makeImage()!)
    return rep.representation(using:.png,properties:[:])!
}
for base in [16,32,128,256,512] {
    for mult in [1,2] {
        let name = "icon_\(base)x\(base)" + (mult == 2 ? "@2x":"") + ".png"
        try icon(base*mult).write(to:folder.appendingPathComponent(name))
    }
}
let proc = Process()
proc.executableURL = URL(fileURLWithPath:"/usr/bin/iconutil")
proc.arguments = ["-c","icns",folder.path,"-o","Resources/Desk.icns"]
try proc.run()
proc.waitUntilExit()
exit(proc.terminationStatus)
