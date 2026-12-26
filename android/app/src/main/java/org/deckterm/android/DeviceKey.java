package org.deckterm.android;

import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import com.jcraft.jsch.Identity;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.interfaces.RSAPublicKey;
import java.util.Base64;

/** Only the public key and SSH signatures leave the Android Keystore. */
final class DeviceKey implements Identity {
    private static final String ALIAS = "DeckTerm.device.v1";
    private final PrivateKey privateKey;
    private final byte[] wire;

    static synchronized DeviceKey load() throws Exception {
        KeyStore keys=KeyStore.getInstance("AndroidKeyStore");
        keys.load(null);
        if (!keys.containsAlias(ALIAS)) {
            KeyPairGenerator generator=KeyPairGenerator.getInstance("RSA","AndroidKeyStore");
            generator.initialize(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_SIGN)
                    .setKeySize(3072).setDigests(KeyProperties.DIGEST_SHA256,KeyProperties.DIGEST_SHA512)
                    .setSignaturePaddings(KeyProperties.SIGNATURE_PADDING_RSA_PKCS1).build());
            generator.generateKeyPair();
        }
        return new DeviceKey((RSAPublicKey)keys.getCertificate(ALIAS).getPublicKey(),
                (PrivateKey)keys.getKey(ALIAS,null));
    }
    DeviceKey(RSAPublicKey pub, PrivateKey privateKey) {
        this.privateKey=privateKey;
        wire=packet("ssh-rsa",pub.getPublicExponent().toByteArray(),pub.getModulus().toByteArray());
    }
    private static byte[] packet(String kind, byte[]... fields) {
        ByteArrayOutputStream b=new ByteArrayOutputStream();
        DataOutputStream out=new DataOutputStream(b);
        try {
            byte[] type=kind.getBytes(StandardCharsets.US_ASCII);
            out.writeInt(type.length); out.write(type);
            for (byte[] part : fields) { out.writeInt(part.length); out.write(part); }
        } catch (IOException ex) { throw new AssertionError(ex); }
        return b.toByteArray();
    }
    public String line() { return "ssh-rsa "+Base64.getEncoder().encodeToString(wire)+" DeckTerm-Android"; }
    public String getName() { return "DeckTerm Android"; }
    public String getAlgName() { return "ssh-rsa"; }
    public byte[] getPublicKeyBlob() { return wire.clone(); }
    public boolean setPassphrase(byte[] unused) { return true; }
    public boolean isEncrypted() { return false; }
    public void clear() {}
    public byte[] getSignature(byte[] data) { return getSignature(data,"rsa-sha2-256"); }
    public byte[] getSignature(byte[] data,String kind) {
        if (!"rsa-sha2-256".equals(kind) && !"rsa-sha2-512".equals(kind)) return null;
        try {
            Signature s=Signature.getInstance(kind.endsWith("512") ? "SHA512withRSA" : "SHA256withRSA");
            s.initSign(privateKey);
            s.update(data);
            return packet(kind,s.sign());
        } catch (GeneralSecurityException ex) { return null; }
    }
}
