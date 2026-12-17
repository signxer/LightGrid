import station as t
import sys,json,time,threading,subprocess,ipaddress,os,statistics,re
from pathlib import Path
if __name__=="__main__":os.chdir(Path(__file__).resolve().parent)
from datetime import datetime
reports=Path.home()/'Movies'/'LightGrid'/'测量报告'
reports.mkdir(parents=True,exist_ok=True)
stop=threading.Event()
gate=threading.Lock()
lock=threading.Lock()
state=dict(msg='正在启动接收站',ip='',code='',phone=False,rgb=[],progress=0,busy=False,stages=['待测']*3,notes=['']*3,report='',tv='未检查',exp='',patch='',ready=False)
def send(**kw):
 with lock:
  state.update(kw)
  print(json.dumps(state),flush=True)
def stage(i,s,n=''):
 a=state['stages'][:];b=state['notes'][:];a[i]=s;b[i]=n;send(stages=a,notes=b)
def listen():
 while True:
  r=t.read()
  ok=bool(r) and t.clock()-r[-1][0]<2
  v=r[-1][1] if ok else []
  send(phone=ok,rgb=v[:3],exp='自动测光已就绪' if ok else '')
  time.sleep(.65)
class Halt(Exception):pass
def guard():
 if stop.is_set():raise Halt('已停止。未更改画质设置')
def fetch(m,i):
 guard()
 t.status=t.modes[m]+' · '+t.labels[i];send(patch=t.status)
 t.patch(m,i)
 guard()
 for _ in range(2):
  try:return t.sample()
  except ValueError:guard()
 raise ValueError('手机断流或读数波动过大，请重新对准并固定手机')
def assess(m,rows):
 tips=[t1 for t1 in t.report(rows) if "ISO" not in t1]
 a=[r['rgb'] for r in rows]
 y=[sum(v)/3 for v in a]
 gap=min(y[2]-y[1],y[3]-y[2])
 drift=max(abs(x-z) for x,z in zip(a[0],a[-1]))
 fail=[]
 if max(a[0])>=249 or max(a[11])>=249:fail.append('高光超出量程')
 if drift>4:fail.append('白点漂移，固定机位重测')
 if gap<2:fail.append('暗阶未分开')
 if any(a[5+k][k]-max(v for j,v in enumerate(a[5+k]) if j!=k)<5 for k in range(3)):fail.append('检查对准和反光')
 if not all(r['verified'] for r in rows):fail.append('电视信号待核实')
 summary=f'暗阶最小差 {gap:.1f}   ·   白点漂移 {drift:.1f}'
 return ('需复核' if fail else '通过'),summary+'\n'+(' · '.join(fail) if fail else '重复性通过，保留当前设置'),tips
def signal():
 s=t.shell("logcat -d -t 2200 -v time | grep -E 'Current stream is (DOLBY|SDR|HDR10) format|isDolbyVision,cur==' | tail -1")
 if 'cur==0' in s:return s,'非杜比'
 for a in ('SDR','HDR10','DOLBY'):
  if 'is '+a+' format' in s:return s,a
 return s,('DOLBY' if 'cur==1' in s else '')
def meter(m):
 guard()
 send(msg='正在自动测光，请保持手机固定',patch=t.modes[m]+' · 峰值白')
 t.patch(m,11)
 idx=0;seen=set()
 try:
  while True:
   guard();seen.add(idx)
   t.status='光阶预检#'+str(idx)
   try:v=t.sample()
   except ValueError:v=t.sample()
   peak=max(v[:3])
   if peak>=245 and idx> -2:n=idx-1
   elif peak<145 and idx<3:n=idx+1
   else:n=idx
   if n==idx or n in seen:
    if peak>=245 and n in seen and n<idx:
     t.status='光阶预检#'+str(n);v=t.sample();peak=max(v[:3])
    if peak>=249 or peak<65:raise ValueError('曝光超出范围，请检查色块位置和屏幕反光')
    return v[3:]
   idx=n
 finally:t.status='已锁定 · 请勿移动'
def fusion(rows,boost):
 # Match equal gray patches to estimate gain, keeping both original sets.
 a=[r.get('raw') for r in rows]
 if not all(a) or not all(boost):return None
 def stable(group):
  return all(abs(v[k]/group[0][k]-1)<.025 for v in group for k in (3,4))
 if not stable(a) or not stable(boost) or max(a[11][:3])>=16000:return None
 gain=boost[0][3]*boost[0][4]/(a[0][3]*a[0][4])
 if gain<1.4 or max(boost[3][:3])>=15000:return None
 result=[]
 for k in range(3):
  lo=a[1][k];hi=boost[0][k]
  x=a[4][k]-lo;y=boost[3][k]-hi
  if min(x,y)<32 or abs(y/x/gain-1)>.18:return None
  scale=x/y
  values=[(v[k]-lo) for v in a]
  for i in (1,2,3):values[i]=(boost[i-1][k]-hi)*scale
  result.append(values)
 return list(map(list,zip(*result)))
def fine(m,rows,folder):
 if not all(r.get('raw') for r in rows):return '视频采样 · RAW 不可用或数据不完整'
 send(msg='正在提高暗部曝光并复测')
 boost=[]
 try:
  for i in range(4):
   guard();t.patch(m,i)
   t.status='光阶预检#3'
   v=t.sample();guard()
   if max(v[:3])>=250:break
   point=t.raw()
   if not point:break
   boost.append(point)
 finally:t.status='已锁定 · 请勿移动'
 merged=fusion(rows,boost) if len(boost)==4 else None
 (folder/f'raw-{m+1}.json').write_text(json.dumps(dict(boost=boost,relative=merged)))
 if merged is None:return 'RAW 单曝光 · 增益或灰阶重叠区未通过检查'
 green=[round(v[1],2) for v in merged[1:5]]
 return 'RAW 双曝光 · 扣除屏幕黑位后的绿色通道相对值 '+str(green)
