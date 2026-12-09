import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'crypto_hash.dart';

/// Result of generating a Time-based One-Time Password (TOTP) token.
class TotpResult {
  /// Creates a [TotpResult] describing either a generated OTP or an error.
  const TotpResult({
    required this.code,
    required this.remainingSeconds,
    required this.period,
    required this.otpAuthUri,
    this.error,
  });

  /// Zero-padded TOTP code string of length `digits`.
  final String code;

  /// Seconds remaining in the current time window (`1..period`).
  final int remainingSeconds;

  /// Time-step duration in seconds.
  final int period;

  /// Standard `otpauth://totp/...` provisioning URI.
  final String otpAuthUri;

  /// Non-null error message when generation failed.
  final String? error;

  /// Whether TOTP generation succeeded without error.
  bool get valid => error == null;
}

/// Pure-Dart RFC 6238 TOTP & RFC 4226 HOTP generator with Base32 helpers.
abstract final class TotpGenerator {
  static const String _base32Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

  /// Decodes an RFC 4648 Base32 [input] string into raw bytes.
  ///
  /// Ignores whitespace, `-` separators, and trailing `=` padding.
  /// Throws a [FormatException] if [input] contains invalid Base32 data.
  static Uint8List decodeBase32(String input) {
    final String stripped =
        input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    if (stripped.isEmpty) {
      return Uint8List(0);
    }

    int end = stripped.length;
    while (end > 0 && stripped[end - 1] == '=') {
      end--;
    }
    final String body = stripped.substring(0, end);
    if (body.contains('=')) {
      throw const FormatException('Unexpected Base32 padding character.');
    }
    if (body.isEmpty) {
      return Uint8List(0);
    }
    final int mod8 = body.length % 8;
    if (mod8 == 1 || mod8 == 3 || mod8 == 6) {
      throw const FormatException('Invalid Base32 string length.');
    }

    final List<int> out = <int>[];
    int buffer = 0;
    int bitsLeft = 0;

    for (int i = 0; i < body.length; i++) {
      final int val = _base32Alphabet.indexOf(body[i]);
      if (val < 0) {
        throw FormatException('Invalid Base32 character: ${body[i]}');
      }
      buffer = (buffer << 5) | val;
      bitsLeft += 5;
      if (bitsLeft >= 8) {
        bitsLeft -= 8;
        out.add((buffer >> bitsLeft) & 0xff);
      }
    }
    return Uint8List.fromList(out);
  }

  /// Generates a cryptographically random Base32-encoded secret of [bytes]
  /// length using [math.Random.secure].
  static String randomBase32Secret({int bytes = 20}) {
    if (bytes <= 0) {
      throw ArgumentError.value(bytes, 'bytes', 'Must be positive.');
    }
    final math.Random rng = math.Random.secure();
    final Uint8List raw = Uint8List(bytes);
    for (int i = 0; i < bytes; i++) {
      raw[i] = rng.nextInt(256);
    }
    return _encodeBase32(raw);
  }

  static String _encodeBase32(Uint8List data) {
    if (data.isEmpty) return '';
    final StringBuffer sb = StringBuffer();
    int buffer = 0;
    int bitsLeft = 0;
    for (final int b in data) {
      buffer = (buffer << 8) | (b & 0xff);
      bitsLeft += 8;
      while (bitsLeft >= 5) {
        bitsLeft -= 5;
        sb.write(_base32Alphabet[(buffer >> bitsLeft) & 0x1f]);
      }
    }
    if (bitsLeft > 0) {
      sb.write(_base32Alphabet[(buffer << (5 - bitsLeft)) & 0x1f]);
    }
    return sb.toString();
  }

  /// Computes HMAC-SHA1 (default) or HMAC-SHA256 ([sha256] = true) over
  /// [message] using [key].
  static Uint8List hmacBytes(
    List<int> key,
    List<int> message, {
    bool sha256 = false,
  }) {
    const int blockSize = 64;
    final Uint8List Function(List<int>) hashFn =
        sha256 ? CryptoHash.sha256Bytes : CryptoHash.sha1Bytes;
    final Uint8List normKey = Uint8List(blockSize);
    final List<int> src = key.length > blockSize ? hashFn(key) : key;
    normKey.setRange(0, src.length, src);

    final Uint8List inner = Uint8List(blockSize + message.length);
    for (int i = 0; i < blockSize; i++) {
      inner[i] = normKey[i] ^ 0x36;
    }
    inner.setRange(blockSize, inner.length, message);
    final Uint8List innerDigest = hashFn(inner);

    final Uint8List outer = Uint8List(blockSize + innerDigest.length);
    for (int i = 0; i < blockSize; i++) {
      outer[i] = normKey[i] ^ 0x5c;
    }
    outer.setRange(blockSize, outer.length, innerDigest);
    return hashFn(outer);
  }

