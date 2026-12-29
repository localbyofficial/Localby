import 'package:flutter_test/flutter_test.dart';
import 'package:lucalby/main.dart';

void main() {
  test('Reported legacy labels share a local feed in either direction', () {
    const sector = Area('Gurugram', 'Sector 18');
    const block = Area('Sarhol', 'B Block');
    expect(sameLegacyNeighborhood(sector, block), isTrue);
    expect(sameLegacyNeighborhood(block, sector), isTrue);
    expect(sameLegacyNeighborhood(const Area('Gurgaon', 'sector-18'), block), isTrue);
    expect(sameLegacyNeighborhood(sector, const Area('Delhi', 'B Block')), isFalse);
    expect(sameLegacyNeighborhood(sector, const Area('Sarhol', 'A Block')), isFalse);
    expect(feedCityGroup('Sarhol'), 'gurugram');
    expect(feedCityGroup('Delhi'), 'delhi');
  });
}