def scan(folder):
 send(progress=0,stages=['待测']*3,notes=['']*3,report=str(folder),msg='对准检查 · 保持手机静止')
 summary=['光阶   /   电视内置播放器   ·   相机相对读数 0–255','本报告不测绝对亮度或 ΔE。电视画质未改动。']
 seq=[4,0,1,2,3,5,6,7,8,9,10,11,4]
 for m in range(3):
  stage(m,'检测中')
  records=[]
  try:
   prev,_=signal();actual='';target=['SDR','HDR10','DOLBY'][m]
   locked=meter(m)
   use_raw=bool(t.read())
   if not m:
    w,b,r=[fetch(0,i) for i in (4,0,5)]
    if sum(w[:3])-sum(b[:3])<75 or r[0]-max(r[1:3])<6:raise Halt('准星未落在色块内，或曝光不足。请重新对准屏幕中心')
    if max(w[:3])>=251:raise Halt('参考白已经饱和，请检查反光并重测')
   for j,i in enumerate(seq):
    send(msg=f'{t.modes[m]}   ·   第 {j+1} / 13 次采样')
    v=fetch(m,i);guard()
    if v[3:]!=locked:raise Halt('采样期间曝光改变，请重新开始')
    line,kind=signal()
    if line!=prev:
     if kind!='非杜比' or actual=='DOLBY':actual=kind
     prev=line
    row=dict(patch=i if j<12 else 12,name=t.labels[i],rgb=v[:3],exposure=v[3:],verified=actual==target,signal=actual,log=line)
    if use_raw:
     row['raw']=t.raw()
     use_raw=row['raw'] is not None
    records.append(row)
    with (folder/f'{m+1}.jsonl').open('a') as f:f.write(json.dumps(row,ensure_ascii=False)+'\n')
    send(progress=(m*13+j+1)/39)
   result,note,tips=assess(m,records)
   try:detail=fine(m,records,folder)
   except ValueError:detail='暗部复测不稳定，已保留基础检测'
   guard();tips.insert(0,detail)
   stage(m,result,note)
   summary.extend(['',t.modes[m]+'  /  '+result,note,*tips,'色块       R       G       B']+[a['name']+'   '+'  '.join('%.1f'%k for k in a['rgb']) for a in records])
  except ValueError as e:
   stage(m,'未完成',str(e));summary.extend(['',t.modes[m],str(e)])
   if not state['phone']:raise Halt('手机已断开，已保留采样记录')
  finally:
   (folder/'汇总.txt').write_text('\n'.join(summary))
 send(progress=1,msg='三种模式已检查，请查看各项结果')
def job(s):
 if not gate.acquire(False):return
 stop.clear();send(busy=True,msg='正在检查电视连接')
 try:
  if s=='demo':return
  try:t.connect()
  except Exception:send(tv='未连接');raise Halt('电视未连通。请检查家庭 Wi-Fi、电视亮屏及 ADB 地址')
  guard();send(tv='已连接')
  if s=='install':
   out=t.cmd(t.adb,'-s',t.tv,'install','-r','LightGrid.apk')
   if 'Success' not in out:raise Halt('安装失败，请检查电视安装提示')
  if 'package:' not in t.shell('pm path local.lightgrid.tv'):raise Halt('请先安装电视端')
  send(tv='已就绪')
  if s in ['check','install']:send(msg='电视端已就绪，可以开始');return
  if s=='white':t.patch(0,4);send(msg='白块已显示，请将准星放在白块正中');return
  if s=='exit':
   if 'local.lightgrid.tv' in t.shell('dumpsys window | grep mCurrentFocus'):t.shell('input keyevent 4')
   send(msg='测试图已关闭');return
  if s=='scan':
   if not state['phone']:raise Halt('请先连接 GrayPhone')
   folder=reports/datetime.now().strftime('%Y-%m-%d %H.%M.%S');folder.mkdir()
   try:scan(folder)
   finally:
    try:
     if 'local.lightgrid.tv' in t.shell('dumpsys window | grep mCurrentFocus'):t.shell('input keyevent 4')
    except Exception:pass
 except Exception as e:
  for i,item in enumerate(state['stages']):
   if item=='检测中':stage(i,'已中断','请检查连接后重试')
  send(msg=str(e)[:85])
 finally:
  t.status='在线 · 等待测量';send(busy=False,patch='');gate.release()
def main():
 global server
 try:
  ip=t.cmd('/usr/sbin/ipconfig','getifaddr','en0')
  if not ipaddress.ip_address(ip).is_private:raise ValueError()
  server=t.ThreadingHTTPServer((ip,8765),t.Handler)
  threading.Thread(target=server.serve_forever,daemon=True).start()
  send(ip=ip,code=t.pin,ready=True,msg='手机对准屏幕中心后点开始')
 except Exception:send(msg='请连接家庭 Wi-Fi，关闭旧版接收站后重新打开光阶')
 threading.Thread(target=listen,daemon=True).start()
 for line in sys.stdin:
  s=line.strip()
  if s=='stop':stop.set();send(msg='正在结束本次采样…')
  elif s in ('check','install','scan','white','exit'):threading.Thread(target=job,args=(s,),daemon=True).start()
if __name__=='__main__':main()
