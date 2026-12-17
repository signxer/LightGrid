import panel as p, tempfile, contextlib,io
from pathlib import Path
s=p.t
a=[[1]*3,[6]*3,[20]*3,[70]*3,[180]*3,[160,8,3],[4,170,5],[3,3,200],[1,150,150],[150,3,150],[155,160,0],[230]*3]
cur=[0,0]
def patch(m,i):cur[:]=[m,i]
s.patch=patch
s.sample=lambda:a[cur[1]]+[55,.0166]
p.signal=lambda:(str(cur),['SDR','HDR10','DOLBY'][cur[0]])
p.state['phone']=True
with tempfile.TemporaryDirectory() as d,contextlib.redirect_stdout(io.StringIO()):
 p.scan(Path(d))
 assert p.state['stages']==['通过']*3,p.state
 assert all(len(f.read_text().splitlines())==13 for f in Path(d).glob('*.jsonl'))
 p.signal=lambda:('old','SDR')
 p.scan(Path(d))
 assert p.state['stages']==['需复核']*3
 p.stop.set()
 try:p.fetch(0,1)
 except p.Halt:pass
 else:raise AssertionError
print('39 samples / fallback / cancel OK')
