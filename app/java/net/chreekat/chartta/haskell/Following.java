package net.chreekat.chartta.haskell;

import android.app.Notification;
import android.app.PendingIntent;
import readydroid.HaskellService;

/** Has the app go on following the phone's position out of sight: see Phone/Position.hs. */
public final class Following extends HaskellService {
    /** Opens the app when it is tapped. */
    @Override
    protected Notification notification() {
        return Notification.Builder.recoverBuilder(this, super.notification())
                .setContentIntent(PendingIntent.getActivity(
                        this,
                        0,
                        getPackageManager().getLaunchIntentForPackage(getPackageName()),
                        PendingIntent.FLAG_IMMUTABLE))
                .setOngoing(true)
                .build();
    }
}
