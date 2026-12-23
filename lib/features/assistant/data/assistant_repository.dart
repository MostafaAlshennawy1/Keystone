import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

/// Hash function used to digest raw assistant bearer tokens before storage.
typedef TokenHasher = String Function(String rawToken);

/// Persisted metadata for an assistant API token. Never contains the raw token.
class AssistantTokenRecord extends Equatable {
  const AssistantTokenRecord({
    required this.id,
    this.label,
    required this.tokenHash,
    required this.createdAt,
    this.revokedAt,
  });

  final String id;
  final String? label;
  final String tokenHash;
  final DateTime createdAt;
  final DateTime? revokedAt;

  bool get isRevoked => revokedAt != null;

  AssistantTokenRecord copyWith({
    String? id,
    String? label,
    bool clearLabel = false,
    String? tokenHash,
    DateTime? createdAt,
    DateTime? revokedAt,
    bool clearRevokedAt = false,
  }) {
    return AssistantTokenRecord(
      id: id ?? this.id,
      label: clearLabel ? null : (label ?? this.label),
      tokenHash: tokenHash ?? this.tokenHash,
      createdAt: createdAt ?? this.createdAt,
      revokedAt: clearRevokedAt ? null : (revokedAt ?? this.revokedAt),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'label': label,
    'token_hash': tokenHash,
    'created_at': createdAt.toUtc().toIso8601String(),
    'revoked_at': revokedAt?.toUtc().toIso8601String(),
  };

  factory AssistantTokenRecord.fromJson(Map<String, dynamic> json) {
    final revokedRaw = json['revoked_at'];
    return AssistantTokenRecord(
      id: json['id'] as String,
      label: json['label'] as String?,
      tokenHash: json['token_hash'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      revokedAt: revokedRaw is String && revokedRaw.isNotEmpty
          ? DateTime.parse(revokedRaw).toUtc()
          : null,
    );
  }

  @override
  List<Object?> get props => [id, label, tokenHash, createdAt, revokedAt];
}

/// One-time result returned when minting a new assistant token.
///
/// Display [rawToken] to the user once and persist only [record].
class GeneratedAssistantToken {
  const GeneratedAssistantToken({required this.rawToken, required this.record});

  final String rawToken;
  final AssistantTokenRecord record;
}

/// Pure-Dart repository helper for creating, hashing, and revoking
/// `sp_`-prefixed assistant bearer tokens without extra package dependencies.
class AssistantRepository {
  AssistantRepository({
    TokenHasher? hasher,
    Random? random,
    DateTime Function()? clock,
    Uuid? uuid,
  }) : _hasher = hasher ?? sha256Hex,
       _random = random ?? Random.secure(),
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _uuid = uuid ?? const Uuid();

  static const String tokenPrefix = 'sp_';
  static const int randomByteLength = 32;

  final TokenHasher _hasher;
  final Random _random;
  final DateTime Function() _clock;
  final Uuid _uuid;

  /// Generates a raw bearer token in the form `sp_<64-lowercase-hex>`.
  String generateRawToken() {
    final buffer = StringBuffer(tokenPrefix);
    for (var i = 0; i < randomByteLength; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// Computes the stored hash for [rawToken] using the configured hasher.
  String hashToken(String rawToken) => _hasher(rawToken);

  /// Generates a new token and returns the raw secret alongside its
  /// hash-only [AssistantTokenRecord].
  GeneratedAssistantToken createToken({String? label}) {
    final rawToken = generateRawToken();
    final record = AssistantTokenRecord(
      id: _uuid.v4(),
      label: label?.trim().isEmpty == true ? null : label?.trim(),
      tokenHash: hashToken(rawToken),
      createdAt: _clock().toUtc(),
    );
    return GeneratedAssistantToken(rawToken: rawToken, record: record);
  }

  /// Returns a revoked copy of [record] stamped with the current UTC time.
  AssistantTokenRecord revokeToken(AssistantTokenRecord record) {
    if (record.isRevoked) return record;
    return record.copyWith(revokedAt: _clock().toUtc());
  }
}

/// Pure-Dart FIPS 180-4 SHA-256 returning a lowercase hexadecimal digest.
String sha256Hex(String input) {
  final bytes = utf8.encode(input);
  final bitLength = bytes.length * 8;

  // Append 0x80 byte, pad with zeros to 56 mod 64 bytes, then append 64-bit length.
  final paddedLength = ((bytes.length + 9 + 63) ~/ 64) * 64;
  final padded = Uint8List(paddedLength);
  padded.setRange(0, bytes.length, bytes);
  padded[bytes.length] = 0x80;

  final view = ByteData.view(padded.buffer);
  view.setUint32(paddedLength - 8, (bitLength >> 32) & 0xffffffff, Endian.big);
  view.setUint32(paddedLength - 4, bitLength & 0xffffffff, Endian.big);

  final h = Uint32List.fromList(const [
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ]);

  const k = <int>[
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];

  final w = Uint32List(64);

  for (var offset = 0; offset < paddedLength; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = view.getUint32(offset + i * 4, Endian.big);
    }
    for (var i = 16; i < 64; i++) {
      final s0 =
          _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 =
          _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    var a = h[0];
    var b = h[1];
    var c = h[2];
    var d = h[3];
    var e = h[4];
    var f = h[5];
    var g = h[6];
    var hh = h[7];

    for (var i = 0; i < 64; i++) {
      final bigS1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (hh + bigS1 + ch + k[i] + w[i]) & 0xffffffff;
      final bigS0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (bigS0 + maj) & 0xffffffff;

      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }

  final digest = StringBuffer();
  for (final word in h) {
    digest.write(word.toRadixString(16).padLeft(8, '0'));
  }
  return digest.toString();
}

int _rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;
