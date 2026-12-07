import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as dart_crypto;
import 'package:cryptography/cryptography.dart';
import 'package:pointycastle/export.dart' as pc;

/// Pure Dart implementation of the AnimeLovers V3 cryptographic session protocol:
/// - OpenSSL EVP_BytesToKey (MD5) + AES-256-CBC (PKCS7) with "Salted__" prefix
/// - X25519 Ephemeral Key Exchange + HKDF-SHA256 session key derivation
class AnimeloversCrypto {
  static const String v2Passphrase =
      'TIR9cVnmr1rxOqtGIztdGy2UX704PbZ2EHoJAhyeojolU3IZxZ4YEaPQcawSXvLq';
  static const String hkdfInfo = 'anilovers-enc-session-v3';

  static final Random _secureRandom = Random.secure();
  static final X25519 _x25519 = X25519();

  /// Derives 32-byte AES key and 16-byte IV using OpenSSL EVP_BytesToKey (MD5).
  static ({Uint8List key, Uint8List iv}) evpKeyIv(String passphrase, Uint8List salt) {
    final passBytes = utf8.encode(passphrase);
    final out = BytesBuilder(copy: false);
    Uint8List prev = Uint8List(0);

    while (out.length < 48) {
      final chunk = BytesBuilder(copy: false)
        ..add(prev)
        ..add(passBytes)
        ..add(salt);
      prev = Uint8List.fromList(dart_crypto.md5.convert(chunk.toBytes()).bytes);
      out.add(prev);
    }

    final derived = out.toBytes();
    return (
      key: Uint8List.sublistView(derived, 0, 32),
      iv: Uint8List.sublistView(derived, 32, 48),
    );
  }

  /// Encrypts [plaintext] using OpenSSL-compatible Salted__ AES-256-CBC (PKCS7) -> Base64.
  static String encrypt(String passphrase, String plaintext) {
    final plainBytes = Uint8List.fromList(utf8.encode(plaintext));
    final salt = Uint8List.fromList(List<int>.generate(8, (_) => _secureRandom.nextInt(256)));
    final (:key, :iv) = evpKeyIv(passphrase, salt);

    final cipher = pc.PaddedBlockCipherImpl(
      pc.PKCS7Padding(),
      pc.CBCBlockCipher(pc.AESEngine()),
    )..init(
        true,
        pc.PaddedBlockCipherParameters<pc.ParametersWithIV<pc.KeyParameter>, Null>(
          pc.ParametersWithIV<pc.KeyParameter>(pc.KeyParameter(key), iv),
          null,
        ),
      );

    final encrypted = cipher.process(plainBytes);
    final result = BytesBuilder(copy: false)
      ..add(ascii.encode('Salted__'))
      ..add(salt)
      ..add(encrypted);
    return base64Encode(result.toBytes());
  }

  /// Decrypts an OpenSSL-compatible Salted__ AES-256-CBC (PKCS7) Base64 payload.
  static String? decrypt(String passphrase, String payload) {
    try {
      final raw = base64Decode(payload.trim());
      if (raw.length < 32) return null;
      final header = ascii.decode(raw.sublist(0, 8), allowInvalid: true);
      if (header != 'Salted__') return null;

      final salt = Uint8List.sublistView(raw, 8, 16);
      final cipherText = Uint8List.sublistView(raw, 16);
      final (:key, :iv) = evpKeyIv(passphrase, salt);

      final decipher = pc.PaddedBlockCipherImpl(
        pc.PKCS7Padding(),
        pc.CBCBlockCipher(pc.AESEngine()),
      )..init(
          false,
          pc.PaddedBlockCipherParameters<pc.ParametersWithIV<pc.KeyParameter>, Null>(
            pc.ParametersWithIV<pc.KeyParameter>(pc.KeyParameter(key), iv),
            null,
          ),
        );

      final decrypted = decipher.process(cipherText);
      return utf8.decode(decrypted);
    } catch (_) {
      return null;
    }
  }

  /// Generates an ephemeral X25519 key pair.
  static Future<SimpleKeyPair> generateX25519KeyPair() => _x25519.newKeyPair();

  /// Derives the V3 session passphrase (base64 of 32-byte HKDF-SHA256 output).
  static Future<String> deriveSessionPassphrase({
    required SimpleKeyPair clientKeyPair,
    required List<int> clientPublicBytes,
    required List<int> serverPublicBytes,
  }) async {
    final sharedSecret = await _x25519.sharedSecretKey(
      keyPair: clientKeyPair,
      remotePublicKey: SimplePublicKey(serverPublicBytes, type: KeyPairType.x25519),
    );

    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    final nonce = Uint8List.fromList([...clientPublicBytes, ...serverPublicBytes]);
    final derived = await hkdf.deriveKey(
      secretKey: sharedSecret,
      nonce: nonce,
      info: utf8.encode(hkdfInfo),
    );
    final keyBytes = await derived.extractBytes();
    return base64Encode(keyBytes);
  }
}