  /// Generates a TOTP code for [base32Secret] at [now] (defaults to UTC now)
  /// following RFC 6238 and RFC 4226 dynamic truncation.
  static TotpResult generate({
    required String base32Secret,
    DateTime? now,
    int period = 30,
    int digits = 6,
    bool sha256 = false,
    String issuer = 'PostPurush',
    String account = 'dev@local',
  }) {
    if (period <= 0) {
      return TotpResult(
        code: '',
        remainingSeconds: 0,
        period: period,
        otpAuthUri: '',
        error: 'Period must be greater than zero.',
      );
    }
    if (digits < 4 || digits > 9) {
      return TotpResult(
        code: '',
        remainingSeconds: 0,
        period: period,
        otpAuthUri: '',
        error: 'Digits must be between 4 and 9.',
      );
    }

    final Uint8List keyBytes;
    try {
      keyBytes = decodeBase32(base32Secret);
    } on FormatException catch (e) {
      return TotpResult(
        code: '',
        remainingSeconds: 0,
        period: period,
        otpAuthUri: '',
        error: e.message,
      );
    }
    if (keyBytes.isEmpty) {
      return TotpResult(
        code: '',
        remainingSeconds: 0,
        period: period,
        otpAuthUri: '',
        error: 'Base32 secret cannot be empty.',
      );
    }

    final DateTime utc = (now ?? DateTime.now()).toUtc();
    final int unixSeconds = utc.millisecondsSinceEpoch ~/ 1000;
    final int counter = unixSeconds >= 0
        ? unixSeconds ~/ period
        : ((unixSeconds - period + 1) ~/ period);
    final int elapsed = ((unixSeconds % period) + period) % period;
    final int remaining = period - elapsed;

    final Uint8List counterBytes = Uint8List(8);
    final ByteData view = ByteData.sublistView(counterBytes);
    view.setUint32(0, (counter ~/ 0x100000000) & 0xffffffff);
    view.setUint32(4, counter & 0xffffffff);

    final Uint8List digest = hmacBytes(keyBytes, counterBytes, sha256: sha256);
    final int offset = digest.last & 0x0f;
    final int binary = ((digest[offset] & 0x7f) << 24) |
        ((digest[offset + 1] & 0xff) << 16) |
        ((digest[offset + 2] & 0xff) << 8) |
        (digest[offset + 3] & 0xff);

    int modulus = 1;
    for (int i = 0; i < digits; i++) {
      modulus *= 10;
    }
    final String code = (binary % modulus).toString().padLeft(digits, '0');
    final String cleanSecret = _encodeBase32(keyBytes);
    final String encIssuer = Uri.encodeComponent(issuer);
    final String encAccount = Uri.encodeComponent(account);
    final String algo = sha256 ? 'SHA256' : 'SHA1';
    final String uri =
        'otpauth://totp/$encIssuer:$encAccount?secret=$cleanSecret'
        '&issuer=$encIssuer&algorithm=$algo&digits=$digits&period=$period';

    return TotpResult(
      code: code,
      remainingSeconds: remaining,
      period: period,
      otpAuthUri: uri,
    );
  }
}

/// Result of symmetric encryption or decryption via [SymmetricCipher].
class CipherResult {
  /// Creates a [CipherResult] with [output] and an optional [error].
  const CipherResult({
    required this.output,
    this.error,
  });

  /// Ciphertext token (on encrypt) or recovered plaintext (on decrypt).
  final String output;

  /// Non-null error message when the operation failed.
  final String? error;

  /// Whether the operation succeeded without error.
  bool get valid => error == null;
}

/// Pure-Dart authenticated symmetric cipher using AES-256-CTR (14 rounds) and
/// truncated 128-bit HMAC-SHA256 Encrypt-then-MAC (`pp1.<base64Url>`).
abstract final class SymmetricCipher {
  static const String _tokenPrefix = 'pp1.';
  static const int _ivLength = 16;
  static const int _macLength = 16;

  static final Uint8List _sBox = _buildAesSBox();

  static int _gfMul(int a, int b) {
    int p = 0;
    int aa = a & 0xff;
    int bb = b & 0xff;
    for (int i = 0; i < 8; i++) {
      if ((bb & 1) != 0) {
        p ^= aa;
      }
      final bool hi = (aa & 0x80) != 0;
      aa = (aa << 1) & 0xff;
      if (hi) {
        aa ^= 0x1b;
      }
      bb >>= 1;
    }
    return p;
  }

  static int _gfInv(int a) {
    if (a == 0) return 0;
    int res = 1;
    int base = a & 0xff;
    int exp = 254;
    while (exp > 0) {
      if ((exp & 1) != 0) {
        res = _gfMul(res, base);
      }
      base = _gfMul(base, base);
      exp >>= 1;
    }
    return res;
  }

  static int _rotl8(int x, int n) => ((x << n) | (x >> (8 - n))) & 0xff;

  static Uint8List _buildAesSBox() {
    final Uint8List box = Uint8List(256);
    for (int i = 0; i < 256; i++) {
      final int inv = _gfInv(i);
      box[i] = inv ^
          _rotl8(inv, 1) ^
          _rotl8(inv, 2) ^
          _rotl8(inv, 3) ^
          _rotl8(inv, 4) ^
          0x63;
    }
    return box;
  }

  static int _xtime(int a) => ((a << 1) ^ ((a & 0x80) != 0 ? 0x1b : 0)) & 0xff;

  static int _subWord(int w) =>
      (_sBox[(w >> 24) & 0xff] << 24) |
      (_sBox[(w >> 16) & 0xff] << 16) |
      (_sBox[(w >> 8) & 0xff] << 8) |
      _sBox[w & 0xff];

  static int _rotWord(int w) =>
      ((w << 8) & 0xffffffff) | ((w & 0xffffffff) >>> 24);

  static Uint32List _expandKey256(Uint8List key) {
    const int nk = 8;
    const int nr = 14;
    const int totalWords = 4 * (nr + 1);
    final Uint32List w = Uint32List(totalWords);
    final ByteData keyView = ByteData.sublistView(key);
    for (int i = 0; i < nk; i++) {
      w[i] = keyView.getUint32(i * 4);
    }

    int rcon = 1;
    for (int i = nk; i < totalWords; i++) {
      int temp = w[i - 1];
      if (i % nk == 0) {
        temp = _subWord(_rotWord(temp)) ^ ((rcon & 0xff) << 24);
        rcon = _xtime(rcon);
      } else if (i % nk == 4) {
        temp = _subWord(temp);
      }
      w[i] = (w[i - nk] ^ temp) & 0xffffffff;
    }
    return w;
  }

