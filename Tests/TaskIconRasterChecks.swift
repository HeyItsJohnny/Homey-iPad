import AppKit
import Foundation
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let data = try Data(contentsOf: root.appendingPathComponent("SharedTaskIcons/catalog.v1.json"))
let catalog = try JSONSerialization.jsonObject(with: data) as! [String: Any]
let icons = catalog["icons"] as! [[String:Any]]
var passed = 0
for icon in icons {
 let path = root.appendingPathComponent("Homey/Assets.xcassets/TaskIcons/\(icon["asset"] as! String).imageset/icon.svg")
 guard let image = NSImage(contentsOf: path), let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 72, pixelsHigh: 72, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { fatalError("Icon decoder failed: \(icon["id"]!)") }
 NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current = context
 image.draw(in: NSRect(x: 0,y: 0,width: 72,height: 72),from: .zero,operation: .sourceOver,fraction: 1)
 NSGraphicsContext.restoreGraphicsState()
 var visible = false
 for y in 0..<72 { for x in 0..<72 { if let c=bitmap.colorAt(x: x,y: y),c.alphaComponent>0.1 { visible=true } } }
 guard visible else { fatalError("Empty icon raster: \(icon["id"]!)") };passed+=1
}
print("PASS: \(passed) bundled SVGs decoded and rendered nonempty at 72 × 72 offline")
