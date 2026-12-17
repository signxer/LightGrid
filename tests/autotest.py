import panel as p,contextlib,io
p.t.patch=lambda *a:None
with contextlib.redirect_stdout(io.StringIO()):
 for path,expect in [([252,202],-1),([70,120,186],2),([88,255,88],0),([255,255,255],None),([177],0)]:
  def sample():
   level=int(p.t.status.split('#')[1]);return [path.pop(0)]*3+[level,0.0166]
  p.t.sample=sample
  try:assert p.meter(0)[0]==expect
  except ValueError:assert expect is None
  assert not path
print('Exposure tests passed')