  static void _addRoundKey(Uint8List state, Uint32List rk, int round) {
    final int base = round * 4;
    for (int c = 0; c < 4; c++) {
      final int word = rk[base + c];
      final int idx = c * 4;
      state[idx] ^= (word >> 24) & 0xff;
      state[idx + 1] ^= (word >> 16) & 0xff;
      state[idx + 2] ^= (word >> 8) & 0xff;
      state[idx + 3] ^= word & 0xff;
    }
  }

  static void _subBytesAndShiftRows(Uint8List s) {
    // SubBytes across all 16 state bytes.
    for (int i = 0; i < 16; i++) {
      s[i] = _sBox[s[i]];
    }
    // Row 1: shift left by 1.
    final int t1 = s[1];
    s[1] = s[5];
    s[5] = s[9];
    s[9] = s[13];
    s[13] = t1;
    // Row 2: shift left by 2.
    final int t2a = s[2];
    final int t2b = s[6];
    s[2] = s[10];
    s[6] = s[14];
    s[10] = t2a;
    s[14] = t2b;
    // Row 3: shift left by 3 (right by 1).
    final int t3 = s[15];
    s[15] = s[11];
    s[11] = s[7];
    s[7] = s[3];
    s[3] = t3;
  }

  static void _mixColumns(Uint8List s) {
    for (int c = 0; c < 4; c++) {
      final int i = c * 4;
      final int a0 = s[i];
      final int a1 = s[i + 1];
      final int a2 = s[i + 2];
      final int a3 = s[i + 3];
      final int t = a0 ^ a1 ^ a2 ^ a3;
      s[i] = a0 ^ t ^ _xtime(a0 ^ a1);
      s[i + 1] = a1 ^ t ^ _xtime(a1 ^ a2);
      s[i + 2] = a2 ^ t ^ _xtime(a2 ^ a3);
      s[i + 3] = a3 ^ t ^ _xtime(a3 ^ a0);
    }
  }

  static Uint8List _aes256EncryptBlock(Uint8List input, Uint32List rk) {
    final Uint8List state = Uint8List.fromList(input);
    _addRoundKey(state, rk, 0);
    for (int round = 1; round < 14; round++) {
      _subBytesAndShiftRows(state);
      _mixColumns(state);
      _addRoundKey(state, rk, round);
    }
    _subBytesAndShiftRows(state);
    _addRoundKey(state, rk, 14);
    return state;
  }

  static Uint8List _aes256CtrXor(
    Uint8List data,
    Uint8List key,
    Uint8List iv,
  ) {
    final Uint32List roundKeys = _expandKey256(key);
    final Uint8List counter = Uint8List.fromList(iv);
    final Uint8List out = Uint8List(data.length);

    for (int offset = 0; offset < data.length; offset += 16) {
      final Uint8List keystream = _aes256EncryptBlock(counter, roundKeys);
      final int blockLen = math.min(16, data.length - offset);
      for (int i = 0; i < blockLen; i++) {
        out[offset + i] = data[offset + i] ^ keystream[i];
      }
      // Increment 128-bit big-endian counter block.
      for (int i = 15; i >= 0; i--) {
        final int next = (counter[i] + 1) & 0xff;
        counter[i] = next;
        if (next != 0) break;
      }
    }
    return out;
  }

  static (Uint8List encKey, Uint8List macKey) _deriveKeys(String passphrase) {
    final Uint8List encKey = CryptoHash.sha256Bytes(
      utf8.encode('pp1:enc:$passphrase'),
    );
    final Uint8List macKey = CryptoHash.sha256Bytes(
      utf8.encode('pp1:mac:$passphrase'),
    );
    return (encKey, macKey);
  }

  /// Encrypts [plaintext] using [passphrase] with AES-256-CTR and HMAC-SHA256.
  ///
  /// Returns a [CipherResult] whose [CipherResult.output] starts with `pp1.`.
  static CipherResult encrypt(String plaintext, String passphrase) {
    if (passphrase.isEmpty) {
      return const CipherResult(
        output: '',
        error: 'Passphrase cannot be empty.',
      );
    }

    final (Uint8List encKey, Uint8List macKey) = _deriveKeys(passphrase);
    final math.Random rng = math.Random.secure();
    final Uint8List iv = Uint8List(_ivLength);
    for (int i = 0; i < _ivLength; i++) {
      iv[i] = rng.nextInt(256);
    }

    final Uint8List plainBytes = Uint8List.fromList(utf8.encode(plaintext));
    final Uint8List ciphertext = _aes256CtrXor(plainBytes, encKey, iv);

    final Uint8List ivAndCipher = Uint8List(_ivLength + ciphertext.length)
      ..setRange(0, _ivLength, iv)
      ..setRange(_ivLength, _ivLength + ciphertext.length, ciphertext);
    final Uint8List fullMac = TotpGenerator.hmacBytes(
      macKey,
      ivAndCipher,
      sha256: true,
    );

    final Uint8List payload = Uint8List(ivAndCipher.length + _macLength)
      ..setRange(0, ivAndCipher.length, ivAndCipher)
      ..setRange(
        ivAndCipher.length,
        ivAndCipher.length + _macLength,
        fullMac.sublist(0, _macLength),
      );

    return CipherResult(output: '$_tokenPrefix${base64Url.encode(payload)}');
  }

