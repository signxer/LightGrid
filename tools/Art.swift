import AppKit
import Foundation
let fm=FileManager.default
guard let icon=NSImage(contentsOfFile:"art/Vector.png") else{fatalError("Missing master")}
func render(_ path:String,_ w:Int,_ h:Int,_ transparent:Bool=false,draw:()->Void){
 try! fm.createDirectory(at:URL(fileURLWithPath:path).deletingLastPathComponent(),withIntermediateDirectories:true)
 let rep=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:(transparent ? CGImageAlphaInfo.premultipliedLast:CGImageAlphaInfo.noneSkipLast).rawValue)!
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current=NSGraphicsContext(cgContext:rep,flipped:false)
 NSGraphicsContext.current!.imageInterpolation = .high
 draw()
 NSGraphicsContext.restoreGraphicsState()
 try! NSBitmapImageRep(cgImage:rep.makeImage()!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
}
func tile(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ round:Bool){
 let box=NSRect(x:x,y:y,width:w,height:w)
 NSGraphicsContext.saveGraphicsState()
 if round{NSBezierPath(roundedRect:box,xRadius:w*0.225,yRadius:w*0.225).addClip()}
 icon.draw(in:box,from:.zero,operation:.copy,fraction:1)
 NSGraphicsContext.restoreGraphicsState()
}
render("ios/Assets.xcassets/AppIcon.appiconset/LightGrid.png",1024,1024){tile(0,0,1024,false)}
for n in [16,32,128,256,512]{
 for scale in 1...2{
 let size=n*scale;let k=CGFloat(size)
 render("LightGrid.iconset/icon_\(n)x\(n)"+(scale==2 ? "@2x":"")+".png",size,size,true){
 let shadow=NSShadow();shadow.shadowBlurRadius=k*0.02;shadow.shadowOffset=NSSize(width:0,height: -k*0.013);shadow.shadowColor=NSColor.black.withAlphaComponent(0.38);shadow.set()
 NSColor.black.setFill();NSBezierPath(roundedRect:NSRect(x:k*0.084,y:k*0.084,width:k*0.832,height:k*0.832),xRadius:k*0.19,yRadius:k*0.19).fill()
 shadow.shadowColor=nil;shadow.set()
 tile(k*0.08,k*0.08,k*0.84,true)
 }
 }}
for (suffix,n) in [("mdpi",48),("hdpi",72),("xhdpi",96),("xxhdpi",144),("xxxhdpi",192)]{
 render("android/res/mipmap-\(suffix)/lightgrid.png",n,n,true){tile(0,0,CGFloat(n),true)}
}
func word(_ s:String,_ x:CGFloat,_ y:CGFloat,_ n:CGFloat,_ color:NSColor,_ weight:NSFont.Weight){
 (s as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[.font:NSFont.systemFont(ofSize:n,weight:weight),.foregroundColor:color])
}
let sea=NSColor(red:0.40,green:0.97,blue:0.82,alpha:1)
render("android/res/drawable-xhdpi/banner.png",320,180){
 NSColor(red:0.01,green:0.015,blue:0.117,alpha:1).setFill();NSRect(x:0,y:0,width:320,height:180).fill()
 tile(6,21,138,false)
 word("光阶 TV",148,86,34,.white,.bold)
 word("LIGHTGRID",150,62,16,sea,.semibold)
}
render("art/Cover.png",1600,520){
 NSColor(red:0.01,green:0.015,blue:0.117,alpha:1).setFill();NSRect(x:0,y:0,width:1600,height:520).fill()
 tile(42,20,480,false)
 word("光阶   LightGrid",550,236,94,.white,.bold)
 word("无线屏幕测量工具",556,163,42,sea,.medium)
 word("macOS     /     iPhone     /     Android TV",559,100,29,.lightGray,.regular)
}
