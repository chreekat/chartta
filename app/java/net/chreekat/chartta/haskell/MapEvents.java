package net.chreekat.chartta.haskell;

import android.content.Context;
import readydroid.HaskellListener;
import org.maplibre.android.maps.MapLibreMap;
import org.maplibre.android.maps.MapView;
import org.maplibre.android.maps.OnMapReadyCallback;
import org.maplibre.android.maps.Style;

/** Tells Haskell what MapLibre says: see Phone/Map.hs. */
public final class MapEvents extends HaskellListener
        implements OnMapReadyCallback, Style.OnStyleLoaded, MapView.OnDidFailLoadingMapListener {
    public MapEvents(Context from) {
        super(from);
    }

    @Override
    public void onMapReady(MapLibreMap map) {
        tell(10, map);
    }

    @Override
    public void onStyleLoaded(Style style) {
        tell(11, style);
    }

    @Override
    public void onDidFailLoadingMap(String why) {
        tell(12, why);
    }
}
