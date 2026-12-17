package local.lightgrid.tv;
import android.app.*;
import android.os.*;
import android.view.*;
import android.widget.*;
import android.media.*;
import android.content.*;
import android.content.res.AssetFileDescriptor;
public class Grid extends Activity implements SurfaceHolder.Callback {
 String[] modes={"sdr","hdr","dv"}, names={"SDR","HDR10","Dolby Vision 8.1"}, patches={"黑","近黑","暗灰","灰","参考白","红","绿","蓝","青","品红","黄","峰值白"};
 int seq=0; int mode=0,n=4; SurfaceView view; TextView info; MediaPlayer player; boolean ready,active;
 Handler h=new Handler(Looper.getMainLooper());
 Runnable hide=()->info.setVisibility(View.GONE);
 public void onCreate(Bundle b){super.onCreate(b);getWindow().addFlags(128);
 FrameLayout box=new FrameLayout(this);view=new SurfaceView(this);box.addView(view);
 info=new TextView(this);info.setTextColor(-1);info.setTextSize(18);info.setBackgroundColor(0xcc15202b);info.setPadding(36,20,36,20);box.addView(info,new FrameLayout.LayoutParams(-2,-2));setContentView(box);
 view.getHolder().addCallback(this);select(getIntent());}
 void select(Intent a){seq=a.getIntExtra("seq",0);int i=a.getIntExtra("patch",4),m=a.getIntExtra("mode",0);if(i>=0&&i<12&&m>=0&&m<3){n=i;mode=m;show();}}
 protected void onNewIntent(Intent a){super.onNewIntent(a);select(a);}
 public void surfaceCreated(SurfaceHolder holder){ready=true;show();}
 public void surfaceDestroyed(SurfaceHolder holder){ready=false;clear();}
 public void surfaceChanged(SurfaceHolder holder,int f,int w,int z){}
 protected void onResume(){super.onResume();active=true;view.setSystemUiVisibility(5894);show();}
 protected void onPause(){active=false;clear();super.onPause();}
 void clear(){h.removeCallbacksAndMessages(null);if(player!=null){player.release();player=null;}}
 void error(){clear();info.setVisibility(0);info.setText("无法解码 "+names[mode]+"   ↑↓ 换模式   ←→ 换色块");android.util.Log.e("LightGrid","ERROR");}
 void show(){
 if(!ready||!active)return;clear();
 info.setText("光阶   /   片源 "+names[mode]+"    "+patches[n]+"     ↑↓ 模式   ←→ 色块   OK 提示");info.setVisibility(0);
 try(AssetFileDescriptor fd=getAssets().openFd(modes[mode]+n+".mp4")){
 MediaPlayer p=new MediaPlayer();player=p;p.setDisplay(view.getHolder());p.setDataSource(fd.getFileDescriptor(),fd.getStartOffset(),fd.getLength());
 p.setOnErrorListener((v,w,e)->{if(v==player)error();return true;});
 p.setOnInfoListener((v,w,e)->{if(v==player&&w==3){h.postDelayed(()->{if(v==player){v.pause();hide.run();android.util.Log.i("LightGrid","READY "+mode+" "+n+" "+seq);}},900);}return false;});
 p.setOnPreparedListener(v->{if(v==player)v.start();});p.prepareAsync();
 }catch(Exception e){error();}}
 public boolean onKeyDown(int k,KeyEvent e){
 seq=0;if(k==21||k==22)n=(n+(k==21?11:1))%12;
 else if(k==19||k==20)mode=(mode+(k==19?1:2))%3;
 else if(k!=23&&k!=66)return super.onKeyDown(k,e);show();return true;}
}
