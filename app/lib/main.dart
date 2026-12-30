import 'dart:async';

import 'package:flutter/material.dart' hide Action;
import 'package:maplibre/maplibre.dart' show MapController;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import 'advisories/advisories.dart';
import 'dev/service_note.dart';
import 'elevation/elevation.dart';
import 'map/archive.dart';
import 'tracking/tracking.dart';
import 'geo/geo.dart';
import 'location/gps.dart';
import 'map/brightness.dart';
import 'map/fetch.dart';
import 'map/glyphs.dart';
import 'map/map_view.dart';
import 'map/pick.dart';
import 'modes/mode.dart';
import 'points/waypoint.dart';
import 'routes/closing.dart';
import 'routes/navigation.dart';
import 'routes/route.dart';
import 'store/nav.dart';
import 'store/settings.dart';
import 'store/store.dart';
import 'ui/hue.dart';
import 'ui/no_map.dart';
import 'ui/shell.dart';

/// The manifest naming the archives the app loads.
const _manifest = String.fromEnvironment(
  'CHART_MANIFEST',
  defaultValue: 'https://chart.chartta.fi/v1/pallas/manifest.json',
);

/// The key shown to chart.chartta.fi, its holder's own.
const _chartKey = String.fromEnvironment('CHART_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  runApp(CharttaApp(store: openStore(p.join(dir.path, 'chartta.sqlite'))));
  noteService();
}

class CharttaApp extends StatelessWidget {
  const CharttaApp({required this.store, super.key});

  /// Where the app's state is saved.
  final Database store;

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
    home: MapPage(store: store),
  );
}

class MapPage extends StatefulWidget {
  const MapPage({required this.store, super.key});

  /// Where the page's state is saved, each change as it happens.
  final Database store;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  /// The settings as the store held them when the page opened.
  late final Settings _read = settingsFrom(readSettings(widget.store));

  /// The waypoints as the store held them when the page opened, with
  /// what of each this build did not understand.
  late final List<ReadWaypoint> _readWaypoints = [
    for (final MapEntry(:key, :value) in readDocs<int>(
      widget.store,
      DocTable.waypoint,
    ).entries)
      ?waypointFrom(key, value),
  ];

  late Mode _mode = startingMap(_read);

  MapController? _map;
  late List<Waypoint> _waypoints = [
    for (final read in _readWaypoints) read.waypoint,
  ]..sort((a, b) => a.index.compareTo(b.index));

  /// The members of each saved waypoint's document this build did not
  /// understand, which it leaves alone, by waypoint number.
  late final Map<int, Set<String>> _notUnderstood = {
    for (final read in _readWaypoints)
      if (read.notUnderstood.isNotEmpty)
        read.waypoint.index: read.notUnderstood,
  };

  /// The elevation of each waypoint's place the elevation archive has
  /// one for, in meters.
  Map<Place, double> _elevations = const {};

  /// The places whose elevations have been asked of the archive.
  final Set<Place> _elevationsAsked = {};

  /// Every route, as waypoint indexes in order, one of them current.
  late Routes _routes = routesFrom(
    readDocs<String>(widget.store, DocTable.route),
    current: valueOr(_read.currentRoute, 0),
  );

  /// The current route.
  List<int> get _route => _routes.route;
  set _route(List<int> route) => _routes = _routes.withRoute(route);

  /// Where navigation stands along [_route].
  late Navigation _navigation = valueOr(_read.navigation, const Navigation());

  /// The distances to navigation's destination, for its closing speed and
  /// ETE.
  Closing _closing = const Closing();

  /// How fast navigation's destination draws near, in km/h, if known.
  double? get _closingKmh =>
      destination(_navigation, _route) == _closing.destination
      ? closingSpeed(_closing)
      : null;

  /// The time to navigation's destination at the pace it has been closing.
  Duration? get _ete => switch ((
    waypointNumbered(_waypoints, destination(_navigation, _route)),
    _tracking.here,
  )) {
    (final target?, final here?) when target.index == _closing.destination =>
      ete(distanceKm(here, target.position), _closingKmh),
    _ => null,
  };

  /// The map's scale at the display's center, once known.
  double? _metersPerPixel;

  /// How bright the map is drawn.
  late double _brightness = valueOr(_read.brightness, initialBrightness);

