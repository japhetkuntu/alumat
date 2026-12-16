import 'dart:math' as math;

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Whether map tiles are fetched. Tests switch this off so they never touch the network.
final mapTilesEnabledProvider = Provider<bool>((_) => true);

/// Where map tiles come from, and who is credited for them. A build sets these in its env file
/// (`MAP_TILE_URL` with `{z}`, `{x}` and `{y}` in it); left out, it uses OpenStreetMap's own tiles,
/// which are for development and light use only.
@immutable
class MapTiles {
  const MapTiles({
    this.url = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    this.credit = '© OpenStreetMap',
    this.creditUrl = 'https://www.openstreetmap.org/copyright',
  });

  factory MapTiles.fromEnvironment() {
    const url = String.fromEnvironment('MAP_TILE_URL');
    const credit = String.fromEnvironment('MAP_CREDIT');
    const creditUrl = String.fromEnvironment('MAP_CREDIT_URL');
    const base = MapTiles();
    if (url.isEmpty) return base;
    return MapTiles(
      url: url,
      credit: credit.isEmpty ? base.credit : credit,
      creditUrl: creditUrl.isEmpty ? base.creditUrl : creditUrl,
    );
  }

  final String url;
  final String credit;
  final String creditUrl;

  String tile(int z, int x, int y) =>
      url.replaceAll('{z}', '$z').replaceAll('{x}', '$x').replaceAll('{y}', '$y');
}

final _tileSource = MapTiles.fromEnvironment();

/// A place on the globe, in degrees.
@immutable
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.latitude == latitude && other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

/// Web Mercator: degrees to and from a position on a world 0..1 wide and tall.
abstract final class Mercator {
  static const maxLatitude = 85.0511;

  static Offset project(GeoPoint p) {
    final sin = math.sin(p.latitude.clamp(-maxLatitude, maxLatitude) * math.pi / 180);
    return Offset((p.longitude + 180) / 360, 0.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi));
  }

  static GeoPoint unproject(Offset o) {
    final n = math.pi * (1 - 2 * o.dy);
    final sinh = (math.exp(n) - math.exp(-n)) / 2;
    return GeoPoint(math.atan(sinh) * 180 / math.pi, (o.dx % 1) * 360 - 180);
  }
}

/// Where a [TileMap] is looking. Listen to it to follow the map; call [flyTo] to move it.
class TileMapController extends ChangeNotifier {
  TileMapController({required GeoPoint center, required this._zoom})
    : _center = Mercator.project(center);

  static const minZoom = 1.5;
  static const maxZoom = 16.0;

  Offset _center;
  double _zoom;
  _TileMapState? _map;

  GeoPoint get center => Mercator.unproject(_center);
  double get zoom => _zoom;

  void _set(Offset center, double zoom) {
    _zoom = zoom.clamp(minZoom, maxZoom);
    _center = Offset(center.dx % 1, center.dy.clamp(0.02, 0.98));
    notifyListeners();
  }

  void jumpTo(GeoPoint point, double zoom) => _set(Mercator.project(point), zoom);

  void flyTo(GeoPoint point, double zoom) {
    final map = _map;
    if (map == null) return jumpTo(point, zoom);
    map._fly(Mercator.project(point), zoom);
  }
}

/// Something drawn at a place on the map, centred on it.
class MapMarker {
  const MapMarker({required this.point, required this.size, required this.child});

  final GeoPoint point;
  final double size;
  final Widget child;
}

/// A pan-and-pinch map of OpenStreetMap tiles with widgets placed on it.
class TileMap extends ConsumerStatefulWidget {
  const TileMap({
    required this.controller,
    this.markers = const [],
    this.attributionBottom = Gap.sm,
    super.key,
  });

  final TileMapController controller;
  final List<MapMarker> markers;

  /// How far above the bottom edge the OpenStreetMap credit sits, to clear whatever covers it.
  final double attributionBottom;

  @override
  ConsumerState<TileMap> createState() => _TileMapState();
}

class _TileMapState extends ConsumerState<TileMap> with SingleTickerProviderStateMixin {
  late final _fling = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  VoidCallback? _tick;
  double _startZoom = 0;
  Offset _anchor = Offset.zero;
  Offset _doubleTapAt = Offset.zero;
  Size _size = Size.zero;

  TileMapController get _c => widget.controller;
  double get _world => 256 * math.pow(2, _c.zoom).toDouble();

