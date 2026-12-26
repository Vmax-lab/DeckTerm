package org.deckterm.android;

import android.graphics.*;
import android.text.*;
import android.view.*;
import android.view.inputmethod.*;
import android.content.Context;
import com.termux.terminal.*;
import com.termux.view.TerminalRenderer;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;

/** One native view for the interactive PTY. No WebView or local shell. */
final class Console extends View {
    final MainActivity app;
    TerminalEmulator vt;
    TerminalRenderer renderer;
    int cols=44, rows=24, scroll=0, left=0;
    boolean list=true;
    private final GestureDetector gestures;
    private final ScaleGestureDetector pinch;
    private float sum,scale=1;
    private boolean multi;
    private long twoDown;
    private float density;
    private final InputMethodManager ime;
    private static final String LEAVE="\033[?1003l\033[?1006l\033[?1049l";
    private static final String RETURN="\033[?25l\033[?1049h\033[2J\033[H\033[?25l\033[?2004h";
    private String tail="";
    private final TerminalOutput output = new TerminalOutput() {
        public void write(byte[] data,int off,int count) { app.send(Console.this,Arrays.copyOfRange(data,off,off+count)); }
        public void titleChanged(String oldTitle,String newTitle) {}
        public void onCopyTextToClipboard(String text) {}
        public void onPasteTextFromClipboard() {}
        public void onBell() { performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP); }
        public void onColorsChanged() { invalidate(); }
    };

    Console(MainActivity a) {
        super(a);app=a;
        density=getResources().getDisplayMetrics().density;
        ime=(InputMethodManager)a.getSystemService(Context.INPUT_METHOD_SERVICE);
        setFocusable(true);setFocusableInTouchMode(true);
        setImportantForAutofill(IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        setContentDescription("Agent Deck 终端，双指轻点切换键盘，长按选取文字");
        gestures=new GestureDetector(a,new GestureDetector.SimpleOnGestureListener() {
            @Override public boolean onDown(MotionEvent e) { sum=0;return true; }
            @Override public boolean onSingleTapUp(MotionEvent e) {
                if (!multi && vt!=null) {
                    if (vt.isMouseTrackingActive()) click(e);
                    else if (list) send("\r");
                    else showKeyboard();
                }
                performClick();return true;
            }
            @Override public void onLongPress(MotionEvent e) {
                if (!multi && vt!=null) { performHapticFeedback(HapticFeedbackConstants.LONG_PRESS);app.selectScreen(row(e)-1); }
            }
            @Override public boolean onScroll(MotionEvent a, MotionEvent e,float dx,float dy) {
                if (multi || vt==null) return true;
                sum+=dy;
                int step=(int)(sum/renderer.getFontLineSpacing());
                if (step==0) return true;
                sum-=step*renderer.getFontLineSpacing();
                if (vt.isMouseTrackingActive() || vt.isAlternateBufferActive()) {
                    for (int i=0;i<Math.min(12,Math.abs(step));i++) {
                        if (vt.isMouseTrackingActive()) vt.sendMouseEvent(step>0?65:64,col(e),row(e),true);
                        else arrow(step>0?"B":"A");
                    }
                } else {
                    scroll=Math.min(0,Math.max(-vt.getScreen().getActiveTranscriptRows(),scroll+step));
                    invalidate();
                }
                return true;
            }
        });
        pinch=new ScaleGestureDetector(a,new ScaleGestureDetector.SimpleOnScaleGestureListener() {
            @Override public boolean onScale(ScaleGestureDetector d) {
                scale*=d.getScaleFactor();
                if (scale>1.09f || scale<0.92f) { zoom(scale>1?1:-1);scale=1;twoDown=0; }
                return true;
            }
        });
        pinch.setQuickScaleEnabled(false);
    }
    int col(MotionEvent e) { return 1+(int)((e.getX()-left)/renderer.getFontWidth()); }
    int row(MotionEvent e) { return 1+(int)(e.getY()/renderer.getFontLineSpacing()); }
    void click(MotionEvent e) {
        vt.sendMouseEvent(0,col(e),row(e),true);
        vt.sendMouseEvent(0,col(e),row(e),false);
    }
    @Override public boolean performClick() { super.performClick();return true; }
    @Override public boolean onTouchEvent(MotionEvent e) {
        if (e.getActionMasked()==MotionEvent.ACTION_DOWN) { multi=false;scale=1;twoDown=0; }
        if (e.getActionMasked()==MotionEvent.ACTION_POINTER_DOWN) { multi=true;twoDown=e.getEventTime(); }
        pinch.onTouchEvent(e);gestures.onTouchEvent(e);
        if (multi && e.getActionMasked()==MotionEvent.ACTION_UP && twoDown!=0 && e.getEventTime()-twoDown<250) toggleKeyboard();
        return true;
    }
    boolean narrow() { return getResources().getConfiguration().smallestScreenWidthDp<600 || getWidth()<600*density; }
    boolean compact() { return list && narrow() && !app.prefs.getBoolean("preview",false); }
    String fontKey() { return compact() ? "font.list" : (narrow()?"font.phone":"font.large"); }
    void zoom(int delta) {
        int current=Math.round(rendererSize/density);
        if (delta==0) app.prefs.edit().remove(fontKey()).apply();
        else app.prefs.edit().putInt(fontKey(),Math.max(9,Math.min(26,current+delta))).apply();
        fit();
    }
    private int rendererSize;
    void fit() {
        if (getWidth()<60 || getHeight()<60) return;
        density=getResources().getDisplayMetrics().density;
        boolean compact=compact();
        int w=getWidth()-app.dp(6),h=getHeight()-app.dp(2);
        float prefer=compact ? Math.max(13,Math.min(18,w/(density*27f))) : (narrow()?12:15);
        int size=Math.round(density*app.prefs.getInt(fontKey(),Math.round(prefer)));
        TerminalRenderer r;
        do {
            r=new TerminalRenderer(size,Typeface.MONOSPACE);
            if ((w/r.getFontWidth()>=24 && h/r.getFontLineSpacing()>=4) || size<=9*density) break;
            size--;
        } while (true);
        renderer=r;rendererSize=size;
        int c=Math.max(4,Math.min(compact?49:400,(int)(w/r.getFontWidth())));
        int n=Math.max(2,Math.min(220,h/r.getFontLineSpacing()));
        left=Math.max(0,(int)((getWidth()-c*r.getFontWidth())/2));
        boolean changed=c!=cols || n!=rows;
        cols=c;rows=n;
        if (vt==null) vt=new TerminalEmulator(output,c,n,Math.round(r.getFontWidth()),r.getFontLineSpacing(),1800,null);
        else vt.resize(c,n,Math.round(r.getFontWidth()),r.getFontLineSpacing());
        scroll=0;
        if (changed) { removeCallbacks(resize);postDelayed(resize,75); }
        invalidate();
    }
    private final Runnable resize=()->{ MainActivity a=(MainActivity)getContext();a.resized(this); };
    @Override protected void onSizeChanged(int w,int h,int oldW,int oldH) { fit(); }
    @Override protected void onDraw(Canvas canvas) {
        canvas.drawColor(0xff0c1116);
        if (vt==null) return;
        canvas.save();canvas.translate(left,0);
        renderer.render(vt,canvas,scroll,-1,-1,-1,-1);
        canvas.restore();
    }
    void feed(byte[] data) {
        if (vt==null) fit();
        if (vt==null) return;
        String s=tail+new String(data,StandardCharsets.ISO_8859_1);
        int out=s.lastIndexOf(LEAVE),in=s.lastIndexOf(RETURN);
        boolean next=in==out?list:in>out;
        tail=s.substring(Math.max(0,s.length()-Math.max(RETURN.length(),LEAVE.length())+1));
        if (next!=list) {
            list=next;fit();
            if (list) app.hideIME();
            app.toolbar();
        }
        vt.append(data,data.length);
        if (scroll<0) scroll=Math.max(-vt.getScreen().getActiveTranscriptRows(),scroll-vt.getScrollCounter());
        vt.clearScrollCounter();
        postInvalidateOnAnimation();
    }
    void send(String s) {
        scroll=0;invalidate();
        app.send(this,s.getBytes(StandardCharsets.UTF_8));
    }
    void arrow(String s) { send((vt!=null && vt.isCursorKeysApplicationMode()?"\033O":"\033[")+s); }
    void showKeyboard() { requestFocus();ime.showSoftInput(this,InputMethodManager.SHOW_IMPLICIT); }
    void toggleKeyboard() { if (app.typing) app.hideIME();else showKeyboard(); }
    @Override public boolean onCheckIsTextEditor() { return true; }
    @Override public InputConnection onCreateInputConnection(EditorInfo info) {
        info.inputType=InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS;
        info.imeOptions=EditorInfo.IME_FLAG_NO_EXTRACT_UI|EditorInfo.IME_FLAG_NO_FULLSCREEN|
                EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING|EditorInfo.IME_ACTION_NONE;
        return new BaseInputConnection(this,true) {
            private void flush() {
                Editable e=getEditable();String text=e.toString();e.clear();
                if (text.length()>0) {
                    if (text.equals("\n") || text.equals("\r")) send("\r");
                    else if (text.length()>80 || text.indexOf('\n')>=0 || text.indexOf('\r')>=0 || text.indexOf('\033')>=0)
                        app.paste(text);
                    else send(text);
                }
            }
            @Override public boolean commitText(CharSequence text,int pos) {
                super.commitText(text,pos);flush();return true;
            }
            @Override public boolean finishComposingText() { super.finishComposingText();flush();return true; }
            @Override public boolean deleteSurroundingText(int before,int after) {
                if (getEditable().length()>0) return super.deleteSurroundingText(before,after);
                for (int i=0;i<Math.min(before,64);i++) send("\177");
                for (int i=0;i<Math.min(after,64);i++) send("\033[3~");
                return true;
            }
            @Override public boolean deleteSurroundingTextInCodePoints(int before,int after) {
                return deleteSurroundingText(before,after);
            }
            @Override public boolean performEditorAction(int action) { send("\r");return true; }
            @Override public boolean performContextMenuAction(int id) {
                if (id==android.R.id.paste || id==android.R.id.pasteAsPlainText) {app.pasteClipboard();return true;}
                return false;
            }
        };
    }
    @Override public boolean onKeyDown(int code,KeyEvent e) {
        if (code==KeyEvent.KEYCODE_BACK || vt==null) return super.onKeyDown(code,e);
        if (e.isCtrlPressed() && e.isShiftPressed() && code==KeyEvent.KEYCODE_C) { app.selectScreen(-1);return true; }
        if (code==KeyEvent.KEYCODE_PASTE || (code==KeyEvent.KEYCODE_V && (e.isMetaPressed() || e.isCtrlPressed() && e.isShiftPressed()))) {app.pasteClipboard();return true;}
        int mods=(e.isCtrlPressed()?KeyHandler.KEYMOD_CTRL:0)|(e.isAltPressed()?KeyHandler.KEYMOD_ALT:0)|(e.isShiftPressed()?KeyHandler.KEYMOD_SHIFT:0);
        String special=KeyHandler.getCode(code,mods,vt.isCursorKeysApplicationMode(),vt.isKeypadApplicationMode());
        if (special!=null) { send(special);return true; }
        int uc=e.getUnicodeChar(e.getMetaState() & ~(KeyEvent.META_CTRL_MASK|KeyEvent.META_ALT_MASK));
        if (uc<=0 || !Character.isValidCodePoint(uc)) return super.onKeyDown(code,e);
        if (e.isCtrlPressed() && uc>=64 && uc<=127) uc&=31;
        send((e.isAltPressed()?"\033":"")+new String(Character.toChars(uc)));
        return true;
    }
}
