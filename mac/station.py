from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
import time,secrets,subprocess as sp,os,json,ipaddress,threading,collections,math,statistics as st,sys,re
from pathlib import Path
if __name__=="__main__":os.chdir(Path(__file__).resolve().parent)
cfg=Path.home()/".lightgrid-tv"
host=cfg.read_text().strip() if cfg.exists() else "192.0.2.1"
tv=host+":5555"
adb=str(Path.home()/"Library/Android/sdk/platform-tools/adb")
modes=['SDR','HDR10','Dolby Vision 8.1']
labels='黑 近黑 暗灰 灰 参考白 红 绿 蓝 青 品红 黄 峰值白'.split()
pin=f'{secrets.randbelow(1000000):06}'
buf=collections.deque(maxlen=120); lock=threading.Lock()
peer=None;status='在线 · 请对准色块中心'
clock=time.monotonic
shots={}
def raw():
 global status
 old=status
 key='RAW#'+secrets.token_hex(8)
 status=key
 try:
  for _ in range(60):
   time.sleep(.05)
   with lock:
    if key in shots:return shots.pop(key)
 finally:
  with lock:
   status=old;shots.pop(key,None)
class Handler(BaseHTTPRequestHandler):
 def log_message(self,*args):pass
 def do_POST(self):
  global peer
  self.connection.settimeout(2)
  if not secrets.compare_digest(self.path.encode(),('/'+pin).encode()):
   time.sleep(.3);self.send_error(403);return
  try:
   n=int(self.headers.get("Content-Length",0))
   if not 1<=n<=200:raise ValueError()
   v=json.loads(self.rfile.read(n))
   rawmsg=isinstance(v,dict)
   if rawmsg:
    key=v.get("shot");v=v.get("v")
    if not isinstance(v,list) or len(v)!=5 or not all(type(x) in (int,float) and 0<=x<=limit for x,limit in zip(v,[16383]*3+[20000,1])) or min(v[3:])<=0:raise ValueError()
    with lock:
     if not peer or peer!=self.client_address[0] or key!=status or not status.startswith("RAW#") or key in shots:raise ValueError()
     shots[key]=v
    self.send_response(204);self.end_headers();return
   if not isinstance(v,list) or len(v)!=5 or not all(type(x) in (int,float) and 0<=x<=limit for x,limit in zip(v,[255,255,255,20000,1])):raise ValueError()
   with lock:
    if peer and self.client_address[0]!=peer:raise ValueError()
    peer=self.client_address[0];buf.append((clock(),v))
  except Exception:self.send_error(400);return
  body=status.encode();self.send_response(200);self.send_header('Content-Length',str(len(body)));self.end_headers();self.wfile.write(body)
def cmd(*a):
 return sp.check_output(a,timeout=16,text=True,stderr=sp.STDOUT).strip()
def shell(s):return cmd(adb,'-s',tv,'shell',s)
def connect():
 ip=ipaddress.IPv4Address(host)
 if not any(ip in ipaddress.ip_network(net) for net in ('192.168.0.0/16','10.0.0.0/8','172.16.0.0/12')):raise ValueError('请在 ~/.lightgrid-tv 设置电视的私有 IPv4 地址')
 cmd(adb,'connect',tv)
 if shell('getprop ro.product.device; getprop ro.build.version.incremental').splitlines()!=['alita','6436']:raise ValueError('电视型号或固件不匹配，停止')
def patch(mode,i):
 seq=secrets.randbelow(990000000)+1
 r=shell(f'am start -W -n local.lightgrid.tv/.Grid --ei mode {mode} --ei patch {i} --ei seq {seq}')
 if 'Error' in r:raise ValueError(r)
 for _ in range(10):
  time.sleep(.45)
  if f'READY {mode} {i} {seq}' in shell('logcat -d -t 1800 -s LightGrid:I | tail -3'):return
 raise ValueError('没有收到本次渲染确认，请检查电视是否成功播放')
def read():
 with lock:return list(buf)
def stats(rows):
 if len(rows)<7 or rows[-1][0]-rows[0][0]<1:raise ValueError("手机断流或样本不足")
 a=list(zip(*(r[1] for r in rows)))
 if any(max(v)-min(v)>0.000001 for v in a[3:]):raise ValueError("曝光尚未稳定")
 if any(max(v)-min(v)>5 for v in a[:3]):raise ValueError('画面不稳定，请固定手机，确认没有反光和弹窗')
 return [round(st.median(v),6) for v in a]
def sample():
 t=clock();time.sleep(2.8)
 return stats([r for r in read() if r[0]>t+.6])
