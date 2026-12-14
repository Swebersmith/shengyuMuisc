/**
 * Shared types, security validators, platform helpers, and HTTP header builders
 * for 声屿Music Cloudflare Worker (Share Service + Web LX Player).
 */

export interface SharePayload {
  title: string;
  artist: string;
  album: string;
  platform: string; // 'wy' | 'tx' | 'kg' | 'kw' | 'mg'
  songId: string;
  songmid: string;
  albumMid: string;
  hash: string;
  copyrightId: string;
  coverUrl: string;
  audioUrl: string;
  lrc: string;
  tlyric?: string;
  quality: string;
  durationMs: number;
  createdAt: number;
}

export interface OfficialLyricBundle {
  lrc: string;
  tlyric: string;
}

export interface OfficialTrackMeta {
  title: string;
  artist: string;
  album: string;
  albumMid: string;
  coverUrl: string;
  durationMs: number;
  lrc: string;
}

export interface WebTrackQuality {
  type: string;
  size?: string;
  hash?: string;
}

export interface WebTrackItem {
  id: string;
  songmid: string;
  strMediaMid?: string;
  albumMid?: string;
  hash?: string;
  copyrightId?: string;
  lrcUrl?: string;
  title: string;
  artist: string;
  album: string;
  platform: string;
  coverUrl: string;
  artistId?: string;
  albumId?: string;
  durationMs: number;
  interval: string;
  qualitys: WebTrackQuality[];
}

export interface HotSearchItem {
  word: string;
  query: string;
  badge: string;
}

export const DEFAULT_BASE_URL = 'https://symusic.531741.xyz';
export const DEFAULT_REPO_URL = 'https://github.com/Swebersmith/shengyuMuisc';
export const SHARE_TTL_SECONDS = 60 * 60 * 24 * 30; // 30 days
export const MAX_SHARE_BODY_BYTES = 140 * 1024;
export const BASE62 = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

export const DESKTOP_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
export const MOBILE_UA =
  'Mozilla/5.0 (Linux; Android 14; HarmonyOS) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

export const ALLOWED_QUALITIES = new Set<string>([
  '128k', '192k', '320k', 'flac', 'flac24bit', 'hires', 'master', 'atmos', 'atmos_plus',
  'HQ', 'SQ', 'FLAC', 'MP3', '16bit', '24bit',
  'Hi-Res', '无损', '极高', '标准', '母带', '高解析', '常规',
  '128 kbps', '192 kbps', '320 kbps', '标准 128k', '较高 192k', 'HQ 320k',
  '无损 16bit', '母带 24bit'
]);

export const TRUSTED_COVER_HOST_SUFFIXES = [
  '.music.126.net',
  '.126.net',
  '.gtimg.cn',
  '.qq.com',
  '.kugou.com',
  '.kuwo.cn',
  '.migu.cn',
  '.migucloud.com'
];

const IMG_SRC_CSP =
  "img-src 'self' data: https://*.music.126.net https://*.126.net https://y.gtimg.cn https://*.gtimg.cn https://y.qq.com https://*.qq.com https://*.kugou.com https://*.kuwo.cn https://*.migu.cn https://*.migucloud.com";

export function htmlSecurityHeaders(cacheControl: string = 'public, max-age=120'): Record<string, string> {
  return {
    'Content-Type': 'text/html; charset=utf-8',
    'Cache-Control': cacheControl,
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer',
    'Content-Security-Policy': [
      "default-src 'none'",
      "script-src 'unsafe-inline'",
      "style-src 'unsafe-inline'",
      IMG_SRC_CSP,
      "media-src 'self' blob: https: http:",
      "connect-src 'self'",
      "frame-src 'self'",
      "font-src 'self' data:",
      "frame-ancestors 'none'",
      "base-uri 'none'",
      "form-action 'none'"
    ].join('; ')
  };
}

export function lxSandboxSecurityHeaders(): Record<string, string> {
  return {
    'Content-Type': 'text/html; charset=utf-8',
    'Cache-Control': 'public, max-age=300',
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'SAMEORIGIN',
    'Referrer-Policy': 'no-referrer',
    'Content-Security-Policy': [
      "default-src 'none'",
      "script-src 'unsafe-inline' 'unsafe-eval'",
      "connect-src 'self'",
      "frame-ancestors 'self'",
      "base-uri 'none'",
      "form-action 'none'"
    ].join('; ')
  };
}

