package net.chreekat.chartta.maptrial;

import android.content.Context;
import katdroid.HaskellListener;
import org.maplibre.android.maps.MapLibreMap;
import org.maplibre.android.maps.MapView;
import org.maplibre.android.maps.OnMapReadyCallback;
import org.maplibre.android.maps.Style;

/** Tells Haskell what MapLibre says: see App.hs. */
public final class MapEvents extends HaskellListener
        implements OnMapReadyCallback,
                Style.OnStyleLoaded,
                MapView.OnDidFailLoadingMapListener,
                MapView.OnDidFinishRenderingMapListener,
                MapView.OnDidFinishRenderingFrameListener {
    public MapEvents(Context from) {
        super(from);
    }

    @Override
    public void onMapReady(MapLibreMap map) {
        tell(0, map);
    }

    @Override
    public void onStyleLoaded(Style style) {
        tell(1, style);
    }

    @Override
    public void onDidFailLoadingMap(String why) {
        tell(2, why);
    }

    @Override
    public void onDidFinishRenderingMap(boolean fully) {
        if (fully) tell(3, null);
    }

    @Override
    public void onDidFinishRenderingFrame(boolean fully, double encoding, double rendering) {
        tell(4, new double[] {encoding, rendering});
    }
}