def report(data):
 x={r['patch']:r['rgb'] for r in data}
 y=lambda i:sum(a*b for a,b in zip(x[i],[.2126,.7152,.0722]))
 out=[]
 if max(x[11])>=250:out.append('峰值白接近相机上限，降低 ISO 重测，勿据此降低电视对比度')
 if y(4)-y(0)<25:out.append('参考白和黑差值过小，请核对准星和曝光')
 if min(y(1)-y(0),y(2)-y(1))<2:out.append('暗阶未充分分离，另做一轮高 ISO 暗部测试')
 if abs(y(4)-y(12))>4:out.append('重复参考白漂移超限，本轮不宜比较')
 if any(x[i][k]<max(x[i])-2 for k,i in enumerate([5,6,7])):out.append('RGB 顺序异常，请确认手机拍到的是测试窗口')
 return out or ['初步检查通过，可在相同曝光下对照复测']
def scan(m):
 global status
 if not read() or clock()-read()[-1][0]>2:raise ValueError('请先连接手机')
 start=shell("date +%m-%d_%H:%M:%S").replace("_"," ")
 data=[];path=Path(time.strftime('测量-%Y%m%d-%H%M%S.jsonl'))
 try:
  for j,i in enumerate([4,0,1,2,3,5,6,7,8,9,10,11,4]):
   status=f'{modes[m]}   {j+1}/13   {labels[i]}'
   patch(m,i);v=sample()
   if data and v[3:]!=data[0]['exposure']:raise ValueError('曝光改变，请重新测量')
   log=shell('logcat -d -v time -t 3500 | grep -E "Current stream is (DOLBY|SDR|HDR10) format|isDolbyVision,cur==" | tail -2')
   evidence=[z for z in log.splitlines() if z[:14]>=start]
   match=re.findall(r'Current stream is (DOLBY|SDR|HDR10) format|isDolbyVision,cur==(1)'," ".join(evidence))
   signal=(match[-1][0] or "DOLBY") if match else "未知"
   expected=["SDR","HDR10","DOLBY"][m]
   row=dict(patch=i if j<12 else 12,source=modes[m],rgb=v[:3],exposure=v[3:],evidence=evidence,signal=signal,verified=signal==expected)
   print(status,v[:3],flush=True);data.append(row)
   with path.open('a') as f:f.write(json.dumps(row,ensure_ascii=False)+'\n')
  tips=report(data)
  seen={r['signal'] for r in data}
  if seen!={expected}:tips.insert(0,'实际输出未完全确认，日志见 '+str(sorted(seen))+'。不能作为该格式的校准依据。')
  else:tips.insert(0,'本轮日志与目标格式一致：'+expected)
  print(*tips,sep='\n');path.with_suffix('.txt').write_text('\n'.join(tips))
  print('请同时核对电视信息条。报告文件',path)
 finally:status='已结束 · 可停止采集'
def main():
 global status
 ip=cmd('/usr/sbin/ipconfig','getifaddr','en0')
 if not ipaddress.ip_address(ip).is_private:raise ValueError('请连接家庭 Wi-Fi')
 with ThreadingHTTPServer((ip,8765),Handler) as server:
  threading.Thread(target=server.serve_forever,daemon=True).start()
  print('光阶  /  本机接收站     ',ip,'   六位码',pin,'\n仅可信家庭 Wi-Fi，关闭窗口即停用。首次接入仅接受一部手机。')
  while True:
   try:
    k=input('\n1 安装或更新电视端    2 显示 SDR 参考白    3 检查手机\n4 SDR 扫描    5 HDR10 扫描    6 杜比视界扫描    7 退出电视测试图    0 关闭\n选择 › ').strip()
    if k=='0':return
    if k=='3':
     rows=read()
     print('等待手机' if not rows or clock()-rows[-1][0]>2 else ('最近 RGB、ISO、快门',rows[-1][1]));continue
    if k not in list('124567'):continue
    connect()
    if k=='1':
     if input('仅安装到 alita 6436，输入 TV 确认 › ')=='TV':print(cmd(adb,'-s',tv,'install','-r','LightGrid.apk'))
    elif k=='2':patch(0,4);print('请对准中央白块')
    elif k=='7':
     if 'local.lightgrid.tv' in shell('dumpsys window | grep mCurrentFocus'):shell('input keyevent 4')
    else:scan(int(k)-4)
   except (KeyboardInterrupt,EOFError):return
   except Exception as e:print('暂停',str(e)[:220],getattr(e,'output','')[:180])
if __name__=='__main__':main()