export function corsHeaders(): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, X-Admin-Password, Authorization'
  };
}

export function jsonResponse(body: unknown, status: number = 200, allowWildcardCors: boolean = true): Response {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff'
  };
  if (allowWildcardCors) {
    Object.assign(headers, corsHeaders());
  }
  return new Response(JSON.stringify(body), { status, headers });
}

export function isSameOriginOrDirect(request: Request, baseUrl: string): boolean {
  const origin = (request.headers.get('origin') || '').trim();
  if (!origin) return true;
  try {
    const reqOrigin = new URL(request.url).origin;
    const baseOrigin = new URL(baseUrl).origin;
    if (origin === reqOrigin || origin === baseOrigin) return true;
    const parsed = new URL(origin);
    if (parsed.hostname === 'localhost' || parsed.hostname === '127.0.0.1') return true;
  } catch {
    return false;
  }
  return false;
}

export function generateShareId(length: number = 8): string {
  const bytes = new Uint8Array(length);
  crypto.getRandomValues(bytes);
  let out = '';
  for (let i = 0; i < length; i++) {
    out += BASE62[bytes[i] % BASE62.length];
  }
  return out;
}

export function normalizePlatform(raw: string): string {
  const s = (raw || '').trim().toLowerCase();
  if (s === 'wy' || s === 'netease') return 'wy';
  if (s === 'tx' || s === 'tencent' || s === 'qq') return 'tx';
  if (s === 'kg' || s === 'kugou') return 'kg';
  if (s === 'kw' || s === 'kuwo') return 'kw';
  if (s === 'mg' || s === 'migu') return 'mg';
  return 'wy';
}

export function platformLabel(plat: string): string {
  switch (normalizePlatform(plat)) {
    case 'tx': return 'QQ音乐';
    case 'kg': return '酷狗音乐';
    case 'kw': return '酷我音乐';
    case 'mg': return '咪咕音乐';
    default: return '网易云音乐';
  }
}

export function platformReferer(plat: string): string {
  switch (normalizePlatform(plat)) {
    case 'tx': return 'https://y.qq.com/';
    case 'kg': return 'https://www.kugou.com/';
    case 'kw': return 'https://www.kuwo.cn/';
    case 'mg': return 'https://music.migu.cn/';
    default: return 'https://music.163.com/';
  }
}

export function decodeHtmlEntities(raw: string): string {
  if (!raw) return '';
  return raw
    .replace(/<[^>]+>/g, '')
    .replace(/&#(\d+);/g, (_m, dec) => {
      const code = Number(dec);
      return Number.isFinite(code) && code > 0 ? String.fromCharCode(code) : _m;
    })
    .replace(/&#x([0-9a-fA-F]+);/g, (_m, hex) => {
      const code = parseInt(hex, 16);
      return Number.isFinite(code) && code > 0 ? String.fromCharCode(code) : _m;
    })
    .replace(/&apos;/g, '\'')
    .replace(/&quot;/g, '"')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&');
}

export function buildOfficialSongUrl(data: SharePayload): string {
  const p = normalizePlatform(data.platform);
  const id = (data.songmid || data.songId || '').trim();
  const q = encodeURIComponent((data.title + ' ' + data.artist).trim());
  if (p === 'wy') {
    return /^\d+$/.test(id)
      ? `https://y.music.163.com/m/song?id=${encodeURIComponent(id)}`
      : `https://y.music.163.com/m/search?s=${q}&type=1`;
  }
  if (p === 'tx') {
    return id
      ? `https://y.qq.com/n/ryqq/songDetail/${encodeURIComponent(id)}`
      : `https://y.qq.com/n/ryqq/search?w=${q}`;
  }
  if (p === 'kg') {
    const hash = (data.hash || '').trim();
    return hash
      ? `https://www.kugou.com/song/#hash=${encodeURIComponent(hash)}`
      : `https://www.kugou.com/yy/html/search.html#searchType=song&searchKeyWord=${q}`;
  }
  if (p === 'kw') {
    return /^\d+$/.test(id)
      ? `https://www.kuwo.cn/play_detail/${encodeURIComponent(id)}`
      : `https://www.kuwo.cn/search/list?key=${q}`;
  }
  if (p === 'mg') {
    const cid = (data.copyrightId || id).trim();
    return cid
      ? `https://music.migu.cn/v3/music/song/${encodeURIComponent(cid)}`
      : `https://music.migu.cn/v3/search?keyword=${q}`;
  }
  return `https://y.music.163.com/m/search?s=${q}&type=1`;
}

