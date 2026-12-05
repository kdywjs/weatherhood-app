import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
// All twelve plates share this 224 x 438 grid. No character, stars or falling precipitation.
let root = CommandLine.arguments[1]
let W = 224, H = 438
func color(_ hex: Int) -> CGColor { CGColor(red: Double((hex >> 16)&255)/255, green: Double((hex >> 8)&255)/255, blue: Double(hex&255)/255, alpha: 1) }
let kinds = ["Clear", "Clouds", "Overcast", "Rain", "Snow", "Mixed"]
for night in [false, true] {
 for (index, kind) in kinds.enumerated() {
  let c = CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:W*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.setShouldAntialias(false); c.translateBy(x:0,y:CGFloat(H)); c.scaleBy(x:1,y:-1)
  let sky = (night ? [0x211E55,0x252253,0x393354,0x252D50,0x34355D,0x303457] : [0x63A1F6,0x75A4F1,0xAAA0CE,0x647EAE,0xA1B2E2,0x949EC8])[index]
  let ground = (night ? [0xAE8BC7,0xA48ABD,0x9B84B1,0x9384AB,0xA49AC6,0x9B92BB] : [0xF8C4E5,0xEBC1E5,0xD5B8DF,0xC7AFCD,0xD9C8ED,0xCAB9DC])[index]
  let cloudTop = night ? (index == 3 ? 0x4D5C87 : index == 2 ? 0x5C547E : 0x777FB0) : (index == 3 ? 0x8EA0C5 : index == 2 ? 0xBBB0D8 : 0xF9E8F0)
  let cloudBottom = night ? 0x575E8E : (index == 3 ? 0x7D90B9 : 0xD4C3EC)
  c.setFillColor(color(sky)); c.fill(CGRect(x:0,y:0,width:W,height:H))
  func cloud(_ x:Double,_ y:Double,_ scale:Double) {
   let pts:[(Double,Double)] = [(0,19),(6,19),(6,13),(13,13),(13,8),(20,8),(20,2),(30,2),(30,0),(38,0),(38,5),(44,5),(44,11),(51,11),(51,8),(61,8),(61,12),(68,12),(68,18),(77,18),(77,21),(85,21),(85,27),(0,27)]
   c.beginPath()
   for (i,p) in pts.enumerated(){ let point=CGPoint(x:(x+p.0*scale).rounded(),y:(y+p.1*scale).rounded()); if i==0 {c.move(to:point)} else {c.addLine(to:point)} }
   c.closePath();c.setFillColor(color(cloudTop));c.fillPath()
   c.setFillColor(color(cloudBottom));c.fill(CGRect(x:x.rounded(),y:(y+23*scale).rounded(),width:(85*scale).rounded(),height:(4*scale).rounded()))
  }
  if index == 0 { cloud(-26,164,0.82);cloud(185,229,0.8) }
  else if index == 1 {cloud(-12,35,1.35);cloud(121,83,1.45);cloud(-27,148,1.0);cloud(180,204,0.9);cloud(155,13,0.6)}
  else {
   cloud(-20,25,1.7);cloud(107,5,1.9);cloud(-46,97,1.8);cloud(89,76,1.9);cloud(168,145,1.25)
  }
  // A single immutable horizon. Quantize every column to the pixel grid.
  c.setFillColor(color(ground))
  for x in 0..<W {let dx=Double(x-W/2)/Double(W/2);let top=Int(297+13*dx*dx); c.fill(CGRect(x:x,y:top,width:1,height:H-top))}
  let craters:[(Double,Double,Double,Double)] = [(18,330,33,11),(185,321,20,7),(125,381,20,7),(166,375,52,21),(-12,408,79,29)]
  for (i,r) in craters.enumerated() {
   c.setFillColor(color(night ? 0xAE73AD : 0xF0A0D3));c.fillEllipse(in:CGRect(x:r.0+2,y:r.1+2,width:r.2,height:r.3+1))
   c.setFillColor(color(night ? 0x8271AA : 0xB795CD));c.fillEllipse(in:CGRect(x:r.0,y:r.1,width:r.2,height:r.3))
   if kind == "Snow" || (kind == "Mixed" && i%2 == 0) {
    c.setFillColor(color(night ? 0xD9DDF5 : 0xF5F4FF))
    // Decorative caps, not inferred snow-depth data.
    for j in 0..<Int(r.2)-4 {let dy = (j/4)%2;c.fill(CGRect(x:r.0+2+Double(j),y:r.1+Double(dy),width:1,height:3))}
   }
  }
  if kind == "Rain" || kind == "Mixed" {
   c.setFillColor(color(night ? 0x797FA4 : 0xA2A7C9))
   c.fillEllipse(in:CGRect(x:45,y:354,width:26,height:4));c.fillEllipse(in:CGRect(x:173,y:351,width:20,height:3))
  }
  let name = "PixelPlanet" + (night ? "Night" : "Day") + kind
  let folder=URL(fileURLWithPath:root).appendingPathComponent(name+".imageset")
  try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
  let dest=CGImageDestinationCreateWithURL(folder.appendingPathComponent("background.png") as CFURL,UTType.png.identifier as CFString,1,nil)!
  CGImageDestinationAddImage(dest,c.makeImage()!,nil);precondition(CGImageDestinationFinalize(dest))
  let json="{\"images\":[{\"filename\":\"background.png\",\"idiom\":\"universal\"}],\"info\":{\"author\":\"xcode\",\"version\":1}}"
  try json.write(to:folder.appendingPathComponent("Contents.json"),atomically:true,encoding:.utf8)
 }
}
print("Generated 12 aligned pixel plates")
