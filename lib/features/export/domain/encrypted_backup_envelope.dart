import 'dart:convert';

import 'package:flutter/services.dart';

/// Interoperable encrypted backup envelope (`keystone_enc_v1`) backed by
/// native platform crypto (`javax.crypto` PBKDF2-HMAC-SHA256 + AES-256-GCM on
/// Android) — zero external cryptography packages required.
class EncryptedBackupService {
  const EncryptedBackupService({
    MethodChannel channel = const MethodChannel(channelName),
  }) : _channel = channel;

  static const String channelName = 'keystone/crypto';
  static const String formatTag = 'keystone_enc_v1';

  final MethodChannel _channel;

  static bool isEncryptedEnvelope(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('{')) return false;
    try {
      final decoded = jsonDecode(trimmed);
      return decoded is Map && decoded['format'] == formatTag;
    } catch (_) {
      return false;
    }
  }

  Future<String> encryptJson({
    required String plainJson,
    required String passphrase,
  }) async {
    if (passphrase.isEmpty) {
      throw ArgumentError('Passphrase must not be empty.');
    }
    final result = await _channel.invokeMethod<String>('encrypt', {
      'plainText': plainJson,
      'passphrase': passphrase,
    });
    if (result == null || result.isEmpty) {
      throw const FormatException('Native encryption returned empty output.');
    }
    return result;
  }

  Future<String> decryptJson({
    required String envelopeJson,
    required String passphrase,
  }) async {
    if (passphrase.isEmpty) {
      throw ArgumentError('Passphrase must not be empty.');
    }
    final result = await _channel.invokeMethod<String>('decrypt', {
      'envelopeJson': envelopeJson,
      'passphrase': passphrase,
    });
    if (result == null || result.isEmpty) {
      throw const FormatException('Decryption failed or wrong passphrase.');
    }
    return result;
  }
}
