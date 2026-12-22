import 'package:flutter_test/flutter_test.dart';
import 'package:gameplane/ui/format.dart';

void main() {
  group('sizeText and formatBytes', () {
    test('give the same text for the same size', () {
      for (final bytes in <int>[
        0,
        512,
        1000,
        1023,
        1024,
        1536,
        2048,
        3500000,
      ]) {
        expect(sizeText('$bytes'), formatBytes(bytes), reason: '$bytes');
      }
      expect(formatBytes(1000), '1000 B');
      expect(formatBytes(1024), '1 KB');
      expect(sizeText('2Gi'), '2 GB');
      expect(sizeText('1.5Mi'), '1.5 MB');
    });

    test('sizeText reads Pi and P quantities', () {
      expect(sizeText('1Pi'), '1 PB');
      expect(sizeText('2P'), formatBytes(2e15));
    });

    test('sizeText returns other text unchanged', () {
      expect(sizeText('1.2 GiB'), '1.2 GiB');
      expect(sizeText(''), '');
    });
  });

  group('initialsFor', () {
    test('takes the first letters of two words, else two letters', () {
      expect(initialsFor('mc-survival'), 'MS');
      expect(initialsFor('Minecraft Java'), 'MJ');
      expect(initialsFor('john.doe'), 'JD');
      expect(initialsFor('.steve_01'), 'S0');
      expect(initialsFor('valheim'), 'VA');
      expect(initialsFor('x'), 'X');
    });

    test('keeps characters outside the BMP whole', () {
      expect(initialsFor('🎮 night'), '🎮N');
      expect(initialsFor('🎮🎲'), '🎮🎲');
    });

    test('is a question mark without words', () {
      expect(initialsFor('  -_. '), '?');
    });
  });
}