  /// Decrypts a `pp1.` [token] encrypted by [encrypt] using [passphrase].
  ///
  /// Verifies the 128-bit HMAC-SHA256 tag in constant time before decrypting.
  static CipherResult decrypt(String token, String passphrase) {
    if (passphrase.isEmpty) {
      return const CipherResult(
        output: '',
        error: 'Passphrase cannot be empty.',
      );
    }
    final String trimmed = token.trim();
    if (!trimmed.startsWith(_tokenPrefix)) {
      return const CipherResult(
        output: '',
        error: 'Invalid token format (expected pp1. prefix).',
      );
    }

    final Uint8List payload;
    try {
      final String encoded = trimmed.substring(_tokenPrefix.length);
      final String padded = base64.normalize(encoded);
      payload = base64Url.decode(padded);
    } on FormatException catch (e) {
      return CipherResult(
        output: '',
        error: 'Invalid Base64Url payload: ${e.message}',
      );
    }

    if (payload.length < _ivLength + _macLength) {
      return const CipherResult(
        output: '',
        error: 'Ciphertext token is truncated.',
      );
    }

    final int macStart = payload.length - _macLength;
    final Uint8List ivAndCipher = payload.sublist(0, macStart);
    final Uint8List providedMac = payload.sublist(macStart);

    final (Uint8List encKey, Uint8List macKey) = _deriveKeys(passphrase);
    final Uint8List expectedMac = TotpGenerator.hmacBytes(
      macKey,
      ivAndCipher,
      sha256: true,
    ).sublist(0, _macLength);

    int diff = 0;
    for (int i = 0; i < _macLength; i++) {
      diff |= providedMac[i] ^ expectedMac[i];
    }
    if (diff != 0) {
      return const CipherResult(
        output: '',
        error: 'Authentication failed (wrong passphrase or corrupted token).',
      );
    }

    final Uint8List iv = ivAndCipher.sublist(0, _ivLength);
    final Uint8List ciphertext = ivAndCipher.sublist(_ivLength);
    final Uint8List plainBytes = _aes256CtrXor(ciphertext, encKey, iv);

    try {
      return CipherResult(output: utf8.decode(plainBytes));
    } on FormatException {
      return const CipherResult(
        output: '',
        error: 'Decrypted bytes are not valid UTF-8 text.',
      );
    }
  }
}

/// Detailed strength assessment returned by [PasswordAnalyzer.analyze].
class PasswordStrengthResult {
  /// Creates a [PasswordStrengthResult].
  const PasswordStrengthResult({
    required this.score,
    required this.label,
    required this.entropyBits,
    required this.charsetSize,
    required this.hasLower,
    required this.hasUpper,
    required this.hasDigit,
    required this.hasSymbol,
    required this.crackTime,
    required this.suggestions,
  });

  /// Discrete strength score from `0` (empty / very weak) to `4` (very strong).
  final int score;

  /// Human-readable strength label (`Empty`, `Very weak`, `Weak`, `Fair`,
  /// `Strong`, `Very strong`).
  final String label;

  /// Estimated effective entropy in bits after pattern penalties.
  final double entropyBits;

  /// Estimated character pool size inferred from observed character classes.
  final int charsetSize;

  /// Whether at least one ASCII lowercase letter is present.
  final bool hasLower;

  /// Whether at least one ASCII uppercase letter is present.
  final bool hasUpper;

  /// Whether at least one ASCII digit is present.
  final bool hasDigit;

  /// Whether at least one symbol, space, or non-ASCII character is present.
  final bool hasSymbol;

  /// Coarse estimate of offline brute-force time (`Instant`, `Seconds`,
  /// `Minutes`, `Hours`, `Days`, `Months`, `Years`, `Centuries`).
  final String crackTime;

  /// Actionable improvement suggestions for strengthening the password.
  final List<String> suggestions;
}

/// Offline password entropy, pattern, and strength analyzer.
abstract final class PasswordAnalyzer {
  static const List<String> _commonPatterns = <String>[
    'password',
    'passw0rd',
    '123456',
    '12345678',
    'qwerty',
    'asdfgh',
    'zxcvbn',
    'letmein',
    'welcome',
    'admin',
    'iloveyou',
    'abc123',
  ];

  static const List<String> _keyboardRows = <String>[
    'qwertyuiop',
    'asdfghjkl',
    'zxcvbnm',
    '1234567890',
    'abcdefghijklmnopqrstuvwxyz',
  ];

