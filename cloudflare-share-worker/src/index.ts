/**
 * 声屿Music — Cloudflare Workers 歌曲分享页服务
 * Domain: https://symusic.531741.xyz
 *
 * Security-hardened routes (zero reflected query parameters, strict CSP & official metadata verification):
 *   GET       /                       Branded landing page
 *   GET       /api/health             Health & KV binding status
 *   POST      /api/share              Create a verified share short link (/s/:id via SHARE_KV, or /m/:p/:id fallback)
 *   GET       /s/:id                  Render interactive share player from KV record
 *   GET       /m/:platform/:id        Render verified stateless share player (zero query params)
 *   GET       /play                   Legacy stateless route (strictly ignores untrusted text/image query params)
 *   GET/HEAD  /api/audio/:id          SSRF-safe & MIME-verified streaming audio proxy for KV records
 *   GET/HEAD  /api/stream/:plat/:id   SSRF-safe & MIME-verified streaming audio proxy for stateless records
 */

interface SharePayload {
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

interface OfficialLyricBundle {
  lrc: string;
  tlyric: string;
}

interface OfficialTrackMeta {
  title: string;
  artist: string;
  album: string;
  albumMid: string;
  coverUrl: string;
  durationMs: number;
  lrc: string;
}

const DEFAULT_BASE_URL = 'https://symusic.531741.xyz';
const DEFAULT_REPO_URL = 'https://github.com/Swebersmith/shengyuMuisc';
const SHARE_TTL_SECONDS = 60 * 60 * 24 * 30; // 30 days
const MAX_SHARE_BODY_BYTES = 140 * 1024;
const BASE62 = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

const ALLOWED_QUALITIES = new Set<string>([
  '128k', '192k', '320k', 'HQ', 'SQ', 'FLAC', 'MP3', '16bit', '24bit',
  'Hi-Res', '无损', '极高', '标准', '母带', '高解析', '常规',
  '128 kbps', '192 kbps', '320 kbps', '标准 128k', '较高 192k', 'HQ 320k',
  '无损 16bit', '母带 24bit'
]);

const TRUSTED_COVER_HOST_SUFFIXES = [
  '.music.126.net',
  '.126.net',
  '.gtimg.cn',
  '.qq.com',
  '.kugou.com',
  '.kuwo.cn',
  '.migu.cn',
  '.migucloud.com'
];

function htmlSecurityHeaders(cacheControl: string = 'public, max-age=120'): Record<string, string> {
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
      "img-src 'self' data: https://*.music.126.net https://*.126.net https://y.gtimg.cn https://*.gtimg.cn https://y.qq.com https://*.qq.com https://*.kugou.com https://*.kuwo.cn https://*.migu.cn https://*.migucloud.com",
      "media-src 'self' https: http:",
      "connect-src 'self'",
      "font-src 'self' data:",
      "frame-ancestors 'none'",
      "base-uri 'none'",
      "form-action 'none'"
    ].join('; ')
  };
}

function corsHeaders(): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type'
  };
}

function jsonResponse(body: unknown, status: number = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      ...corsHeaders()
    }
  });
}

function generateShareId(length: number = 8): string {
  const bytes = new Uint8Array(length);
  crypto.getRandomValues(bytes);
  let out = '';
  for (let i = 0; i < length; i++) {
    out += BASE62[bytes[i] % BASE62.length];
  }
  return out;
}

function normalizePlatform(raw: string): string {
  const s = (raw || '').trim().toLowerCase();
  if (s === 'wy' || s === 'netease') return 'wy';
  if (s === 'tx' || s === 'tencent' || s === 'qq') return 'tx';
  if (s === 'kg' || s === 'kugou') return 'kg';
  if (s === 'kw' || s === 'kuwo') return 'kw';
  if (s === 'mg' || s === 'migu') return 'mg';
  return 'wy';
}

function platformLabel(plat: string): string {
  switch (normalizePlatform(plat)) {
    case 'tx': return 'QQ音乐';
    case 'kg': return '酷狗音乐';
    case 'kw': return '酷我音乐';
    case 'mg': return '咪咕音乐';
    default: return '网易云音乐';
  }
}

function platformReferer(plat: string): string {
  switch (normalizePlatform(plat)) {
    case 'tx': return 'https://y.qq.com/';
    case 'kg': return 'https://www.kugou.com/';
    case 'kw': return 'https://www.kuwo.cn/';
    case 'mg': return 'https://music.migu.cn/';
    default: return 'https://music.163.com/';
  }
}

