package org.deckterm.android;
import java.security.*;
import java.security.interfaces.RSAPublicKey;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
class Smoke {
    static String env(String key){return System.getenv("MOCK_"+key);}
    static void ok(boolean b) {if(!b)throw new AssertionError();}
    static void echo(Link l,Profile p) throws Exception {
        try {
            InputStream in=l.connect(p,null,44,25);
            byte[] b=new byte[1024];
            int n=in.read(b);
            ok(new String(b,0,n).equals("44x25"));
            l.resize(90,28);
            Thread.sleep(240);
            l.send("中文".getBytes(StandardCharsets.UTF_8));
            n=in.read(b);ok(new String(b,0,n,StandardCharsets.UTF_8).equals("90x28:中文"));
            System.out.println("SSH OK, relay="+l.relayed+"; PTY + resize + Chinese echo");
        } finally {l.close();}
    }
    public static void main(String[] args)throws Exception{
        try{
        KeyPairGenerator g=KeyPairGenerator.getInstance("RSA");
        g.initialize(3072);
        KeyPair pair=g.generateKeyPair();
        DeviceKey k=new DeviceKey((RSAPublicKey)pair.getPublic(),pair.getPrivate());
        Profile p=new Profile();
        p.host.address="127.0.0.1";p.host.port=Integer.parseInt(env("PORT"));p.host.user="fixture";
        p.jump.address="127.0.0.1";p.jump.port=Integer.parseInt(env("RELAY_PORT"));p.jump.user="fixture-jump";
        p.mode=1;
        for (boolean jump:new boolean[]{true,false}){
            try {new Link(k).connect(p,null,44,25);throw new AssertionError();}
            catch(Link.Challenge c) {
                ok(c.jump==jump && c.fingerprint.equals(env(jump?"RELAY_PIN":"PIN")));
                (jump?p.jump:p.host).pin=c.fingerprint;
            }
        }
        System.out.println("SSH two trust prompts verified");
        echo(new Link(k),p);
        p.mode=0;echo(new Link(k),p);
        p.mode=2;p.host.pin=p.jump.pin;
        try {new Link(k).connect(p,null,44,25);throw new AssertionError();}
        catch(Link.Fault f){ok(!f.network && f.getMessage().contains("指纹不符"));}
        System.out.println("Changed key refused without fallback");
        p.host.pin=env("PIN");p.host.address="127.0.0.2";p.via="127.0.0.1";
        Link l=new Link(k);echo(l,p);ok(l.relayed);
        System.exit(0);
        } catch(Throwable e){e.printStackTrace();System.exit(1);}
    }
}
