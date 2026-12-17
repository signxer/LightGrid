import AVFoundation
import SwiftUI
import CoreVideo
class Sensor:NSObject, ObservableObject,AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
 var photos=AVCapturePhotoOutput()
 var lastShot="", shotURL:URL?, shotID:Int64 = -1
 let patterns:[OSType:[Int]]=[kCVPixelFormatType_14Bayer_GRBG:[1,0,2,1],kCVPixelFormatType_14Bayer_RGGB:[0,1,1,2],kCVPixelFormatType_14Bayer_BGGR:[2,1,1,0],kCVPixelFormatType_14Bayer_GBRG:[1,2,0,1]]
 func shoot(_ key:String,_ url:URL){
 guard lastShot != key,shotID == -1, let fmt=photos.availableRawPhotoPixelFormatTypes.first(where:{patterns[$0] != nil}) else{return}
 lastShot=key
 let settings=AVCapturePhotoSettings(rawPixelFormatType:fmt)
 shotID=settings.uniqueID;shotURL=url
 photos.capturePhoto(with:settings,delegate:self)
 }
 func photoOutput(_ output:AVCapturePhotoOutput,didFinishProcessingPhoto photo:AVCapturePhoto,error:Error?){
 q.async {
 guard self.shotID==photo.resolvedSettings.uniqueID else{return}
 defer{self.shotID = -1}
 guard error==nil,photo.isRawPhoto,let im=photo.pixelBuffer,let map=self.patterns[CVPixelBufferGetPixelFormatType(im)],let url=self.shotURL,url==self.endpoint,
 let exif=photo.metadata["{Exif}"] as? [String:Any],let iso=(exif["ISOSpeedRatings"] as? [NSNumber])?.first,let duration=exif["ExposureTime"] as? NSNumber else{return}
 guard CVPixelBufferLockBaseAddress(im,.readOnly) == kCVReturnSuccess else{return}
 defer{CVPixelBufferUnlockBaseAddress(im,.readOnly)}
 guard let ptr=CVPixelBufferGetBaseAddress(im) else{return}
 let x=CVPixelBufferGetWidth(im)/2,y=CVPixelBufferGetHeight(im)/2
 guard x>=64,y>=64 else{return}
 var planes=[[Int]](repeating:[],count:3)
 for j in y-64..<y+64 {
 let row=ptr.advanced(by:j*CVPixelBufferGetBytesPerRow(im)).assumingMemoryBound(to:UInt16.self)
 for i in x-64..<x+64 {planes[map[(j%2)*2+i%2]].append(Int(row[i]))}
 }
 let rgb=planes.map{v -> Double in
 let a=v.sorted(),n=a.count/10
 return Double(a[n..<(a.count-n)].reduce(0,+))/Double(a.count-2*n)
 }
 var req=URLRequest(url:url,timeoutInterval:2);req.httpMethod="POST"
 req.httpBody=try? JSONSerialization.data(withJSONObject:["shot":self.lastShot,"v":rgb+[iso.doubleValue,duration.doubleValue]])
 URLSession.shared.dataTask(with:req).resume()
 }
 }

 let session=AVCaptureSession(), q=DispatchQueue(label:"sensor")
 @Published var state="等待启动"
 @Published var distance="约 2.5 米"
 @Published var rgb="—"
 @Published var running=false
 var exposureIndex=0
 var endpoint:URL?,device:AVCaptureDevice?,last=0.0,busy=false,epoch=0
 func msg(_ s:String){DispatchQueue.main.async{self.state=s}}
 func stop(){running=false;q.async{self.shotID = -1;self.epoch+=1;self.endpoint=nil;self.session.stopRunning();self.session.inputs.forEach{self.session.removeInput($0)};self.session.outputs.forEach{self.session.removeOutput($0)};self.msg("已停止")}}
 func start(_ host:String,_ pin:String){
 let iso:Float=50
 let a=host.split(separator:".").compactMap{UInt8($0)}
 guard a.count==4,a.map({String($0)}).joined(separator:".")==host,(a[0]==10 || (a[0]==192 && a[1]==168) || (a[0]==172 && (16...31).contains(a[1]))),pin.count==6,pin.allSatisfy({$0.isNumber}) else{msg("检查局域网 IP 和六位码");return}
 running=true
 AVCaptureDevice.requestAccess(for:.video){ok in self.q.async{
 guard ok,let d=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back),d.isExposureModeSupported(.custom),d.isWhiteBalanceModeSupported(.locked),d.isFocusModeSupported(.locked) else{self.msg("检查相机权限和锁定能力");return}
 self.device=d;self.exposureIndex=0
 do{
 let input=try AVCaptureDeviceInput(device:d)
 let out=AVCaptureVideoDataOutput()
 out.videoSettings=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
 out.alwaysDiscardsLateVideoFrames=true
 out.setSampleBufferDelegate(self,queue:self.q)
 self.session.sessionPreset = .hd1280x720
 guard self.session.canAddInput(input) else{self.msg("无法连接镜头");return}
 self.session.addInput(input)
 guard self.session.canAddOutput(out) else{self.msg("无法输出");return}
 self.session.addOutput(out)
 self.photos=AVCapturePhotoOutput()
 if self.session.canAddOutput(self.photos){self.session.addOutput(self.photos)}
 self.session.startRunning()
 let fov=Double(d.activeFormat.videoFieldOfView)*Double.pi/180
 if fov>0 {
 let meters=1.815/(2*tan(fov/2)*9/16*0.86)
 DispatchQueue.main.async{self.distance=String(format:"约 %.1f 米",meters)}
 }
 try d.lockForConfiguration()
 d.setExposureModeCustom(duration:CMTime(value:1,timescale:60),iso:min(max(iso,d.activeFormat.minISO),d.activeFormat.maxISO),completionHandler:nil)
 let g=d.deviceWhiteBalanceGains(for:AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature:6500,tint:0))
 func clip(_ x:Float)->Float{min(d.maxWhiteBalanceGain,max(1,x))}
 d.setWhiteBalanceModeLocked(with:AVCaptureDevice.WhiteBalanceGains(redGain:clip(g.redGain),greenGain:clip(g.greenGain),blueGain:clip(g.blueGain)),completionHandler:nil)
 d.unlockForConfiguration()
 self.measuring=false
 self.focus(CGPoint(x:0.5,y:0.5))
 self.endpoint=URL(string:"http://"+host+":8765/"+pin)
 }catch{self.msg(error.localizedDescription)}
 }}
 }
 @Published var focusText="连接后自动对焦"
 var measuring=false, settleUntil=0.0
 func focus(_ point:CGPoint){
 guard let d=device,!measuring,session.isRunning else{return}
 do{
 try d.lockForConfiguration()
 defer{d.unlockForConfiguration()}
 if d.isFocusPointOfInterestSupported {d.focusPointOfInterest=point}
 if d.isFocusModeSupported(.continuousAutoFocus){d.focusMode = .continuousAutoFocus}
 else if d.isFocusModeSupported(.autoFocus){d.focusMode = .autoFocus}
 settleUntil=ProcessInfo.processInfo.systemUptime+0.65
 DispatchQueue.main.async{self.focusText="正在对焦…"}
 }catch{msg("无法启动自动对焦，请重新连接")}
 }
 func captureOutput(_ output:AVCaptureOutput,didOutput b:CMSampleBuffer,from connection:AVCaptureConnection){
 let now=ProcessInfo.processInfo.systemUptime
 guard let url=endpoint,!busy,now-last>0.18,let d=device,d.exposureMode == .custom,d.whiteBalanceMode == .locked,let im=CMSampleBufferGetImageBuffer(b) else{return}
 if !measuring {
 if d.isAdjustingFocus {settleUntil=now+0.35}
 guard now>=settleUntil else{return}
 DispatchQueue.main.async{self.focusText="自动对焦 · 轻点画面中的文字可重新对焦"}
 }
 last=now
 CVPixelBufferLockBaseAddress(im,.readOnly);defer{CVPixelBufferUnlockBaseAddress(im,.readOnly)}
 guard let ptr=CVPixelBufferGetBaseAddress(im) else{return}
 let x=CVPixelBufferGetWidth(im)/2,y=CVPixelBufferGetHeight(im)/2,s=CVPixelBufferGetBytesPerRow(im)
 var v=[[Int]](repeating:[],count:3)
 for j in y-20..<y+20 {let row=ptr.advanced(by:j*s).assumingMemoryBound(to:UInt8.self)
 for i in x-20..<x+20 {for k in 0..<3 {v[k].append(Int(row[4*i+2-k]))}}}
 let values=v.map{Double($0.sorted()[160..<1440].reduce(0,+))/1280}
 var req=URLRequest(url:url,timeoutInterval:2);req.httpMethod="POST"
 req.httpBody=try? JSONSerialization.data(withJSONObject:values+[Double(d.iso),CMTimeGetSeconds(d.exposureDuration)])
 busy=true;let e=epoch
 URLSession.shared.dataTask(with:req){data,r,err in
 self.q.async{self.busy=false;guard self.epoch==e else{return}
 let status=(r as? HTTPURLResponse)?.statusCode
 let label=status==200 ? String(data:data ?? Data(),encoding:.utf8) ?? "在线" : (status==403 ? "配对码错误" : "检查 Mac 服务和本地网络权限")
 if status==200 && label.hasPrefix("在线") && self.measuring {
 self.measuring=false
 self.focus(CGPoint(x:0.5,y:0.5))
 }
 if label.hasPrefix("光阶预检#") && !self.measuring {
 guard !d.isAdjustingFocus,ProcessInfo.processInfo.systemUptime>=self.settleUntil else{return}
 do{
 try d.lockForConfiguration()
 d.focusMode = .locked
 d.unlockForConfiguration()
 self.measuring=true
 DispatchQueue.main.async{self.focusText="测量中 · 焦点已锁定"}
 }catch{self.endpoint=nil;self.msg("锁焦失败，请重新连接");return}
 }
 if label.hasPrefix("RAW#"){self.shoot(label,url);self.msg("精细采样中，请勿移动");return}
 if label.hasPrefix("光阶预检#"), let index=Int(label.split(separator:"#").last ?? ""), (-2...3).contains(index), self.exposureIndex != index {
 do {
 try d.lockForConfiguration()
 defer{d.unlockForConfiguration()}
 let speed:Int32 = index == -2 ? 240 : (index == -1 ? 120 : 60)
 let requested=max(Float(50),d.activeFormat.minISO)*Float(1 << max(0,index))
 let duration=CMTime(value:1,timescale:speed)
 if duration >= d.activeFormat.minExposureDuration && duration <= d.activeFormat.maxExposureDuration {
 d.setExposureModeCustom(duration:duration,iso:min(requested,d.activeFormat.maxISO),completionHandler:nil)
 self.exposureIndex=index
 }
 } catch {self.msg("曝光锁定失败，请重新连接");return}
 }
 DispatchQueue.main.async{self.state=label.hasPrefix("光阶预检#") ? "正在自动测光，请勿移动" : label; self.rgb=values.map{String(format:"%.1f",$0)}.joined(separator:"   ")}
 }}.resume()
 }
}
struct TVGuide:View {
 var body:some View {
 GeometryReader { g in
 let width=g.size.width*0.86
 let height=width*9/16
 let sample=g.size.width*40/720
 ZStack {
 Rectangle().stroke(.white.opacity(0.78),lineWidth:1).frame(width:width,height:height)
 ForEach(0..<4,id: \.self){i in
 Path { p in
 p.move(to:CGPoint(x:0,y:17));p.addLine(to:.zero);p.addLine(to:CGPoint(x:17,y:0))
 }.stroke(.mint,style:StrokeStyle(lineWidth:3,lineCap:.round))
 .frame(width:width,height:height).scaleEffect(x:i%2==0 ? 1 : -1,y:i<2 ? 1 : -1)
 }
 Rectangle().stroke(.mint,lineWidth:2).frame(width:sample,height:sample)
 Circle().fill(.white).frame(width:3,height:3)
 Text("电视四角贴近绿线").font(.caption.bold()).padding(.horizontal,10).padding(.vertical,4).background(.black.opacity(0.68),in:Capsule()).offset(y: -height/2-19)
 }.shadow(color:.black.opacity(0.8),radius:2).frame(maxWidth:.infinity,maxHeight:.infinity)
 }.allowsHitTesting(false)
 }
}
class CameraView:UIView{
 weak var sensor:Sensor?
 @objc func tap(_ gesture:UITapGestureRecognizer){
 guard let sensor=sensor,let preview=layer as? AVCaptureVideoPreviewLayer,preview.connection != nil else{return}
 let pos=preview.captureDevicePointConverted(fromLayerPoint:gesture.location(in:self))
 sensor.q.async{sensor.focus(pos)}
 }
 override class var layerClass:AnyClass{AVCaptureVideoPreviewLayer.self}}
