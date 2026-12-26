package org.deckterm.android;

import android.app.*;
import android.content.*;
import android.graphics.Typeface;
import android.net.Uri;
import android.text.InputType;
import android.view.*;
import android.widget.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import org.json.JSONObject;
import static org.deckterm.android.MainActivity.*;

final class Form {
    final MainActivity a;
    Form(MainActivity a) {this.a=a;}
    private LinearLayout body(String page,String title,String action,Runnable onClick) {
        a.hideIME();
        LinearLayout root=a.box(true),header=a.box(false);
        header.setPadding(a.dp(12),a.dp(4),a.dp(12),a.dp(4));
        TextView t=a.text(title,21,LIGHT);t.setTypeface(Typeface.DEFAULT_BOLD);
        header.addView(t,a.weight());
        if (onClick!=null) header.addView(a.btn(action,onClick,false));
        root.addView(header,MATCH,WRAP);
        ScrollView scroll=new ScrollView(a);
        LinearLayout items=a.box(true);items.setPadding(a.dp(16),0,a.dp(16),a.dp(20));scroll.addView(items);
        root.addView(scroll,new LinearLayout.LayoutParams(MATCH,0,1));
        FrameLayout cover=new FrameLayout(a);
        cover.addView(root,new FrameLayout.LayoutParams(MATCH,MATCH,Gravity.CENTER_HORIZONTAL));
        cover.addOnLayoutChangeListener((v,l,top,r,b,ol,ot,or,ob)->{
            int w=Math.min(a.dp(605),r-l);
            if (w>0 && w!=root.getLayoutParams().width) {
                root.setLayoutParams(new FrameLayout.LayoutParams(w,MATCH,Gravity.CENTER_HORIZONTAL));
            }
        });
        a.screen(page,cover);
        return items;
    }
    LinearLayout panel(LinearLayout parent) {
        LinearLayout group=a.box(true);
        group.setPadding(a.dp(10),a.dp(6),a.dp(10),a.dp(8));
        group.setBackground(a.round(PANEL,15));
        LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(MATCH,WRAP);
        lp.bottomMargin=a.dp(12);parent.addView(group,lp);return group;
    }
    void hosts() {
        if (a.hosts.isEmpty()) { edit(new Profile());return; }
        LinearLayout body=body("hosts","连接设置","添加主机",()->edit(new Profile()));
        for (Profile h:a.hosts.values()) {
            LinearLayout p=panel(body),row=a.box(false),info=a.box(true);
            TextView title=a.text(h.label(),18,LIGHT);
            title.setTypeface(Typeface.DEFAULT_BOLD);
            info.addView(title);info.addView(a.text(h.endpoint(),13,FAINT));
            boolean current=a.online && h==a.selected;
            boolean auto=h.id.equals(a.startup);
            if (auto||current) info.addView(a.text((current?"已连接"+(a.link.relayed?" · SSH 跳板":" · 直连"):"")+
                    (current&&auto?"    ":"")+(auto?"启动时连接":""),12,MINT));
            info.setOnClickListener(v->{if (current) a.displayTerminal();else a.connect(h,null);});
            info.setContentDescription("连接 "+h.label()+" "+h.endpoint());
            row.addView(info,a.weight());
            Button manage=a.btn("•••",()->menu(h),false);manage.setContentDescription("管理 "+h.label());
            row.addView(manage,a.dp(52),a.dp(52));p.addView(row);
        }
        body.addView(a.btn("导入连接配置",this::pick,false),MATCH,WRAP);
        body.addView(a.btn("本机公钥",a::publicKey,false),MATCH,WRAP);
        if (a.online) {
            body.addView(a.btn("返回终端",a::displayTerminal,true),MATCH,WRAP);
            body.addView(a.btn("断开当前连接",()->{a.disconnect();hosts();},false),MATCH,WRAP);
        }
    }
    void menu(Profile h) {
        boolean auto=h.id.equals(a.startup);
        String[] names={"编辑连接",auto?"取消启动时连接":"启动时连接此主机","仅本次使用密码","移除主机"};
        a.modal=new AlertDialog.Builder(a).setTitle(h.label()).setItems(names,(d,i)->{
            if (i==0) edit(h);
            if (i==1) {a.startup=auto?"":h.id;a.persist();hosts();}
            if (i==2) password(h);
            if (i==3) a.modal=new AlertDialog.Builder(a).setTitle("移除 "+h.label()+"？")
                    .setMessage("这会移除本机配置和草稿。服务器上的授权需单独撤销。")
                    .setPositiveButton("移除",(dialog,which)->{
                        if (h==a.selected) { a.disconnect();a.selected=null; }
                        if (auto) a.startup="";
                        a.hosts.remove(h.id);a.drafts.remove(h.id);a.persist();hosts();
                    }).setNegativeButton("取消",null).show();
        }).show();
    }
    EditText field(LinearLayout parent,String label,String value,String hint,boolean numeric) {
        EditText e=new EditText(a);
        e.setTextSize(16);e.setTextColor(LIGHT);e.setHintTextColor(FAINT);
        e.setHint(hint);e.setContentDescription(label);
        e.setInputType(numeric?InputType.TYPE_CLASS_NUMBER:InputType.TYPE_CLASS_TEXT|
                InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS|InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD);
        e.setSingleLine(true);e.setText(value);e.setMinHeight(a.dp(48));
        e.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO);
        if (numeric) {
            LinearLayout row=a.box(false);row.addView(a.text(label,15,FAINT),a.weight());
            row.addView(e,a.dp(110),WRAP);parent.addView(row);
        } else {
            if (!value.isEmpty()) parent.addView(a.text(label,12,FAINT));
            parent.addView(e,MATCH,WRAP);
        }
        return e;
    }
    private String val(EditText e) {return e.getText().toString().trim();}
    private String port(int value) {return value==22?"":String.valueOf(value);}
    private void pick() {
        Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
        try {a.startActivityForResult(i,19);} catch(ActivityNotFoundException ex){a.toast("请先安装系统文件选择器");}
    }
    void importProfile(Uri uri) {
        if (!"content".equals(uri.getScheme())) {a.toast("请选择本机的 JSON 文件");return;}
        a.pool.execute(()->{
            try (InputStream in=a.getContentResolver().openInputStream(uri)) {
                ByteArrayOutputStream b=new ByteArrayOutputStream();
                byte[] chunk=new byte[2048];int n;
                while ((n=in.read(chunk))!=-1) {
                    if (b.size()+n>16384) throw new IOException();
                    b.write(chunk,0,n);
                }
                Profile p=Profile.parse(new JSONObject(new String(b.toByteArray(),StandardCharsets.UTF_8)),false);
                a.ui.post(()->{if (!a.isDestroyed()) edit(p);});
            } catch(Exception e) {a.ui.post(()->a.toast("请使用 16 KB 以内的有效 DeckTerm JSON 配置"));}
        });
    }
    void password(Profile p) {
        if (p.host.pin.isEmpty() || (p.mode!=0 && p.jump.pin.isEmpty())) {
            a.message("先核对主机指纹","请先点选该主机进行指纹核对，确认后再使用密码。");return;
        }
        EditText e=new EditText(a);e.setSingleLine(true);
        e.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_PASSWORD);
        e.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO);
        e.setHint("目标主机密码");
        a.modal=new AlertDialog.Builder(a).setTitle(p.label()).setMessage("只用于这一次 SSH 登录，跳板仍使用本机密钥。")
                .setView(e).setNegativeButton("取消",(d,i)->e.setText(""))
                .setPositiveButton("连接",(d,i)->{
                    byte[] pass=e.getText().toString().getBytes(StandardCharsets.UTF_8);
                    e.setText("");if (pass.length>0) a.connect(p,pass);
                }).show();
        a.modal.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
    }
    void edit(Profile old) {
        boolean existing=a.hosts.containsKey(old.id);
        LinearLayout body=body("edit",existing?"编辑主机":"添加主机",
                a.hosts.isEmpty()?"导入配置":"取消",a.hosts.isEmpty()?this::pick:this::hosts);
        LinearLayout main=panel(body);
        main.addView(a.text("目标主机",14,MINT));
        EditText name=field(main,"名称",old.name,"名称（选填）",false);
        EditText host=field(main,"主机名或 IP 地址",old.host.address,"主机名或 IP 地址",false);
        EditText user=field(main,"SSH 用户名",old.host.user,"SSH 用户名",false);
        EditText port=field(main,"端口",port(old.host.port),"22",true);
        LinearLayout network=panel(body);
        RadioGroup mode=new RadioGroup(a);mode.setOrientation(RadioGroup.HORIZONTAL);
        for (int i=0;i<3;i++) {
            RadioButton b=new RadioButton(a);b.setId(300+i);b.setText(Profile.LABELS[i]);
            b.setMinHeight(a.dp(48));b.setTextSize(14);b.setTextColor(LIGHT);
            mode.addView(b,new RadioGroup.LayoutParams(0,WRAP,i==1?1.35f:1f));
        }
        network.addView(mode,MATCH,WRAP);
        TextView explain=a.text("",13,FAINT);network.addView(explain);
        Switch startup=new Switch(a);startup.setText("启动时连接此主机");startup.setMinHeight(a.dp(48));
        startup.setChecked(old.id.equals(a.startup));network.addView(startup,MATCH,WRAP);
        CheckBox keep=new CheckBox(a);keep.setText("保留已保存的跳板设置");keep.setChecked(true);network.addView(keep);
        LinearLayout jump=panel(body);
        jump.addView(a.text("SSH 跳板",14,MINT));
        EditText relay=field(jump,"跳板机地址",old.jump.address,"跳板机地址",false);
        EditText login=field(jump,"跳板机用户名",old.jump.user,"跳板机用户名",false);
        EditText relayPort=field(jump,"跳板机端口",port(old.jump.port),"22",true);
        EditText via=field(jump,"从跳板访问的目标地址",old.via,"从跳板访问的目标地址（选填）",false);
        jump.addView(a.text("留空使用上面的目标地址。跳板账号需授权本机公钥和目标端口转发。",13,FAINT));
        LinearLayout advanced=a.box(true),buttons=a.box(false);
        buttons.addView(a.btn("主机指纹",()->advanced.setVisibility(advanced.getVisibility()==View.VISIBLE?View.GONE:View.VISIBLE),false),a.weight());
        buttons.addView(a.btn("本机公钥",a::publicKey,false),a.weight());body.addView(buttons);
        body.addView(advanced);
        EditText pin=field(advanced,"目标 SHA256 指纹",old.host.pin,"目标 SHA256 指纹",false);
        LinearLayout jp=a.box(true);advanced.addView(jp);
        EditText pinJump=field(jp,"跳板 SHA256 指纹",old.jump.pin,"跳板 SHA256 指纹",false);
        advanced.addView(a.text("首次连接时可留空，连接前核对指纹。更换机器后请核实新指纹。",13,FAINT));
        if (existing || (old.host.pin.isEmpty() && old.jump.pin.isEmpty())) advanced.setVisibility(View.GONE);
        mode.setOnCheckedChangeListener((g,id)->{
            boolean direct=id==300;
            jump.setVisibility(direct?View.GONE:View.VISIBLE);jp.setVisibility(jump.getVisibility());
            keep.setVisibility(direct && old.hasJump()?View.VISIBLE:View.GONE);
            explain.setText(direct?"使用局域网地址、域名或已接入的 Tailscale 地址。":
                    id==301?"通过 SSH 跳板机连接，手机无需接入目标内网。":"先直连，地址无法访问时尝试跳板。认证失败不会换路。");
        });
        mode.check(300+old.mode);
        View.OnClickListener save=v->{
            boolean go="connect".equals(v.getTag());
            try {
                Profile p=new Profile();p.id=old.id;p.name=val(name);p.mode=mode.getCheckedRadioButtonId()-300;
                p.host.address=val(host);p.host.user=val(user);p.host.port=Profile.port(val(port));p.host.pin=val(pin);
                if (p.mode!=0 || (old.hasJump() && keep.isChecked())) {
                    p.jump.address=val(relay);p.jump.user=val(login);p.jump.port=Profile.port(val(relayPort));
                    p.jump.pin=val(pinJump);p.via=val(via);
                }
                p.check();
                boolean same=existing && old.host.json().toString().equals(p.host.json().toString())
                        && old.jump.json().toString().equals(p.jump.json().toString()) && old.via.equals(p.via);
                if (!same) a.drafts.remove(p.id);
                if (a.selected==old) {
                    if (!same || p.mode!=old.mode) a.disconnect();
                    a.selected=p;
                }
                a.hosts.put(p.id,p);
                if (startup.isChecked()) a.startup=p.id;
                else if (p.id.equals(a.startup)) a.startup="";
                a.persist();
                if (go) a.connect(p,null);else hosts();
            } catch(Exception ex) { a.message("请检查连接配置",ex.getMessage()); }
        };
        Button connect=a.btn("保存并连接",()->{},true);connect.setTag("connect");connect.setOnClickListener(save);
        Button only=a.btn("仅保存",()->{},false);only.setOnClickListener(save);
        body.addView(connect,MATCH,a.dp(50));body.addView(only,MATCH,WRAP);
        if (a.hosts.isEmpty()) body.addView(a.btn("导入连接配置",this::pick,false),MATCH,WRAP);
    }
}