  /// The chrome's hue, in degrees.
  late double _hue = valueOr(_read.hue, initialHue);

  /// Where the map's camera last came to rest, or started.
  late Camera? _camera = valueOr(_read.camera, null);

  /// The settings as last saved, or as read.
  late Map<String, Object?> _saved = _settings;

  /// The waypoints and routes as last saved, or as read.
  late var _savedWaypoints = _waypointDocs;
  late var _savedRoutes = routeDocs(_routes);

  Map<int, Map<String, Object?>> get _waypointDocs => {
    for (final w in _waypoints) w.index: waypointDoc(w),
  };

  Map<String, Object?> get _settings => settingsDoc(
    currentRoute: _routes.current,
    navigation: _navigation,
    hue: _hue,
    brightness: _brightness,
    map: mapOf(_mode),
    camera: _camera,
  );

  /// The actions that would change a setting the store holds in a form
  /// this build does not understand.
  late final Set<Action> _offLimitSettings = offLimitsOf(_read);

  /// The actions that would change what the store holds in a form this
  /// build does not understand: a setting, or the reviewed waypoint.
  Set<Action> get _offLimits => {
    ..._offLimitSettings,
    if (reviewed(_mode) case final index?
        when _notUnderstood.containsKey(index))
      Action.togglePointPrompt,
  };

  /// The phone's position as tracked.
  Tracking _tracking = const Tracking();

  /// The advisories the user cleared, while they stay in force.
  Set<Advisory> _cleared = const {};

  /// The map's credit, once the map's archive is known.
  Advisory? _credit;

  /// The app coming back to the foreground.
  final _resumed = StreamController<void>.broadcast();
  late AppLifecycleListener _lifecycle;

  /// Keeps [_tracking] current. Typed loosely, so that a hot reload that
  /// changes the event type can still cancel the one from before.
  late StreamSubscription<Object?> _location;

  /// Checks, with the clock, whether the fixes have stopped.
  late Timer _clock;

  @override
  void initState() {
    super.initState();
    _listen();
    unawaited(_readElevations());
    unawaited(_showCredit());
  }

  /// Every change is saved as it happens, the POINT sub-page kept
  /// reviewing a point, and a new waypoint's elevation read.
  @override
  void setState(VoidCallback change) {
    super.setState(() {
      change();
      _mode = keepReviewing(
        _mode,
        pointToReview(_navigation, _route, _waypoints),
      );
    });
    final settings = _settings;
    writeSettings(
      widget.store,
      settingsChanged(_read, before: _saved, after: settings),
    );
    _saved = settings;
    final waypoints = _waypointDocs;
    final (:patches, :deleted) = docsChanged(
      before: _savedWaypoints,
      after: waypoints,
      offLimits: _notUnderstood,
    );
    writeDocs(
      widget.store,
      DocTable.waypoint,
      patches: patches,
      deleted: deleted,
    );
    // A number deleted may come back as a new waypoint, all its own.
    _notUnderstood.removeWhere((index, _) => deleted.contains(index));
    _savedWaypoints = waypoints;
    final routes = routeDocs(_routes);
    writeDocs(
      widget.store,
      DocTable.route,
      patches: docsChanged(before: _savedRoutes, after: routes).patches,
    );
    _savedRoutes = routes;
    unawaited(_readElevations());
  }

  /// A hot reload keeps the listeners made before it, with their old code:
  /// make them again from the new.
  @override
  void reassemble() {
    super.reassemble();
    _renewStale();
    _stopListening();
    _listen();
  }