  /// Evaluates [password] and returns a [PasswordStrengthResult].
  static PasswordStrengthResult analyze(String password) {
    if (password.isEmpty) {
      return const PasswordStrengthResult(
        score: 0,
        label: 'Empty',
        entropyBits: 0,
        charsetSize: 0,
        hasLower: false,
        hasUpper: false,
        hasDigit: false,
        hasSymbol: false,
        crackTime: 'Instant',
        suggestions: <String>['Enter a password to analyze its strength.'],
      );
    }

    bool hasLower = false;
    bool hasUpper = false;
    bool hasDigit = false;
    bool hasSymbol = false;

    final List<int> runes = password.runes.toList();
    for (final int r in runes) {
      if (r >= 0x61 && r <= 0x7a) {
        hasLower = true;
      } else if (r >= 0x41 && r <= 0x5a) {
        hasUpper = true;
      } else if (r >= 0x30 && r <= 0x39) {
        hasDigit = true;
      } else {
        hasSymbol = true;
      }
    }

    int charsetSize = 0;
    if (hasLower) charsetSize += 26;
    if (hasUpper) charsetSize += 26;
    if (hasDigit) charsetSize += 10;
    if (hasSymbol) charsetSize += 33;

    final int length = runes.length;
    final double rawEntropy =
        charsetSize > 0 ? length * (math.log(charsetSize) / math.ln2) : 0;

    final bool hasRepeats = _hasRepeatedRun(runes);
    final bool hasSequence = _hasSequence(password);
    final bool hasCommonWord = _hasCommonPattern(password);
    final int uniqueCount = runes.toSet().length;
    final double uniqueRatio = uniqueCount / length;

    double effectiveBits = rawEntropy;
    if (uniqueRatio < 0.5) {
      effectiveBits *= (0.4 + uniqueRatio);
    }
    if (hasRepeats) {
      effectiveBits -= 10.0;
    }
    if (hasSequence) {
      effectiveBits -= 12.0;
    }
    if (hasCommonWord) {
      effectiveBits = math.min(effectiveBits - 20.0, 22.0);
    }
    if (effectiveBits < 0) {
      effectiveBits = 0;
    }

    final int score;
    final String label;
    if (effectiveBits < 28) {
      score = 0;
      label = 'Very weak';
    } else if (effectiveBits < 40) {
      score = 1;
      label = 'Weak';
    } else if (effectiveBits < 56) {
      score = 2;
      label = 'Fair';
    } else if (effectiveBits < 75) {
      score = 3;
      label = 'Strong';
    } else {
      score = 4;
      label = 'Very strong';
    }

    final String crackTime = _estimateCrackTime(effectiveBits);
    final List<String> suggestions = <String>[];

    if (length < 12) {
      suggestions.add('Use at least 12 characters (16 or more is best).');
    }
    if (!hasLower) {
      suggestions.add('Add lowercase letters.');
    }
    if (!hasUpper) {
      suggestions.add('Add uppercase letters.');
    }
    if (!hasDigit) {
      suggestions.add('Include numbers.');
    }
    if (!hasSymbol) {
      suggestions.add('Include special symbols (such as !, @, #, or %).');
    }
    if (hasRepeats || uniqueRatio < 0.5) {
      suggestions.add('Avoid repeating the same character multiple times.');
    }
    if (hasSequence || hasCommonWord) {
      suggestions.add(
        'Avoid keyboard walks, number sequences, or common dictionary words.',
      );
    }

    return PasswordStrengthResult(
      score: score,
      label: label,
      entropyBits: double.parse(effectiveBits.toStringAsFixed(1)),
      charsetSize: charsetSize,
      hasLower: hasLower,
      hasUpper: hasUpper,
      hasDigit: hasDigit,
      hasSymbol: hasSymbol,
      crackTime: crackTime,
      suggestions: suggestions,
    );
  }

  static bool _hasRepeatedRun(List<int> runes) {
    int run = 1;
    for (int i = 1; i < runes.length; i++) {
      if (runes[i] == runes[i - 1]) {
        run++;
        if (run >= 3) return true;
      } else {
        run = 1;
      }
    }
    return false;
  }