  @override
  void initState() {
    super.initState();
    _c._map = this;
  }

  @override
  void dispose() {
    if (_c._map == this) _c._map = null;
    _fling.dispose();
    super.dispose();
  }

  void _stop() {
    if (_tick case final tick?) _fling.removeListener(tick);
    _fling.stop();
    _tick = null;
  }

  void _fly(Offset center, double zoom) {
    _stop();
    final from = _c._center;
    final fromZoom = _c.zoom;
    var dx = center.dx - from.dx;
    if (dx.abs() > 0.5) dx -= dx.sign; // the short way round the globe
    void tick() {
      final t = Curves.easeInOutCubic.transform(_fling.value);
      _c._set(from + Offset(dx, center.dy - from.dy) * t, fromZoom + (zoom - fromZoom) * t);
    }

    _tick = tick;
    _fling
      ..addListener(tick)
      ..forward(from: 0).ignore();
  }

  Offset _fromCentre(Offset local) => local - _size.center(Offset.zero);

  @override
  Widget build(BuildContext context) {
    final tiles = ref.watch(mapTilesEnabledProvider);
    return LayoutBuilder(
      builder: (context, box) {
        _size = box.biggest;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (d) {
            _stop();
            _startZoom = _c.zoom;
            _anchor = _c._center + _fromCentre(d.localFocalPoint) / _world;
          },
          onScaleUpdate: (d) {
            final zoom = (_startZoom + math.log(d.scale) / math.ln2).clamp(
              TileMapController.minZoom,
              TileMapController.maxZoom,
            );
            final world = 256 * math.pow(2, zoom);
            // Whatever was under the fingers stays under them.
            _c._set(_anchor - _fromCentre(d.localFocalPoint) / world.toDouble(), zoom);
          },
          onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
          onDoubleTap: () {
            final zoom = math.min(_c.zoom + 1.5, TileMapController.maxZoom);
            final at = _c._center + _fromCentre(_doubleTapAt) / _world;
            _fly(at - _fromCentre(_doubleTapAt) / (256 * math.pow(2, zoom).toDouble()), zoom);
          },
          child: ColoredBox(
            color: const Color(0xFFAAD3DF), // OpenStreetMap's sea, while tiles load
            child: ClipRect(
              child: ListenableBuilder(
                listenable: _c,
                builder: (context, _) => Stack(
                  fit: StackFit.expand,
                  children: [
                    if (tiles) ..._tiles(),
                    for (final m in widget.markers) ?_place(m),
                    Positioned(
                      left: Gap.sm,
                      bottom: widget.attributionBottom,
                      child: GestureDetector(
                        onTap: () => openLink(
                          context,
                          Uri.parse(_tileSource.creditUrl),
                          title: 'Map credits',
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(Corner.small),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            child: Text(
                              _tileSource.credit,
                              textScaler: TextScaler.noScaling,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.mutedForeground,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget? _place(MapMarker m) {
    var d = Mercator.project(m.point) - _c._center;
    if (d.dx.abs() > 0.5) d = Offset(d.dx - d.dx.sign, d.dy);
    final at = _size.center(Offset.zero) + d * _world;
    if (!(Offset.zero & _size).inflate(m.size).contains(at)) return null;
    return Positioned(
      left: at.dx - m.size / 2,
      top: at.dy - m.size / 2,
      width: m.size,
      height: m.size,
      child: m.child,
    );
  }

  List<Widget> _tiles() {
    final z = _c.zoom.round().clamp(0, 18);
    final count = 1 << z;
    final side = _world / count;
    final origin = _c._center * _world - _size.center(Offset.zero);
    return [
      for (var x = (origin.dx / side).floor(); x * side < origin.dx + _size.width; x++)
        for (var y = (origin.dy / side).floor(); y * side < origin.dy + _size.height; y++)
          if (y >= 0 && y < count)
            Positioned(
              key: ValueKey('$z/$x/$y'),
              left: x * side - origin.dx,
              top: y * side - origin.dy,
              // A hair over size, so rounding never leaves a seam between tiles.
              width: side + 0.5,
              height: side + 0.5,
              child: CachedNetworkImage(
                imageUrl: _tileSource.tile(z, x % count, y),
                httpHeaders: const {'User-Agent': 'AlumUnion member app'},
                fit: BoxFit.fill,
                fadeInDuration: const Duration(milliseconds: 150),
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
    ];
  }
}
