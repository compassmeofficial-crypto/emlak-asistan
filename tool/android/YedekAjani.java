package com.rainakara.compasspro;

import android.app.backup.BackupAgent;
import android.app.backup.BackupDataInput;
import android.app.backup.BackupDataOutput;
import android.app.backup.FullBackupDataOutput;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.os.Build;
import android.os.ParcelFileDescriptor;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

/**
 * Google yedeğine yalnızca kayıtları koyar (uygulama başına 25 MB sınırı var, fotoğraflar sığmaz).
 * Veritabanının bir kopyası çıkarılır; bilgisayar eşleşmesi, Pro ve bu telefona özel ayarlar kopyadan
 * silinir. Kullanıcı Ayarlar'dan kapattıysa kayıtlar yerine boş bir işaret yazılır, böylece Google'daki
 * eski kopyanın yerini alır. Telefondan telefona doğrudan aktarımda fotoğraf ve videolar da gider.
 */
public class YedekAjani extends BackupAgent {
    static final String VT = "emlak.db";

    static File klasor(Context c) {
        return new File(c.getFilesDir(), "google_yedek");
    }

    @Override
    public void onBackup(ParcelFileDescriptor eski, BackupDataOutput veri, ParcelFileDescriptor yeni) {}

    @Override
    public void onRestore(BackupDataInput veri, int surum, ParcelFileDescriptor yeni) {}

    @Override
    public void onFullBackup(FullBackupDataOutput cikti) throws IOException {
        boolean aktarim = Build.VERSION.SDK_INT >= 28
                && (cikti.getTransportFlags() & FLAG_DEVICE_TO_DEVICE_TRANSFER) != 0;
        try {
            fullBackupFile(hazirla(this, aktarim), cikti);
            if (aktarim) {
                File[] medya = new File(getDir("flutter", MODE_PRIVATE), "mulk_foto").listFiles();
                if (medya != null) for (File f : medya) if (f.isFile()) fullBackupFile(f, cikti);
            }
        } finally {
            sil(klasor(this));
        }
    }

    @Override
    public void onRestoreFinished() {
        yerlestir(this);
    }

    /** Yedeğe girecek dosya: temizlenmiş kayıtlar ya da (kapalıysa, kayıt yoksa) boş işaret. */
    static File hazirla(Context c, boolean aktarim) throws IOException {
        File k = klasor(c);
        sil(k);
        if (!k.mkdirs()) throw new IOException("yedek klasoru");
        File asil = c.getDatabasePath(VT), kopya = new File(k, VT);
        if (asil.exists()) {
            // Uygulama kapalıyken çalışır; yarım kalmış yazma varsa yanındaki dosyalar da gerekir.
            for (String ek : new String[] {"", "-journal", "-wal"}) {
                File f = new File(asil.getPath() + ek);
                if (f.exists()) kopyala(f, new File(kopya.getPath() + ek));
            }
            boolean girsin;
            SQLiteDatabase db = SQLiteDatabase.openDatabase(kopya.getPath(), null, SQLiteDatabase.OPEN_READWRITE);
            try {
                girsin = aktarim || acik(db);
                if (girsin) temizle(db);
            } finally {
                db.close();
            }
            if (girsin) return kopya;
            SQLiteDatabase.deleteDatabase(kopya);
        }
        File bos = new File(k, "kapali.txt");
        if (!bos.createNewFile()) throw new IOException("yedek isareti");
        return bos;
    }

    private static boolean acik(SQLiteDatabase db) {
        try (Cursor s = db.rawQuery("SELECT deger FROM ayar WHERE anahtar = 'google_yedek'", null)) {
            return !s.moveToFirst() || !"0".equals(s.getString(0));
        }
    }

    private static void temizle(SQLiteDatabase db) {
        db.execSQL("DELETE FROM ayar WHERE substr(anahtar, 1, 4) = 'tel_' "
                + "OR anahtar IN ('pro', 'pro_belge', 'pro_gecici', 'bildirim_izin_soruldu', 'tam_alarm_soruldu')");
        for (String t : new String[] {"tel_kimlik", "tel_durum"}) db.execSQL("DROP TABLE IF EXISTS " + t);
        db.execSQL("VACUUM"); // silinenlerin izi dosyada kalmasın
    }

    /** Geri gelen kayıtları yerine koyar; telefonda zaten kayıt varsa dokunmaz. */
    static void yerlestir(Context c) {
        File gelen = new File(klasor(c), VT), asil = c.getDatabasePath(VT);
        if (gelen.exists() && !asil.exists()) {
            File ust = asil.getParentFile();
            if (ust != null) ust.mkdirs();
            gelen.renameTo(asil);
        }
        sil(klasor(c));
    }

    private static void kopyala(File a, File b) throws IOException {
        try (InputStream i = new FileInputStream(a); OutputStream o = new FileOutputStream(b)) {
            byte[] t = new byte[65536];
            for (int n; (n = i.read(t)) > 0; ) o.write(t, 0, n);
        }
    }

    private static void sil(File f) {
        File[] ic = f.listFiles();
        if (ic != null) for (File x : ic) sil(x);
        f.delete();
    }
}