function decodeHtmlEntities(raw: string): string {
  if (!raw) return '';
  return raw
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

function buildOfficialSongUrl(data: SharePayload): string {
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

function isSafeExternalHttpUrl(raw: string): boolean {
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

function safeHttps(raw: string): string {
  const clean = (raw || '').trim().replace(/^http:\/\//i, 'https://');
  return isSafeExternalHttpUrl(clean) ? clean : '';
}

function isTrustedCoverUrl(raw: string): string {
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

function isValidTrackId(platform: string, id: string): boolean {
  const p = normalizePlatform(platform);
  const v = (id || '').trim();
  if (!v) return false;
  if (p === 'wy' || p === 'kw') return /^\d{1,16}$/.test(v);
  if (p === 'tx') return /^[A-Za-z0-9]{4,28}$/.test(v);
  if (p === 'kg') return /^[A-Fa-f0-9]{16,64}$/.test(v);
  if (p === 'mg') return /^[A-Za-z0-9]{4,32}$/.test(v);
  return false;
}

function normalizeQualityBadge(raw: unknown): string {
  const s = clampText(raw, 32);
  return ALLOWED_QUALITIES.has(s) ? s : '';
}

function isAllowedAudioMime(contentType: string): boolean {
  const ct = (contentType || '').split(';')[0].trim().toLowerCase();
  if (!ct) return true;
  if (ct.startsWith('audio/')) return true;
  return ct === 'application/octet-stream' || ct === 'binary/octet-stream' || ct === 'video/mp4';
}

function clampText(raw: unknown, maxLen: number): string {
  if (typeof raw !== 'string') return '';
  return raw.replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '').trim().slice(0, maxLen);
}

async function fetchOfficialTrackMeta(platform: string, trackId: string): Promise<OfficialTrackMeta | null> {
  const p = normalizePlatform(platform);
  const id = (trackId || '').trim();
  if (!isValidTrackId(p, id)) return null;
  try {
    if (p === 'wy') {
      const resp = await fetch(
        `https://music.163.com/api/song/detail/?id=${encodeURIComponent(id)}&ids=%5B${encodeURIComponent(id)}%5D`,
        {
          headers: {
            'Referer': 'https://music.163.com/',
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36'
          }
        }
      );
      if (!resp.ok) return null;
      const j = (await resp.json()) as {
        songs?: Array<{
          name?: string;
          duration?: number;
          artists?: Array<{ name?: string }>;
          album?: { name?: string; picUrl?: string };
        }>;
      };
      const song = j?.songs?.[0];
      if (!song?.name) return null;
      const artist = (song.artists || []).map((a) => (a.name || '').trim()).filter(Boolean).join(' / ');
      return {
        title: clampText(song.name, 160),
        artist: clampText(artist, 160),
        album: clampText(song.album?.name || '', 160),
        albumMid: '',
        coverUrl: isTrustedCoverUrl(song.album?.picUrl || ''),
        durationMs: Math.max(0, Number(song.duration || 0) || 0),
        lrc: ''
      };
    }
    if (p === 'tx') {
      const resp = await fetch('https://u.y.qq.com/cgi-bin/musicu.fcg', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Referer': 'https://y.qq.com/',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36'
        },
        body: JSON.stringify({
          comm: { ct: 24, cv: 0 },
          songinfo: {
            method: 'get_song_detail_yqq',
            param: { song_type: 0, song_mid: id, song_id: 0 },
            module: 'music.pf_song_detail_svr'
          }
        })
      });
      if (!resp.ok) return null;
      const j = (await resp.json()) as {
        songinfo?: {
          data?: {
            track_info?: {
              name?: string;
              interval?: number;
              singer?: Array<{ name?: string }>;
              album?: { name?: string; mid?: string };
            };
          };
        };
      };
      const ti = j?.songinfo?.data?.track_info;
      if (!ti?.name) return null;
      const artist = (ti.singer || []).map((s) => (s.name || '').trim()).filter(Boolean).join(' / ');
      const albumMid = clampText(ti.album?.mid || '', 64);
      const coverUrl = albumMid
        ? `https://y.gtimg.cn/music/photo_new/T002R500x500M000${encodeURIComponent(albumMid)}.jpg`
        : '';
      return {
        title: clampText(ti.name, 160),
        artist: clampText(artist, 160),
        album: clampText(ti.album?.name || '', 160),
        albumMid,
        coverUrl: isTrustedCoverUrl(coverUrl),
        durationMs: Math.max(0, (Number(ti.interval || 0) || 0) * 1000),
        lrc: ''
      };
    }
    if (p === 'kw') {
      const resp = await fetch(
        `https://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=${encodeURIComponent(id)}`,
        { headers: { 'Referer': 'https://m.kuwo.cn/' } }
      );
      if (!resp.ok) return null;
      const j = (await resp.json()) as {
        data?: {
          songinfo?: { songName?: string; artist?: string; album?: string; pic?: string; duration?: string };
          lrclist?: Array<{ time?: string; lineLyric?: string }>;
        };
      };
      const si = j?.data?.songinfo;
      if (!si?.songName) return null;
      const rows = j?.data?.lrclist ?? [];
      const lrc = rows.length > 0
        ? rows.map((r) => {
          const sec = Number(r.time || 0);
          const mm = String(Math.floor(sec / 60)).padStart(2, '0');
          const ss = (sec % 60).toFixed(2).padStart(5, '0');
          return `[${mm}:${ss}]${r.lineLyric || ''}`;
        }).join('\n').slice(0, 48000)
        : '';
      return {
        title: clampText(si.songName, 160),
        artist: clampText(si.artist || '', 160),
        album: clampText(si.album || '', 160),
        albumMid: '',
        coverUrl: isTrustedCoverUrl(si.pic || ''),
        durationMs: Math.max(0, (Number(si.duration || 0) || 0) * 1000),
        lrc
      };
    }
    if (p === 'kg') {
      const resp = await fetch(
        `https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=${encodeURIComponent(id)}`,
        { headers: { 'Referer': 'https://m.kugou.com/' } }
      );
      if (!resp.ok) return null;
      const j = (await resp.json()) as { songName?: string; singerName?: string; album_img?: string; timeLength?: number };
      if (!j?.songName) return null;
      const rawImg = (j.album_img || '').replace('{size}', '400');
      return {
        title: clampText(j.songName, 160),
        artist: clampText(j.singerName || '', 160),
        album: '',
        albumMid: '',
        coverUrl: isTrustedCoverUrl(rawImg),
        durationMs: Math.max(0, (Number(j.timeLength || 0) || 0) * 1000),
        lrc: ''
      };
    }
  } catch (err) {
    console.error(JSON.stringify({ message: 'official_meta_error', platform: p, error: String(err) }));
  }
  return null;
}

function escapeHtml(s: string): string {
  return s
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function safeEmbedJson(obj: unknown): string {
  return JSON.stringify(obj)
    .replace(/</g, '\\u003c')
    .replace(/>/g, '\\u003e')
    .replace(/&/g, '\\u0026')
    .replace(/\u2028/g, '\\u2028')
    .replace(/\u2029/g, '\\u2029');
}

async function fetchOfficialLyricsFallback(data: SharePayload): Promise<OfficialLyricBundle> {
  const p = normalizePlatform(data.platform);
  const id = (data.songmid || data.songId || '').trim();
  if (!id) return { lrc: '', tlyric: '' };
  try {
    if (p === 'wy' && /^\d+$/.test(id)) {
      const resp = await fetch(
        `https://music.163.com/api/song/lyric?id=${encodeURIComponent(id)}&lv=1&tv=1`,
        {
          headers: {
            'Referer': 'https://music.163.com/',
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36'
          }
        }
      );
      if (resp.ok) {
        const j = (await resp.json()) as { lrc?: { lyric?: string }; tlyric?: { lyric?: string } };
        return {
          lrc: clampText(decodeHtmlEntities(j?.lrc?.lyric || ''), 48000),
          tlyric: clampText(decodeHtmlEntities(j?.tlyric?.lyric || ''), 48000)
        };
      }
    } else if (p === 'tx') {
      const resp = await fetch(
        `https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=${encodeURIComponent(id)}&format=json&nobase64=1&g_tk=5381`,
        {
          headers: {
            'Referer': 'https://y.qq.com/',
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36'
          }
        }
      );
      if (resp.ok) {
        const j = (await resp.json()) as { lyric?: string; trans?: string };
        return {
          lrc: clampText(decodeHtmlEntities(j?.lyric || ''), 48000),
          tlyric: clampText(decodeHtmlEntities(j?.trans || ''), 48000)
        };
      }
    } else if (p === 'kw' && /^\d+$/.test(id)) {
      const resp = await fetch(
        `https://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=${encodeURIComponent(id)}`,
        { headers: { 'Referer': 'https://m.kuwo.cn/' } }
      );
      if (resp.ok) {
        const j = (await resp.json()) as { data?: { lrclist?: Array<{ time?: string; lineLyric?: string }> } };
        const rows = j?.data?.lrclist ?? [];
        if (rows.length > 0) {
          const lrc = rows
            .map((r) => {
              const sec = Number(r.time || 0);
              const mm = String(Math.floor(sec / 60)).padStart(2, '0');
              const ss = (sec % 60).toFixed(2).padStart(5, '0');
              return `[${mm}:${ss}]${r.lineLyric || ''}`;
            })
            .join('\n')
            .slice(0, 48000);
          return { lrc, tlyric: '' };
        }
      }
    }
  } catch (err) {
    console.error(JSON.stringify({ message: 'official_lyric_fallback_error', platform: p, error: String(err) }));
  }
  return { lrc: '', tlyric: '' };
}

async function resolveBackupAudioUrl(data: SharePayload, env: Env): Promise<string> {
  const backupBase = (env.BACKUP_AUDIO_API || '').trim();
  if (!backupBase || !isSafeExternalHttpUrl(backupBase)) return '';
  const sourceMap: Record<string, string> = {
    wy: 'netease',
    tx: 'tencent',
    kg: 'kugou',
    kw: 'kuwo',
    mg: 'migu'
  };
  const src = sourceMap[normalizePlatform(data.platform)] || 'netease';
  const id = (data.songmid || data.songId || '').trim();
  if (!id) return '';
  try {
    const url = `${backupBase}${backupBase.includes('?') ? '&' : '?'}types=url&source=${encodeURIComponent(src)}&id=${encodeURIComponent(id)}&br=320`;
    const resp = await fetch(url, { headers: { 'User-Agent': 'SoundIsleShareWorker/1.4' } });
    if (!resp.ok) return '';
    const j = (await resp.json()) as { url?: string };
    const resolved = (j?.url || '').trim();
    return isSafeExternalHttpUrl(resolved) ? resolved : '';
  } catch {
    return '';
  }
}

function buildStatelessShareUrl(baseUrl: string, data: SharePayload): string {
  const p = normalizePlatform(data.platform);
  const id = (p === 'kg' ? (data.hash || data.songId) : (p === 'mg' ? (data.copyrightId || data.songId) : (data.songmid || data.songId))).trim();
  if (isValidTrackId(p, id)) {
    return `${baseUrl}/m/${p}/${encodeURIComponent(id)}`;
  }
  return baseUrl + '/';
}

function renderPlayerHtml(
  data: SharePayload,
  shareUrl: string,
  audioEndpoint: string,
  repoUrl: string
): string {
  const platName = platformLabel(data.platform);
  const accent = normalizePlatform(data.platform) === 'tx' ? '#9EE8E5' : '#A9EFAD';
  const officialUrl = buildOfficialSongUrl(data);
  const cover = isTrustedCoverUrl(data.coverUrl) ||
    (normalizePlatform(data.platform) === 'tx' && data.albumMid && /^[A-Za-z0-9]{6,24}$/.test(data.albumMid)
      ? `https://y.gtimg.cn/music/photo_new/T002R500x500M000${encodeURIComponent(data.albumMid)}.jpg`
      : '');
  const qualityBadge = normalizeQualityBadge(data.quality);
  const pageTitle = `${data.title} - ${data.artist || platName} · 声屿Music`;
  const pageDesc = `${data.album ? `专辑《${data.album}》· ` : ''}来自 声屿Music（${platName}）`;

  const clientModel = {
    title: data.title,
    artist: data.artist,
    album: data.album,
    platform: normalizePlatform(data.platform),
    platformName: platName,
    quality: qualityBadge,
    cover,
    audioEndpoint,
    officialUrl,
    shareUrl,
    lrc: decodeHtmlEntities(data.lrc || ''),
    tlyric: decodeHtmlEntities(data.tlyric || '')
  };

  return `<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
  <title>${escapeHtml(pageTitle)}</title>
  <meta name="description" content="${escapeHtml(pageDesc)}" />
  <meta property="og:type" content="music.song" />
  <meta property="og:title" content="${escapeHtml(data.title + ' - ' + (data.artist || platName))}" />
  <meta property="og:description" content="${escapeHtml(pageDesc)}" />
  <meta property="og:url" content="${escapeHtml(shareUrl)}" />
  ${cover ? `<meta property="og:image" content="${escapeHtml(cover)}" />` : ''}
  <meta name="twitter:card" content="summary_large_image" />
  <meta name="theme-color" content="#0B110E" />
  <style>
    :root {
      --bg: #0B110E;
      --glass: rgba(20, 30, 25, 0.56);
      --glass-strong: rgba(24, 36, 30, 0.78);
      --border: rgba(255, 255, 255, 0.11);
      --text: #F4F8F5;
      --muted: rgba(226, 238, 231, 0.62);
      --faint: rgba(226, 238, 231, 0.36);
      --accent: ${accent};
      --dark: #0A1B12;
      --pct: 0%;
    }
    * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
    html, body {
      margin: 0; padding: 0; min-height: 100%;
      background: var(--bg); color: var(--text);
      font-family: -apple-system, BlinkMacSystemFont, "HarmonyOS Sans SC", "SF Pro Display", "PingFang SC", "Microsoft YaHei", sans-serif;
      overflow-x: hidden;
    }

    /* Ambient Full-Bleed Blurred Artwork Backdrop */
    .backdrop {
      position: fixed; inset: 0; z-index: 0; overflow: hidden; pointer-events: none;
      background: radial-gradient(circle at 25% 18%, rgba(44, 104, 76, 0.52), #0B110E 72%);
    }
    .backdrop img {
      width: 100%; height: 100%; object-fit: cover;
      transform: scale(1.32); filter: blur(72px) saturate(1.35) brightness(0.76);
      opacity: 0.62; transition: opacity 0.6s ease;
    }
    .backdrop::after {
      content: ""; position: absolute; inset: 0;
      background: linear-gradient(180deg, rgba(11,17,14,0.34) 0%, rgba(11,17,14,0.68) 54%, rgba(11,17,14,0.94) 100%);
    }

    .shell {
      position: relative; z-index: 1;
      max-width: 980px; margin: 0 auto;
      padding: max(18px, env(safe-area-inset-top)) 20px max(24px, env(safe-area-inset-bottom));
      min-height: 100vh; min-height: 100dvh;
      display: flex; flex-direction: column; gap: 16px;
    }

    /* Top Header */
    .topbar {
      display: flex; align-items: center; justify-content: space-between; gap: 12px;
    }
    .brand {
      display: inline-flex; align-items: center; gap: 9px;
      padding: 6px 13px 6px 9px; border-radius: 999px;
      background: rgba(255,255,255,0.08); backdrop-filter: blur(20px); -webkit-backdrop-filter: blur(20px);
      border: 1px solid rgba(255,255,255,0.09);
      font-size: 13px; font-weight: 700; letter-spacing: 0.01em;
    }
    .brand-dot {
      width: 22px; height: 22px; border-radius: 50%;
      background: var(--accent); color: var(--dark);
      display: inline-flex; align-items: center; justify-content: center;
      box-shadow: 0 0 16px rgba(169, 239, 173, 0.35);
    }
    .top-right { display: inline-flex; align-items: center; gap: 8px; }
    .plat-pill {
      font-size: 11px; font-weight: 700; padding: 6px 12px; border-radius: 999px;
      background: rgba(255,255,255,0.09); color: var(--accent);
      border: 1px solid rgba(255,255,255,0.09); backdrop-filter: blur(18px);
    }
    .mode-btn {
      display: inline-flex; align-items: center; justify-content: center;
      height: 30px; padding: 0 12px; border-radius: 999px; border: 1px solid rgba(255,255,255,0.12);
      background: rgba(255,255,255,0.08); color: var(--text); font-size: 12px; font-weight: 600;
      cursor: pointer; transition: all 0.2s ease;
    }
    .mode-btn.active { background: var(--accent); color: var(--dark); border-color: transparent; }

    /* Main Stage: Mobile Single Column / Desktop Two Column */
    .stage {
      flex: 1; display: grid; grid-template-columns: 1fr; gap: 18px; align-items: stretch;
    }
    @media (min-width: 820px) {
      .stage { grid-template-columns: 390px 1fr; gap: 26px; align-items: center; }
      .mode-btn { display: none; }
    }

    .player-panel, .lyrics-panel {
      background: var(--glass); backdrop-filter: blur(34px); -webkit-backdrop-filter: blur(34px);
      border: 1px solid var(--border); border-radius: 28px;
      box-shadow: 0 24px 64px rgba(0, 0, 0, 0.42);
    }
    .player-panel {
      padding: 24px 22px 22px; display: flex; flex-direction: column; gap: 18px;
    }
    .lyrics-panel {
      padding: 18px 16px; display: flex; flex-direction: column; gap: 10px;
      min-height: 290px;
    }
    @media (min-width: 820px) {
      .lyrics-panel { height: min(640px, calc(100vh - 150px)); padding: 24px 26px; }
    }

    /* Mobile Full-Lyrics Mode Toggle */
    .stage.lyrics-focus .cover-stage { display: none; }
    .stage.lyrics-focus .lyrics-panel { min-height: min(460px, 56dvh); }

    /* Cover Art */
    .cover-stage { display: flex; flex-direction: column; align-items: center; gap: 16px; }
    .cover-wrap {
      width: min(256px, 68vw); aspect-ratio: 1; border-radius: 22px; overflow: hidden;
      position: relative; background: linear-gradient(135deg, #27533E, #121E18);
      border: 1px solid rgba(255,255,255,0.14);
      box-shadow: 0 20px 48px rgba(0, 0, 0, 0.55);
      transform: scale(0.95);
      transition: transform 0.55s cubic-bezier(0.22, 1, 0.36, 1), box-shadow 0.55s ease;
    }
    .cover-wrap.playing {
      transform: scale(1.0);
      box-shadow: 0 26px 60px rgba(0, 0, 0, 0.65), 0 0 42px rgba(169, 239, 173, 0.14);
    }
    .cover-wrap img { width: 100%; height: 100%; object-fit: cover; display: block; }
    .cover-placeholder {
      width: 100%; height: 100%; display: flex; align-items: center; justify-content: center;
      color: var(--accent); opacity: 0.7;
    }

    .meta { text-align: center; display: flex; flex-direction: column; gap: 6px; width: 100%; }
    .title {
      font-size: 21px; font-weight: 800; letter-spacing: -0.02em; line-height: 1.25;
      word-break: break-word;
    }
    .artist { font-size: 13.5px; color: var(--muted); line-height: 1.4; }
    .badges { display: flex; justify-content: center; gap: 7px; flex-wrap: wrap; margin-top: 2px; }
    .badge {
      font-size: 10.5px; font-weight: 600; padding: 3px 9px; border-radius: 999px;
      background: rgba(255,255,255,0.09); color: #DDEBE2;
    }
    .badge.accent { background: var(--accent); color: var(--dark); font-weight: 700; }

    /* Progress Scrubber */
    .scrubber-wrap { display: flex; flex-direction: column; gap: 7px; }
    .seek-input {
      width: 100%; -webkit-appearance: none; appearance: none;
      height: 5px; border-radius: 999px; outline: none; cursor: pointer;
      background: linear-gradient(90deg, var(--accent) var(--pct), rgba(255,255,255,0.18) var(--pct));
      transition: height 0.15s ease;
    }
    .seek-input:hover { height: 7px; }
    .seek-input::-webkit-slider-thumb {
      -webkit-appearance: none; appearance: none;
      width: 14px; height: 14px; border-radius: 50%;
      background: #FFFFFF; border: 2px solid var(--accent);
      box-shadow: 0 2px 10px rgba(0, 0, 0, 0.45);
    }
    .seek-input::-moz-range-thumb {
      width: 14px; height: 14px; border-radius: 50%;
      background: #FFFFFF; border: 2px solid var(--accent);
      box-shadow: 0 2px 10px rgba(0, 0, 0, 0.45);
    }
    .time-row {
      display: flex; justify-content: space-between;
      font-size: 11px; color: var(--muted); font-variant-numeric: tabular-nums;
    }

    /* Vector Transport Controls */
    .transport {
      display: flex; align-items: center; justify-content: center; gap: 22px;
    }
    .icon-btn {
      width: 44px; height: 44px; border-radius: 50%; border: none; cursor: pointer;
      background: rgba(255,255,255,0.09); color: var(--text);
      display: inline-flex; align-items: center; justify-content: center;
      transition: transform 0.15s ease, background 0.2s ease;
    }
    .icon-btn:hover { background: rgba(255,255,255,0.16); }
    .icon-btn:active { transform: scale(0.91); }
    .icon-btn:disabled { opacity: 0.35; cursor: not-allowed; }

    .play-btn {
      width: 64px; height: 64px; border-radius: 50%; border: none; cursor: pointer;
      background: var(--accent); color: var(--dark);
      display: inline-flex; align-items: center; justify-content: center;
      box-shadow: 0 12px 30px rgba(0, 0, 0, 0.42), 0 0 24px rgba(169, 239, 173, 0.22);
      transition: transform 0.16s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.2s ease;
    }
    .play-btn:active { transform: scale(0.92); }
    .play-btn:disabled { opacity: 0.4; cursor: not-allowed; box-shadow: none; }
    .play-btn svg { width: 26px; height: 26px; display: block; }
    .spin { animation: spin 0.9s linear infinite; }
    @keyframes spin { to { transform: rotate(360deg); } }

    .status-note {
      text-align: center; font-size: 12px; color: #FFD3A8; min-height: 16px; line-height: 1.4;
    }

    /* Synchronized Lyrics Panel */
    .lyrics-head {
      display: flex; align-items: center; justify-content: space-between; padding: 0 6px;
    }
    .lyrics-label { font-size: 12px; font-weight: 700; color: var(--muted); letter-spacing: 0.04em; }
    .lyrics-hint { font-size: 11px; color: var(--faint); }
    .lyrics-box {
      position: relative; flex: 1; height: 248px; overflow-y: auto;
      padding: 96px 10px; text-align: center; scrollbar-width: none;
      overscroll-behavior: contain;
      -webkit-mask-image: linear-gradient(180deg, transparent 0%, #000 18%, #000 82%, transparent 100%);
      mask-image: linear-gradient(180deg, transparent 0%, #000 18%, #000 82%, transparent 100%);
    }
    @media (min-width: 820px) {
      .lyrics-box { height: 100%; padding: 170px 18px; text-align: left; }
    }
    .lyrics-box::-webkit-scrollbar { display: none; }
    .lrc-line {
      padding: 9px 10px; border-radius: 14px; cursor: pointer;
      color: rgba(244, 248, 245, 0.40);
      transition: color 0.28s ease, transform 0.28s cubic-bezier(0.22, 1, 0.36, 1), background 0.25s ease;
    }
    .lrc-line:hover { background: rgba(255,255,255,0.05); color: rgba(244, 248, 245, 0.72); }
    .lrc-main { font-size: 15px; font-weight: 500; line-height: 1.55; }
    .lrc-trans { font-size: 12.5px; margin-top: 3px; opacity: 0.75; line-height: 1.4; }
    .lrc-line.active {
      color: #FFFFFF; transform: scale(1.03);
      text-shadow: 0 2px 18px rgba(169, 239, 173, 0.28);
    }
    .lrc-line.active .lrc-main { font-size: 18px; font-weight: 800; color: var(--accent); }
    .lrc-line.active .lrc-trans { font-size: 13.5px; color: #E8F4EC; opacity: 0.92; }
    .lrc-empty { color: var(--muted); font-size: 13px; padding: 24px 8px; text-align: center; }

    /* Actions */
    .actions { display: flex; gap: 10px; flex-wrap: nowrap; }
    .action-btn {
      flex: 1 1 0; min-width: 0; text-decoration: none; cursor: pointer; border: none;
      height: 42px; padding: 0 12px; border-radius: 999px;
      font-size: 12.5px; font-weight: 700; white-space: nowrap;
      display: inline-flex; align-items: center; justify-content: center; gap: 6px;
      transition: transform 0.15s ease, opacity 0.15s ease;
    }
    .action-btn svg { flex-shrink: 0; }
    .action-btn span { overflow: hidden; text-overflow: ellipsis; }
    .action-btn:active { transform: scale(0.97); opacity: 0.88; }
    .action-primary { background: var(--accent); color: var(--dark); }
    .action-secondary { background: rgba(255,255,255,0.10); color: var(--text); border: 1px solid rgba(255,255,255,0.08); }

    .footer {
      text-align: center; font-size: 12px; color: var(--muted); padding-top: 4px;
    }
    .footer a { color: var(--accent); text-decoration: none; font-weight: 600; }

    .toast {
      position: fixed; left: 50%; bottom: max(28px, env(safe-area-inset-bottom));
      transform: translateX(-50%) translateY(16px); opacity: 0; pointer-events: none;
      z-index: 99; padding: 10px 18px; border-radius: 999px;
      background: rgba(20, 32, 26, 0.94); color: var(--text); font-size: 13px; font-weight: 600;
      border: 1px solid rgba(169, 239, 173, 0.32); box-shadow: 0 10px 30px rgba(0,0,0,0.45);
      transition: all 0.25s cubic-bezier(0.22, 1, 0.36, 1);
    }
    .toast.show { opacity: 1; transform: translateX(-50%) translateY(0); }
  </style>
</head>
<body>
  <div class="backdrop">
    ${cover ? `<img src="${escapeHtml(cover)}" alt="" />` : ''}
  </div>

  <main class="shell">
    <header class="topbar">
      <div class="brand">
        <span class="brand-dot">
          <svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
            <path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/>
          </svg>
        </span>
        <span>声屿Music</span>
      </div>
      <div class="top-right">
        <button id="modeBtn" class="mode-btn" type="button">纯歌词</button>
        <span class="plat-pill">${escapeHtml(platName)}</span>
      </div>
    </header>

    <div class="stage" id="stage">
      <section class="player-panel">
        <div class="cover-stage">
          <div class="cover-wrap" id="coverWrap">
            ${cover
              ? `<img src="${escapeHtml(cover)}" alt="${escapeHtml(data.title)}" />`
              : `<div class="cover-placeholder"><svg width="64" height="64" viewBox="0 0 24 24" fill="currentColor"><path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg></div>`}
          </div>
          <div class="meta">
            <div class="title">${escapeHtml(data.title)}</div>
            <div class="artist">${escapeHtml(data.artist || '未知歌手')}${data.album ? ' · ' + escapeHtml(data.album) : ''}</div>
            <div class="badges">
              ${qualityBadge ? `<span class="badge accent">${escapeHtml(qualityBadge)}</span>` : ''}
              <span class="badge">${escapeHtml(platName)}官方元数据</span>
            </div>
          </div>
        </div>

        <div class="scrubber-wrap">
          <input id="seekBar" class="seek-input" type="range" min="0" max="1000" value="0" aria-label="播放进度" />
          <div class="time-row">
            <span id="curTime">0:00</span>
            <span id="durTime">0:00</span>
          </div>
        </div>

        <div class="transport">
          <button id="backBtn" class="icon-btn" type="button" aria-label="快退 15 秒" title="快退 15 秒">
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
              <path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5"/><text x="12" y="15" text-anchor="middle" fill="currentColor" stroke="none" font-size="7.5" font-weight="700">15</text>
            </svg>
          </button>

          <button id="playBtn" class="play-btn" type="button" aria-label="播放或暂停">
            <svg id="playIcon" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
              <path d="M8.5 5.4c0-1.15 1.25-1.86 2.24-1.28l9.28 5.45c.98.58.98 2.0 0 2.58l-9.28 5.45c-.99.58-2.24-.13-2.24-1.28V5.4z"/>
            </svg>
          </button>

          <button id="fwdBtn" class="icon-btn" type="button" aria-label="快进 15 秒" title="快进 15 秒">
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
              <path d="M21 12a9 9 0 1 1-3-6.7L21 8"/><path d="M21 3v5h-5"/><text x="12" y="15" text-anchor="middle" fill="currentColor" stroke="none" font-size="7.5" font-weight="700">15</text>
            </svg>
          </button>
        </div>

        <div class="status-note" id="statusNote"></div>

        <div class="actions">
          <a class="action-btn action-primary" href="${escapeHtml(officialUrl)}" target="_blank" rel="noopener noreferrer">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
              <path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/>
            </svg>
            <span>打开${escapeHtml(platName)}</span>
          </a>
          <button class="action-btn action-secondary" id="copyBtn" type="button">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
              <rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/>
            </svg>
            <span>复制链接</span>
          </button>
        </div>
      </section>

      <section class="lyrics-panel">
        <div class="lyrics-head">
          <span class="lyrics-label">同步歌词</span>
          <span class="lyrics-hint" id="lyricsHint">点击任意歌词跳转</span>
        </div>
        <div class="lyrics-box" id="lyricsBox"></div>
      </section>
    </div>

    <footer class="footer">
      由 <a href="${escapeHtml(repoUrl)}" target="_blank" rel="noopener">声屿Music · HarmonyOS NEXT 开源音乐播放器</a> 分享
    </footer>
  </main>

  <div class="toast" id="toast"></div>
  <audio id="audioEl" preload="metadata" playsinline webkit-playsinline="true"></audio>

  <script>
    const DATA = ${safeEmbedJson(clientModel)};
    const audio = document.getElementById('audioEl');
    const playBtn = document.getElementById('playBtn');
    const backBtn = document.getElementById('backBtn');
    const fwdBtn = document.getElementById('fwdBtn');
    const seekBar = document.getElementById('seekBar');
    const curTime = document.getElementById('curTime');
    const durTime = document.getElementById('durTime');
    const statusNote = document.getElementById('statusNote');
    const coverWrap = document.getElementById('coverWrap');
    const lyricsBox = document.getElementById('lyricsBox');
    const lyricsHint = document.getElementById('lyricsHint');
    const copyBtn = document.getElementById('copyBtn');
    const modeBtn = document.getElementById('modeBtn');
    const stage = document.getElementById('stage');
    const toastEl = document.getElementById('toast');

    const SVG_PLAY = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M8.5 5.4c0-1.15 1.25-1.86 2.24-1.28l9.28 5.45c.98.58.98 2.0 0 2.58l-9.28 5.45c-.99.58-2.24-.13-2.24-1.28V5.4z"/></svg>';
    const SVG_PAUSE = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><rect x="6" y="4.5" width="4.4" height="15" rx="2.2"/><rect x="13.6" y="4.5" width="4.4" height="15" rx="2.2"/></svg>';
    const SVG_SPIN = '<svg class="spin" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" aria-hidden="true"><path d="M21 12a9 9 0 1 1-6.22-8.56"/></svg>';

    let toastTimer = 0;
    function showToast(msg) {
      toastEl.textContent = msg;
      toastEl.classList.add('show');
      clearTimeout(toastTimer);
      toastTimer = setTimeout(() => toastEl.classList.remove('show'), 2200);
    }

    function setPlayBtnState(state) {
      if (state === 'loading') playBtn.innerHTML = SVG_SPIN;
      else if (state === 'playing') playBtn.innerHTML = SVG_PAUSE;
      else playBtn.innerHTML = SVG_PLAY;
    }

    function fmt(sec) {
      if (!isFinite(sec) || sec < 0) return '0:00';
      const s = Math.floor(sec);
      return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
    }

    function setScrubVisual(permille) {
      const clamped = Math.max(0, Math.min(1000, permille));
      seekBar.value = String(Math.round(clamped));
      seekBar.style.setProperty('--pct', (clamped / 10).toFixed(2) + '%');
    }

    function decodeClientEntities(s) {
      if (!s) return '';
      return s
        .replace(/&#(\\d+);/g, (_, d) => String.fromCharCode(Number(d)))
        .replace(/&#x([0-9a-fA-F]+);/g, (_, h) => String.fromCharCode(parseInt(h, 16)))
        .replace(/&apos;/g, "'").replace(/&quot;/g, '"').replace(/&amp;/g, '&');
    }

    function parseRawLrc(raw) {
      const clean = decodeClientEntities(raw || '');
      if (!clean.trim()) return [];
      const out = [];
      const re = /\\[(\\d{1,2}):(\\d{2})(?:[.:](\\d{1,3}))?\\]/g;
      for (const row of clean.split(/\\r?\\n/)) {
        const times = [];
        let m;
        re.lastIndex = 0;
        while ((m = re.exec(row)) !== null) {
          const min = Number(m[1]);
          const sec = Number(m[2]);
          const frac = m[3] ? Number(m[3].padEnd(3, '0')) / 1000 : 0;
          times.push(min * 60 + sec + frac);
        }
        const text = row.replace(re, '').trim();
        if (times.length > 0 && text && !text.startsWith('//')) {
          for (const t of times) out.push({ time: t, text });
        }
      }
      out.sort((a, b) => a.time - b.time);
      return out;
    }

    function mergeLyrics(mainRaw, transRaw) {
      const main = parseRawLrc(mainRaw);
      const trans = parseRawLrc(transRaw);
      if (main.length === 0) return [];
      return main.map((line) => {
        let matched = '';
        if (trans.length > 0) {
          for (const t of trans) {
            if (Math.abs(t.time - line.time) <= 0.35) {
              matched = t.text;
              break;
            }
          }
        }
        return { time: line.time, text: line.text, trans: matched };
      });
    }

    const parsedLyrics = mergeLyrics(DATA.lrc, DATA.tlyric);
    let activeIdx = -1;
    let dragging = false;
    let userManualScrollUntil = 0;
    let rafId = 0;

    if (parsedLyrics.length > 0) {
      parsedLyrics.forEach((item, idx) => {
        const div = document.createElement('div');
        div.className = 'lrc-line';
        const mainDiv = document.createElement('div');
        mainDiv.className = 'lrc-main';
        mainDiv.textContent = item.text;
        div.appendChild(mainDiv);
        if (item.trans) {
          const transDiv = document.createElement('div');
          transDiv.className = 'lrc-trans';
          transDiv.textContent = item.trans;
          div.appendChild(transDiv);
        }
        div.addEventListener('click', () => {
          userManualScrollUntil = 0;
          if (audio.src) {
            audio.currentTime = item.time;
            syncLyrics(item.time, true);
            audio.play().catch(() => {});
          }
        });
        lyricsBox.appendChild(div);
      });
    } else {
      lyricsHint.textContent = '';
      const empty = document.createElement('div');
      empty.className = 'lrc-empty';
      empty.textContent = '暂无同步歌词，可点击下方在原平台查看完整信息';
      lyricsBox.appendChild(empty);
    }

    function centerLyricElement(el, smooth) {
      if (!el) return;
      const boxRect = lyricsBox.getBoundingClientRect();
      const elRect = el.getBoundingClientRect();
      const targetTop = lyricsBox.scrollTop + (elRect.top - boxRect.top) - (boxRect.height / 2) + (elRect.height / 2);
      lyricsBox.scrollTo({ top: Math.max(0, targetTop), behavior: smooth ? 'smooth' : 'auto' });
    }

    function syncLyrics(sec, forceScroll) {
      if (parsedLyrics.length === 0) return;
      let idx = -1;
      for (let i = 0; i < parsedLyrics.length; i++) {
        if (sec + 0.12 >= parsedLyrics[i].time) idx = i;
        else break;
      }
      if (idx === activeIdx && !forceScroll) return;
      activeIdx = idx;
      const children = lyricsBox.children;
      for (let i = 0; i < children.length; i++) {
        children[i].classList.toggle('active', i === idx);
      }
      if (idx >= 0 && children[idx] && (forceScroll || Date.now() >= userManualScrollUntil)) {
        centerLyricElement(children[idx], true);
      }
    }

    // Pause auto-scroll briefly when user manually swipes/scrolls lyrics
    const markManualScroll = () => { userManualScrollUntil = Date.now() + 3500; };
    lyricsBox.addEventListener('touchstart', markManualScroll, { passive: true });
    lyricsBox.addEventListener('wheel', markManualScroll, { passive: true });

    function tickLoop() {
      if (!audio.paused && !audio.ended) {
        if (!dragging && isFinite(audio.duration) && audio.duration > 0) {
          setScrubVisual((audio.currentTime / audio.duration) * 1000);
          curTime.textContent = fmt(audio.currentTime);
          durTime.textContent = fmt(audio.duration);
        }
        syncLyrics(audio.currentTime, false);
        rafId = requestAnimationFrame(tickLoop);
      } else {
        rafId = 0;
      }
    }

    function setupMediaSession() {
      if (!('mediaSession' in navigator)) return;
      try {
        navigator.mediaSession.metadata = new MediaMetadata({
          title: DATA.title || '声屿Music',
          artist: DATA.artist || DATA.platformName,
          album: DATA.album || '声屿Music',
          artwork: DATA.cover ? [{ src: DATA.cover, sizes: '500x500', type: 'image/jpeg' }] : []
        });
        navigator.mediaSession.setActionHandler('play', () => audio.play().catch(() => {}));
        navigator.mediaSession.setActionHandler('pause', () => audio.pause());
        navigator.mediaSession.setActionHandler('seekbackward', () => {
          audio.currentTime = Math.max(0, audio.currentTime - 15);
          syncLyrics(audio.currentTime, true);
        });
        navigator.mediaSession.setActionHandler('seekforward', () => {
          if (isFinite(audio.duration)) audio.currentTime = Math.min(audio.duration, audio.currentTime + 15);
          syncLyrics(audio.currentTime, true);
        });
        navigator.mediaSession.setActionHandler('seekto', (details) => {
          if (details.seekTime != null && isFinite(details.seekTime)) {
            audio.currentTime = details.seekTime;
            syncLyrics(audio.currentTime, true);
          }
        });
      } catch {}
    }

    if (DATA.audioEndpoint) {
      audio.src = DATA.audioEndpoint;
      setupMediaSession();
    } else {
      playBtn.disabled = true;
      backBtn.disabled = true;
      fwdBtn.disabled = true;
      statusNote.textContent = '此分享未附带实时音频流，可点击下方前往 ' + DATA.platformName + ' 收听';
    }

    playBtn.addEventListener('click', () => {
      if (!audio.src) return;
      if (audio.paused) {
        setPlayBtnState('loading');
        statusNote.textContent = '正在缓冲音频…';
        audio.play().then(() => {
          statusNote.textContent = '';
        }).catch(() => {
          setPlayBtnState('paused');
          statusNote.textContent = '当前音频直链可能已过期，可点击下方在 ' + DATA.platformName + ' 收听';
        });
      } else {
        audio.pause();
      }
    });

    backBtn.addEventListener('click', () => {
      if (!audio.src) return;
      audio.currentTime = Math.max(0, audio.currentTime - 15);
      syncLyrics(audio.currentTime, true);
    });
    fwdBtn.addEventListener('click', () => {
      if (!audio.src || !isFinite(audio.duration)) return;
      audio.currentTime = Math.min(audio.duration, audio.currentTime + 15);
      syncLyrics(audio.currentTime, true);
    });

    audio.addEventListener('waiting', () => setPlayBtnState('loading'));
    audio.addEventListener('playing', () => {
      setPlayBtnState('playing');
      coverWrap.classList.add('playing');
      statusNote.textContent = '';
      if (!rafId) rafId = requestAnimationFrame(tickLoop);
    });
    audio.addEventListener('pause', () => {
      setPlayBtnState('paused');
      coverWrap.classList.remove('playing');
      if (rafId) { cancelAnimationFrame(rafId); rafId = 0; }
    });
    audio.addEventListener('ended', () => {
      setPlayBtnState('paused');
      coverWrap.classList.remove('playing');
      if (rafId) { cancelAnimationFrame(rafId); rafId = 0; }
    });
    audio.addEventListener('loadedmetadata', () => {
      durTime.textContent = fmt(audio.duration);
    });
    audio.addEventListener('timeupdate', () => {
      if (!dragging && isFinite(audio.duration) && audio.duration > 0) {
        setScrubVisual((audio.currentTime / audio.duration) * 1000);
        curTime.textContent = fmt(audio.currentTime);
        durTime.textContent = fmt(audio.duration);
      }
      syncLyrics(audio.currentTime, false);
    });
    audio.addEventListener('error', () => {
      setPlayBtnState('paused');
      coverWrap.classList.remove('playing');
      statusNote.textContent = '音频直链已失效或受版权限制，可点击下方前往 ' + DATA.platformName + ' 收听';
    });

    seekBar.addEventListener('input', () => {
      dragging = true;
      const val = Number(seekBar.value);
      setScrubVisual(val);
      if (isFinite(audio.duration) && audio.duration > 0) {
        curTime.textContent = fmt((val / 1000) * audio.duration);
      }
    });
    seekBar.addEventListener('change', () => {
      dragging = false;
      if (isFinite(audio.duration) && audio.duration > 0) {
        const nextSec = (Number(seekBar.value) / 1000) * audio.duration;
        audio.currentTime = nextSec;
        userManualScrollUntil = 0;
        syncLyrics(nextSec, true);
      }
    });

    modeBtn.addEventListener('click', () => {
      const on = stage.classList.toggle('lyrics-focus');
      modeBtn.classList.toggle('active', on);
      modeBtn.textContent = on ? '封面' : '纯歌词';
      if (activeIdx >= 0 && lyricsBox.children[activeIdx]) {
        setTimeout(() => centerLyricElement(lyricsBox.children[activeIdx], false), 60);
      }
    });

    copyBtn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(DATA.shareUrl);
        showToast('已复制分享链接');
      } catch {
        const ta = document.createElement('textarea');
        ta.value = DATA.shareUrl;
        ta.style.position = 'fixed';
        ta.style.opacity = '0';
        document.body.appendChild(ta);
        ta.select();
        document.execCommand('copy');
        document.body.removeChild(ta);
        showToast('已复制分享链接');
      }
    });
  </script>
</body>
</html>`;
}

function renderLandingHtml(baseUrl: string, repoUrl: string, kvEnabled: boolean): string {
  return `<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>声屿Music · 歌曲分享服务</title>
  <style>
    body {
      margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
      background: radial-gradient(circle at top, #1A3629, #0B110E 65%);
      color: #F2F7F4; font-family: -apple-system, BlinkMacSystemFont, "HarmonyOS Sans SC", sans-serif;
      padding: 24px;
    }
    .card {
      max-width: 440px; width: 100%; background: rgba(24,34,29,0.8);
      border: 1px solid rgba(255,255,255,0.1); border-radius: 26px; padding: 30px 24px;
      text-align: center; box-shadow: 0 24px 60px rgba(0,0,0,0.45);
    }
    h1 { margin: 0 0 10px; font-size: 24px; }
    p { margin: 0 0 18px; font-size: 14px; color: #9FB0A6; line-height: 1.65; }
    .tag {
      display: inline-block; font-size: 12px; font-weight: 700; padding: 5px 12px;
      border-radius: 999px; background: rgba(169,239,173,0.16); color: #A9EFAD; margin-bottom: 18px;
    }
    a {
      display: inline-block; padding: 11px 22px; border-radius: 999px; text-decoration: none;
      background: #A9EFAD; color: #0E1F15; font-weight: 700; font-size: 14px;
    }
  </style>
</head>
<body>
  <div class="card">
    <h1>声屿Music 分享站</h1>
    <div class="tag">${kvEnabled ? '短链与音频流代理已就绪' : '无状态分享模式运行中'}</div>
    <p>在鸿蒙端 <strong>声屿Music</strong> 点击任意歌曲的「分享 → 声屿Music 分享」，即可生成专属播放页（含高清封面、实时同步歌词与在线试听）。</p>
    <p style="font-size:12px;opacity:0.8">服务地址：${escapeHtml(baseUrl)}</p>
    <a href="${escapeHtml(repoUrl)}" target="_blank" rel="noopener">查看 GitHub 开源仓库</a>
  </div>
</body>
</html>`;
}

async function handleCreateShare(request: Request, env: Env): Promise<Response> {
  const contentLen = Number(request.headers.get('content-length') || '0');
  if (contentLen > MAX_SHARE_BODY_BYTES) {
    return jsonResponse({ ok: false, error: 'Payload too large' }, 413);
  }
  const rawBody = await request.text();
  if (rawBody.length > MAX_SHARE_BODY_BYTES) {
    return jsonResponse({ ok: false, error: 'Payload too large' }, 413);
  }
  let input: Record<string, unknown>;
  try {
    input = JSON.parse(rawBody) as Record<string, unknown>;
  } catch {
    return jsonResponse({ ok: false, error: 'Invalid JSON body' }, 400);
  }

  const platform = normalizePlatform(clampText(input.platform, 20));
  const songId = clampText(input.songId, 120);
  const songmid = clampText(input.songmid, 120);
  const hash = clampText(input.hash, 120);
  const copyrightId = clampText(input.copyrightId, 120);
  const canonicalId = platform === 'kg'
    ? (hash || songId)
    : (platform === 'mg' ? (copyrightId || songId) : (songmid || songId));

  // Strictly require a real music platform track ID so this endpoint can NEVER be abused for arbitrary content hosting.
  if (!isValidTrackId(platform, canonicalId)) {
    return jsonResponse({ ok: false, error: 'Invalid track identifier' }, 400);
  }

  // Server-side verify & overwrite title/artist/album/cover from official platform API whenever reachable.
  const verified = await fetchOfficialTrackMeta(platform, canonicalId);
  const fallbackTitle = clampText(input.title, 120);
  const title = verified?.title || fallbackTitle;
  if (!title) {
    return jsonResponse({ ok: false, error: 'Track not found' }, 404);
  }

  const rawAudio = clampText(input.audioUrl, 2000);
  const data: SharePayload = {
    title,
    artist: verified?.artist || clampText(input.artist, 120),
    album: verified?.album || clampText(input.album, 120),
    platform,
    songId: platform === 'wy' || platform === 'kw' ? canonicalId : songId,
    songmid: platform === 'tx' ? canonicalId : songmid,
    albumMid: verified?.albumMid || clampText(input.albumMid, 64),
    hash: platform === 'kg' ? canonicalId : hash,
    copyrightId: platform === 'mg' ? canonicalId : copyrightId,
    coverUrl: verified?.coverUrl || isTrustedCoverUrl(clampText(input.coverUrl, 1000)),
    audioUrl: isSafeExternalHttpUrl(rawAudio) ? rawAudio : '',
    lrc: verified?.lrc || clampText(input.lrc, 48000),
    tlyric: clampText(input.tlyric, 48000),
    quality: normalizeQualityBadge(input.quality),
    durationMs: verified?.durationMs || Math.max(0, Number(input.durationMs || 0) || 0),
    createdAt: Date.now()
  };

  const baseUrl = (env.SHARE_BASE_URL || DEFAULT_BASE_URL).replace(/\/+$/, '');

  if (env.SHARE_KV) {
    const id = generateShareId(8);
    await env.SHARE_KV.put('share:' + id, JSON.stringify(data), { expirationTtl: SHARE_TTL_SECONDS });
    const shareUrl = `${baseUrl}/s/${id}`;
    console.log(JSON.stringify({ message: 'share_created', mode: 'kv', id, platform: data.platform, hasAudio: Boolean(data.audioUrl), verified: Boolean(verified) }));
    return jsonResponse({ ok: true, id, shareUrl, mode: 'kv' });
  }

  const shareUrl = buildStatelessShareUrl(baseUrl, data);
  console.log(JSON.stringify({ message: 'share_created', mode: 'stateless', platform: data.platform, verified: Boolean(verified) }));
  return jsonResponse({ ok: true, id: '', shareUrl, mode: 'stateless' });
}

async function streamAudioFromCandidates(
  data: SharePayload,
  request: Request,
  env: Env
): Promise<Response> {
  const isHead = request.method === 'HEAD';
  const fetchUpstream = async (targetUrl: string): Promise<Response> => {
    const headers = new Headers();
    headers.set('Referer', platformReferer(data.platform));
    headers.set('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36');
    const range = request.headers.get('range');
    if (range) {
      headers.set('Range', range);
    }
    return fetch(targetUrl, { method: isHead ? 'HEAD' : 'GET', headers, redirect: 'follow' });
  };

  const tryUrl = async (targetUrl: string): Promise<Response | null> => {
    if (!targetUrl || !isSafeExternalHttpUrl(targetUrl)) return null;
    try {
      const resp = await fetchUpstream(targetUrl);
      const ct = resp.headers.get('content-type') || '';
      if ((resp.ok || resp.status === 206) && isAllowedAudioMime(ct)) {
        return resp;
      }
      await resp.body?.cancel();
    } catch {
      return null;
    }
    return null;
  };

  let upstream = await tryUrl(data.audioUrl);
  if (!upstream) {
    const freshUrl = await resolveBackupAudioUrl(data, env);
    upstream = await tryUrl(freshUrl);
  }

  if (!upstream) {
    return new Response('Audio stream unavailable', { status: 410, headers: { 'X-Content-Type-Options': 'nosniff' } });
  }

  const outHeaders = new Headers();
  const upstreamCt = (upstream.headers.get('content-type') || '').trim();
  outHeaders.set('Content-Type', upstreamCt && upstreamCt !== 'application/octet-stream' ? upstreamCt : 'audio/mpeg');
  const cl = upstream.headers.get('content-length');
  if (cl) outHeaders.set('Content-Length', cl);
  const cr = upstream.headers.get('content-range');
  if (cr) outHeaders.set('Content-Range', cr);
  outHeaders.set('Accept-Ranges', upstream.headers.get('accept-ranges') || 'bytes');
  outHeaders.set('Cache-Control', 'public, max-age=300');
  outHeaders.set('Access-Control-Allow-Origin', '*');
  outHeaders.set('X-Content-Type-Options', 'nosniff');

  return new Response(isHead ? null : upstream.body, {
    status: upstream.status,
    headers: outHeaders
  });
}

async function handleAudioProxy(id: string, request: Request, env: Env): Promise<Response> {
  if (!env.SHARE_KV || !/^[A-Za-z0-9]{6,16}$/.test(id)) {
    return new Response('Not found', { status: 404 });
  }
  const data = (await env.SHARE_KV.get('share:' + id, 'json')) as SharePayload | null;
  if (!data) {
    return new Response('Share expired', { status: 404 });
  }
  return streamAudioFromCandidates(data, request, env);
}

async function renderVerifiedStatelessPage(
  platform: string,
  trackId: string,
  baseUrl: string,
  repoUrl: string,
  env: Env
): Promise<Response> {
  const p = normalizePlatform(platform);
  const id = (trackId || '').trim();
  if (!isValidTrackId(p, id)) {
    return new Response('曲目链接无效', {
      status: 404,
      headers: { 'Content-Type': 'text/plain; charset=utf-8', 'X-Content-Type-Options': 'nosniff' }
    });
  }
  const meta = await fetchOfficialTrackMeta(p, id);
  if (!meta) {
    return new Response('未找到该官方曲目信息，请稍后重试', {
      status: 404,
      headers: { 'Content-Type': 'text/plain; charset=utf-8', 'X-Content-Type-Options': 'nosniff' }
    });
  }
  const data: SharePayload = {
    title: meta.title,
    artist: meta.artist,
    album: meta.album,
    platform: p,
    songId: id,
    songmid: p === 'tx' ? id : '',
    albumMid: meta.albumMid,
    hash: p === 'kg' ? id : '',
    copyrightId: p === 'mg' ? id : '',
    coverUrl: meta.coverUrl,
    audioUrl: '',
    lrc: meta.lrc,
    tlyric: '',
    quality: '',
    durationMs: meta.durationMs,
    createdAt: Date.now()
  };
  if (!data.lrc) {
    const fetched = await fetchOfficialLyricsFallback(data);
    data.lrc = fetched.lrc;
    data.tlyric = fetched.tlyric;
  }
  const canonicalUrl = `${baseUrl}/m/${p}/${encodeURIComponent(id)}`;
  const audioEndpoint = env.BACKUP_AUDIO_API ? `${baseUrl}/api/stream/${p}/${encodeURIComponent(id)}` : '';
  const html = renderPlayerHtml(data, canonicalUrl, audioEndpoint, repoUrl);
  return new Response(html, {
    status: 200,
    headers: htmlSecurityHeaders('public, max-age=180')
  });
}

export default {
  async fetch(request: Request, env: Env, _ctx: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    const baseUrl = (env.SHARE_BASE_URL || `${url.protocol}//${url.host}`).replace(/\/+$/, '');
    const repoUrl = env.REPO_URL || DEFAULT_REPO_URL;

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }

    if (url.pathname === '/api/health') {
      return jsonResponse({
        ok: true,
        service: 'shengyu-music-share',
        domain: baseUrl,
        kvEnabled: Boolean(env.SHARE_KV),
        backupAudioEnabled: Boolean(env.BACKUP_AUDIO_API)
      });
    }

    if (url.pathname === '/api/share' && request.method === 'POST') {
      return handleCreateShare(request, env);
    }

    if (url.pathname.startsWith('/api/audio/') && (request.method === 'GET' || request.method === 'HEAD')) {
      const id = url.pathname.slice('/api/audio/'.length).trim();
      return handleAudioProxy(id, request, env);
    }

    if (url.pathname.startsWith('/api/stream/') && (request.method === 'GET' || request.method === 'HEAD')) {
      const parts = url.pathname.slice('/api/stream/'.length).split('/').filter(Boolean);
      if (parts.length !== 2 || !isValidTrackId(parts[0], decodeURIComponent(parts[1]))) {
        return new Response('Not found', { status: 404 });
      }
      const plat = normalizePlatform(parts[0]);
      const id = decodeURIComponent(parts[1]).trim();
      const stub: SharePayload = {
        title: '',
        artist: '',
        album: '',
        platform: plat,
        songId: id,
        songmid: plat === 'tx' ? id : '',
        albumMid: '',
        hash: plat === 'kg' ? id : '',
        copyrightId: plat === 'mg' ? id : '',
        coverUrl: '',
        audioUrl: '',
        lrc: '',
        quality: '',
        durationMs: 0,
        createdAt: Date.now()
      };
      return streamAudioFromCandidates(stub, request, env);
    }

    if (url.pathname.startsWith('/s/') && request.method === 'GET') {
      const id = url.pathname.slice('/s/'.length).trim();
      if (!env.SHARE_KV || !/^[A-Za-z0-9]{6,16}$/.test(id)) {
        return new Response('分享链接无效或已过期', {
          status: 404,
          headers: { 'Content-Type': 'text/plain; charset=utf-8', 'X-Content-Type-Options': 'nosniff' }
        });
      }
      const data = (await env.SHARE_KV.get('share:' + id, 'json')) as SharePayload | null;
      if (!data) {
        return new Response('该歌曲分享已过期（保留 30 天）', {
          status: 404,
          headers: { 'Content-Type': 'text/plain; charset=utf-8', 'X-Content-Type-Options': 'nosniff' }
        });
      }
      if (!data.lrc) {
        const fetched = await fetchOfficialLyricsFallback(data);
        data.lrc = fetched.lrc;
        data.tlyric = fetched.tlyric;
      }
      const audioEndpoint = (data.audioUrl || env.BACKUP_AUDIO_API) ? `${baseUrl}/api/audio/${id}` : '';
      const html = renderPlayerHtml(data, `${baseUrl}/s/${id}`, audioEndpoint, repoUrl);
      return new Response(html, {
        status: 200,
        headers: htmlSecurityHeaders('public, max-age=120')
      });
    }

    // Clean zero-query stateless route: /m/:platform/:id
    if (url.pathname.startsWith('/m/') && request.method === 'GET') {
      const parts = url.pathname.slice('/m/'.length).split('/').filter(Boolean);
      if (parts.length !== 2) {
        return Response.redirect(baseUrl + '/', 302);
      }
      return renderVerifiedStatelessPage(parts[0], decodeURIComponent(parts[1]), baseUrl, repoUrl, env);
    }

    // Legacy /play route: STRICTLY ignores all untrusted text/image query params (t, a, al, c, q) — only accepts official p + id!
    if (url.pathname === '/play' && request.method === 'GET') {
      const plat = normalizePlatform(url.searchParams.get('p') || 'wy');
      const id = (url.searchParams.get('id') || url.searchParams.get('h') || url.searchParams.get('cid') || '').trim();
      if (!isValidTrackId(plat, id)) {
        return Response.redirect(baseUrl + '/', 302);
      }
      return renderVerifiedStatelessPage(plat, id, baseUrl, repoUrl, env);
    }

    if (url.pathname === '/' || url.pathname === '') {
      return new Response(renderLandingHtml(baseUrl, repoUrl, Boolean(env.SHARE_KV)), {
        status: 200,
        headers: htmlSecurityHeaders('public, max-age=300')
      });
    }

    return new Response('Not Found', { status: 404, headers: { 'X-Content-Type-Options': 'nosniff' } });
  }
} satisfies ExportedHandler<Env>;
