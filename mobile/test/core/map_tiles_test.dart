import 'package:alumunion_app/core/widgets/tile_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('with nothing set, tiles come from OpenStreetMap', () {
    expect(MapTiles.fromEnvironment().tile(3, 4, 5), 'https://tile.openstreetmap.org/3/4/5.png');
  });

  test('a provider address keeps its key', () {
    const tiles = MapTiles(url: 'https://maps.example.test/{z}/{x}/{y}@2x.png?key=abc');
    expect(tiles.tile(10, 511, 340), 'https://maps.example.test/10/511/340@2x.png?key=abc');
  });
}
