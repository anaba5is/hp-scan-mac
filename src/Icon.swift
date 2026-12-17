// swift Icon.swift
import CoreGraphics
import Foundation
import ImageIO

func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(rgb >> 16)/255, green: CGFloat((rgb >> 8)&255)/255,
            blue: CGFloat(rgb&255)/255, alpha: alpha)
}
let space = CGColorSpaceCreateDeviceRGB()
func render(_ size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size)/1024
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: scale, y: -scale)
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat,
             _ top: Int, _ bottom: Int, _ depth: CGFloat = 0) {
        let path = CGPath(roundedRect: CGRect(x:x,y:y,width:w,height:h),
                          cornerWidth:r,cornerHeight:r,transform:nil)
        if depth > 0 {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width:0,height: -depth*scale), blur: depth*scale*2,
                          color: color(0x021f34,0.38))
            ctx.addPath(path); ctx.setFillColor(color(bottom)); ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        let gradient = CGGradient(colorsSpace: space, colors:[color(top),color(bottom)] as CFArray, locations:nil)!
        ctx.drawLinearGradient(gradient,start:CGPoint(x:x,y:y),end:CGPoint(x:x,y:y+h),options:[])
        ctx.restoreGState()
    }
    box(100,100,824,824,188,0x5cf3df,0x064979,14)
    box(104,105,816,810,184,0x1cdcc3,0x005170)
    box(215,403,594,313,85,0x125665,0x082e48,24)
    box(288,221,448,344,35,0xffffff,0xade1e5,11)
    box(347,289,197,29,14,0x0cb9b1,0x079caa)
    box(347,353,325,22,11,0x92b8c9,0x92b8c9)
    box(347,401,266,22,11,0x92b8c9,0x92b8c9)
    box(201,476,622,235,66,0x68ffed,0x006275,16)
    box(202,495,620,200,60,0x1dcbbc,0x05839a)
    box(264,574,496,76,38,0x063349,0x085968)
    box(299,612,426,177,30,0xb3dedd,0xffffff,13)
    box(257,479,510,19,9,0xe0fffc,0x66fff6,5)
    box(726,521,32,32,16,0xffffff,0xc8ff9b)
    return ctx.makeImage()!
}
let folder = URL(fileURLWithPath:"Scan.iconset",isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
for points in [16,32,128,256,512] {
    for multiplier in [1,2] {
        let suffix = multiplier == 2 ? "@2x" : ""
        let file = folder.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        let dest = CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,render(points*multiplier),nil)
        precondition(CGImageDestinationFinalize(dest))
    }
}
func chunk(_ key: String, _ payload: Data) -> Data {
    var length = UInt32(payload.count + 8).bigEndian
    return Data(key.utf8) + withUnsafeBytes(of:&length){Data($0)} + payload
}
var entries = Data()
for (i, tag) in ["icp4","ic11","icp5","ic12","ic07","ic13","ic08","ic14","ic09","ic10"].enumerated() {
    let n = [16,32,128,256,512][i/2]
    let suffix = i%2 == 1 ? "@2x" : ""
    let bytes = try Data(contentsOf:folder.appendingPathComponent("icon_\(n)x\(n)\(suffix).png"))
    entries.append(chunk(tag,bytes))
}
try chunk("icns", entries).write(to:URL(fileURLWithPath:"Scan.icns"))
