import struct,json,subprocess as sp
from pathlib import Path
def call(cmd):return sp.check_output(cmd.split(),stderr=sp.STDOUT)
for i in range(12):
 p=Path(f'android/assets/dv{i}.mp4')
 call(f"ffmpeg -y -loglevel error -i android/assets/hdr{i}.mp4 -c copy -bsf:v hevc_mp4toannexb -f hevc base.hevc")
 call("./dovi_tool inject-rpu -i base.hevc -r rpu.bin -o injected.hevc")
 call("ffmpeg -y -loglevel error -r 24 -i injected.hevc -c copy -strict unofficial -tag:v dvh1 test.mp4")
 b=bytearray(Path('test.mp4').read_bytes())
 assert b.index(b'mdat')<b.index(b'moov')
 if b'dvvC' not in b:
  box=struct.pack('>I4sBBBBB19x',32,b'dvvC',1,0,16,37,16)
  j=b.index(b'moov')-4
  for t in [b'moov',b'trak',b'mdia',b'minf',b'stbl',b'stsd',b'dvh1']:
   j=b.index(t,j)-4;n=struct.unpack_from('>I',b,j)[0];struct.pack_into('>I',b,j,n+32)
  b[j+n:j+n]=box
 p.write_bytes(b)
for f in sorted(Path('android/assets').glob('*.mp4')):
 data=json.loads(call(f'ffprobe -v error -show_streams -show_frames -of json {f}'))
 st=data['streams'][0];fr=data['frames'];assert len(fr)==48
 assert st['color_transfer']==('bt709' if f.name.startswith('sdr') else 'smpte2084')
 if f.name.startswith('dv'):
  x=st['side_data_list'][0];assert x['dv_profile']==8 and x['dv_bl_signal_compatibility_id']==1
  assert all('Dolby Vision RPU Data' in str(k) for k in fr)
  if f.name=='dv0.mp4':print(x)
 print(f,'OK')
