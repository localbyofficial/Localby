part of 'main.dart';

// Post documents use a grid, never raw GPS. Each cell is about 111m by
// 98m at Gurugram. The larger tile is for candidate discovery only.
bool validFix(double lat, double lon, double accuracy) =>
    lat.isFinite &&
    lon.isFinite &&
    lat.abs() <= 90 &&
    lon.abs() <= 180 &&
    accuracy.isFinite &&
    accuracy > 0 &&
    accuracy <= 100;

Map<String, int> postLocationFields(maps.LatLng? point) {
  if (point == null || !validFix(point.latitude, point.longitude, 1)) return {};
  final y = (point.latitude * 1000).round() + 90000;
  final x = ((point.longitude * 1000).round() + 180000) % 360000;
  return {'gridY': y, 'gridX': x, 'feedTile': (y ~/ 40) * 10000 + x ~/ 40};
}

List<int> nearbyTiles(maps.LatLng pin, num radiusKm) {
  final cell = postLocationFields(pin);
  final row = cell['gridY']! ~/ 40, col = cell['gridX']! ~/ 40;
  final span = (radiusKm / 4.4).ceil();
  final latitude = math.min(90.0, pin.latitude.abs() + radiusKm / 110);
  final width = math.min(
    4500,
    (radiusKm / (4.4 * math.max(.00001, math.cos(latitude * math.pi / 180))))
        .ceil(),
  );
  return [
    for (int r = math.max(0, row - span); r <= math.min(4500, row + span); r++)
      for (int c = col - width; c <= col + width; c++) r * 10000 + (c % 9000),
  ];
}

bool matchesPostRadius(
  Map<String, dynamic> data,
  maps.LatLng? center,
  num radiusKm, {
  required bool legacyMatch,
}) {
  if (radiusKm == 0) return legacyMatch;
  final y = data['gridY'], x = data['gridX'];
  if (y == null && x == null) return legacyMatch;
  if (center == null ||
      y is! int ||
      x is! int ||
      y < 0 ||
      y > 180000 ||
      x < 0 ||
      x >= 360000) {
    return false;
  }
  final distance = Geolocator.distanceBetween(
    center.latitude,
    center.longitude,
    (y - 90000) / 1000,
    (x - 180000) / 1000,
  );
  return distance.isFinite && distance <= radiusKm * 1000;
}
