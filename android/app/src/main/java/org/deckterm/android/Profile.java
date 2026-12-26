package org.deckterm.android;

import java.util.Base64;
import java.util.UUID;
import java.net.Inet6Address;
import java.net.InetAddress;
import org.json.*;

final class Profile {
    static final String[] ROUTES = {"direct", "relay", "automatic"};
    static final String[] LABELS = {"直连", "SSH 跳板", "自动"};
    String id = UUID.randomUUID().toString(), name = "", via = "";
    Host host = new Host(), jump = new Host();
    int mode;
    String label() { return name.isEmpty() ? host.address : name; }
    String endpoint() { return host.user + "@" + host.display() + " · " + LABELS[mode]; }
    boolean hasJump() { return !jump.address.isEmpty(); }
    static int port(String text) {
        text = text.trim();
        if (text.isEmpty()) return 22;
        try { int i = Integer.parseInt(text); if (i >= 1 && i <= 65535) return i; }
        catch (NumberFormatException ignored) {}
        throw new IllegalArgumentException("SSH 端口应在 1 到 65535 之间");
    }
    static String address(String value) {
        String a = value.trim();
        if (a.startsWith("[") && a.endsWith("]")) a = a.substring(1,a.length()-1);
        if (a.length() <= 253 && a.matches("[a-zA-Z0-9_][a-zA-Z0-9_.-]*") && !a.contains("..")) {
            if (!a.matches("[0-9.]+")) return a;
            String[] parts = a.split("\\.", -1);
            if (parts.length==4) {
                for (String v : parts) {
                    if (v.isEmpty() || v.length()>3 || Integer.parseInt(v)>255)
                        throw new IllegalArgumentException("请检查 IPv4 地址");
                }
                return a;
            }
        } else if (a.length()<=45 && a.contains(":") && a.matches("[0-9a-fA-F:.]+")) {
            try { if (InetAddress.getByName(a) instanceof Inet6Address) return a; }
            catch (Exception ignored) {}
        }
        throw new IllegalArgumentException("请填写主机名或 IP 地址，端口单独填写");
    }
    static final class Host {
        String address = "", user = "", pin = "";
        int port = 22;
        String display() { return (address.contains(":") ? "["+address+"]" : address) + ":" + port; }
        void check() {
            address = Profile.address(address);
            user = user.trim();
            pin = pin.trim();
            Profile.port(String.valueOf(port));
            if (user.isEmpty() || user.length()>128 || user.matches("(?s).*[\\p{Cntrl}\\s@].*"))
                throw new IllegalArgumentException("请单独填写 SSH 用户名");
            if (!pin.isEmpty() && (!pin.matches("SHA256:[A-Za-z0-9+/]{43}") ||
                    Base64.getDecoder().decode(pin.substring(7)).length!=32))
                throw new IllegalArgumentException("请填写完整的 SHA256 指纹，或留空在首次连接时核对");
        }
        JSONObject json() throws JSONException {
            return new JSONObject().put("address",address).put("user",user)
                    .put("port",port).put("fingerprint",pin);
        }
        Host() {}
        Host(JSONObject j) throws JSONException {
            address=j.getString("address"); user=j.getString("user");
            port=Profile.port(j.optString("port","22")); pin=j.optString("fingerprint","");
        }
    }
    void check() {
        name = name.trim();
        if (name.length()>64 || name.matches("(?s).*\\p{Cntrl}.*")) throw new IllegalArgumentException("名称应在 64 字以内");
        host.check();
        via = via.trim();
        if (mode != 0 || hasJump()) {
            try { jump.check(); if (!via.isEmpty()) via=address(via); }
            catch (IllegalArgumentException e) { throw new IllegalArgumentException("跳板机设置有误。"+e.getMessage()); }
            if (jump.address.equalsIgnoreCase(target()) && jump.port==host.port)
                throw new IllegalArgumentException("跳板与目标的地址及端口不能完全相同");
        } else { via=""; jump=new Host(); }
    }
    String target() { return via.isEmpty() ? host.address : via; }
    JSONObject json() throws JSONException {
        JSONObject j=new JSONObject().put("id",id).put("name",name).put("host",host.json())
                .put("route",ROUTES[mode]).put("relayTarget",via);
        if (hasJump()) j.put("relay",jump.json());
        return j;
    }
    static Profile parse(JSONObject j, boolean local) throws JSONException {
        Profile p=new Profile();
        if (local) p.id=UUID.fromString(j.getString("id")).toString();
        p.name=j.optString("name","");
        p.host=new Host(j.getJSONObject("host"));
        if (j.optJSONObject("relay")!=null) p.jump=new Host(j.getJSONObject("relay"));
        p.via=j.optString("relayTarget","");
        String route=j.optString("route","direct");
        p.mode=java.util.Arrays.asList(ROUTES).indexOf(route);
        if (p.mode<0) throw new IllegalArgumentException("未知的连接方式");
        p.check();
        return p;
    }
}