export function isSafeExternalHttpUrl(raw: string): boolean {
  const clean = (raw || '').trim();
  if (!clean || clean.length > 2048) return false;
  let parsed: URL;
  try {
    parsed = new URL(clean);
  } catch {
    return false;
  }
  if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') return false;
  const host = parsed.hostname.toLowerCase();
  if (
    !host ||
    host === 'localhost' ||
    host.endsWith('.local') ||
    host.endsWith('.internal') ||
    host.endsWith('.localhost') ||
    host === '0.0.0.0' ||
    host === '[::1]' ||
    host === '::1'
  ) {
    return false;
  }
  const ipv4 = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host);
  if (ipv4) {
    const a = Number(ipv4[1]);
    const b = Number(ipv4[2]);
    if (
      a === 10 ||
      a === 127 ||
      a === 0 ||
      (a === 169 && b === 254) ||
      (a === 172 && b >= 16 && b <= 31) ||
      (a === 192 && b === 168) ||
      (a === 100 && b >= 64 && b <= 127)
    ) {
      return false;
    }
  }
  if (host.includes(':')) return false;
  return true;
}

export function safeHttps(raw: string): string {
  const clean = (raw || '').trim().replace(/^http:\/\//i, 'https://');
  return isSafeExternalHttpUrl(clean) ? clean : '';
}

export function isTrustedCoverUrl(raw: string): string {
  const clean = safeHttps(raw);
  if (!clean) return '';
  try {
    const host = new URL(clean).hostname.toLowerCase();
    for (const suffix of TRUSTED_COVER_HOST_SUFFIXES) {
      if (host === suffix.slice(1) || host.endsWith(suffix)) {
        return clean;
      }
    }
  } catch {
    return '';
  }
  return '';
}

export function isValidTrackId(platform: string, id: string): boolean {
  const p = normalizePlatform(platform);
  const v = (id || '').trim();
  if (!v) return false;
  if (p === 'wy' || p === 'kw') return /^\d{1,16}$/.test(v);
  if (p === 'tx') return /^[A-Za-z0-9]{4,28}$/.test(v);
  if (p === 'kg') return /^[A-Fa-f0-9]{16,64}$/.test(v);
  if (p === 'mg') return /^[A-Za-z0-9]{4,32}$/.test(v);
  return false;
}

export function normalizeQualityBadge(raw: unknown): string {
  const s = clampText(raw, 32);
  return ALLOWED_QUALITIES.has(s) ? s : '';
}

export function isAllowedAudioMime(contentType: string): boolean {
  const ct = (contentType || '').split(';')[0].trim().toLowerCase();
  if (!ct) return true;
  if (ct.startsWith('audio/')) return true;
  return (
    ct === 'application/octet-stream' ||
    ct === 'binary/octet-stream' ||
    ct === 'video/mp4' ||
    ct === 'application/ogg'
  );
}

export function clampText(raw: unknown, maxLen: number): string {
  if (typeof raw !== 'string') return '';
  return raw.replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '').trim().slice(0, maxLen);
}

export function escapeHtml(s: string): string {
  return s
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export function safeEmbedJson(obj: unknown): string {
  return JSON.stringify(obj)
    .replace(/</g, '\\u003c')
    .replace(/>/g, '\\u003e')
    .replace(/&/g, '\\u0026')
    .replace(/\u2028/g, '\\u2028')
    .replace(/\u2029/g, '\\u2029');
}

export function bytesToBase64(bytes: Uint8Array): string {
  let bin = '';
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    bin += String.fromCharCode(...bytes.subarray(i, Math.min(i + chunk, bytes.length)));
  }
  return btoa(bin);
}

export function base64ToBytes(b64: string): Uint8Array {
  const clean = (b64 || '').replace(/[^A-Za-z0-9+/=]/g, '');
  if (!clean) return new Uint8Array(0);
  const bin = atob(clean);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

export function bytesToBase64Url(bytes: Uint8Array): string {
  return bytesToBase64(bytes).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

export function base64UrlToBytes(b64u: string): Uint8Array {
  const pad = b64u.length % 4 === 0 ? '' : '='.repeat(4 - (b64u.length % 4));
  return base64ToBytes(b64u.replace(/-/g, '+').replace(/_/g, '/') + pad);
}
