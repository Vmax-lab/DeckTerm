package org.deckterm.android;

import com.jcraft.jsch.*;
import java.io.*;
import java.net.Socket;
import java.net.ConnectException;
import java.net.UnknownHostException;
import java.net.SocketTimeoutException;
import java.net.NoRouteToHostException;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.Base64;
import java.util.concurrent.*;

/** A connection owns its channels and writer. Nothing is replayed into another session. */
final class Link {
    static final String COMMAND = "export PATH=\"$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH\" LANG=en_US.UTF-8 LC_CTYPE=en_US.UTF-8 COLORTERM=truecolor; exec agent-deck";
    static class Fault extends Exception {
        final boolean network, auth;
        Fault(String message,boolean network,boolean auth) { super(message);this.network=network;this.auth=auth; }
        Fault(String message) { this(message,false,false); }
    }
    static final class Challenge extends Fault {
        final String fingerprint,endpoint;
        final boolean jump;
        Challenge(String fingerprint,String endpoint,boolean jump) {
            super(jump?"核对跳板机指纹":"核对目标主机指纹");
            this.fingerprint=fingerprint;this.jump=jump;this.endpoint=endpoint;
        }
    }
    private static final class PinnedHost implements HostKeyRepository {
        final String expected;
        volatile String actual;
        PinnedHost(String pin) { expected=pin; }
        public int check(String name,byte[] key) {
            try {
                actual="SHA256:"+Base64.getEncoder().withoutPadding().encodeToString(
                        MessageDigest.getInstance("SHA-256").digest(key));
                return actual.equals(expected) ? OK : NOT_INCLUDED;
            } catch (Exception e) { return NOT_INCLUDED; }
        }
        public void add(HostKey h, UserInfo u) {}
        public void remove(String h,String t) {}
        public void remove(String h,String t,byte[] k) {}
        public String getKnownHostsRepositoryID() { return "DeckTerm"; }
        public HostKey[] getHostKey() { return new HostKey[0]; }
        public HostKey[] getHostKey(String h,String t) { return new HostKey[0]; }
    }
    /** Carry the nested SSH stream over a direct-tcpip channel without a listening port. */
    private static final class Jump implements Proxy {
        final Session session;
        volatile Channel channel;
        InputStream in; OutputStream out;
        Jump(Session session) { this.session=session; }
        public void connect(SocketFactory unused,String host,int port,int timeout) throws Exception {
            channel=session.getStreamForwarder(host,port);
            in=channel.getInputStream(); out=channel.getOutputStream();
            channel.connect(timeout);
        }
        public Socket getSocket() { return null; }
        public InputStream getInputStream() { return in; }
        public OutputStream getOutputStream() { return out; }
        public void close() { if (channel!=null) channel.disconnect(); }
    }
    private static final ScheduledExecutorService WATCH = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t=new Thread(r,"DeckTerm deadlines");t.setDaemon(true);return t;
    });
    private final ExecutorService writer=Executors.newSingleThreadExecutor();
    private volatile Session gateway,remote;
    private volatile ChannelExec shell;
    private volatile OutputStream input;
    volatile boolean closed;
    volatile boolean relayed;
    private volatile int sentCols,sentRows;
    private final DeviceKey key;
    Link(DeviceKey key) { this.key=key; }
    private static boolean unreachable(Throwable cause) {
        for (Throwable t=cause;t!=null;t=t.getCause()) {
            if (t instanceof UnknownHostException || t instanceof SocketTimeoutException ||
                t instanceof ConnectException || t instanceof NoRouteToHostException) return true;
        }
        return String.valueOf(cause.getMessage()).contains("timeout: socket is not established");
    }
    private void check() throws Fault { if (closed) throw new Fault("已取消连接"); }
    private Session dial(Profile.Host h,String address,boolean jump,Session parent,byte[] password,int timeout) throws Fault {
        check();
        String who=jump?"跳板机":"目标主机";
        PinnedHost verifier=new PinnedHost(h.pin);
        Session s=null;
        ScheduledFuture<?> deadline=null;
        try {
            JSch j=new JSch();
            if (password==null) j.addIdentity(key,null);
            s=j.getSession(h.user,address,h.port);
            if (jump) gateway=s; else remote=s;
            s.setHostKeyRepository(verifier);
            s.setConfig("StrictHostKeyChecking","yes");
            s.setConfig("server_host_key","ssh-ed25519,ecdsa-sha2-nistp256,ecdsa-sha2-nistp384,ecdsa-sha2-nistp521,rsa-sha2-512,rsa-sha2-256");
            s.setConfig("PubkeyAcceptedAlgorithms","rsa-sha2-512,rsa-sha2-256");
            s.setConfig("PreferredAuthentications",password==null?"publickey":"password");
            s.setConfig("MaxAuthTries","1");
            s.setConfig("kex","curve25519-sha256,curve25519-sha256@libssh.org,ecdh-sha2-nistp256,ecdh-sha2-nistp384,ecdh-sha2-nistp521");
            if (password!=null) {
                if (h.pin.isEmpty()) throw new Fault("先核对目标主机指纹，再输入密码");
                s.setPassword(password);
            }
            if (parent!=null) s.setProxy(new Jump(parent));
            s.setDaemonThread(true);
            s.setServerAliveInterval(18000);
            s.setServerAliveCountMax(2);
            check();
            final Session candidate=s;
            deadline=WATCH.schedule(candidate::disconnect,timeout+7500L,TimeUnit.MILLISECONDS);
            s.connect(timeout);
            check();
            return s;
        } catch (Exception ex) {
            if (s!=null) s.disconnect();
            check();
            if (ex instanceof Fault) throw (Fault)ex;
            if (verifier.actual!=null && !verifier.actual.equals(h.pin)) {
                if (h.pin.isEmpty()) throw new Challenge(verifier.actual,h.user+"@"+address+" · "+h.port,jump);
                throw new Fault(who+"指纹不符，连接已停止。请联系管理员核实。");
            }
            String msg=String.valueOf(ex.getMessage());
            if (msg.contains("Auth fail") || msg.contains("USERAUTH") || msg.contains("Auth cancel"))
                throw new Fault(jump?"跳板机未接受本机公钥，请检查跳板账号授权。":"登录失败，请确认用户名及本机公钥授权。",false,!jump);
            if (msg.contains("Algorithm negotiation") || msg.contains("not available"))
                throw new Fault(who+"与本机没有共同支持的 SSH 算法");
            boolean network=verifier.actual==null && unreachable(ex);
            if (parent!=null && verifier.actual==null) throw new Fault("无法通过跳板连接目标，请检查内网地址及转发权限。",true,false);
            throw new Fault(who+(network?"无法访问，请检查地址、端口和网络。":" SSH 握手失败，请检查 SSH 服务和账号配置。"),network,false);
        } finally {
            if (deadline!=null) deadline.cancel(false);
        }
    }
    InputStream connect(Profile profile,byte[] password,int cols,int rows) throws Fault {
        profile.check();
        Session s=null;
        try {
            if (profile.mode!=1) {
                try { s=dial(profile.host,profile.host.address,false,null,password,profile.mode==2 ? 3000 : 10000); }
                catch (Fault f) { if (profile.mode!=2 || !f.network) throw f; }
            }
            check();
            if (s==null) {
                Session outer=dial(profile.jump,profile.jump.address,true,null,null,12000);
                s=dial(profile.host,profile.target(),false,outer,password,14000);
                relayed=true;
            }
            check();
            ChannelExec c=(ChannelExec)s.openChannel("exec");
            shell=c;
            c.setPty(true);
            c.setPtyType("xterm-256color",cols,rows,0,0);
            c.setCommand(COMMAND);
            InputStream output=c.getInputStream();
            input=c.getOutputStream();
            // JSch also applies the channel connect timeout to window-change.
            // Some PTYs never acknowledge a resize, so bound the open from outside.
            ScheduledFuture<?> openDeadline=WATCH.schedule(s::disconnect,12,TimeUnit.SECONDS);
            try { c.connect(); } finally { openDeadline.cancel(false); }
            sentCols=cols;sentRows=rows;
            check();
            return output;
        } catch (Fault e) { close();throw e; }
        catch (Exception e) { close();throw new Fault("未能打开终端，请检查目标主机是否允许执行 agent-deck。"); }
        finally { if (password!=null) Arrays.fill(password,(byte)0); }
    }
    int exitCode() { return shell==null ? -1 : shell.getExitStatus(); }
    void send(byte[] bytes) {
        if (closed || input==null) return;
        try { writer.execute(()->{
            if (!closed) try { input.write(bytes);input.flush(); }
            catch (IOException e) { close(); }
        }); } catch (RejectedExecutionException ignored) {}
    }
    void resize(int cols,int rows) {
        if (closed || shell==null) return;
        try { writer.execute(()->{
            if (closed || (cols==sentCols && rows==sentRows)) return;
            shell.setPtySize(cols,rows,0,0);
            sentCols=cols;sentRows=rows;
        }); }
        catch (RejectedExecutionException ignored) {}
    }
    void close() {
        closed=true;
        writer.shutdownNow();
        if (shell!=null) shell.disconnect();
        if (remote!=null) remote.disconnect();
        if (gateway!=null) gateway.disconnect();
    }
}
