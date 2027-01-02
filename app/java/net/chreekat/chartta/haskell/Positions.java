package net.chreekat.chartta.haskell;

import android.content.Context;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.location.LocationRequest;
import android.os.Build;
import readydroid.HaskellListener;

/** Tells Haskell what Android says of the phone's position: see Phone/Position.hs. */
public final class Positions extends HaskellListener implements LocationListener {
    private final Context context;
    private final LocationManager manager;

    public Positions(Context from) {
        super(from);
        context = from;
        manager = from.getSystemService(LocationManager.class);
    }

    /**
     * Has positions come each second, from one source, and says whether
     * location is on. The source is Android's own mix of satellites, networks
     * and motion, asked not to settle for a rough position; before Android 12,
     * which can't be asked that, it is the satellites.
     */
    public boolean begin() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && manager.hasProvider(LocationManager.FUSED_PROVIDER)) {
            LocationRequest request =
                    new LocationRequest.Builder(1000).setQuality(LocationRequest.QUALITY_HIGH_ACCURACY).build();
            manager.requestLocationUpdates(LocationManager.FUSED_PROVIDER, request, context.getMainExecutor(), this);
        } else {
            manager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 0, this);
        }
        return manager.isLocationEnabled();
    }

    public void end() {
        manager.removeUpdates(this);
    }

    @Override
    public void onLocationChanged(Location location) {
        tell(20, location);
    }

    @Override
    public void onProviderEnabled(String provider) {
        tell(21, null);
    }

    @Override
    public void onProviderDisabled(String provider) {
        tell(22, null);
    }
}
