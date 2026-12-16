package com.golive.app;

import android.util.Base64;
import java.io.BufferedWriter;
import java.io.File;
import java.io.FileWriter;
import java.io.IOException;
import java.security.GeneralSecurityException;
import java.security.KeyStore;
import java.security.cert.X509Certificate;
import javax.net.ssl.TrustManager;
import javax.net.ssl.TrustManagerFactory;
import javax.net.ssl.X509TrustManager;

// FFmpeg 的 mbedTLS 后端需要 PEM 文件，不能直接使用 Android 的信任管理器。
final class PlayerTrustStore {
    private static File bundle;

    // 每个进程首次播放重新生成，避免系统更新后继续使用旧的信任根。
    static synchronized String caFile(File directory) throws GeneralSecurityException, IOException {
        if (bundle != null && bundle.isFile()) return bundle.getAbsolutePath();

        TrustManagerFactory factory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
        factory.init((KeyStore) null);
        File temp = File.createTempFile("mpv-ca-", ".tmp", directory);
        File target = new File(directory, "mpv-ca.pem");
        try {
            try (BufferedWriter out = new BufferedWriter(new FileWriter(temp))) {
                for (TrustManager manager : factory.getTrustManagers()) {
                    if (!(manager instanceof X509TrustManager)) continue;
                    for (X509Certificate cert : ((X509TrustManager) manager).getAcceptedIssuers()) {
                        out.write("-----BEGIN CERTIFICATE-----\n");
                        out.write(Base64.encodeToString(cert.getEncoded(), Base64.DEFAULT));
                        out.write("-----END CERTIFICATE-----\n");
                    }
                }
            }
            if (temp.length() == 0 || !temp.renameTo(target)) {
                throw new IOException("Cannot write player CA bundle");
            }
            bundle = target;
            return target.getAbsolutePath();
        } finally {
            temp.delete();
        }
    }
}