struct Preview:UIViewRepresentable{
 let sensor:Sensor
 let session:AVCaptureSession
 func makeUIView(context:Context)->CameraView{let v=CameraView();v.sensor=sensor;v.addGestureRecognizer(UITapGestureRecognizer(target:v,action:#selector(CameraView.tap(_:))));let l=v.layer as! AVCaptureVideoPreviewLayer;l.session=session;l.videoGravity = .resizeAspectFill;return v}
 func updateUIView(_ v:CameraView,context:Context){}
}
@main struct GrayPhone:App{
 @StateObject var sensor=Sensor()
 @AppStorage("host") var host=""
 @State var pin=""

 @Environment(\.scenePhase) var phase
 var body:some Scene{WindowGroup{
 ScrollView{VStack(alignment:.leading,spacing:16){
 Text("光阶  /  03").font(.largeTitle.bold())
 Text("后置主摄  ·  自动测光  ·  仅发送测量值").font(.caption)
 Preview(sensor:sensor,session:sensor.session).aspectRatio(1.22,contentMode:.fit).overlay(TVGuide()).clipShape(RoundedRectangle(cornerRadius:20))
 Text(sensor.focusText).font(.footnote).foregroundStyle(.mint)
 Text("82 英寸 · 竖握手机，距屏幕"+sensor.distance).font(.headline)
 Text("镜头与屏幕中心齐平。电视超框就后退，框内留白太多就靠近。").font(.footnote).foregroundStyle(.secondary)
 Text(sensor.state).foregroundStyle(.mint)
 Text(sensor.rgb).font(.system(.body,design:.monospaced))
 Group{TextField("Mac 局域网 IP",text:$host).keyboardType(.numbersAndPunctuation)
 SecureField("六位配对码",text:$pin).keyboardType(.numberPad)
 }.disabled(sensor.running).textFieldStyle(.roundedBorder)
 Button(sensor.running ? "停止采集" : "连接"){UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil);if sensor.running{sensor.stop()}else{sensor.start(host,pin)}}.buttonStyle(.borderedProminent).tint(.mint).foregroundColor(.black)
 Text("准星对准屏幕中心。在 Mac 上点开始，曝光会自动调整并锁定。").font(.footnote)
 }.padding(22)}.scrollDismissesKeyboard(.immediately).preferredColorScheme(.dark).onChange(of:sensor.running){ UIApplication.shared.isIdleTimerDisabled=sensor.running }.onChange(of:phase){if phase == .background{sensor.stop()}}
 }}
}