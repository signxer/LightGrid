import panel as p
import http.client as http,json,threading,time
t=p.t
a=[dict(raw=[x+100]*3+[50,.016]) for x in [500,0,2,4,100,60,70,80,90,120,130,1000,500]]
b=[[200+4*x]*3+[200,.016] for x in [0,2,4,100]]
assert p.fusion(a,b)[2]==[2]*3
assert p.fusion(a,b[:-1]+[[16000]*3+[200,.016]]) is None
assert p.fusion(a,b[:-1]+[[900]*3+[200,.016]]) is None
with t.ThreadingHTTPServer(('127.0.0.1',0),t.Handler) as s:
 threading.Thread(target=s.serve_forever,daemon=True).start()
 def post(obj,code):
  c=http.HTTPConnection(*s.server_address)
  c.request('POST','/'+t.pin,json.dumps(obj));r=c.getresponse()
  assert r.status==code;r.read();c.close()
 post([1,2,3,50,.016],200)
 out=[]
 thread=threading.Thread(target=lambda:out.append(t.raw()));thread.start()
 for _ in range(50):
  if t.status.startswith('RAW#'):break
  time.sleep(.01)
 key=t.status
 post(dict(shot='stale',v=b[0]),400)
 post(dict(shot=key,v=b[0]),204)
 thread.join();assert out==[b[0]]
 post(dict(shot=key,v=b[0]),400)
 s.shutdown()
print('RAW gain, clipping, stale and duplicate tests passed')
