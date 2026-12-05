import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
// Main-only sunny plate. Sun and clouds are separate SpriteKit nodes.
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let w = 224, h = 438
let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
c.setShouldAntialias(false)
c.translateBy(x:0,y:CGFloat(h));c.scaleBy(x:1,y:-1)
func color(_ hex: Int) -> CGColor { CGColor(red:Double((hex>>16)&255)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255,alpha:1) }
func ellipse(_ rect: CGRect, _ hex: Int) { c.setFillColor(color(hex)); c.fillEllipse(in:rect) }
c.setFillColor(color(0x98C6F0)); c.fill(CGRect(x:0,y:0,width:w,height:h))
c.setFillColor(color(0xF8C4E5))
for x in 0..<w { let dx=Double(x-w/2)/Double(w/2);let top=Int(297+13*dx*dx);c.fill(CGRect(x:x,y:top,width:1,height:h-top)) }
// Restore the original flat ground colors, markings and shared coordinates.
for r in [CGRect(x:18,y:330,width:33,height:11),CGRect(x:185,y:321,width:20,height:7),
          CGRect(x:125,y:381,width:20,height:7),CGRect(x:166,y:375,width:52,height:21),
          CGRect(x:-12,y:408,width:79,height:29)] {
    ellipse(CGRect(x:r.minX+2,y:r.minY+2,width:r.width,height:r.height+1),0xF0A0D3)
    ellipse(r,0xB795CD)
}
let folder=root.appendingPathComponent("MainPlanetDayClear.imageset")
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
let destination=CGImageDestinationCreateWithURL(folder.appendingPathComponent("background.png") as CFURL,UTType.png.identifier as CFString,1,nil)!
CGImageDestinationAddImage(destination,c.makeImage()!,nil)
precondition(CGImageDestinationFinalize(destination))
try "{\"images\":[{\"filename\":\"background.png\",\"idiom\":\"universal\"}],\"info\":{\"author\":\"xcode\",\"version\":1}}".write(to:folder.appendingPathComponent("Contents.json"),atomically:true,encoding:.utf8)
