import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/core/sound/keystone_sound_synth.dart';
import 'package:syncpulse/core/sound/keystone_sound_types.dart';

void _expectValidWavHeader(Uint8List bytes) {
  expect(bytes.length, greaterThan(44));
  final ascii = String.fromCharCodes;
  expect(ascii(bytes.sublist(0, 4)), 'RIFF');
  expect(ascii(bytes.sublist(8, 12)), 'WAVE');
  expect(ascii(bytes.sublist(12, 16)), 'fmt ');
  expect(ascii(bytes.sublist(36, 40)), 'data');

  final data = ByteData.sublistView(bytes);
  expect(data.getUint32(4, Endian.little), bytes.length - 8);
  expect(data.getUint32(16, Endian.little), 16); // PCM subchunk size
  expect(data.getUint16(20, Endian.little), 1); // PCM format
  expect(data.getUint16(22, Endian.little), 1); // mono
  expect(data.getUint32(24, Endian.little), kKeystoneSampleRate);
  expect(data.getUint32(28, Endian.little), kKeystoneSampleRate * 2);
  expect(data.getUint16(32, Endian.little), 2); // block align
  expect(data.getUint16(34, Endian.little), 16); // bits per sample
  expect(data.getUint32(40, Endian.little), bytes.length - 44);
}

void main() {
  group('synthesizeCue', () {
    test('silent pack returns empty bytes for every cue', () {
      for (final cue in KeystoneCue.values) {
        final bytes = synthesizeCue(KeystoneSoundPack.silent, cue);
        expect(bytes, isEmpty, reason: 'Expected empty buffer for $cue');
      }
    });

    test('all non-silent packs produce valid RIFF/WAVE headers', () {
      for (final pack in KeystoneSoundPack.values) {
        if (pack == KeystoneSoundPack.silent) continue;
        for (final cue in KeystoneCue.values) {
          final bytes = synthesizeCue(pack, cue);
          _expectValidWavHeader(bytes);
        }
      }
    });

    test('non-silent packs produce distinct waveforms for the same cue', () {
      final rendered = <KeystoneSoundPack, Uint8List>{};
      for (final pack in KeystoneSoundPack.values) {
        if (pack == KeystoneSoundPack.silent) continue;
        rendered[pack] = synthesizeCue(pack, KeystoneCue.reminderChime);
      }

      final packs = rendered.keys.toList();
      for (var i = 0; i < packs.length; i++) {
        for (var j = i + 1; j < packs.length; j++) {
          final a = rendered[packs[i]]!;
          final b = rendered[packs[j]]!;
          expect(
            a,
            isNot(equals(b)),
            reason: '${packs[i]} and ${packs[j]} should differ',
          );
        }
      }
    });
  });

  group('synthesizeAmbientLoop', () {
    test('off returns empty bytes', () {
      expect(synthesizeAmbientLoop(KeystoneAmbient.off), isEmpty);
    });

    test('ambient modes produce exact byte length and valid WAV headers', () {
      const seconds = 2;
      const expectedLength = 44 + seconds * kKeystoneSampleRate * 2;
      final rendered = <KeystoneAmbient, Uint8List>{};

      for (final mode in KeystoneAmbient.values) {
        if (mode == KeystoneAmbient.off) continue;
        final bytes = synthesizeAmbientLoop(mode, seconds: seconds);
        _expectValidWavHeader(bytes);
        expect(bytes.length, expectedLength);
        rendered[mode] = bytes;
      }

      final modes = rendered.keys.toList();
      for (var i = 0; i < modes.length; i++) {
        for (var j = i + 1; j < modes.length; j++) {
          expect(rendered[modes[i]]!, isNot(equals(rendered[modes[j]]!)));
        }
      }
    });
  });
}
