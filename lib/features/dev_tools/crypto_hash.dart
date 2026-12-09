import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart cryptographic digests and HMAC implementations (MD5, SHA-1,
/// SHA-256, HMAC-SHA256) so Dev Tools works offline with zero extra packages.
abstract final class CryptoHash {
  static String md5Hex(String input) => _hex(md5Bytes(utf8.encode(input)));
  static String sha1Hex(String input) => _hex(sha1Bytes(utf8.encode(input)));
  static String sha256Hex(String input) => _hex(sha256Bytes(utf8.encode(input)));

  static String hmacSha256Hex(String key, String message) {
    final Uint8List keyBytes = _hmacKey(utf8.encode(key), 64, sha256Bytes);
    final Uint8List iPad = Uint8List(64);
    final Uint8List oPad = Uint8List(64);
    for (int i = 0; i < 64; i++) {
      iPad[i] = keyBytes[i] ^ 0x36;
      oPad[i] = keyBytes[i] ^ 0x5c;
    }
    final List<int> msgBytes = utf8.encode(message);
    final Uint8List inner = Uint8List(64 + msgBytes.length)
      ..setAll(0, iPad)
      ..setAll(64, msgBytes);
    final Uint8List innerHash = sha256Bytes(inner);
    final Uint8List outer = Uint8List(64 + innerHash.length)
      ..setAll(0, oPad)
      ..setAll(64, innerHash);
    return _hex(sha256Bytes(outer));
  }

  static Uint8List _hmacKey(
    List<int> key,
    int blockSize,
    Uint8List Function(List<int>) hashFn,
  ) {
    final Uint8List out = Uint8List(blockSize);
    final List<int> src = key.length > blockSize ? hashFn(key) : key;
    out.setRange(0, src.length, src);
    return out;
  }

  static String _hex(Uint8List bytes) {
    final StringBuffer sb = StringBuffer();
    for (final int b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static int _rotr32(int x, int n) =>
      ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

  static int _rotl32(int x, int n) =>
      ((x << n) & 0xffffffff) | ((x & 0xffffffff) >>> (32 - n));

  static Uint8List sha256Bytes(List<int> input) {
    const List<int> k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
      0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
      0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
      0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
      0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
      0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
      0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
      0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
      0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];
    final List<int> h = <int>[
      0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
      0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
    ];

    final int bitLen = input.length * 8;
    final int padLen = ((input.length + 9 + 63) ~/ 64) * 64;
    final Uint8List padded = Uint8List(padLen)..setAll(0, input);
    padded[input.length] = 0x80;
    final ByteData lenView = ByteData.sublistView(padded, padLen - 8);
    lenView.setUint32(0, (bitLen ~/ 0x100000000) & 0xffffffff);
    lenView.setUint32(4, bitLen & 0xffffffff);

    final Uint32List w = Uint32List(64);
    for (int offset = 0; offset < padLen; offset += 64) {
      final ByteData block = ByteData.sublistView(padded, offset, offset + 64);
      for (int i = 0; i < 16; i++) {
        w[i] = block.getUint32(i * 4);
      }
      for (int i = 16; i < 64; i++) {
        final int s0 =
            _rotr32(w[i - 15], 7) ^ _rotr32(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final int s1 =
            _rotr32(w[i - 2], 17) ^ _rotr32(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      int a = h[0], b = h[1], c = h[2], d = h[3];
      int e = h[4], f = h[5], g = h[6], hh = h[7];

      for (int i = 0; i < 64; i++) {
        final int s1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
        final int ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final int temp1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final int s0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
        final int maj = (a & b) ^ (a & c) ^ (b & c);
        final int temp2 = (s0 + maj) & 0xffffffff;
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

    final Uint8List out = Uint8List(32);
    final ByteData outView = ByteData.sublistView(out);
    for (int i = 0; i < 8; i++) {
      outView.setUint32(i * 4, h[i]);
    }
    return out;
  }

  static Uint8List sha1Bytes(List<int> input) {
    final List<int> h = <int>[
      0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0,
    ];
    final int bitLen = input.length * 8;
    final int padLen = ((input.length + 9 + 63) ~/ 64) * 64;
    final Uint8List padded = Uint8List(padLen)..setAll(0, input);
    padded[input.length] = 0x80;
    final ByteData lenView = ByteData.sublistView(padded, padLen - 8);
    lenView.setUint32(0, (bitLen ~/ 0x100000000) & 0xffffffff);
    lenView.setUint32(4, bitLen & 0xffffffff);

    final Uint32List w = Uint32List(80);
    for (int offset = 0; offset < padLen; offset += 64) {
      final ByteData block = ByteData.sublistView(padded, offset, offset + 64);
      for (int i = 0; i < 16; i++) {
        w[i] = block.getUint32(i * 4);
      }
      for (int i = 16; i < 80; i++) {
        w[i] = _rotl32(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
      }

      int a = h[0], b = h[1], c = h[2], d = h[3], e = h[4];
      for (int i = 0; i < 80; i++) {
        final int f;
        final int k;
        if (i < 20) {
          f = (b & c) | ((~b & 0xffffffff) & d);
          k = 0x5a827999;
        } else if (i < 40) {
          f = b ^ c ^ d;
          k = 0x6ed9eba1;
        } else if (i < 60) {
          f = (b & c) | (b & d) | (c & d);
          k = 0x8f1bbcdc;
        } else {
          f = b ^ c ^ d;
          k = 0xca62c1d6;
        }
        final int temp = (_rotl32(a, 5) + f + e + k + w[i]) & 0xffffffff;
        e = d;
        d = c;
        c = _rotl32(b, 30);
        b = a;
        a = temp;
      }
      h[0] = (h[0] + a) & 0xffffffff;
      h[1] = (h[1] + b) & 0xffffffff;
      h[2] = (h[2] + c) & 0xffffffff;
      h[3] = (h[3] + d) & 0xffffffff;
      h[4] = (h[4] + e) & 0xffffffff;
    }

    final Uint8List out = Uint8List(20);
    final ByteData outView = ByteData.sublistView(out);
    for (int i = 0; i < 5; i++) {
      outView.setUint32(i * 4, h[i]);
    }
    return out;
  }

  static Uint8List md5Bytes(List<int> input) {
    const List<int> s = <int>[
      7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
      5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
      4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
      6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
    ];
    const List<int> k = <int>[
      0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a,
      0xa8304613, 0xfd469501, 0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
      0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821, 0xf61e2562, 0xc040b340,
      0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
      0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8,
      0x676f02d9, 0x8d2a4c8a, 0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
      0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70, 0x289b7ec6, 0xeaa127fa,
      0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
      0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92,
      0xffeff47d, 0x85845dd1, 0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
      0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
    ];

    int a0 = 0x67452301;
    int b0 = 0xefcdab89;
    int c0 = 0x98badcfe;
    int d0 = 0x10325476;

    final int bitLen = input.length * 8;
    final int padLen = ((input.length + 9 + 63) ~/ 64) * 64;
    final Uint8List padded = Uint8List(padLen)..setAll(0, input);
    padded[input.length] = 0x80;
    final ByteData lenView = ByteData.sublistView(padded, padLen - 8);
    lenView.setUint32(0, bitLen & 0xffffffff, Endian.little);
    lenView.setUint32(4, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.little);

    final Uint32List m = Uint32List(16);
    for (int offset = 0; offset < padLen; offset += 64) {
      final ByteData block = ByteData.sublistView(padded, offset, offset + 64);
      for (int i = 0; i < 16; i++) {
        m[i] = block.getUint32(i * 4, Endian.little);
      }
      int a = a0, b = b0, c = c0, d = d0;
      for (int i = 0; i < 64; i++) {
        final int f;
        final int g;
        if (i < 16) {
          f = (b & c) | ((~b & 0xffffffff) & d);
          g = i;
        } else if (i < 32) {
          f = (d & b) | ((~d & 0xffffffff) & c);
          g = (5 * i + 1) % 16;
        } else if (i < 48) {
          f = b ^ c ^ d;
          g = (3 * i + 5) % 16;
        } else {
          f = c ^ (b | (~d & 0xffffffff));
          g = (7 * i) % 16;
        }
        final int fSum = (f + a + k[i] + m[g]) & 0xffffffff;
        a = d;
        d = c;
        c = b;
        b = (b + _rotl32(fSum, s[i])) & 0xffffffff;
      }
      a0 = (a0 + a) & 0xffffffff;
      b0 = (b0 + b) & 0xffffffff;
      c0 = (c0 + c) & 0xffffffff;
      d0 = (d0 + d) & 0xffffffff;
    }

    final Uint8List out = Uint8List(16);
    final ByteData outView = ByteData.sublistView(out);
    outView.setUint32(0, a0, Endian.little);
    outView.setUint32(4, b0, Endian.little);
    outView.setUint32(8, c0, Endian.little);
    outView.setUint32(12, d0, Endian.little);
    return out;
  }
}