  static bool _hasSequence(String password) {
    final String lower = password.toLowerCase();
    for (final String row in _keyboardRows) {
      for (int i = 0; i <= row.length - 3; i++) {
        final String sub = row.substring(i, i + 3);
        final String rev = String.fromCharCodes(sub.codeUnits.reversed);
        if (lower.contains(sub) || lower.contains(rev)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _hasCommonPattern(String password) {
    final String lower = password.toLowerCase();
    for (final String word in _commonPatterns) {
      if (lower.contains(word)) {
        return true;
      }
    }
    return false;
  }

  static String _estimateCrackTime(double entropyBits) {
    // Assumes an offline attacker at 10^10 guesses/second (half search space).
    const double guessesPerSecond = 1e10;
    final double exponent = math.min(entropyBits - 1, 100);
    final double seconds = math.pow(2.0, exponent) / guessesPerSecond;
    if (seconds < 1) return 'Instant';
    if (seconds < 60) return 'Seconds';
    if (seconds < 3600) return 'Minutes';
    if (seconds < 86400) return 'Hours';
    if (seconds < 2592000) return 'Days';
    if (seconds < 31536000) return 'Months';
    if (seconds < 3153600000) return 'Years';
    return 'Centuries';
  }
}

/// Result of generating an ISO/IEC 18004 QR Code matrix.
class QrMatrixResult {
  /// Creates a [QrMatrixResult].
  const QrMatrixResult({
    required this.modules,
    required this.size,
    required this.version,
    this.error,
  });

  /// Square matrix of dark (`true`) and light (`false`) QR modules.
  final List<List<bool>> modules;

  /// Width and height of [modules] in modules (`0` on error).
  final int size;

  /// Selected QR version (`1..10`, or `0` on error).
  final int version;

  /// Non-null error message when generation failed.
  final String? error;

  /// Whether QR generation succeeded without error.
  bool get valid => error == null;
}

class _QrVersionSpec {
  const _QrVersionSpec({
    required this.version,
    required this.ecPerBlock,
    required this.g1Blocks,
    required this.g1Data,
    this.g2Blocks = 0,
    this.g2Data = 0,
  });

  final int version;
  final int ecPerBlock;
  final int g1Blocks;
  final int g1Data;
  final int g2Blocks;
  final int g2Data;

  int get totalDataCodewords => g1Blocks * g1Data + g2Blocks * g2Data;
  int get countBits => version <= 9 ? 8 : 16;
  int get maxByteCapacity => ((totalDataCodewords * 8) - 4 - countBits) ~/ 8;
}

/// Pure-Dart ISO/IEC 18004 Byte-mode QR Code matrix generator (Versions 1..10,
/// Error Correction Level M).
abstract final class QrMatrix {
  static const List<_QrVersionSpec> _specsLevelM = <_QrVersionSpec>[
    _QrVersionSpec(version: 1, ecPerBlock: 10, g1Blocks: 1, g1Data: 16),
    _QrVersionSpec(version: 2, ecPerBlock: 16, g1Blocks: 1, g1Data: 28),
    _QrVersionSpec(version: 3, ecPerBlock: 26, g1Blocks: 1, g1Data: 44),
    _QrVersionSpec(version: 4, ecPerBlock: 18, g1Blocks: 2, g1Data: 32),
    _QrVersionSpec(version: 5, ecPerBlock: 24, g1Blocks: 2, g1Data: 43),
    _QrVersionSpec(version: 6, ecPerBlock: 16, g1Blocks: 4, g1Data: 27),
    _QrVersionSpec(version: 7, ecPerBlock: 18, g1Blocks: 4, g1Data: 31),
    _QrVersionSpec(
      version: 8,
      ecPerBlock: 22,
      g1Blocks: 2,
      g1Data: 38,
      g2Blocks: 2,
      g2Data: 39,
    ),
    _QrVersionSpec(
      version: 9,
      ecPerBlock: 22,
      g1Blocks: 3,
      g1Data: 36,
      g2Blocks: 2,
      g2Data: 37,
    ),
    _QrVersionSpec(
      version: 10,
      ecPerBlock: 26,
      g1Blocks: 4,
      g1Data: 43,
      g2Blocks: 1,
      g2Data: 44,
    ),
  ];

  static final (Uint8List exp, Uint8List log) _gfTables = _buildGfTables();

  static (Uint8List exp, Uint8List log) _buildGfTables() {
    final Uint8List exp = Uint8List(512);
    final Uint8List log = Uint8List(256);
    int x = 1;
    for (int i = 0; i < 255; i++) {
      exp[i] = x;
      exp[i + 255] = x;
      log[x] = i;
      x <<= 1;
      if (x >= 256) {
        x ^= 0x11d;
      }
    }
    return (exp, log);
  }

  static int _gfMul(int a, int b) {
    if (a == 0 || b == 0) return 0;
    final (Uint8List exp, Uint8List log) = _gfTables;
    return exp[log[a] + log[b]];
  }

  static List<int> _rsGeneratorPoly(int degree) {
    final (Uint8List exp, _) = _gfTables;
    List<int> gen = <int>[1];
    for (int i = 0; i < degree; i++) {
      final List<int> next = List<int>.filled(gen.length + 1, 0);
      final int root = exp[i];
      for (int j = 0; j < gen.length; j++) {
        next[j] ^= gen[j];
        next[j + 1] ^= _gfMul(gen[j], root);
      }
      gen = next;
    }
    return gen;
  }

  static List<int> _rsComputeEc(List<int> data, int ecCount) {
    final List<int> gen = _rsGeneratorPoly(ecCount);
    final List<int> rem = List<int>.filled(ecCount, 0);
    for (final int b in data) {
      final int factor = b ^ rem[0];
      for (int j = 0; j < ecCount - 1; j++) {
        rem[j] = rem[j + 1];
      }
      rem[ecCount - 1] = 0;
      for (int j = 0; j < ecCount; j++) {
        rem[j] ^= _gfMul(gen[j + 1], factor);
      }
    }
    return rem;
  }

  /// Generates a scannable Byte-mode QR Code matrix (Level M, Versions 1..10)
  /// for UTF-8 encoded [data].
  static QrMatrixResult generate(String data) {
    if (data.isEmpty) {
      return const QrMatrixResult(
        modules: <List<bool>>[],
        size: 0,
        version: 0,
        error: 'Input data cannot be empty.',
      );
    }

    final List<int> bytes = utf8.encode(data);
    _QrVersionSpec? selected;
    for (final _QrVersionSpec spec in _specsLevelM) {
      if (bytes.length <= spec.maxByteCapacity) {
        selected = spec;
        break;
      }
    }
    if (selected == null) {
      return QrMatrixResult(
        modules: const <List<bool>>[],
        size: 0,
        version: 0,
        error: 'Input exceeds Version 10 Level M capacity '
            '(${_specsLevelM.last.maxByteCapacity} bytes).',
      );
    }

    final int version = selected.version;
    final int size = 17 + 4 * version;

    // 1. Encode Byte-mode payload into padded data codewords.
    final List<int> bits = <int>[];
    _appendBits(bits, 0x4, 4); // Byte mode indicator.
    _appendBits(bits, bytes.length, selected.countBits);
    for (final int b in bytes) {
      _appendBits(bits, b, 8);
    }

    final int totalDataBits = selected.totalDataCodewords * 8;
    final int terminatorLen = math.min(4, totalDataBits - bits.length);
    _appendBits(bits, 0, terminatorLen);
    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    final List<int> dataCodewords = <int>[];
    for (int i = 0; i < bits.length; i += 8) {
      int byteVal = 0;
      for (int j = 0; j < 8; j++) {
        byteVal = (byteVal << 1) | bits[i + j];
      }
      dataCodewords.add(byteVal);
    }
    const List<int> padBytes = <int>[0xec, 0x11];
    int padIdx = 0;
    while (dataCodewords.length < selected.totalDataCodewords) {
      dataCodewords.add(padBytes[padIdx % 2]);
      padIdx++;
    }

    // 2. Split into blocks, compute Reed-Solomon EC, and interleave.
    final List<List<int>> dataBlocks = <List<int>>[];
    final List<List<int>> ecBlocks = <List<int>>[];
    int offset = 0;
    for (int b = 0; b < selected.g1Blocks; b++) {
      final List<int> block =
          dataCodewords.sublist(offset, offset + selected.g1Data);
      dataBlocks.add(block);
      ecBlocks.add(_rsComputeEc(block, selected.ecPerBlock));
      offset += selected.g1Data;
    }
    for (int b = 0; b < selected.g2Blocks; b++) {
      final List<int> block =
          dataCodewords.sublist(offset, offset + selected.g2Data);
      dataBlocks.add(block);
      ecBlocks.add(_rsComputeEc(block, selected.ecPerBlock));
      offset += selected.g2Data;
    }

    final List<int> interleaved = <int>[];
    final int maxDataLen =
        selected.g2Blocks > 0 ? selected.g2Data : selected.g1Data;
    for (int i = 0; i < maxDataLen; i++) {
      for (final List<int> block in dataBlocks) {
        if (i < block.length) interleaved.add(block[i]);
      }
    }
    for (int i = 0; i < selected.ecPerBlock; i++) {
      for (final List<int> ec in ecBlocks) {
        interleaved.add(ec[i]);
      }
    }

    final List<bool> streamBits = <bool>[];
    for (final int cw in interleaved) {
      for (int bit = 7; bit >= 0; bit--) {
        streamBits.add(((cw >> bit) & 1) != 0);
      }
    }

    // 3. Build function patterns and reserve format/version areas.
    final List<List<bool>> baseGrid = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );
    final List<List<bool>> isFunction = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );

    _placeFinderAndSeparator(baseGrid, isFunction, 0, 0, size);
    _placeFinderAndSeparator(baseGrid, isFunction, 0, size - 7, size);
    _placeFinderAndSeparator(baseGrid, isFunction, size - 7, 0, size);
    _placeAlignmentPatterns(baseGrid, isFunction, version, size);
    _placeTimingPatterns(baseGrid, isFunction, size);
    _reserveFormatInfo(isFunction, size);
    // Dark module at (4 * version + 9, 8).
    baseGrid[4 * version + 9][8] = true;
    isFunction[4 * version + 9][8] = true;
    if (version >= 7) {
      _placeVersionInfo(baseGrid, isFunction, version, size);
    }

    // 4. Place data + EC bits in zig-zag order.
    _placeDataBits(baseGrid, isFunction, streamBits, size);

    // 5. Evaluate all 8 masks and choose the lowest-penalty pattern.
    int bestPenalty = 1 << 30;
    List<List<bool>> bestGrid = baseGrid;
    for (int mask = 0; mask < 8; mask++) {
      final List<List<bool>> candidate = _applyMask(
        baseGrid,
        isFunction,
        mask,
        size,
      );
      _writeFormatInfo(candidate, mask, size);
      final int penalty = _evaluatePenalty(candidate, size);
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestGrid = candidate;
      }
    }

    return QrMatrixResult(
      modules: bestGrid,
      size: size,
      version: version,
    );
  }

  static void _appendBits(List<int> out, int value, int bitCount) {
    for (int i = bitCount - 1; i >= 0; i--) {
      out.add((value >> i) & 1);
    }
  }

  static void _placeFinderAndSeparator(
    List<List<bool>> grid,
    List<List<bool>> isFn,
    int top,
    int left,
    int size,
  ) {
    for (int dr = -1; dr <= 7; dr++) {
      for (int dc = -1; dc <= 7; dc++) {
        final int r = top + dr;
        final int c = left + dc;
        if (r < 0 || r >= size || c < 0 || c >= size) continue;
        final int dist = math.max((dr - 3).abs(), (dc - 3).abs());
        grid[r][c] = dr >= 0 &&
            dr <= 6 &&
            dc >= 0 &&
            dc <= 6 &&
            (dist == 0 || dist == 1 || dist == 3);
        isFn[r][c] = true;
      }
    }
  }

  static List<int> _alignmentCenters(int version, int size) {
    if (version == 1) return const <int>[];
    if (version <= 6) return <int>[6, size - 7];
    return <int>[6, 8 + 2 * version, size - 7];
  }

  static void _placeAlignmentPatterns(
    List<List<bool>> grid,
    List<List<bool>> isFn,
    int version,
    int size,
  ) {
    final List<int> centers = _alignmentCenters(version, size);
    for (final int rCenter in centers) {
      for (final int cCenter in centers) {
        // Skip corners overlapping the three finder patterns.
        final bool topLeft = rCenter <= 8 && cCenter <= 8;
        final bool topRight = rCenter <= 8 && cCenter >= size - 9;
        final bool bottomLeft = rCenter >= size - 9 && cCenter <= 8;
        if (topLeft || topRight || bottomLeft) continue;

        for (int dr = -2; dr <= 2; dr++) {
          for (int dc = -2; dc <= 2; dc++) {
            final int dist = math.max(dr.abs(), dc.abs());
            grid[rCenter + dr][cCenter + dc] = dist != 1;
            isFn[rCenter + dr][cCenter + dc] = true;
          }
        }
      }
    }
  }

  static void _placeTimingPatterns(
    List<List<bool>> grid,
    List<List<bool>> isFn,
    int size,
  ) {
    for (int i = 8; i < size - 8; i++) {
      final bool dark = i.isEven;
      if (!isFn[6][i]) {
        grid[6][i] = dark;
        isFn[6][i] = true;
      }
      if (!isFn[i][6]) {
        grid[i][6] = dark;
        isFn[i][6] = true;
      }
    }
  }

  static void _reserveFormatInfo(List<List<bool>> isFn, int size) {
    for (int i = 0; i <= 8; i++) {
      if (i != 6) {
        isFn[8][i] = true;
        isFn[i][8] = true;
      }
    }
    for (int i = size - 8; i < size; i++) {
      isFn[8][i] = true;
    }
    for (int i = size - 7; i < size; i++) {
      isFn[i][8] = true;
    }
  }

  static void _placeVersionInfo(
    List<List<bool>> grid,
    List<List<bool>> isFn,
    int version,
    int size,
  ) {
    int rem = version << 12;
    for (int i = 5; i >= 0; i--) {
      if ((rem & (1 << (i + 12))) != 0) {
        rem ^= 0x1f25 << i;
      }
    }
    final int bits = (version << 12) | rem;
    for (int i = 0; i < 18; i++) {
      final bool dark = ((bits >> i) & 1) != 0;
      final int a = size - 11 + (i % 3);
      final int b = i ~/ 3;
      grid[a][b] = dark;
      isFn[a][b] = true;
      grid[b][a] = dark;
      isFn[b][a] = true;
    }
  }

  static void _placeDataBits(
    List<List<bool>> grid,
    List<List<bool>> isFn,
    List<bool> bits,
    int size,
  ) {
    int bitIdx = 0;
    int col = size - 1;
    int dir = -1;
    while (col > 0) {
      if (col == 6) col--;
      int row = dir == -1 ? size - 1 : 0;
      while (row >= 0 && row < size) {
        for (int dx = 0; dx < 2; dx++) {
          final int c = col - dx;
          if (!isFn[row][c]) {
            grid[row][c] = bitIdx < bits.length ? bits[bitIdx++] : false;
          }
        }
        row += dir;
      }
      dir = -dir;
      col -= 2;
    }
  }

  static bool _maskCondition(int mask, int r, int c) {
    return switch (mask) {
      0 => (r + c) % 2 == 0,
      1 => r % 2 == 0,
      2 => c % 3 == 0,
      3 => (r + c) % 3 == 0,
      4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
      5 => ((r * c) % 2) + ((r * c) % 3) == 0,
      6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
      _ => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
    };
  }

  static List<List<bool>> _applyMask(
    List<List<bool>> baseGrid,
    List<List<bool>> isFn,
    int mask,
    int size,
  ) {
    return List<List<bool>>.generate(size, (int r) {
      return List<bool>.generate(size, (int c) {
        final bool v = baseGrid[r][c];
        if (!isFn[r][c] && _maskCondition(mask, r, c)) {
          return !v;
        }
        return v;
      });
    });
  }

  static void _writeFormatInfo(List<List<bool>> grid, int mask, int size) {
    // Error correction level M indicator = 00.
    final int data = mask & 0x7;
    int rem = data << 10;
    for (int i = 4; i >= 0; i--) {
      if ((rem & (1 << (i + 10))) != 0) {
        rem ^= 0x537 << i;
      }
    }
    final int format = ((data << 10) | rem) ^ 0x5412;

    for (int k = 0; k < 15; k++) {
      final bool dark = ((format >> (14 - k)) & 1) != 0;
      // Copy 1: top-left finder perimeter.
      if (k < 6) {
        grid[8][k] = dark;
      } else if (k == 6) {
        grid[8][7] = dark;
      } else if (k == 7) {
        grid[8][8] = dark;
      } else if (k == 8) {
        grid[7][8] = dark;
      } else {
        grid[14 - k][8] = dark;
      }

      // Copy 2: bottom-left and top-right perimeters.
      if (k < 7) {
        grid[size - 1 - k][8] = dark;
      } else {
        grid[8][size - 15 + k] = dark;
      }
    }
  }

  static int _evaluatePenalty(List<List<bool>> grid, int size) {
    int penalty = 0;

    // N1: 5+ consecutive same-colored modules in rows and columns.
    for (int r = 0; r < size; r++) {
      int rowRun = 1;
      int colRun = 1;
      for (int c = 1; c < size; c++) {
        if (grid[r][c] == grid[r][c - 1]) {
          rowRun++;
        } else {
          if (rowRun >= 5) penalty += 3 + (rowRun - 5);
          rowRun = 1;
        }
        if (grid[c][r] == grid[c - 1][r]) {
          colRun++;
        } else {
          if (colRun >= 5) penalty += 3 + (colRun - 5);
          colRun = 1;
        }
      }
      if (rowRun >= 5) penalty += 3 + (rowRun - 5);
      if (colRun >= 5) penalty += 3 + (colRun - 5);
    }

    // N2: 2x2 blocks of identical modules.
    for (int r = 0; r < size - 1; r++) {
      for (int c = 0; c < size - 1; c++) {
        final bool v = grid[r][c];
        if (v == grid[r][c + 1] &&
            v == grid[r + 1][c] &&
            v == grid[r + 1][c + 1]) {
          penalty += 3;
        }
      }
    }

    // N3: 1:1:3:1:1 finder-like patterns preceded or followed by 4 light mods.
    for (int i = 0; i < size; i++) {
      for (int j = 0; j <= size - 11; j++) {
        if (_matchesFinderPenalty(grid, i, j, horizontal: true)) {
          penalty += 40;
        }
        if (_matchesFinderPenalty(grid, j, i, horizontal: false)) {
          penalty += 40;
        }
      }
    }

    // N4: Deviation of dark module proportion from 50%.
    int darkCount = 0;
    for (int r = 0; r < size; r++) {
      for (int c = 0; c < size; c++) {
        if (grid[r][c]) darkCount++;
      }
    }
    final int total = size * size;
    final int k = ((darkCount * 20 - total).abs()) ~/ total;
    penalty += k * 10;

    return penalty;
  }

  static bool _matchesFinderPenalty(
    List<List<bool>> grid,
    int r,
    int c, {
    required bool horizontal,
  }) {
    const List<bool> patA = <bool>[
      true, false, true, true, true, false, true, false, false, false, false,
    ];
    const List<bool> patB = <bool>[
      false, false, false, false, true, false, true, true, true, false, true,
    ];
    bool matchA = true;
    bool matchB = true;
    for (int k = 0; k < 11; k++) {
      final bool v = horizontal ? grid[r][c + k] : grid[r + k][c];
      if (v != patA[k]) matchA = false;
      if (v != patB[k]) matchB = false;
      if (!matchA && !matchB) return false;
    }
    return true;
  }
}
