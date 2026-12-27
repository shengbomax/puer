import SwiftUI

/// The lens orbits its working position. The grip follows the handle, while the
/// elbow solves the two-link arm in the same coordinate system as the coat.
struct DetectiveMark:View {
    let phase: Double
    var body:some View {
        Canvas { g, size in
            let unit=min(size.width,size.height)/156
            g.translateBy(x:(size.width-156*unit)/2,y:(size.height-156*unit)/2)
            g.scaleBy(x:unit,y:unit)
            let t=phase*2*Double.pi
            let ink=Color(red:0.045,green:0.086,blue:0.091)
            let coat=Color(red:0.137,green:0.257,blue:0.245)
            let trim=Color(red:0.349,green:0.490,blue:0.442)
            let gold=DetectiveTheme.brass
            let tan=Color(red:0.814,green:0.549,blue:0.273)
            let brown=Color(red:0.359,green:0.212,blue:0.122)
            func point(_ x:Double,_ y:Double)->CGPoint {.init(x:x,y:y)}
            func disk(_ p:CGPoint,_ r:Double)->Path {Path(ellipseIn:CGRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r))}
            func path(_ points:[CGPoint],closed:Bool=false)->Path {
                Path { line in line.addLines(points);if closed {line.closeSubpath()} }
            }
            func stroke(_ points:[CGPoint],_ color:Color,_ line:Double=1.5) {
                g.stroke(path(points),with:.color(color),style:StrokeStyle(lineWidth:line,lineCap:.round,lineJoin:.round))
            }
            func fill(_ points:[CGPoint],_ color:Color) {g.fill(path(points,closed:true),with:.color(color))}
            let center=point(78,78)
            g.fill(disk(center,68),with:.color(coat.opacity(0.21)))
            g.stroke(disk(center,69),with:.color(gold.opacity(0.32)),lineWidth:0.9)
            for i in 0..<36 {
                let a=Double(i)*Double.pi/18
                let r:Double=i%3==0 ? 63:66
                stroke([point(78+cos(a)*r,78+sin(a)*r),point(78+cos(a)*69,78+sin(a)*69)],gold.opacity(0.38),0.8)
            }
            var arc=Path()
            arc.addArc(center:center,radius:72,startAngle:.radians(t-1.1),endAngle:.radians(t),clockwise:false)
            g.stroke(arc,with:.color(gold),style:StrokeStyle(lineWidth:2,lineCap:.round))
            g.fill(disk(point(78+72*cos(t),78+72*sin(t)),3.1),with:.color(gold))
            let sway=sin(t)*1.8
            // A blank silhouette under the checked deerstalker, with no facial features.
            g.translateBy(x:sway,y:cos(t)*1.4)
            let head=Path { p in
                p.move(to:point(39,57));p.addQuadCurve(to:point(89,57),control:point(68,20))
                p.addCurve(to:point(78,88),control1:point(92,73),control2:point(84,79))
                p.addLine(to:point(77,96));p.addLine(to:point(50,91));p.addLine(to:point(50,78))
                p.addQuadCurve(to:point(39,57),control:point(39,71));p.closeSubpath()
            }
            g.fill(head,with:.color(ink));g.stroke(head,with:.color(trim),lineWidth:1.5)
            let crown=Path { p in
                p.move(to:point(32,57))
                p.addCurve(to:point(63,26),control1:point(37,38),control2:point(44,27))
                p.addCurve(to:point(94,53),control1:point(83,26),control2:point(89,43))
                p.addQuadCurve(to:point(32,57),control:point(60,49))
                p.closeSubpath()
            }
            g.fill(crown,with:.color(tan))
            g.drawLayer { layer in
                layer.clip(to:crown)
                for offset in stride(from:10.0,through:103.0,by:10) {
                    for d in [-1.0,1.0] {
                        let stripe=path([point(offset,23),point(offset+d*22,60)])
                        layer.stroke(stripe,with:.color(brown.opacity(0.65)),lineWidth:2.8)
                        layer.stroke(stripe.applying(CGAffineTransform(translationX:3,y:0)),with:.color(gold),lineWidth:0.7)
                    }
                }
            }
            g.stroke(crown,with:.color(gold),lineWidth:1.5)
            fill([point(32,55),point(20,65),point(45,59),point(88,58),point(107,61),point(94,51),point(63,49)],brown)
            stroke([point(21,64),point(35,55),point(65,50),point(93,52),point(106,61),point(85,58)],gold,2)
            fill([point(53,22),point(55,30),point(64,27),point(75,30),point(74,21),point(64,25)],tan)
            stroke([point(64,28),point(55,38),point(53,53)],brown,2)
            fill([point(39,56),point(40,67),point(52,69),point(60,52)],tan)
            stroke([point(44,55),point(44,64),point(50,65),point(55,53)],brown)
            g.translateBy(x:-sway,y:-cos(t)*1.4)
            // Turned-up collar and cape.
            let cape=Path { p in
                p.move(to:point(31,127));p.addQuadCurve(to:point(47,88),control:point(27,102))
                p.addLine(to:point(37,73));p.addLine(to:point(71,83));p.addLine(to:point(92,76))
                p.addLine(to:point(87,91));p.addQuadCurve(to:point(104,136),control:point(108,109))
                p.addQuadCurve(to:point(31,127),control:point(63,151));p.closeSubpath()
            }
            g.fill(cape,with:.color(coat));g.stroke(cape,with:.color(trim),lineWidth:1.8)
            fill([point(39,75),point(71,84),point(91,77),point(75,115),point(59,88)],ink)
            fill([point(39,75),point(59,87),point(75,118),point(45,100),point(52,93)],trim)
            stroke([point(39,75),point(59,87),point(75,118)],gold,1.2)
            stroke([point(72,114),point(72,135)],ink,2.4)
            for y in [120.0,130.0] {g.fill(disk(point(80,y),1.8),with:.color(gold))}
            let lens=point(110+cos(t)*12,66+sin(t)*13)
            let tilt=2.05+0.23*cos(t)
            let hand=point(lens.x+32*cos(tilt),lens.y+32*sin(tilt))
            let shoulder=point(79,99)
            let dx=hand.x-shoulder.x, dy=hand.y-shoulder.y
            let distance=max(1,hypot(dx,dy))
            let reach=sqrt(max(0,24*24-distance*distance/4))
            let elbow=point(shoulder.x+dx/2-dy*reach/distance,shoulder.y+dy/2+dx*reach/distance)
            stroke([shoulder,elbow,hand],ink,17)
            stroke([shoulder,elbow,hand],coat,13)
            stroke([point(elbow.x+5,elbow.y),point(hand.x+5,hand.y)],trim,1.7)
            let end=point(lens.x+42*cos(tilt),lens.y+42*sin(tilt))
            let rim=point(lens.x+18*cos(tilt),lens.y+18*sin(tilt))
            stroke([rim,end],ink,8)
            stroke([rim,end],gold,4.8)
            g.fill(disk(hand,7.6),with:.color(ink));g.stroke(disk(hand,7.6),with:.color(trim),lineWidth:1.4)
            g.fill(disk(lens,19),with:.radialGradient(Gradient(colors:[trim.opacity(0.78),coat,ink]),center:lens,startRadius:1,endRadius:21))
            g.stroke(disk(lens,19),with:.color(ink),lineWidth:6)
            g.stroke(disk(lens,19),with:.color(gold),lineWidth:3.4)
            var reflection=Path()
            reflection.addArc(center:lens,radius:13,startAngle:.radians(3.3+0.25*sin(t)),endAngle:.radians(4.54+0.25*sin(t)),clockwise:false)
            g.stroke(reflection,with:.color(DetectiveTheme.paper),style:StrokeStyle(lineWidth:2,lineCap:.round))
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}

struct DetectiveProgress:View {
    let label:String
    var detail=""
    /// nil means a model provider that reports no measured fraction.
    var fraction:Double?=nil
    var compact=false
    var started:Date?=nil
    @State private var appeared=Date()
    @Environment(\.accessibilityReduceMotion) private var reduce
    static func percent(fraction:Double?,elapsed:TimeInterval)->Int {
        if let fraction {return min(100,max(0,Int((fraction*100).rounded(.down))))}
        return min(95,Int(5+91*(1-exp(-max(0,elapsed)/27))))
    }
    var body:some View {
        TimelineView(.animation(minimumInterval:reduce ? 1:1/30)) { clock in
            let seconds=max(0,clock.date.timeIntervalSince(started ?? appeared))
            readout(seconds:seconds,reduce:reduce)
        }
    }
    func readout(seconds:TimeInterval,reduce:Bool)->some View {
        let percent=Self.percent(fraction:fraction,elapsed:seconds)
        return HStack(spacing:compact ? 12:21) {
            DetectiveMark(phase:reduce ? 0.86:seconds.truncatingRemainder(dividingBy:2.8)/2.8)
                .frame(width:compact ? 48:132,height:compact ? 48:132)
            VStack(alignment:.leading,spacing:compact ? 5:10) {
                HStack(spacing:10) {
                    Text(label).font(.system(size:compact ? 13:16,weight:.semibold)).lineLimit(compact ? 1:2).minimumScaleFactor(0.88)
                    Spacer(minLength:5)
                    if fraction == nil {Text("预估").font(.caption).foregroundStyle(DetectiveTheme.mist)}
                    Text("\(percent)%").monospacedDigit().font(.system(size:compact ? 14:18,weight:.medium,design:.rounded))
                        .foregroundStyle(DetectiveTheme.brass)
                }
                GeometryReader { track in
                    Capsule().fill(DetectiveTheme.edge).overlay(alignment:.leading) {
                        Capsule().fill(DetectiveTheme.accent).frame(width:track.size.width*CGFloat(percent)/100)
                            .animation(reduce ? nil:.easeOut(duration:0.28),value:percent)
                    }
                }.frame(height:compact ? 3:5)
                if !detail.isEmpty {Text(detail).font(.callout).lineLimit(1).truncationMode(.middle).foregroundStyle(DetectiveTheme.mist)}
            }.frame(maxWidth:compact ? 540:315)
        }.foregroundStyle(DetectiveTheme.paper)
            .accessibilityElement(children:.combine)
            .accessibilityValue((fraction == nil ? "预估 ":"")+"\(percent)%")
    }
}
