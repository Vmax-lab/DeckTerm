package org.deckterm.android;

import android.app.*;
import android.content.*;
import android.content.res.Configuration;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.os.*;
import android.text.InputType;
import android.view.*;
import android.view.inputmethod.InputMethodManager;
import android.widget.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.*;
import org.json.*;

public final class MainActivity extends Activity {
    static final int BG=0xff0c1116, PANEL=0xff16212b, MINT=0xff78e6c9, LIGHT=0xffeaf1f5, FAINT=0xffacbbc8;
    static final int MATCH=-1,WRAP=-2;
    SharedPreferences prefs;
    final LinkedHashMap<String,Profile> hosts=new LinkedHashMap<>();
    final HashMap<String,String> drafts=new HashMap<>();
    final Handler ui=new Handler(Looper.getMainLooper());
    final ExecutorService pool=Executors.newCachedThreadPool();
    volatile DeviceKey device;
    Profile selected;
    String startup="";
    FrameLayout root;
    LinearLayout workspace,bar;
    Console console;
    Link link;
    int generation, attempts;
    boolean online,typing,stopped,usingPassword;
    String page="";
    Dialog modal;
    Form form;
    Tools tools;
    Runnable retry;
    boolean returnToHost;
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        prefs=getSharedPreferences("DeckTerm",MODE_PRIVATE);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE |
                WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN);
        root=new FrameLayout(this);
        root.setBackgroundColor(BG);
        if (Build.VERSION.SDK_INT>=30) {
            getWindow().setDecorFitsSystemWindows(false);
            root.setOnApplyWindowInsetsListener((v,i)->{
                Insets f=i.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());
                v.setPadding(f.left,f.top,f.right,f.bottom);
                keyboardChanged(i.isVisible(WindowInsets.Type.ime()));
                return WindowInsets.CONSUMED;
            });
        } else {
            root.getViewTreeObserver().addOnGlobalLayoutListener(()->{
                Rect r=new Rect();root.getWindowVisibleDisplayFrame(r);
                keyboardChanged(root.getRootView().getHeight()-r.bottom>dp(120));
            });
        }
        root.addOnLayoutChangeListener((v,l,t,r,b,ol,ot,or,ob)->{
            if ((r-l!=or-ol || b-t!=ob-ot) && online) ui.post(this::toolbar);
        });
        setContentView(root);
        form=new Form(this);tools=new Tools(this);
        try {
            JSONArray items=new JSONArray(prefs.getString("profiles","[]"));
            for (int i=0;i<items.length();i++) {
                try { Profile p=Profile.parse(items.getJSONObject(i),true);hosts.put(p.id,p); }
                catch(Exception e) { toast("一项主机配置无效，请重新检查"); }
            }
        } catch(JSONException ex) { toast("读取主机配置失败"); }
        startup=prefs.getString("startup","");
        pool.execute(()->{ try { device=DeviceKey.load(); } catch(Exception ignored) {} });
        if (hosts.containsKey(startup)) connect(hosts.get(startup),null);
        else form.hosts();
    }
    void keyboardChanged(boolean on) {
        if (typing!=on) { typing=on; ui.post(this::toolbar); }
    }
    @Override public void onConfigurationChanged(Configuration config) {
        super.onConfigurationChanged(config);
        ui.post(()->{ if (console!=null && online) console.fit();toolbar(); });
    }
    int dp(float v) { return Math.round(v*getResources().getDisplayMetrics().density); }
    LinearLayout box(boolean vertical) {
        LinearLayout v=new LinearLayout(this);v.setOrientation(vertical?LinearLayout.VERTICAL:LinearLayout.HORIZONTAL);
        v.setGravity(vertical?Gravity.START:Gravity.CENTER_VERTICAL);
        return v;
    }
    TextView text(String s,int size,int color) {
        TextView v=new TextView(this);v.setText(s);v.setTextColor(color);v.setTextSize(size);
        v.setPadding(dp(6),dp(6),dp(6),dp(6));v.setLineSpacing(0,1.12f);
        return v;
    }
    Button btn(String title,Runnable action,boolean primary) {
        Button b=new Button(this);b.setAllCaps(false);b.setText(title);
        b.setPadding(dp(6),dp(2),dp(6),dp(2));b.setMinWidth(0);b.setMinimumWidth(0);
        b.setMinHeight(dp(48));b.setMinimumHeight(dp(48));b.setTextSize(15);
        b.setTextColor(primary?BG:MINT);b.setOnClickListener(v->action.run());
        if (primary) b.setBackground(round(MINT,13));
        else b.setBackgroundResource(android.R.drawable.list_selector_background);
        return b;
    }
    GradientDrawable round(int color,int radius) {
        GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(radius));return d;
    }
    LinearLayout.LayoutParams weight() { return new LinearLayout.LayoutParams(0,WRAP,1); }
    void screen(String name,View child) {
        page=name;
        root.removeAllViews();
        root.addView(child,new FrameLayout.LayoutParams(MATCH,MATCH));
    }
    void hideIME() {
        ((InputMethodManager)getSystemService(INPUT_METHOD_SERVICE)).hideSoftInputFromWindow(root.getWindowToken(),0);
    }
    void toast(String msg) { Toast.makeText(this,msg,Toast.LENGTH_SHORT).show(); }
    void persist() {
        JSONArray j=new JSONArray();
        try { for (Profile p : hosts.values()) j.put(p.json()); }
        catch(JSONException ex) { toast("无法保存主机，请检查设置");return; }
        prefs.edit().putString("profiles",j.toString()).putString("startup",startup).apply();
    }
    void message(String title,String info) {
        modal=new AlertDialog.Builder(this).setTitle(title).setMessage(info).setPositiveButton("知道了",null).show();
    }
    void copy(String s) {
        if (s.isEmpty()) return;
        ((ClipboardManager)getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("DeckTerm",s));
        if (Build.VERSION.SDK_INT<33) toast("已复制");
    }
    void publicKey() {
        if (device==null) { toast("本机密钥尚未准备好，请解锁后重试");return; }
        String key=device.line();
        TextView t=text(key,13,LIGHT);t.setTextIsSelectable(true);t.setTypeface(Typeface.MONOSPACE);
        t.setPadding(dp(22),dp(12),dp(22),dp(16));
        ScrollView area=new ScrollView(this);area.addView(t);
        modal=new AlertDialog.Builder(this).setTitle("本机公钥").setMessage("请让管理员给目标账号授权。使用跳板时，跳板账号也需要授权。")
                .setView(area).setPositiveButton("复制公钥",(d,i)->copy(key)).setNegativeButton("关闭",null).show();
    }
    void disconnect() {
        generation++; online=false;returnToHost=false;
        if (modal!=null) {modal.dismiss();modal=null;}
        if (retry!=null) ui.removeCallbacks(retry);
        if (link!=null) { Link old=link;link=null;pool.execute(old::close); }
        console=null;workspace=null;bar=null;
        hideIME();
    }
    void connect(Profile p,byte[] password) {
        attempts=0;
        start(p,password);
    }
    private void start(Profile p,byte[] password) {
        disconnect();selected=p;usingPassword=password!=null;
        int seq=generation;
        pageStatus("正在连接 "+p.label(),p.endpoint(),false);
        Console view=new Console(this);
        console=view;
        // An automatic connection can begin before the first window layout.
        // Size the remote PTY from the actual screen rather than a placeholder.
        root.post(new Runnable() {
          @Override public void run() {
            if (generation!=seq) { if (password!=null) Arrays.fill(password,(byte)0);return; }
            int width=root.getWidth()-root.getPaddingLeft()-root.getPaddingRight();
            int height=root.getHeight()-root.getPaddingTop()-root.getPaddingBottom()-dp(54);
            if (width<60 || height<60) { root.postOnAnimation(this);return; }
            view.layout(0,0,width,height);
            final int cols=view.cols,rows=view.rows;
            pool.execute(()->open(seq,p,view,password,cols,rows));
          }
        });
    }
    private void open(int seq,Profile p,Console view,byte[] password,int cols,int rows) {
        Link pipe=null;
        try {
            if (device==null) device=DeviceKey.load();
            Link current=new Link(device);
            pipe=current;
            CountDownLatch ready=new CountDownLatch(1);
            ui.post(()->{ if (seq==generation) link=current; else current.closed=true;ready.countDown(); });
            ready.await();
            if (current.closed) return;
            InputStream out=current.connect(p,password,cols,rows);
            ui.post(()->{
                if (seq!=generation) return;
                online=true;workspace=box(true);bar=box(false);
                workspace.addView(view,new LinearLayout.LayoutParams(MATCH,0,1));
                workspace.addView(bar);
                displayTerminal();
                resized(view);
                ui.postDelayed(()->{if (seq==generation && online) attempts=0;},12000);
            });
            byte[] buffer=new byte[16384];int n;
            Semaphore pending=new Semaphore(12);
            while (!current.closed && (n=out.read(buffer))!=-1) {
                pending.acquire();
                final byte[] bytes=Arrays.copyOf(buffer,n);
                ui.post(()->{
                    try { if (generation==seq) view.feed(bytes); }
                    finally {pending.release();}
                });
            }
            int code=current.exitCode();
            throw new Link.Fault(code==127?"目标主机找不到 agent-deck，请检查安装路径。":
                    code<0?"SSH 连接已断开":"Agent Deck 已退出",code<0,false);
        } catch(Exception ex) {
            Link.Fault e=ex instanceof Link.Fault ? (Link.Fault)ex :
                    (pipe==null?new Link.Fault("无法访问本机密钥，请确认设备已解锁。"):new Link.Fault("SSH 连接已断开",true,false));
            ui.post(()->{ if (seq==generation) failed(p,e); });
        } finally {
            if (password!=null) Arrays.fill(password,(byte)0);
            if (pipe!=null) pipe.close();
        }
    }
    void displayTerminal() {
        if (!online || workspace==null) {form.hosts();return;}
        screen("terminal",workspace);toolbar();console.requestFocus();
    }
    void toolbar() { if (online && "terminal".equals(page) && bar!=null) tools.toolbar(); }
    void resized(Console view) { if (online && console==view && link!=null) link.resize(view.cols,view.rows); }
    void send(Console view,byte[] bytes) { if (online && console==view && link!=null) link.send(bytes); }
    void failed(Profile p,Link.Fault error) {
        online=false;link=null;
        if (page.equals("edit") || page.equals("hosts")) return;
        if (modal!=null) modal.dismiss();
        hideIME();
        if (error instanceof Link.Challenge) {
            Link.Challenge q=(Link.Challenge)error;
            LinearLayout pane=pageStatus(q.getMessage(),q.endpoint,false);
            TextView t=text(q.fingerprint,15,LIGHT);
            t.setTypeface(Typeface.MONOSPACE);t.setTextIsSelectable(true);
            pane.addView(t,2);
            pane.addView(text("请向主机管理员核对完整指纹。确认一致后才会登录。",14,FAINT),3);
            pane.addView(btn("指纹一致，信任并连接",()->{
                if (hosts.get(p.id)!=p) {form.hosts();return;}
                Profile.Host endpoint=q.jump?p.jump:p.host;
                if (!endpoint.pin.isEmpty()) return;
                endpoint.pin=q.fingerprint;persist();connect(p,null);
            },true),4,new LinearLayout.LayoutParams(MATCH,dp(50)));
        } else if (error.network && attempts<3 && !usingPassword && !stopped) {
            int delay=1<<attempts++;
            pageStatus(p.label(),error.getMessage()+"\n"+delay+" 秒后重连",true);
            retry=()->start(p,null);ui.postDelayed(retry,delay*1000L);
        } else {
            LinearLayout pane=pageStatus(p.label(),error.getMessage(),true);
            if (error.auth) {
                pane.addView(btn("仅本次使用密码",()->form.password(p),false),2);
                pane.addView(btn("本机公钥",this::publicKey,false),3);
            }
        }
    }
    LinearLayout pageStatus(String title,String detail,boolean reconnect) {
        LinearLayout pane=box(true);pane.setGravity(Gravity.CENTER);
        pane.setPadding(dp(24),dp(24),dp(24),dp(24));
        pane.addView(text(title,21,LIGHT));pane.addView(text(detail,15,FAINT));
        if (reconnect) pane.addView(btn("重新连接",()->connect(selected,null),true),MATCH,dp(50));
        pane.addView(btn("连接设置",()->{disconnect();form.hosts();},false));
        ScrollView sv=new ScrollView(this);sv.setFillViewport(true);sv.addView(pane);screen("status",sv);
        return pane;
    }
    void selectScreen(int row) { tools.select(row); }
    void pasteClipboard() {
        ClipData clip=((ClipboardManager)getSystemService(CLIPBOARD_SERVICE)).getPrimaryClip();
        if (clip==null || clip.getItemCount()==0 || clip.getItemAt(0).getText()==null) {toast("没有可粘贴的文字");return;}
        paste(clip.getItemAt(0).getText().toString());
    }
    void paste(String s) { tools.paste(s); }
    @Override public void onBackPressed() {
        if (page.equals("edit") && hosts.size()>0) form.hosts();
        else if (page.equals("terminal")) { hideIME();form.hosts(); }
        else if (page.equals("hosts") && online) displayTerminal();
        else if (page.equals("status")) {disconnect();form.hosts();}
        else super.onBackPressed();
    }
    @Override protected void onActivityResult(int request,int result,Intent intent) {
        super.onActivityResult(request,result,intent);
        if (request==19) {
            if (result==RESULT_OK && intent!=null && intent.getData()!=null) form.importProfile(intent.getData());
        }
    }
    private final Runnable pauseSSH=()->{
        if (stopped && (online || link!=null)) {
            boolean reconnect="terminal".equals(page) || "status".equals(page);
            disconnect();returnToHost=reconnect;
        }
    };
    @Override public void onStop() { super.onStop();stopped=true;ui.postDelayed(pauseSSH,15000); }
    @Override public void onStart() {
        super.onStart();stopped=false;ui.removeCallbacks(pauseSSH);
        if (returnToHost && selected!=null) {
            returnToHost=false;
            if (usingPassword) {pageStatus(selected.label(),"请重新输入本次登录密码",true);form.password(selected);}
            else connect(selected,null);
        }
    }
    @Override protected void onDestroy() {
        disconnect();ui.removeCallbacksAndMessages(null);pool.shutdownNow();super.onDestroy();
    }
}
