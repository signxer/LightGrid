import station as t, http.client as http,zipfile,subprocess as sp
with t.ThreadingHTTPServer(('127.0.0.1',0),t.Handler) as s:
 t.threading.Thread(target=s.serve_forever,daemon=True).start()
 for key,payload,expect in [('wrong','[]',403),(t.pin,'[500,0,0,0,0]',400),(t.pin,'[40,60,50,50,0.016666]',200)]:
  c=http.HTTPConnection(*s.server_address);c.request('POST','/'+key,payload);r=c.getresponse();assert r.status==expect;r.read();c.close()
 s.shutdown()
assert t.read()[-1][1][:3]==[40,60,50]
for q in ([],[(a/5,[a*5]*5) for a in range(10)]):
 try:t.stats(q)
 except ValueError:pass
 else:raise AssertionError()
v=t.stats([(a/5,[20,20,20,50,.016666]) for a in range(10)])
print("network validation / dropout / stability OK",v)
z=zipfile.ZipFile('LightGrid.apk')
for mode in ('sdr','hdr','dv'):
 levels=[]
 for i in range(12):
  name='assets/'+mode+str(i)+'.mp4'
  assert z.getinfo(name).compress_type==0
  assert z.read(name)==t.Path('android/'+name).read_bytes()
  b=sp.check_output(['ffmpeg','-v','error','-i','android/'+name,'-vf','crop=4:4:960:540','-frames:v','1','-f','rawvideo','-'])
  levels.append(int.from_bytes(b[:2],'little'))
 print(mode,levels)
 assert levels[0]<levels[1]<levels[2]<levels[3]<levels[4]<levels[11]
print("36 assets OK")
