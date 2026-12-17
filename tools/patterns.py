import subprocess as s,json,pathlib,numpy as np
def run(cmd,data=None):s.run(cmd.split(),input=data,check=True)
def pq(n):
 x=(n/10000)**(2610/16384)
 return ((3424/4096+2413/128*x)/(1+2392/128*x))**(2523/32)
labels=['black','near','dark','gray','white','red','green','blue','cyan','magenta','yellow','peak']
def make(i,mode):
 hdr=mode!='sdr'
 level=([0,.1,1,10,100]+[50]*6+[600])[i] if hdr else [0,.04,.12,.5,.85, .75,.75,.75,.75,.75,.75,1][i]
 r,g,b=np.array(([1,1,1] if i<5 or i==11 else [[1,0,0],[0,1,0],[0,0,1],[0,1,1],[1,0,1],[1,1,0]][i-5]))*(pq(level) if hdr else level)
 kr,kb=(.2627,.0593) if hdr else (.2126,.0722)
 y=r*kr+g*(1-kr-kb)+b*kb
 vals=[16+219*y,128+112*(b-y)/(1-kb),128+112*(r-y)/(1-kr)]
 buf=b''
 for j,value in enumerate(vals):
  k=2 if j else 1
  a=np.full((1080//k,1920//k),(128 if j else 16)*4,dtype='<u2')
  a[360//k:720//k,640//k:1280//k]=round(value*4)
  buf+=a.tobytes()
 dv=mode=='dv'
 c='bt2020nc -color_trc smpte2084 -color_primaries bt2020' if hdr else 'bt709 -color_trc bt709 -color_primaries bt709'
 opt='log-level=error:pools=3:bframes=0:repeat-headers=1:qp=8'
 if hdr:opt+=':hdr10=1:master-display=G(13250,34500)B(7500,3000)R(34000,16000)WP(15635,16450)L(10000000,1):max-cll=600,67'
 if dv:opt+=':dolby-vision-profile=8.1:dolby-vision-rpu=rpu.bin'
 run(f'ffmpeg -y -loglevel error -f rawvideo -s 1920x1080 -pix_fmt yuv420p10le -r 24 -color_range tv -colorspace {c} -i - -vf loop=loop=47:size=1:start=0 -c:v libx265 -preset ultrafast -x265-params {opt} -strict unofficial -tag:v {"dvh1" if dv else "hvc1"} -movflags +faststart android/assets/{mode}{i}.mp4',buf)
if __name__=='__main__':
 import sys
 pathlib.Path('rpu.json').write_text(json.dumps(dict(cm_version="V29",length=48,level6=dict(max_display_mastering_luminance=1000,min_display_mastering_luminance=1,max_content_light_level=600,max_frame_average_light_level=67))))
 run('./dovi_tool generate -j rpu.json -o rpu.bin')
 for mode in sys.argv[1:] or ['dv','hdr','sdr']:
  for i in range(12):make(i,mode)