  /// Rebuilds from its default each piece of state a hot reload left
  /// stale, its class having gained a field the old object lacks, so a
  /// new field needs no hot restart.
  void _renewStale() {
    T renewed<T>(String name, T value, int Function(T) hash, T fresh) {
      try {
        hash(value);
        return value;
        // A field the object lacks reads as null, failing its type.
        // ignore: avoid_catching_errors
      } on TypeError {
        debugPrint('hot reload: renewed stale $name');
        return fresh;
      }
    }

    int hash(Object value) => value.hashCode;
    _mode = renewed('mode', _mode, hash, const MapMode());
    _waypoints = renewed('waypoints', _waypoints, Object.hashAll, const []);
    _routes = renewed('routes', _routes, hash, Routes());
    _navigation = renewed('navigation', _navigation, hash, const Navigation());
    _tracking = renewed('tracking', _tracking, hash, const Tracking());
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

  void _onLocation(LocationEvent event) => _follow(
    track(_tracking, event, DateTime.now()),
    fix: event is Fix ? event : null,
  );

  /// Checks for a fix if the regular ones have stopped, and redraws, as
  /// what is shown ages with the clock (the present position window's age of the last fix).
  void _onTick() {
    setState(() {});
    if (checkDue(_tracking, DateTime.now())) _checkFix();
  }

  /// Asks the phone for a fix outright, the regular ones having stopped;
  /// the fix is lost if none comes.
  Future<void> _checkFix() async {
    setState(() => _tracking = checking(_tracking));
    final fix = await phonePosition();
    if (mounted) _follow(checked(_tracking, fix, DateTime.now()), fix: fix);
  }

  /// Takes [next] as the tracked position, navigation and, under the crosshairs, the
  /// map following a move, the distance to the destination at the time of
  /// its [fix], and the cleared advisories still in force.
  void _follow(Tracking next, {Fix? fix}) => setState(() {
    if ((_tracking.here, next.here) case (final from, final to?)
        when next.lastFix != _tracking.lastFix) {
      _navigation = arrive(_navigation, _route, _waypoints, from, to);
      if (fix != null) {
        final target = waypointNumbered(
          _waypoints,
          destination(_navigation, _route),
        );
        _closing = switch (target) {
          final target? => closingAfter(
            _closing,
            target.index,
            fix.at,
            distanceKm(to, target.position),
          ),
          null => const Closing(),
        };
      }
      // Crosshairs: the map follows the position, but for RTM's preview.
      if ((mapOf(_mode), _map)
          case (MapMode(centering: Centering.following), final map?)
          when routePreview(_mode, _routes, _waypoints) == null) {
        centerOn(map, to);
      }
    }
    _tracking = next;
    _cleared = stillCleared(
      _cleared,
      activeAdvisories(_tracking, credit: _credit),
    );
  });

  @override
  void dispose() {
    _stopListening();
    _resumed.close();
    super.dispose();
  }

  /// The advisories to show now.
  List<Advisory> get _shownAdvisories =>
      shownAdvisories(activeAdvisories(_tracking, credit: _credit), _cleared);

  /// Shows the map's credit, until CLR.
  Future<void> _showCredit() async {
    final kind = (await _archive).kind;
    if (kind == null || !mounted) return;
    setState(() => _credit = creditFor(kind));
  }

  /// The map's archive, what it holds, and where its labels' glyphs are,
  /// once the app's directories are known.
  late Future<({String path, MapKind? kind, String glyphsDir})> _archive =
      _findArchive();

  /// The map's archive in the app's external files directory, where
  /// `adb push` can write without root; the glyphs installed in its support directory.
  Future<({String path, MapKind? kind, String glyphsDir})>
  _findArchive() async {
    final dir = await getExternalStorageDirectory();
    final path = p.join(dir?.path ?? '/', archiveNames.map);
    final support = await getApplicationSupportDirectory();
    final glyphsDir = p.join(support.path, 'glyphs');
    await installGlyphs(glyphsDir);
    return (path: path, kind: await mapKindOf(path), glyphsDir: glyphsDir);
  }

  /// Loads the map into [dir], then draws it, shows its credit and reads
  /// the elevations it came with.
  Future<void> _load(
    String dir,
    void Function(int bytes, int of) onProgress,
  ) async {
    await fetchArchives(
      Uri.parse(_manifest),
      key: _chartKey,
      dir: dir,
      onProgress: onProgress,
    );
    if (!mounted) return;
    _elevationsAsked.clear();
    setState(() => _archive = _findArchive());
    unawaited(_showCredit());
  }

  /// Reads the elevations of the waypoints' places not asked for yet from
  /// the elevation archive beside the map's.
  Future<void> _readElevations() async {
    final places = {for (final waypoint in _waypoints) waypoint.position}
        .difference(_elevationsAsked);
    if (places.isEmpty) return;
    _elevationsAsked.addAll(places);
    final path = p.join(
      p.dirname((await _archive).path),
      archiveNames.elevation,
    );
    final read = await elevationsAt(path, places);
    if (mounted && read.isNotEmpty) {
      setState(() => _elevations = {..._elevations, ...read});
    }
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
      case MapTap.pickOnRoute:
        final index = _waypointAt(screen);
        setState(() => _mode = pickOnRoute(_mode, _route, _navigation, index));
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
          final (mode, navigation) = directTo(
            _mode,
            _navigation,
            _route,
            index,
          );
          setState(() {
            _mode = mode;
            _navigation = navigation;
          });
        }
      case MapTap.drawPoint:
        final (mode, waypoints, route) = drawPoint(
          _mode,
          _waypoints,
          _route,
          position,
          _waypointAt(screen),
        );
        setState(() {
          _mode = mode;
          _waypoints = waypoints;
          _route = route;
        });
      case null:
    }
  }

  /// The phone's position: the last fix while current, or else a fresh
  /// fix, taken as a fix, or failing one the last.
  Future<Place?> _locate() async {
    if ((freshness(_tracking), _tracking.here) case (
      Freshness.live,
      final here?,
    )) {
      return here;
    }
    final fix = await phonePosition();
    if (fix != null && mounted) {
      _follow(track(_tracking, fix, DateTime.now()), fix: fix);
    }
    return fix?.place ?? _tracking.here;
  }

  /// Steps the mode by [action] and performs the effect it asks for.
  void _send(Action action) {
    if (_offLimits.contains(action)) return;
    if (action == Action.reverseRoute) {
      final (routes, navigation) = reverseRoute(_routes, _navigation);
      setState(() {
        _routes = routes;
        _navigation = navigation;
      });
      return;
    }
    final (mode, effect) = step(
      _mode,
      action,
      route: _route,
      toReview: pointToReview(_navigation, _route, _waypoints),
      points: _waypoints.length,
    );
    setState(() {
      _waypoints = leaveUnfinished(_mode, mode, _waypoints);
      _mode = mode;
    });
    if (effect != null) _run(effect);
  }

  /// Performs [effect], if there is a map to perform it on.
  Future<void> _run(Effect effect) async {
    final map = _map;
    try {
      if (map != null) await perform(map, effect, locate: _locate);
    } catch (exception, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: exception, stack: stack),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    // The keyboard covers the map; the shell lifts the status window clear.
    resizeToAvoidBottomInset: false,
    body: SafeArea(
      child: FutureBuilder(
        future: _archive,
        builder: (context, snapshot) {
          final archive = snapshot.data;
          if (archive == null) return const SizedBox.expand();
          final (:path, :kind, :glyphsDir) = archive;
          if (kind == null) {
            return NoMap(
              path: path,
              load: (onProgress) => _load(p.dirname(path), onProgress),
            );
          }
          // The chrome's ink at the chosen hue; see ui/hue.dart.
          final theme = Theme.of(context);
          return Theme(
            data: theme.copyWith(
              colorScheme: theme.colorScheme.copyWith(
                onSurface: chromeInk(_hue),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => Shell(
                routePreview: routePreview(_mode, _routes, _waypoints),
                mode: _mode,
                status: status(
                  _mode,
                  _waypoints,
                  here: _tracking.here,
                  date: DateTime.now(),
                  elevations: _elevations,
                  route: _route,
                  navigation: _navigation,
                ),
                map: MapView(
                  archivePath: path,
                  kind: kind,
                  glyphsDir: glyphsDir,
                  brightness: _brightness,
                  here: _tracking.here,
                  hereFreshness: freshness(_tracking),
                  // Only beside the present position window, and only
                  // for a current fix.
                  accuracyM: switch ((
                    presentPositionIn(_mode),
                    freshness(_tracking),
                  )) {
                    (PresentPosition.shown, Freshness.live) =>
                      _tracking.accuracyM,
                    _ => null,
                  },
                  orientation: mapOf(_mode).orientation,
                  waypoints: _waypoints,
                  route: [
                    for (final index in _route)
                      ?waypointNumbered(_waypoints, index),
                  ],
                  direct: waypointNumbered(_waypoints, _navigation.direct),
                  highlighted: highlighted(_mode),
                  drag: mapDrag(_mode),
                  onBox: (indexes) =>
                      setState(() => _mode = selectForDelete(_mode, indexes)),
                  tap: mapTap(_mode),
                  onTap: _tap,
                  onMapCreated: (controller) => _map = controller,
                  camera: valueOr(_read.camera, null),
                  onCameraRest: (camera) => setState(() => _camera = camera),
                  onScale: (metersPerPixel) =>
                      setState(() => _metersPerPixel = metersPerPixel),
                  centering: mapOf(_mode).centering,
                  preview: switch (routePreview(_mode, _routes, _waypoints)) {
                    final points? => (
                      points: points,
                      // The preview map's window, the map behind it filling
                      // the display.
                      padding: Shell.previewPadding(constraints.biggest),
                    ),
                    null => null,
                  },
                ),
                onKey: _send,
                offLimits: _offLimits,
                brightness: _brightness,
                onBrightness: (fraction) {
                  setState(
                    () => _brightness = adjustBrightness(_brightness, fraction),
                  );
                },
                hue: _hue,
                onHue: (fraction) {
                  setState(() => _hue = adjustHue(_hue, fraction));
                },
                onConfirmDelete: () {
                  final (mode, waypoints, routes, navigation) = confirmDelete(
                    _mode,
                    _waypoints,
                    _routes,
                    _navigation,
                  );
                  setState(() {
                    _mode = mode;
                    _waypoints = waypoints;
                    _routes = routes;
                    _navigation = navigation;
                  });
                },
                waypoints: _waypoints,
                routeWindow: routeWindow(
                  _mode,
                  _route,
                  _navigation,
                  name: _routes.name,
                  peek: Shell.peek,
                ),
                routeMenu: routeMenu(
                  _mode,
                  _routes,
                  waypoints: _waypoints,
                  peek: Shell.peek,
                ),
                listScroll: listScroll(_mode, _route, _waypoints.length),
                pointMenu: pointMenu(
                  _mode,
                  _waypoints,
                  here: _tracking.here,
                  date: DateTime.now(),
                  elevations: _elevations,
                  peek: Shell.peek,
                ),
                onPointInfo: (index) =>
                    setState(() => _mode = togglePointInfo(_mode, index)),
                onPointRow: (index) {
                  setState(() => _mode = acquirePoint(_mode, index));
                  // The acquisition centers the map on the point.
                  if ((_map, waypointNumbered(_waypoints, index)) case (
                    final map?,
                    final waypoint?,
                  )) {
                    centerOn(map, waypoint.position);
                  }
                },
                onRouteMenu: (index) {
                  final (mode, routes, navigation) = pressRouteMenu(
                    _mode,
                    _routes,
                    _navigation,
                    index,
                  );
                  setState(() {
                    _mode = mode;
                    _routes = routes;
                    _navigation = navigation;
                  });
                },
                onConfirmRouteDelete: () {
                  final (mode, routes, navigation) = confirmRouteDelete(
                    _mode,
                    _routes,
                    _navigation,
                  );
                  setState(() {
                    _mode = mode;
                    _routes = routes;
                    _navigation = navigation;
                  });
                },
                metersPerPixel: _metersPerPixel,
                presentPosition: presentPositionLines(
                  _mode,
                  _tracking.here,
                  accuracyM: _tracking.accuracyM,
                  freshness: freshness(_tracking),
                  lastFix: _tracking.lastFix,
                  now: DateTime.now(),
                ),
                presentPositionFreshness: freshness(_tracking),
                waypointStatus: waypointStatus(
                  _mode,
                  _navigation,
                  _route,
                  _waypoints,
                  _tracking.here,
                ),
                waypointClosingKmh: _closingKmh,
                waypointEte: _ete,
                advisories: [
                  for (final advisory in _shownAdvisories)
                    advisoryText(advisory),
                ],
                onClearAdvisories: () => setState(
                  () => _cleared = {..._cleared, ..._shownAdvisories},
                ),
                commandHeading: commandHeading(
                  _navigation,
                  _route,
                  _waypoints,
                  _tracking.here,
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
                onText: (text) {
                  final next = enterText(
                    _mode,
                    _waypoints,
                    text,
                    route: _route,
                  );
                  // See enterText: what it can't take changes nothing.
                  final refused =
                      next.$1 == _mode && identical(next.$2, _waypoints);
                  _update(next);
                  return refused ? Entry.refused : Entry.accepted;
                },
                onChoice: (choice) =>
                    _update(choose(_mode, _waypoints, choice)),
              ),
            ),
          );
        },
      ),
    ),
  );
}
