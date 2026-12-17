import AVFoundation
import SwiftUI
import CoreVideo
class Sensor:NSObject, ObservableObject,AVCaptureVideoDataOutputSampleBufferDelegate {
 let session=AVCaptureSession(), q=DispatchQueue(label:"sensor")
 @Published var state="等待启动"
 @Published var rgb="—"
 @Published var running=false
 var exposureIndex=0
 var endpoint:URL?,device:AVCaptureDevice?,last=0.0,busy=false,epoch=0
 func msg(_ s:String){DispatchQueue.main.async{self.state=s}}
 func stop(){running=false;q.async{self.epoch+=1;self.endpoint=nil;self.session.stopRunning();self.session.inputs.forEach{self.session.removeInput($0)};self.session.outputs.forEach{self.session.removeOutput($0)};self.msg("已停止")}}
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
 self.session.addOutput(out);self.session.startRunning()
 try d.lockForConfiguration()
 d.setExposureModeCustom(duration:CMTime(value:1,timescale:60),iso:min(max(iso,d.activeFormat.minISO),d.activeFormat.maxISO),completionHandler:nil)
 let g=d.deviceWhiteBalanceGains(for:AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature:6500,tint:0))
 func clip(_ x:Float)->Float{min(d.maxWhiteBalanceGain,max(1,x))}
 d.setWhiteBalanceModeLocked(with:AVCaptureDevice.WhiteBalanceGains(redGain:clip(g.redGain),greenGain:clip(g.greenGain),blueGain:clip(g.blueGain)),completionHandler:nil)
 d.unlockForConfiguration()
 self.msg("正在锁定，请将准星对准屏幕中心")
 let e=self.epoch
 self.q.asyncAfter(deadline:.now()+2){
 guard self.epoch==e else{return}
 do{try d.lockForConfiguration();d.focusMode = .locked;d.unlockForConfiguration()
 self.endpoint=URL(string:"http://"+host+":8765/"+pin)
 }catch{self.msg("锁焦失败")}
 }
 }catch{self.msg(error.localizedDescription)}
 }}
 }
 func captureOutput(_ output:AVCaptureOutput,didOutput b:CMSampleBuffer,from connection:AVCaptureConnection){
 let now=ProcessInfo.processInfo.systemUptime
 guard let url=endpoint,!busy,now-last>0.18,let d=device,d.exposureMode == .custom,d.whiteBalanceMode == .locked,let im=CMSampleBufferGetImageBuffer(b) else{return}
 last=now
 CVPixelBufferLockBaseAddress(im,.readOnly);defer{CVPixelBufferUnlockBaseAddress(im,.readOnly)}
 guard let ptr=CVPixelBufferGetBaseAddress(im) else{return}
 let x=CVPixelBufferGetWidth(im)/2,y=CVPixelBufferGetHeight(im)/2,s=CVPixelBufferGetBytesPerRow(im)
 var v=[0,0,0]
 for j in y-20..<y+20 {let row=ptr.advanced(by:j*s).assumingMemoryBound(to:UInt8.self)
 for i in x-20..<x+20 {for k in 0..<3 {v[k]+=Int(row[4*i+2-k])}}}
 let values=v.map{Double($0)/1600}
 var req=URLRequest(url:url,timeoutInterval:2);req.httpMethod="POST"
 req.httpBody=try? JSONSerialization.data(withJSONObject:values+[Double(d.iso),CMTimeGetSeconds(d.exposureDuration)])
 busy=true;let e=epoch
 URLSession.shared.dataTask(with:req){data,r,err in
 self.q.async{self.busy=false;guard self.epoch==e else{return}
 let status=(r as? HTTPURLResponse)?.statusCode
 let label=status==200 ? String(data:data ?? Data(),encoding:.utf8) ?? "在线" : (status==403 ? "配对码错误" : "检查 Mac 服务和本地网络权限")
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
class CameraView:UIView{override class var layerClass:AnyClass{AVCaptureVideoPreviewLayer.self}}
struct Preview:UIViewRepresentable{
 let session:AVCaptureSession
 func makeUIView(context:Context)->CameraView{let v=CameraView();let l=v.layer as! AVCaptureVideoPreviewLayer;l.session=session;l.videoGravity = .resizeAspectFill;return v}
 func updateUIView(_ v:CameraView,context:Context){}
}
@main struct GrayPhone:App{
 @StateObject var sensor=Sensor()
 @AppStorage("host") var host=""
 @State var pin=""

 @Environment(\.scenePhase) var phase
 var body:some Scene{WindowGroup{
 ScrollView{VStack(alignment:.leading,spacing:16){
 Text("光阶  /  02").font(.largeTitle.bold())
 Text("后置主摄  ·  自动测光  ·  仅发送测量值").font(.caption)
 Preview(session:sensor.session).frame(height:250).clipShape(RoundedRectangle(cornerRadius:20)).overlay(Rectangle().stroke(.mint,lineWidth:2).frame(width:28,height:28))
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