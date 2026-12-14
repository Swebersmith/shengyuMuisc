/**
 * Isolated Same-Origin Browser Sandbox (/lx-sandbox) for LX Music Custom Sources.
 * Ported from HarmonyOS entry/src/main/resources/rawfile/lx_sandbox.html.
 *
 * Security model:
 *   - Only route in the entire Worker whose CSP allows `'unsafe-eval'` (required to run user LX scripts).
 *   - Strict `frame-ancestors 'self'` and `X-Frame-Options: SAMEORIGIN`.
 *   - Strict `connect-src 'self'` — all `lx.request` calls go through `/api/lx/http` SSRF-safe bridge.
 *   - All postMessage IPC strictly checks `event.origin === window.location.origin`.
 */

export function renderLxSandboxHtml(): string {
  return `<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8" />
<title>SoundIsle Web LX Sandbox</title>
</head>
<body>
<script>
(function () {
  'use strict';

  var ORIGIN = window.location.origin;
  var textEncoder = new TextEncoder();
  var textDecoder = new TextDecoder('utf-8');

  function bytesToBase64(bytes) {
    var u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    var bin = '';
    var chunk = 0x8000;
    for (var i = 0; i < u8.length; i += chunk) {
      bin += String.fromCharCode.apply(null, u8.subarray(i, Math.min(i + chunk, u8.length)));
    }
    return btoa(bin);
  }

  function base64ToBytes(b64) {
    var clean = String(b64 || '').replace(/[^A-Za-z0-9+/=]/g, '');
    if (!clean) return new Uint8Array(0);
    var bin = atob(clean);
    var out = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }

  function hexToBytes(hex) {
    var clean = String(hex || '').replace(/[^0-9a-fA-F]/g, '');
    var len = Math.floor(clean.length / 2);
    var out = new Uint8Array(len);
    for (var i = 0; i < len; i++) {
      out[i] = parseInt(clean.substr(i * 2, 2), 16);
    }
    return out;
  }

  function bytesToHex(bytes) {
    var u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    var hex = '';
    for (var i = 0; i < u8.length; i++) {
      var h = u8[i].toString(16);
      hex += h.length === 1 ? '0' + h : h;
    }
    return hex;
  }

  function latin1ToBytes(str) {
    var s = String(str || '');
    var out = new Uint8Array(s.length);
    for (var i = 0; i < s.length; i++) out[i] = s.charCodeAt(i) & 0xff;
    return out;
  }

  function bytesToLatin1(bytes) {
    var u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    var out = '';
    for (var i = 0; i < u8.length; i++) out += String.fromCharCode(u8[i]);
    return out;
  }

  // ==================== Node-compatible Buffer Shim ====================
  function wrapBuffer(u8) {
    var buf = u8 instanceof Uint8Array ? u8 : new Uint8Array(u8 || 0);
    if (!buf.__isLxBuffer) {
      Object.defineProperty(buf, '__isLxBuffer', { value: true, enumerable: false });
      Object.defineProperty(buf, 'toString', {
        value: function (encoding) {
          var enc = String(encoding || 'utf8').toLowerCase();
          if (enc === 'hex') return bytesToHex(this);
          if (enc === 'base64') return bytesToBase64(this);
          if (enc === 'latin1' || enc === 'binary') return bytesToLatin1(this);
          return textDecoder.decode(this);
        },
        enumerable: false,
        configurable: true
      });
    }
    return buf;
  }

  function bufferFrom(input, encoding) {
    if (input instanceof Uint8Array) return wrapBuffer(new Uint8Array(input));
    if (input instanceof ArrayBuffer) return wrapBuffer(new Uint8Array(input));
    if (Array.isArray(input)) return wrapBuffer(new Uint8Array(input));
    if (typeof input === 'string') {
      var enc = String(encoding || 'utf8').toLowerCase();
      if (enc === 'hex') return wrapBuffer(hexToBytes(input));
      if (enc === 'base64') return wrapBuffer(base64ToBytes(input));
      if (enc === 'latin1' || enc === 'binary') return wrapBuffer(latin1ToBytes(input));
      return wrapBuffer(textEncoder.encode(input));
    }
    return wrapBuffer(new Uint8Array(0));
  }

  function bufToString(buf, encoding) {
    return wrapBuffer(buf instanceof Uint8Array ? buf : bufferFrom(buf)).toString(encoding || 'utf8');
  }

  var BufferShim = {
    from: bufferFrom,
    alloc: function (size, fill) {
      var u8 = new Uint8Array(Math.max(0, Number(size) || 0));
      if (typeof fill === 'number') u8.fill(fill & 0xff);
      return wrapBuffer(u8);
    },
    allocUnsafe: function (size) {
      return wrapBuffer(new Uint8Array(Math.max(0, Number(size) || 0)));
    },
    isBuffer: function (obj) {
      return Boolean(obj && (obj.__isLxBuffer || obj instanceof Uint8Array));
    },
    concat: function (list, totalLength) {
      var arr = Array.isArray(list) ? list : [];
      var len = totalLength;
      if (typeof len !== 'number') {
        len = 0;
        for (var i = 0; i < arr.length; i++) len += arr[i].length;
      }
      var out = new Uint8Array(len);
      var offset = 0;
      for (var j = 0; j < arr.length; j++) {
        var part = arr[j] instanceof Uint8Array ? arr[j] : bufferFrom(arr[j]);
        var copyLen = Math.min(part.length, len - offset);
        if (copyLen > 0) {
          out.set(part.subarray(0, copyLen), offset);
          offset += copyLen;
        }
      }
      return wrapBuffer(out);
    },
    byteLength: function (str, encoding) {
      return bufferFrom(str, encoding).length;
    }
  };
  globalThis.Buffer = BufferShim;

  // ==================== Synchronous RFC 1321 MD5 ====================
  var MD5_K = new Uint32Array([
    0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
    0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
    0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
    0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
    0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
    0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
    0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
    0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
  ]);
  var MD5_S = [
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
  ];

  function md5Hex(input) {
    var msg = input instanceof Uint8Array ? input : textEncoder.encode(String(input || ''));
    var origBitLen = msg.length * 8;
    var paddedLen = (((msg.length + 8) >> 6) + 1) << 6;
    var padded = new Uint8Array(paddedLen);
    padded.set(msg);
    padded[msg.length] = 0x80;
    var dv = new DataView(padded.buffer);
    dv.setUint32(paddedLen - 8, origBitLen >>> 0, true);
    dv.setUint32(paddedLen - 4, Math.floor(origBitLen / 4294967296) >>> 0, true);

    var a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
    var M = new Uint32Array(16);
    for (var offset = 0; offset < paddedLen; offset += 64) {
      for (var i = 0; i < 16; i++) M[i] = dv.getUint32(offset + i * 4, true);
      var A = a0, B = b0, C = c0, D = d0;
      for (var r = 0; r < 64; r++) {
        var F, g;
        if (r < 16) { F = (B & C) | ((~B) & D); g = r; }
        else if (r < 32) { F = (D & B) | ((~D) & C); g = (5 * r + 1) % 16; }
        else if (r < 48) { F = B ^ C ^ D; g = (3 * r + 5) % 16; }
        else { F = C ^ (B | (~D)); g = (7 * r) % 16; }
        var sum = (F + A + MD5_K[r] + M[g]) >>> 0;
        var s = MD5_S[r];
        A = D; D = C; C = B;
        B = (B + ((sum << s) | (sum >>> (32 - s)))) >>> 0;
      }
      a0 = (a0 + A) >>> 0; b0 = (b0 + B) >>> 0; c0 = (c0 + C) >>> 0; d0 = (d0 + D) >>> 0;
    }
    var out = new Uint8Array(16);
    var odv = new DataView(out.buffer);
    odv.setUint32(0, a0, true); odv.setUint32(4, b0, true);
    odv.setUint32(8, c0, true); odv.setUint32(12, d0, true);
    return bytesToHex(out);
  }

  // ==================== Synchronous FIPS-197 AES (128/192/256 CBC & ECB) ====================
  var SBOX = new Uint8Array([
    0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76,
    0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0,
    0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15,
    0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75,
    0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84,
    0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf,
    0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8,
    0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2,
    0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73,
    0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb,
    0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79,
    0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08,
    0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a,
    0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e,
    0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf,
    0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16
  ]);
  var RCON = new Uint8Array([0x00,0x01,0x02,0x04,0x08,0x10,0x20,0x40,0x80,0x1b,0x36]);

  function xtime(a) { return ((a << 1) ^ (((a >> 7) & 1) * 0x1b)) & 0xff; }

  function aesExpandKey(key) {
    var nk = key.length >> 2;
    var nr = nk + 6;
    var w = new Uint8Array(16 * (nr + 1));
    w.set(key);
    var temp = new Uint8Array(4);
    for (var i = nk; i < 4 * (nr + 1); i++) {
      var prev = (i - 1) * 4;
      temp[0] = w[prev]; temp[1] = w[prev + 1]; temp[2] = w[prev + 2]; temp[3] = w[prev + 3];
      if (i % nk === 0) {
        var t = temp[0];
        temp[0] = SBOX[temp[1]] ^ RCON[i / nk];
        temp[1] = SBOX[temp[2]];
        temp[2] = SBOX[temp[3]];
        temp[3] = SBOX[t];
      } else if (nk > 6 && i % nk === 4) {
        temp[0] = SBOX[temp[0]]; temp[1] = SBOX[temp[1]];
        temp[2] = SBOX[temp[2]]; temp[3] = SBOX[temp[3]];
      }
      var back = (i - nk) * 4;
      var cur = i * 4;
      w[cur] = w[back] ^ temp[0];
      w[cur + 1] = w[back + 1] ^ temp[1];
      w[cur + 2] = w[back + 2] ^ temp[2];
      w[cur + 3] = w[back + 3] ^ temp[3];
    }
    return { w: w, nr: nr };
  }

  function aesEncryptBlock(block, expanded) {
    var s = new Uint8Array(block);
    var w = expanded.w;
    var nr = expanded.nr;
    for (var i = 0; i < 16; i++) s[i] ^= w[i];
    for (var round = 1; round <= nr; round++) {
      for (var k = 0; k < 16; k++) s[k] = SBOX[s[k]];
      var t = s[1]; s[1] = s[5]; s[5] = s[9]; s[9] = s[13]; s[13] = t;
      t = s[2]; s[2] = s[10]; s[10] = t; t = s[6]; s[6] = s[14]; s[14] = t;
      t = s[15]; s[15] = s[11]; s[11] = s[7]; s[7] = s[3]; s[3] = t;
      if (round < nr) {
        for (var c = 0; c < 4; c++) {
          var idx = c * 4;
          var a0 = s[idx], a1 = s[idx + 1], a2 = s[idx + 2], a3 = s[idx + 3];
          var xr = a0 ^ a1 ^ a2 ^ a3;
          s[idx] ^= xr ^ xtime(a0 ^ a1);
          s[idx + 1] ^= xr ^ xtime(a1 ^ a2);
          s[idx + 2] ^= xr ^ xtime(a2 ^ a3);
          s[idx + 3] ^= xr ^ xtime(a3 ^ a0);
        }
      }
      var rk = round * 16;
      for (var j = 0; j < 16; j++) s[j] ^= w[rk + j];
    }
    return s;
  }

  function aesEncrypt(buffer, mode, key, iv) {
    var data = bufferFrom(buffer);
    var m = String(mode || 'aes-128-cbc').toLowerCase();
    var isEcb = m.indexOf('ecb') >= 0;
    var targetKeyLen = m.indexOf('256') >= 0 ? 32 : (m.indexOf('192') >= 0 ? 24 : 16);
    var rawKey = bufferFrom(key);
    var keyBytes = new Uint8Array(targetKeyLen);
    keyBytes.set(rawKey.subarray(0, Math.min(rawKey.length, targetKeyLen)));
    var ivBytes = new Uint8Array(16);
    if (!isEcb && iv) {
      var rawIv = bufferFrom(iv);
      ivBytes.set(rawIv.subarray(0, Math.min(rawIv.length, 16)));
    }
    var padLen = 16 - (data.length % 16);
    var padded = new Uint8Array(data.length + padLen);
    padded.set(data);
    for (var p = data.length; p < padded.length; p++) padded[p] = padLen;
    var expanded = aesExpandKey(keyBytes);
    var out = new Uint8Array(padded.length);
    var prev = ivBytes;
    for (var off = 0; off < padded.length; off += 16) {
      var blk = new Uint8Array(16);
      for (var b = 0; b < 16; b++) blk[b] = isEcb ? padded[off + b] : (padded[off + b] ^ prev[b]);
      var enc = aesEncryptBlock(blk, expanded);
      out.set(enc, off);
      prev = enc;
    }
    return wrapBuffer(out);
  }

  // ==================== Synchronous BigInt RSA ====================
  function readDerLength(der, pos) {
    var first = der[pos++];
    if ((first & 0x80) === 0) return { len: first, pos: pos };
    var count = first & 0x7f;
    var len = 0;
    for (var i = 0; i < count; i++) len = (len << 8) | der[pos++];
    return { len: len, pos: pos };
  }

  function parseRsaPublicKeyPem(pem) {
    var b64 = String(pem || '').replace(/-----[^-]+-----/g, '').replace(/\\s+/g, '');
    var der = base64ToBytes(b64);
    var pos = 0;
    if (der[pos++] !== 0x30) throw new Error('Invalid RSA PEM');
    pos = readDerLength(der, pos).pos;
    if (der[pos] === 0x30) {
      pos++;
      var alg = readDerLength(der, pos);
      pos = alg.pos + alg.len;
      if (der[pos++] !== 0x03) throw new Error('Invalid SPKI BIT STRING');
      pos = readDerLength(der, pos).pos;
      pos++;
      if (der[pos++] !== 0x30) throw new Error('Invalid inner RSA SEQUENCE');
      pos = readDerLength(der, pos).pos;
    }
    if (der[pos++] !== 0x02) throw new Error('Invalid RSA modulus');
    var modLen = readDerLength(der, pos);
    var modBytes = der.subarray(modLen.pos, modLen.pos + modLen.len);
    pos = modLen.pos + modLen.len;
    if (der[pos++] !== 0x02) throw new Error('Invalid RSA exponent');
    var expLen = readDerLength(der, pos);
    var expBytes = der.subarray(expLen.pos, expLen.pos + expLen.len);
    var startMod = modBytes[0] === 0 ? 1 : 0;
    var k = modBytes.length - startMod;
    var n = BigInt('0x' + bytesToHex(modBytes.subarray(startMod)));
    var e = BigInt('0x' + bytesToHex(expBytes));
    return { n: n, e: e, k: k };
  }

  function modPow(base, exp, mod) {
    var result = 1n;
    var b = base % mod;
    var e = exp;
    while (e > 0n) {
      if ((e & 1n) === 1n) result = (result * b) % mod;
      e >>= 1n;
      b = (b * b) % mod;
    }
    return result;
  }

  function rsaEncrypt(buffer, key) {
    var pub = parseRsaPublicKeyPem(key);
    var raw = bufferFrom(buffer);
    var padded = new Uint8Array(pub.k);
    if (raw.length >= pub.k) {
      padded.set(raw.subarray(raw.length - pub.k));
    } else {
      padded.set(raw, pub.k - raw.length);
    }
    var mHex = bytesToHex(padded);
    var m = mHex ? BigInt('0x' + mHex) : 0n;
    var c = modPow(m, pub.e, pub.n);
    var cHex = c.toString(16);
    if (cHex.length % 2 === 1) cHex = '0' + cHex;
    while (cHex.length < pub.k * 2) cHex = '00' + cHex;
    return wrapBuffer(hexToBytes(cHex));
  }

  // ==================== Promise Zlib (inflate / deflate) ====================
  function streamTransform(buf, format, compress) {
    var input = bufferFrom(buf);
    var Ctor = compress ? globalThis.CompressionStream : globalThis.DecompressionStream;
    if (typeof Ctor !== 'function') {
      return Promise.reject(new Error('zlib stream API unavailable'));
    }
    var ds = new Ctor(format);
    var writer = ds.writable.getWriter();
    writer.write(input);
    writer.close();
    return new Response(ds.readable).arrayBuffer().then(function (ab) {
      return wrapBuffer(new Uint8Array(ab));
    });
  }

  var lxUtils = {
    buffer: {
      from: bufferFrom,
      bufToString: bufToString
    },
    crypto: {
      aesEncrypt: aesEncrypt,
      rsaEncrypt: rsaEncrypt,
      randomBytes: function (size) {
        var u8 = new Uint8Array(Math.max(0, Number(size) || 0));
        crypto.getRandomValues(u8);
        return wrapBuffer(u8);
      },
      md5: md5Hex
    },
    zlib: {
      inflate: function (buf) {
        return streamTransform(buf, 'deflate', false).catch(function () {
          return streamTransform(buf, 'deflate-raw', false);
        });
      },
      deflate: function (buf) {
        return streamTransform(buf, 'deflate', true);
      }
    }
  };

  // ==================== Same-Origin Worker Bridge for lx.request ====================
  function encodeUrlForm(obj) {
    var pairs = [];
    for (var k in obj) {
      if (Object.prototype.hasOwnProperty.call(obj, k)) {
        pairs.push(encodeURIComponent(k) + '=' + encodeURIComponent(String(obj[k] == null ? '' : obj[k])));
      }
    }
    return pairs.join('&');
  }

  function buildMultipart(obj) {
    var boundary = '----SoundIsleLx' + Date.now().toString(16) + Math.random().toString(16).slice(2, 8);
    var lines = [];
    for (var k in obj) {
      if (Object.prototype.hasOwnProperty.call(obj, k)) {
        lines.push('--' + boundary);
        lines.push('Content-Disposition: form-data; name="' + String(k).replace(/"/g, '\\\\"') + '"');
        lines.push('');
        lines.push(String(obj[k] == null ? '' : obj[k]));
      }
    }
    lines.push('--' + boundary + '--');
    lines.push('');
    return { boundary: boundary, body: lines.join('\\r\\n') };
  }

  function lxRequest(targetUrl, optionsOrCb, maybeCb) {
    var options = typeof optionsOrCb === 'function' ? {} : (optionsOrCb || {});
    var callback = typeof optionsOrCb === 'function' ? optionsOrCb : maybeCb;
    if (typeof callback !== 'function') callback = function () {};

    var aborted = false;
    var controller = typeof AbortController !== 'undefined' ? new AbortController() : null;
    var headers = {};
    if (options.headers && typeof options.headers === 'object') {
      for (var hk in options.headers) {
        if (Object.prototype.hasOwnProperty.call(options.headers, hk) && options.headers[hk] !== undefined) {
          headers[hk] = String(options.headers[hk]);
        }
      }
    }
    var method = String(options.method || 'GET').toUpperCase();
    var bodyStr = '';
    var hasBody = false;
    if (options.body !== undefined && options.body !== null) {
      hasBody = true;
      if (typeof options.body === 'string') {
        bodyStr = options.body;
      } else if (options.body instanceof Uint8Array) {
        bodyStr = bufToString(options.body, 'utf8');
      } else {
        bodyStr = JSON.stringify(options.body);
        if (!headers['Content-Type'] && !headers['content-type']) {
          headers['Content-Type'] = 'application/json';
        }
      }
    } else if (options.form && typeof options.form === 'object') {
      hasBody = true;
      bodyStr = encodeUrlForm(options.form);
      if (!headers['Content-Type'] && !headers['content-type']) {
        headers['Content-Type'] = 'application/x-www-form-urlencoded';
      }
    } else if (options.formData && typeof options.formData === 'object') {
      hasBody = true;
      var mp = buildMultipart(options.formData);
      bodyStr = mp.body;
      headers['Content-Type'] = 'multipart/form-data; boundary=' + mp.boundary;
    }

    var payload = {
      url: String(targetUrl || ''),
      method: method,
      timeout: Math.max(3000, Math.min(20000, Number(options.timeout) || 15000)),
      headers: headers,
      body: bodyStr,
      hasBody: hasBody
    };

    fetch('/api/lx/http', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
      signal: controller ? controller.signal : undefined
    })
      .then(function (r) { return r.json(); })
      .then(function (data) {
        if (aborted) return;
        if (!data || data.ok === false || data.error) {
          callback(new Error((data && data.error) || 'LX HTTP request failed'), null, null);
          return;
        }
        var rawBytes = base64ToBytes(data.bodyBase64 || '');
        var rawText = textDecoder.decode(rawBytes);
        var parsedBody = rawText;
        var trimmed = rawText.trim();
        if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
            (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
          try { parsedBody = JSON.parse(trimmed); } catch (_) { parsedBody = rawText; }
        }
        var lowerHeaders = {};
        if (data.headers && typeof data.headers === 'object') {
          for (var k in data.headers) {
            if (Object.prototype.hasOwnProperty.call(data.headers, k)) {
              lowerHeaders[String(k).toLowerCase()] = data.headers[k];
            }
          }
        }
        var resp = {
          statusCode: Number(data.statusCode) || 0,
          statusMessage: String(data.statusMessage || ''),
          headers: lowerHeaders,
          body: parsedBody,
          raw: wrapBuffer(rawBytes)
        };
        callback(null, resp, parsedBody);
      })
      .catch(function (err) {
        if (aborted) return;
        callback(err instanceof Error ? err : new Error(String(err || 'Network error')), null, null);
      });

    return function cancelRequest() {
      aborted = true;
      if (controller) {
        try { controller.abort(); } catch (_) {}
      }
    };
  }

  // ==================== LX Event Bus & postMessage IPC ====================
  var EVENT_NAMES = {
    inited: 'inited',
    request: 'request',
    updateAlert: 'updateAlert'
  };

  var requestHandler = null;
  var activeLoadId = 0;

  function postParent(msg) {
    if (window.parent && window.parent !== window) {
      window.parent.postMessage(msg, ORIGIN);
    }
  }

  var lxApi = {
    EVENT_NAMES: EVENT_NAMES,
    version: '2.0.0',
    env: 'desktop',
    currentScriptInfo: {
      name: '',
      description: '',
      version: '',
      author: '',
      homepage: '',
      rawScript: ''
    },
    request: lxRequest,
    utils: lxUtils,
    on: function (eventName, handler) {
      if (eventName === EVENT_NAMES.request && typeof handler === 'function') {
        requestHandler = handler;
      }
    },
    send: function (eventName, data) {
      return new Promise(function (resolve) {
        if (eventName === EVENT_NAMES.inited) {
          postParent({ type: 'lx:inited', loadId: activeLoadId, data: data || {} });
        } else if (eventName === EVENT_NAMES.updateAlert) {
          postParent({ type: 'lx:updateAlert', loadId: activeLoadId, data: data || {} });
        }
        resolve();
      });
    }
  };

  globalThis.lx = lxApi;
  window.lx = lxApi;

  window.addEventListener('message', function (ev) {
    if (ev.origin !== ORIGIN) return;
    var msg = ev.data;
    if (!msg || typeof msg !== 'object') return;

    if (msg.type === 'lx:load') {
      activeLoadId = Number(msg.loadId) || 0;
      requestHandler = null;
      try {
        var meta = msg.meta || {};
        var code = String(msg.code || '');
        lxApi.currentScriptInfo = {
          name: String(meta.name || ''),
          description: String(meta.description || ''),
          version: String(meta.version || ''),
          author: String(meta.author || ''),
          homepage: String(meta.homepage || ''),
          rawScript: code
        };
        var runner = new Function('lx', 'Buffer', code);
        var ret = runner.call(globalThis, lxApi, BufferShim);
        if (ret && typeof ret.catch === 'function') {
          ret.catch(function (err) {
            postParent({
              type: 'lx:inited',
              loadId: activeLoadId,
              data: { status: false, message: (err && err.message) ? err.message : String(err || '脚本初始化异常') }
            });
          });
        }
      } catch (err) {
        postParent({
          type: 'lx:inited',
          loadId: activeLoadId,
          data: { status: false, message: (err && err.message) ? err.message : String(err || '脚本执行异常') }
        });
      }
      return;
    }

    if (msg.type === 'lx:invoke') {
      var callId = msg.callId;
      if (typeof requestHandler !== 'function') {
        postParent({ type: 'lx:result', callId: callId, ok: false, error: '当前 LX 音源未注册 request 处理函数' });
        return;
      }
      try {
        Promise.resolve()
          .then(function () {
            return requestHandler({
              source: msg.source,
              action: msg.action,
              info: msg.info
            });
          })
          .then(function (result) {
            postParent({ type: 'lx:result', callId: callId, ok: true, data: result === undefined ? null : result });
          })
          .catch(function (err) {
            postParent({
              type: 'lx:result',
              callId: callId,
              ok: false,
              error: (err && err.message) ? err.message : String(err || '音源解析失败')
            });
          });
      } catch (err) {
        postParent({
          type: 'lx:result',
          callId: callId,
          ok: false,
          error: (err && err.message) ? err.message : String(err || '音源调用异常')
        });
      }
    }
  });

  postParent({ type: 'lx:ready' });
})();
</script>
</body>
</html>`;
}
