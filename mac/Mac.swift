import SwiftUI
import AppKit
struct Reading:Decodable {
 var msg="启动测量服务…",ip="",code="",phone=false,rgb=[Double](),progress=0.0,busy=false,stages=["待测","待测","待测"],notes=["","",""],report="",tv="未检查",exp="",patch="",ready=false
}
let mint=Color(red:0.42,green:0.92,blue:0.76)
let home=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/LightGrid")
let targetHost=(try? String(contentsOf:FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".lightgrid-tv"),encoding:.utf8))?.trimmingCharacters(in:.whitespacesAndNewlines) ?? "请配置电视地址"
class Station:ObservableObject {
 @Published var r=Reading()
 let p=Process(),input=Pipe(),output=Pipe()
 init(){
  p.executableURL=URL(fileURLWithPath:"/usr/bin/python3")
  p.arguments=["-B","-u",Bundle.main.path(forResource:"panel",ofType:"py")!]
  p.standardInput=input;p.standardOutput=output
  do{try p.run()}catch{r.msg=error.localizedDescription;return}
  DispatchQueue.global().async{
   var data=Data()
   while true {
    let block=self.output.fileHandleForReading.availableData
    if block.isEmpty{break}
    data.append(block)
    while let idx=data.firstIndex(of:10){
     if let s=try? JSONDecoder().decode(Reading.self,from:data.prefix(upTo:idx)){
      DispatchQueue.main.async{self.r=s}
     }
     data.removeSubrange(...idx)
    }
   }
   DispatchQueue.main.async{self.r.msg="服务已退出，请重新打开光阶";self.r.ready=false;self.r.phone=false}
  }
 }
 func action(_ s:String){try? input.fileHandleForWriting.write(contentsOf:Data((s+"\n").utf8))}
 func end(){if p.isRunning{p.terminate()}}
}
extension View{
 func card()->some View{self.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:17)).overlay(RoundedRectangle(cornerRadius:17).stroke(.white.opacity(0.08)))}
}
struct Panel:View{
 @StateObject var model=Station()
 @State var ask=false
 let names=["SDR","HDR10","Dolby Vision"]
 let subs=["Rec. 709","PQ  /  BT.2020","Profile 8.1"]
 var body:some View{
 let s=model.r
 VStack(alignment:.leading,spacing:16){
 HStack{
 Image(systemName:"circle.lefthalf.filled").font(.system(size:33)).foregroundStyle(mint)
 Text("光阶").font(.largeTitle.bold())
 Text("无线测量   /   小米大师 82″").foregroundStyle(.secondary)
 Spacer()
 Button("查看报告",systemImage:"folder"){NSWorkspace.shared.open(s.report.isEmpty ? home.appendingPathComponent("测量报告") : URL(fileURLWithPath:s.report))}
 Button("帮助",systemImage:"questionmark.circle"){NSWorkspace.shared.open(Bundle.main.resourceURL!.appendingPathComponent("Guide.txt"))}
 }
 HStack(alignment:.top,spacing:14){
 VStack(alignment:.leading,spacing:11){
 Label("01   电视   ·   "+s.tv,systemImage:"tv").font(.headline)
 Text("\(targetHost)   /   内置播放器").font(.system(.body,design:.monospaced))
 HStack{Button("检查"){model.action("check")};Button("安装电视端"){ask=true};Button("显示白块"){model.action("white")};Button("退出画面"){model.action("exit")}}.disabled(s.busy)
 }.card()
 VStack(alignment:.leading,spacing:11){
 Label(s.phone ? "02   GrayPhone 已在线":"02   连接 GrayPhone",systemImage:"iphone").font(.headline).foregroundStyle(s.phone ? mint:.white)
 Text(s.ip.isEmpty ? "等待局域网" : s.ip+"    /    "+s.code).font(.system(.body,design:.monospaced).bold()).foregroundStyle(mint)
 Text(s.phone ? s.exp : "在手机中填写上面的地址和六位码").foregroundStyle(.secondary).frame(height:22)
 }.card()
 }
 HStack(spacing:22){
 ZStack{
 RoundedRectangle(cornerRadius:9).fill(.black).frame(width:180,height:102)
 Rectangle().fill(s.rgb.count==3 ? Color(red:s.rgb[0]/255,green:s.rgb[1]/255,blue:s.rgb[2]/255):Color.gray).frame(width:60,height:34)
 Image(systemName:"plus.viewfinder").foregroundStyle(.white).shadow(radius:1)
 }
 VStack(alignment:.leading,spacing:9){
 Text(s.patch.isEmpty ? "中心取样   ·   主摄 1×" : s.patch).font(.title3.bold())
 Text("保持镜头垂直屏幕，准星落在色块中央。无需拍到四角。").foregroundStyle(.secondary)
 Text(s.rgb.count==3 ? String(format:"R  %5.1f     G  %5.1f     B  %5.1f",s.rgb[0],s.rgb[1],s.rgb[2]) : "R   —      G   —      B   —").font(.system(.body,design:.monospaced)).foregroundStyle(mint)
 }
 Spacer()
 }.card()
 HStack(spacing:14){
 ForEach(0..<3,id:\.self){i in
 VStack(alignment:.leading,spacing:7){
 HStack{Text(names[i]).font(.title3.bold());Spacer();Text(s.stages[i]).foregroundStyle(s.stages[i]=="需复核" ? Color.orange:mint)}
 Text(subs[i]).font(.caption).foregroundStyle(.secondary)
 Text(s.notes[i].isEmpty ? "12 个色块  +  参考白复测" : s.notes[i]).font(.callout).frame(maxWidth:.infinity,minHeight:57,alignment:.topLeading).fixedSize(horizontal:false,vertical:true)
 }.card()
 }}
 ProgressView(value:s.progress).tint(mint)
 HStack{
 VStack(alignment:.leading,spacing:5){
 Text(s.msg).font(.headline).lineLimit(2)
 Text("自动测光并检查漂移，保留电视原设置。仅在可信家庭网络使用。").font(.callout).foregroundStyle(.secondary)
 }
 Spacer()
 Button(s.busy ? "停止" : "一键检测"){model.action(s.busy ? "stop":"scan")}.buttonStyle(.borderedProminent).tint(s.busy ? .orange:mint).foregroundStyle(.black).controlSize(.large).disabled(!s.busy && (!s.phone || !s.ready))
 }
 }.padding(26).frame(minWidth:890,idealWidth:940,minHeight:620).background(Color(red:0.055,green:0.08,blue:0.11)).preferredColorScheme(.dark)
 .alert("安装或更新光阶 TV？",isPresented:$ask){Button("取消",role:.cancel){};Button("安装"){model.action("install")}}message:{Text("仅安装到 \(targetHost) 的 alita 6436 电视。")}
 .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)){_ in model.end()}
 }
}
class Delegate:NSObject,NSApplicationDelegate{
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
}
@main struct LightGrid:App{
 @NSApplicationDelegateAdaptor(Delegate.self) var delegate
 var body:some Scene{Window("光阶 · 无线测量",id:"panel"){Panel()}.windowResizability(.contentMinSize)}
}
