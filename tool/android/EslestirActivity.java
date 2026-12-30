package com.rainakara.compasspro;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

/**
 * Bilgisayardaki eşleştirme karekodu telefonun kamerasından okutulunca açılır. Hiçbir şey göstermez:
 * bağlantıyı saklar ve uygulamayı simgesine basılmış gibi öne getirir. Eşleştirme burada başlamaz;
 * uygulama bağlantıyı alır, bilgileri gösterir ve kullanıcının onayını bekler.
 */
public class EslestirActivity extends Activity {
    private static String bekleyen;

    /** Bağlantı yalnızca bir kez verilir. */
    static synchronized String al() {
        String b = bekleyen;
        bekleyen = null;
        return b;
    }

    private static synchronized void sakla(String b) {
        bekleyen = b;
    }

    @Override
    protected void onCreate(Bundle durum) {
        super.onCreate(durum);
        Uri adres = getIntent().getData();
        if (adres != null && adres.toString().length() < 2000) sakla(adres.toString());
        Intent ac = getPackageManager().getLaunchIntentForPackage(getPackageName());
        if (ac != null) startActivity(ac);
        finish();
    }
}
