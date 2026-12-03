import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Action;
import 'package:maplibre/maplibre.dart' show MapController;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'advisories/advisories.dart';
import 'geo/geo.dart';
import 'location/gps.dart';
import 'map/brightness.dart';
import 'map/map_view.dart';
import 'map/pick.dart';
import 'modes/mode.dart';
import 'points/waypoint.dart';
import 'routes/navigation.dart';
import 'ui/shell.dart';

/// The AH-64D's MPD symbology green (DESIGN.md, Visual).
const mpdGreen = Color(0xFF33FF33);

void main() => runApp(const CharttaApp());

class CharttaApp extends StatelessWidget {
  const CharttaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'chartta',
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        surface: Colors.black,
        onSurface: mpdGreen,
      ),
      fontFamily: 'monospace',
    ),
    home: const MapPage(),
  );
}

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  Mode _mode = const MapMode();

  MapController? _map;
  List<Waypoint> _waypoints = const [];

  /// The route, as waypoint indexes in order.
  List<int> _route = const [];

  /// Where navigation stands along [_route].
  Navigation _navigation = const Navigation();

  /// The map's scale at the display's center, once known.
  double? _metersPerPixel;

  /// How bright the map is drawn.
  double _brightness = initialBrightness;

  /// The phone's last known position.
  Place? _here;

  /// When [_here] was fixed.
  DateTime? _lastFix;

  /// The radius, in meters, the phone is likely within of [_here].
  double? _accuracyM;

  /// When tracking last began, before any fix since.
  DateTime? _trackingSince;

  /// Why the phone's position cannot be read, if it cannot.
  LocationTrouble? _trouble;

  /// Where a check for a fix stands, once the fixes stop.
  FixCheck _check = FixCheck.idle;

  /// The advisories the user cleared, while they stay in force.
  Set<Advisory> _cleared = const {};

  /// The app coming back to the foreground.
  final _resumed = StreamController<void>.broadcast();
  late AppLifecycleListener _lifecycle;

  /// Keeps [_here] current.
  late StreamSubscription<LocationEvent> _location;

  /// Checks, with the clock, whether the fixes have stopped.
  late Timer _clock;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  /// A hot reload keeps the listeners made before it, with their old code:
  /// make them again from the new.
  @override
  void reassemble() {
    super.reassemble();
    _stopListening();
    _listen();
  }

  /// Starts following the phone's location, the clock, and the app's
  /// coming back to the foreground.
  void _listen() {
    _lifecycle = AppLifecycleListener(onResume: () => _resumed.add(null));
    _location = phoneLocation(resumed: _resumed.stream).listen(_onLocation);
    _clock = Timer.periodic(const Duration(seconds: 5), (_) => _onTick());
  }

  void _stopListening() {
    _clock.cancel();
    _location.cancel();
    _lifecycle.dispose();
  }

  void _onLocation(LocationEvent event) => setState(() {
    switch (event) {
      case Tracking():
        _trouble = null;
        _check = FixCheck.idle;
        _trackingSince = DateTime.now();
      case final Fix fix:
        _takeFix(fix);
      case Unavailable(:final trouble):
        _trouble = trouble;
        _check = FixCheck.idle;
    }
    _cleared = stillCleared(_cleared, _advisories);
  });

  /// Checks for a fix if the regular ones have stopped.
  void _onTick() {
    if (fixCheckDue(
      trouble: _trouble,
      lastFix: _lastFix,
      trackingSince: _trackingSince,
      check: _check,
      now: DateTime.now(),
    )) {
      _checkFix();
    }
  }

  /// [fix] as the phone's position, fixed now. Call within setState.
  void _takeFix(Fix fix) {
    _trouble = null;
    _check = FixCheck.idle;
    _navigation = arrive(_navigation, _route, _waypoints, _here, fix.place);
    _here = fix.place;
    _accuracyM = fix.accuracyM;
    _lastFix = DateTime.now();
  }

  /// Asks the phone for a fix outright, the regular ones having stopped;
  /// the fix is lost if none comes.
  Future<void> _checkFix() async {
    setState(() => _check = FixCheck.checking);
    final fix = await phonePosition();
    if (!mounted || _check != FixCheck.checking) return;
    setState(() {
      if (fix != null) {
        _takeFix(fix);
      } else {
        _check = FixCheck.failed;
      }
      _cleared = stillCleared(_cleared, _advisories);
    });
  }

  @override
  void dispose() {
    _stopListening();
    _resumed.close();
    super.dispose();
  }

  /// The advisories to show now.
  List<Advisory> get _shownAdvisories => shownAdvisories(_advisories, _cleared);

  /// Whether [_here] is current.
  Freshness get _freshness => freshness(trouble: _trouble, check: _check);

  /// The advisories in force.
  Set<Advisory> get _advisories =>
      activeAdvisories(trouble: _trouble, check: _check);

  /// The archive's path, once the app's files directory is known.
  late final Future<String> _archivePath = _findArchive();

  /// `maastokartta.pmtiles` in the app's external files directory, where
  /// `adb push` can write without root.
  Future<String> _findArchive() async {
    final dir = await getExternalStorageDirectory();
    return p.join(dir?.path ?? '/', 'maastokartta.pmtiles');
  }

  void _update((Mode, List<Waypoint>) next) => setState(() {
    final (mode, waypoints) = next;
    _mode = mode;
    _waypoints = waypoints;
  });

  /// The index of the waypoint whose mark is at [screen], if any.
  int? _waypointAt(Offset screen) {
    final map = _map;
    if (map == null) return null;
    return waypointOnScreen(map, _waypoints, screen);
  }

  /// Does what a tap on the map at [position], [screen] on the screen, does
  /// in the current mode.
  void _tap(Place position, Offset screen) {
    switch (mapTap(_mode)) {
      case MapTap.dropWaypoint:
        _update(drop(_mode, _waypoints, position));
      case MapTap.reviewWaypoint:
        final index = _waypointAt(screen);
        setState(() => _mode = review(_mode, index));
      case MapTap.leaveRoute:
        if (_waypointAt(screen) case final index?) {
          final (mode, route, navigation) = leaveRouteAt(
            _mode,
            _route,
            _navigation,
            index,
          );
          setState(() {
            _mode = mode;
            _route = route;
            _navigation = navigation;
          });
        }
      case MapTap.directTo:
        if (_waypointAt(screen) case final index?) {
          final (mode, navigation) = directTo(_mode, _navigation, index);
          setState(() {
            _mode = mode;
            _navigation = navigation;
          });
        }
      case null:
    }
  }

  /// The phone's position: the last known, or else a fresh fix, kept in
  /// [_here].
  Future<Place?> _locate() async {
    if (_here case final here?) return here;
    final fix = await phonePosition();
    if (fix != null && mounted) setState(() => _takeFix(fix));
    return fix?.place;
  }

  /// Steps the mode by [action] and performs the effect it asks for.
  void _send(Action action) {
    final (mode, effect) = step(_mode, action, route: _route);
    setState(() => _mode = mode);
    if (effect != null) _run(effect);
  }

  /// Performs [effect], then sends its follow-up action however it ended:
  /// done, failed, or skipped for want of a map.
  Future<void> _run(Effect effect) async {
    final map = _map;
    try {
      if (map != null) await perform(map, effect, locate: _locate);
    } catch (exception, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: exception, stack: stack),
      );
    }
    final next = after(effect);
    if (next != null && mounted) _send(next);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    // The keyboard covers the map; the shell lifts the status window clear.
    resizeToAvoidBottomInset: false,
    body: SafeArea(
      child: FutureBuilder(
        future: _archivePath,
        builder: (context, snapshot) {
          final path = snapshot.data;
          if (path == null) return const SizedBox.expand();
          if (!File(path).existsSync()) {
            return Center(child: Text('NO MAP AT $path'));
          }
          return Shell(
            mode: _mode,
            status: status(
              _mode,
              _waypoints,
              here: _here,
              date: DateTime.now(),
            ),
            map: MapView(
              archivePath: path,
              brightness: _brightness,
              here: _here,
              hereFreshness: _freshness,
              accuracyM: switch ((_mode, _freshness)) {
                (
                  MapMode(presentPosition: PresentPosition.shown),
                  Freshness.live,
                ) =>
                  _accuracyM,
                _ => null,
              },
              orientation: switch (_mode) {
                MapMode(:final orientation) => orientation,
              },
              waypoints: _waypoints,
              route: [
                for (final index in _route)
                  ?_waypoints.where((w) => w.index == index).firstOrNull,
              ],
              direct: _waypoints
                  .where((w) => w.index == _navigation.direct)
                  .firstOrNull,
              reviewed: reviewed(_mode),
              tap: mapTap(_mode),
              onTap: _tap,
              onMapCreated: (controller) => _map = controller,
              onScale: (metersPerPixel) =>
                  setState(() => _metersPerPixel = metersPerPixel),
            ),
            onKey: _send,
            brightness: _brightness,
            onBrightness: (delta) {
              setState(
                () => _brightness = adjustBrightness(_brightness, delta),
              );
            },
            onConfirmDelete: () {
              final (mode, waypoints, route, navigation) = confirmDelete(
                _mode,
                _waypoints,
                _route,
                _navigation,
              );
              setState(() {
                _mode = mode;
                _waypoints = waypoints;
                _route = route;
                _navigation = navigation;
              });
            },
            routeWindow: routeWindow(_mode, _route, _navigation),
            metersPerPixel: _metersPerPixel,
            presentPosition: presentPositionLines(
              _mode,
              _here,
              accuracyM: _accuracyM,
              freshness: _freshness,
              lastFix: _lastFix,
              now: DateTime.now(),
            ),
            presentPositionFreshness: _freshness,
            advisories: [
              for (final advisory in _shownAdvisories) advisoryText(advisory),
            ],
            onClearAdvisories: () =>
                setState(() => _cleared = {..._cleared, ..._shownAdvisories}),
            commandHeading: commandHeading(
              _navigation,
              _route,
              _waypoints,
              _here,
              DateTime.now(),
            ),
            onRouteSlot: (position) {
              final (mode, route, navigation) = pressRouteSlot(
                _mode,
                _route,
                _navigation,
                position,
              );
              setState(() {
                _mode = mode;
                _route = route;
                _navigation = navigation;
              });
            },
            onZoom: (levels) {
              if (_map case final map?) zoomBy(map, levels);
            },
            onFreeText: (text) =>
                _update(enterFreeText(_mode, _waypoints, text)),
          );
        },
      ),
    ),
  );
}
