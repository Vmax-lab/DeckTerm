package org.deckterm.android;

import android.app.*;
import android.graphics.Typeface;
import android.text.*;
import android.view.*;
import android.view.inputmethod.InputMethodManager;
import android.widget.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import static org.deckterm.android.MainActivity.*;

/** Wide layouts spend their extra room on direct keys. All secondary actions stay in one menu. */
final class Tools {
    final MainActivity a;
    Tools(MainActivity a) { this.a=a; }
    void toolbar() {
        Console c=a.console;
        int w=a.root.getWidth()-a.root.getPaddingLeft()-a.root.getPaddingRight();
        int h=a.root.getHeight()-a.root.getPaddingTop()-a.root.getPaddingBottom();
        boolean side=a.typing && w>=a.dp(480) && h<a.dp(255) && h>=a.dp(100);
        a.workspace.setOrientation(side?LinearLayout.HORIZONTAL:LinearLayout.VERTICAL);
        c.setLayoutParams(new LinearLayout.LayoutParams(side?0:MATCH,side?MATCH:0,1));
        a.bar.setOrientation(side?LinearLayout.VERTICAL:LinearLayout.HORIZONTAL);
        a.bar.setLayoutParams(new LinearLayout.LayoutParams(side?a.dp(154):MATCH,side?MATCH:a.dp(54)));
        a.bar.setBackgroundColor(0xff111a22);a.bar.setPadding(a.dp(2),a.dp(2),a.dp(2),a.dp(2));
        a.bar.removeAllViews();
        if (side) {
            String[][] rows=h>=a.dp(148)?new String[][]{{"Esc","Tab","键盘"},{"←","↑","→"},{"•••","↓","↵"}}:
                    new String[][]{{"Esc","↑","键盘"},{"•••","↓","↵"}};
            for (String[] group : rows) {
                LinearLayout row=a.box(false);a.bar.addView(row,new LinearLayout.LayoutParams(MATCH,0,1));
                for (String k:group) addKey(c,row,k);
            }
            return;
        }
        int slots=Math.max(5,(w-a.dp(4))/a.dp(48));
        String keys;
        if (slots>=13) keys="Esc Tab Ctrl ← ↑ ↓ → ↵ "+(c.list?"搜索":"⌃Q")+" 选取 粘贴 键盘 •••";
        else if (slots>=11) keys="Esc Tab Ctrl ← ↑ ↓ → ↵ "+(c.list?"搜索":"⌃Q")+" 键盘 •••";
        else if (a.typing && slots>=8) keys="Esc ← ↑ ↓ → ↵ 键盘 •••";
        else if (a.typing && slots>=7) keys="Esc Tab ← → ↵ 键盘 •••";
        else if (slots>=8) keys="Esc "+(c.list?"搜索":"⌃Q")+" ↑ ↓ ↵ 粘贴 键盘 •••";
        else if (slots>=7) keys="Esc "+(c.list?"搜索":"⌃Q")+" ↑ ↓ ↵ 键盘 •••";
        else if (slots>=6) keys="Esc ↑ ↓ ↵ 键盘 •••";
        else keys="↑ ↓ ↵ 键盘 •••";
        for (String k:keys.split(" ")) addKey(c,a.bar,k);
    }
    void addKey(Console c,LinearLayout group,String key) {
        Button b=a.btn(key,()->press(c,key),false);
        String desc=key;
        switch(key) {
            case "↑":desc="上";break;case "↓":desc="下";break;case "←":desc="左";break;case "→":desc="右";break;
            case "↵":desc="回车";break;case "•••":desc="更多操作";break;
            case "键盘":desc=a.typing?"收起键盘":"键盘";break;
            case "⌃Q":desc="分离会话";break;case "搜索":desc="搜索会话";break;
        }
        b.setContentDescription(desc);b.setTextSize(key.length()==1?21:14);b.setPadding(0,0,0,0);
        b.setTextColor("↵".equals(key)?BG:("•••".equals(key)||"键盘".equals(key)?MINT:LIGHT));
        b.setBackground(a.round("↵".equals(key)?MINT:0xff21303c,9));
        if ("←↑↓→".contains(key)) {
            b.setOnTouchListener(new View.OnTouchListener() {
                boolean repeated;
                final Runnable repeat=new Runnable() {
                    public void run() {
                        if (b.isPressed() && b.isAttachedToWindow() && c==a.console) {
                            repeated=true;press(c,key);b.postDelayed(this,94);
                        }
                    }
                };
                public boolean onTouch(View v,MotionEvent e) {
                    if (e.getActionMasked()==MotionEvent.ACTION_DOWN) {
                        b.setPressed(true);b.setAlpha(.55f);repeated=false;b.postDelayed(repeat,330);
                    } else if (e.getActionMasked()!=MotionEvent.ACTION_MOVE || e.getX()<0 || e.getY()<0 ||
                            e.getX()>b.getWidth() || e.getY()>b.getHeight()) {
                        if (e.getActionMasked()==MotionEvent.ACTION_UP && b.isPressed() && !repeated) b.performClick();
                        b.setPressed(false);b.setAlpha(1);b.removeCallbacks(repeat);
                    }
                    return true;
                }
            });
        } else b.setOnTouchListener((v,e)->{v.setAlpha(e.getActionMasked()==MotionEvent.ACTION_DOWN?.60f:1);return false;});
        LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,MATCH,1);
        lp.setMargins(a.dp(1),a.dp(1),a.dp(1),a.dp(1));group.addView(b,lp);
    }
    void press(Console c,String key) {
        if (c!=a.console || !a.online) return;
        switch(key) {
            case "↑":c.arrow("A");break;case "↓":c.arrow("B");break;
            case "→":c.arrow("C");break;case "←":c.arrow("D");break;
            case "Esc":c.send("\033");break;case "Tab":c.send("\t");break;
            case "↵":c.send("\r");break;case "⌃Q":c.send("\021");break;
            case "搜索":c.send("/");c.showKeyboard();break;
            case "键盘":c.toggleKeyboard();break;case "粘贴":a.pasteClipboard();break;
            case "选取":select(-1);break;case "Ctrl":control(c);break;case "•••":more(c);break;
        }
    }
    void control(Console c) {
        String[] keys={"C","A","B","D","E","F","K","L","N","P","Q","R","U","W","X","Z"};
        for (int i=0;i<keys.length;i++) keys[i]="Ctrl + "+keys[i];
        a.modal=new AlertDialog.Builder(a).setTitle("Ctrl 组合键").setItems(keys,(d,i)->{
            if (i==0) a.modal=new AlertDialog.Builder(a).setTitle("发送 Ctrl+C 中断当前操作？")
                    .setPositiveButton("中断",(dialog,n)->c.send("\003")).setNegativeButton("取消",null).show();
            else c.send(String.valueOf((char)(keys[i].charAt(7)-64)));
        }).show();
    }
    void more(Console c) {
        LinkedHashMap<String,Runnable> items=new LinkedHashMap<>();
        items.put("连接设置",()->a.form.hosts());
        items.put("选取文字",()->select(-1));
        items.put("粘贴到草稿",a::pasteClipboard);
        items.put(draft().isEmpty()?"编辑文字":"继续编辑草稿",()->editor(draft()));
        if (c.list) {
            items.put("搜索会话",()->press(c,"搜索"));
            if (c.narrow()) items.put(c.compact()?"恢复原生预览布局":"隐藏预览",()->{
                a.prefs.edit().putBoolean("preview",c.compact()).apply();c.fit();
            });
        } else items.put("分离会话  Ctrl+Q",()->press(c,"⌃Q"));
        items.put("Ctrl 组合键",()->control(c));
        items.put("移动与翻页",()->{
            String[] keys={"←","↑","↓","→","Tab","Esc","空格","上一页","下一页"};
            a.modal=new AlertDialog.Builder(a).setTitle("移动与翻页").setItems(keys,(d,i)->{
                if (i<6) press(c,keys[i]);else c.send(i==6?" ":i==7?"\033[5~":"\033[6~");
            }).show();
        });
        items.put("放大字号",()->c.zoom(1));items.put("缩小字号",()->c.zoom(-1));items.put("自动字号",()->c.zoom(0));
        items.put("重新连接",()->a.connect(a.selected,null));
        items.put("断开连接",()->{a.disconnect();a.form.hosts();});
        String[] names=items.keySet().toArray(new String[0]);
        a.modal=new AlertDialog.Builder(a).setTitle(a.selected.label()+" · "+(a.link.relayed?"SSH 跳板":"直连")+" · "+c.cols+"×"+c.rows)
                .setItems(names,(d,i)->items.get(names[i]).run()).show();
    }
    void select(int row) {
        Console c=a.console;if (c==null || c.vt==null || !a.online) return;
        StringBuilder s=new StringBuilder();int from=0,to=0;
        for(int j=0;j<c.rows;j++) {
            int line=c.scroll+j;
            if (j>0 && !c.vt.getScreen().getLineWrap(line-1)) s.append('\n');
            if (j==row) from=s.length();
            s.append(c.vt.getSelectedText(0,line,c.cols-1,line));
            if (j==row) to=s.length();
        }
        if (s.toString().trim().isEmpty()) {a.toast("屏幕上没有文字");return;}
        a.hideIME();
        EditText screen=new EditText(a);screen.setTypeface(Typeface.MONOSPACE);screen.setTextSize(14);
        screen.setText(s);screen.setKeyListener(null);screen.setTextIsSelectable(true);screen.setShowSoftInputOnFocus(false);
        screen.setPadding(a.dp(16),a.dp(10),a.dp(16),a.dp(10));screen.setMaxLines(22);
        int lo=from,hi=to;
        AlertDialog d=new AlertDialog.Builder(a).setTitle("选取文字").setView(screen)
                .setNegativeButton("取消",null).setNeutralButton("全选",null)
                .setPositiveButton("复制",(dialog,i)->{
                    int x=screen.getSelectionStart(),y=screen.getSelectionEnd();
                    if (x>=0 && y>=0 && x!=y) a.copy(s.substring(Math.min(x,y),Math.max(x,y)));
                    else a.copy(s.toString());
                }).create();
        a.modal=d;d.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);d.show();
        d.getButton(-3).setOnClickListener(v->screen.selectAll());
        screen.post(()->{screen.requestFocus();if (hi>lo) screen.setSelection(lo,hi);else screen.selectAll();});
    }
    String draft() {return a.drafts.getOrDefault(a.selected.id,"");}
    void paste(String s) {
        if (!a.online || a.console==null) return;
        if (s.getBytes(StandardCharsets.UTF_8).length>65536) {a.toast("文字超过 64 KB");return;}
        String raw=s.replace("\r\n","\n").replace('\r','\n');
        int len=raw.length();while(len>0 && raw.charAt(len-1)=='\n') len--;
        if (len==0) {a.toast("没有可粘贴的文字");return;}
        String value=raw.substring(0,len);
        if (draft().isEmpty()) editor(value);
        else a.modal=new AlertDialog.Builder(a).setTitle("已有草稿").setItems(new String[]{"追加到末尾","替换草稿","取消"},
                (d,i)->{if(i<2) editor((i==0?draft():"")+value);}).show();
    }
    void editor(String value) {
        Console c=a.console;if (c==null || !a.online) return;
        String id=a.selected.id;
        EditText e=new EditText(a);e.setMinLines(2);e.setMaxLines(8);e.setGravity(Gravity.TOP);
        e.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        e.setHint("输入或粘贴文字，插入后另按回车提交");e.setText(value);e.setSelection(e.length());
        e.setPadding(a.dp(20),a.dp(12),a.dp(20),a.dp(12));
        AlertDialog d=new AlertDialog.Builder(a).setTitle("草稿 · "+a.selected.label()).setView(e)
                .setNegativeButton("收起",null).setNeutralButton("清空",null).setPositiveButton("插入",null).create();
        a.modal=d;d.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        d.setOnDismissListener(dialog->{ if (a.hosts.containsKey(id)) a.drafts.put(id,e.getText().toString()); });
        d.show();
        d.getButton(-3).setOnClickListener(v->e.setText(""));
        d.getButton(-1).setOnClickListener(v->{
            if (a.console!=c || !a.online || c.vt==null) return;
            String data=e.getText().toString();
            if (data.isEmpty()) return;
            if (data.getBytes(StandardCharsets.UTF_8).length>65536 || data.matches("(?s).*[\\x00-\\x09\\x0b-\\x1f\\x7f-\\x9f].*")) {
                e.setError("含控制符或超过 64 KB");return;
            }
            boolean bracket=c.vt.allowsBracketedPaste();
            if (!bracket && data.contains("\n")) {e.setError("远端不支持多行粘贴，请分行插入");return;}
            c.send(bracket?"\033[200~"+data+"\033[201~":data);
            e.setText("");d.dismiss();a.toast("已插入，按回车提交");
        });
        e.requestFocus();
        d.getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE);
    }
}
