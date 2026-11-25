Repo: https://github.com/maplibre/flutter-maplibre/issues

Title: maplibre_native: a map created during the warm-up frame renders at scale 1.0 forever (bottom-left 1/dpr of its area on Android)

## What happens

On a cold start on Android, `MapLibreMap` sometimes draws the map in the
bottom-left corner of its area, scaled down by the device pixel ratio
(1/2.25 of the width and height on a Pixel 9 Pro XL). The rest of the
area stays blank. Resizing the widget does not fix it. A hot restart, or
a second start, usually renders correctly.

Flutter 3.47.4, maplibre 0.4.0, maplibre_native 0.4.0,
maplibre_native_ffi 0.202611.0 (OpenGL ES build), Android 16 on a Pixel
9 Pro XL (device pixel ratio 2.25).

## Why

`MapLibreMapStateNative.buildPlatformWidget` creates the renderer from
the first build that reaches it. On a cold start that can be Flutter's
warm-up frame, which runs before the engine has the view's metrics: the
view is 0x0 and `MediaQuery.devicePixelRatioOf` is 1.0. The map is then
created with `LogicalExtent(width: 1, height: 1, scaleFactor: 1.0)`.

The C library fixes a map's scale factor when the map is created
(`mln_map_options.initial_extent`), and `mln_render_session_resize`
carries only a logical size, so every later layout keeps the session at
scale 1.0. The plugin's Android target sizes its `SurfaceProducer` at the
physical size of the real extent, so the session renders a logical-size
image into a physical-size surface.

Logged with `RenderSessionHandle.getSnapshot()` in `MapRenderer.create`
and in the Android target's `resize`:

```
MLNDBG create extent=LogicalExtent(width=1, height=1, scaleFactor=1.0)
MLNDBG ready snapshot=RenderSessionSnapshot(state=attached, extent=LogicalExtent(width=1, height=1, scaleFactor=1.0), ...)
MLNDBG resize extent=LogicalExtent(width=448, height=931, scaleFactor=2.25) physical=(1008,2095) before=RenderSessionSnapshot(... extent=LogicalExtent(width=1, height=1, scaleFactor=1.0) ...)
MLNDBG resize done after=RenderSessionSnapshot(... extent=LogicalExtent(width=448, height=931, scaleFactor=1.0) ...)
```

and, with the fix below, the first build that reaches the map:

```
no metrics yet: view=Size(0.0, 0.0) dpr=1.0
```

## Fix

Return an empty box until the view has metrics, so the map is created at
the real scale factor:

```dart
  @override
  Widget buildPlatformWidget(BuildContext context) {
    // A map keeps the scale factor it is created with, so it waits for the
    // view's metrics, which the warm-up frame may build before.
    if (MediaQuery.sizeOf(context).isEmpty) return const SizedBox.expand();
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
```

Verified on the device above: with the patch, cold starts render the
whole map at the right scale (three cold starts in a row).

## Related

A device pixel ratio that changes while a map lives (a desktop window
moved between displays with different scales, or an Android display size
change with `density` in `configChanges`) hits the same rule and is not
followed either, by this fix or by the plugin today. Following it needs a
way to give a live map a new scale factor in maplibre-native-ffi, or the
plugin recreating the map.
