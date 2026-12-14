/**
 * 声屿Music — Cloudflare Workers 歌曲分享页服务
 * Domain: https://symusic.531741.xyz
 *
 * Routes:
 *   GET  /                Branded landing page
 *   GET  /api/health      Health & KV binding status
 *   POST /api/share       Create a share link (KV short link /s/:id, or stateless /play?... fallback)
 *   GET  /s/:id           Render rich interactive share player from KV record
 *   GET  /play            Render rich interactive share player from stateless query params
 *   GET  /api/audio/:id   SSRF-safe streaming audio proxy with Range & Referer support (KV records only)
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
  quality: string;
  durationMs: number;
  createdAt: number;
}

const DEFAULT_BASE_URL = 'https://symusic.531741.xyz';
const DEFAULT_REPO_URL = 'https://github.com/Swebersmith/shengyuMuisc';
const SHARE_TTL_SECONDS = 60 * 60 * 24 * 30; // 30 days
const MAX_SHARE_BODY_BYTES = 140 * 1024;
const BASE62 = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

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
  // Reject IPv4 private/loopback/link-local/metadata ranges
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
  // Reject raw IPv6 literals
  if (host.includes(':')) return false;
  return true;
}

function safeHttps(raw: string): string {
  const clean = (raw || '').trim().replace(/^http:\/\//i, 'https://');
  return isSafeExternalHttpUrl(clean) ? clean : '';
}

function clampText(raw: unknown, maxLen: number): string {
  if (typeof raw !== 'string') return '';
  return raw.trim().slice(0, maxLen);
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
  return JSON.stringify(obj).replace(/</g, '\\u003c').replace(/>/g, '\\u003e').replace(/&/g, '\\u0026');
}

async function fetchOfficialLyricsFallback(data: SharePayload): Promise<string> {
  const p = normalizePlatform(data.platform);
  const id = (data.songmid || data.songId || '').trim();
  if (!id) return '';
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
        const j = (await resp.json()) as { lrc?: { lyric?: string } };
        return clampText(j?.lrc?.lyric || '', 48000);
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
        const j = (await resp.json()) as { lyric?: string };
        return clampText(j?.lyric || '', 48000);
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
          return rows
            .map((r) => {
              const sec = Number(r.time || 0);
              const mm = String(Math.floor(sec / 60)).padStart(2, '0');
              const ss = (sec % 60).toFixed(2).padStart(5, '0');
              return `[${mm}:${ss}]${r.lineLyric || ''}`;
            })
            .join('\n')
            .slice(0, 48000);
        }
      }
    }
  } catch (err) {
    console.error(JSON.stringify({ message: 'official_lyric_fallback_error', platform: p, error: String(err) }));
  }
  return '';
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
  const u = new URL('/play', baseUrl);
  u.searchParams.set('p', normalizePlatform(data.platform));
  if (data.songmid || data.songId) u.searchParams.set('id', data.songmid || data.songId);
  if (data.albumMid) u.searchParams.set('amid', data.albumMid);
  if (data.hash) u.searchParams.set('h', data.hash);
  if (data.copyrightId) u.searchParams.set('cid', data.copyrightId);
  u.searchParams.set('t', data.title);
  if (data.artist) u.searchParams.set('a', data.artist);
  if (data.album) u.searchParams.set('al', data.album);
  if (data.coverUrl) u.searchParams.set('c', data.coverUrl);
  if (data.quality) u.searchParams.set('q', data.quality);
  return u.toString();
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
  const cover = safeHttps(data.coverUrl) ||
    (normalizePlatform(data.platform) === 'tx' && data.albumMid
      ? `https://y.gtimg.cn/music/photo_new/T002R500x500M000${encodeURIComponent(data.albumMid)}.jpg`
      : '');
  const pageTitle = `${data.title} - ${data.artist || platName} · 声屿Music`;
  const pageDesc = `${data.album ? `专辑《${data.album}》· ` : ''}来自 声屿Music（${platName}）`;

  const clientModel = {
    title: data.title,
    artist: data.artist,
    album: data.album,
    platform: normalizePlatform(data.platform),
    platformName: platName,
    quality: data.quality,
    cover,
    audioEndpoint,
    officialUrl,
    shareUrl,
    lrc: data.lrc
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
  <meta name="theme-color" content="#0E1411" />
  <style>
    :root {
      --bg: #0E1411;
      --surface: rgba(24, 34, 29, 0.72);
      --border: rgba(255, 255, 255, 0.10);
      --text: #F2F7F4;
      --muted: #9DB0A5;
      --accent: ${accent};
      --dark: #0D1F15;
    }
    * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
    html, body {
      margin: 0; padding: 0; min-height: 100%;
      background: var(--bg); color: var(--text);
      font-family: -apple-system, BlinkMacSystemFont, "HarmonyOS Sans SC", "PingFang SC", "Microsoft YaHei", sans-serif;
      overflow-x: hidden;
    }
    .backdrop {
      position: fixed; inset: 0; z-index: 0; overflow: hidden; pointer-events: none;
      background: radial-gradient(circle at 30% 15%, rgba(44, 96, 70, 0.45), #0E1411 70%);
    }
    .backdrop img {
      width: 100%; height: 100%; object-fit: cover;
      transform: scale(1.28); filter: blur(64px) saturate(1.25); opacity: 0.42;
    }
    .backdrop::after {
      content: ""; position: absolute; inset: 0;
      background: linear-gradient(180deg, rgba(14,20,17,0.35) 0%, rgba(14,20,17,0.78) 55%, #0E1411 100%);
    }
    .shell {
      position: relative; z-index: 1;
      max-width: 480px; margin: 0 auto;
      padding: max(20px, env(safe-area-inset-top)) 20px max(28px, env(safe-area-inset-bottom));
      min-height: 100vh; display: flex; flex-direction: column; gap: 18px;
    }
    .brand {
      display: flex; align-items: center; justify-content: space-between;
      font-size: 13px; color: var(--muted);
    }
    .brand-left { display: flex; align-items: center; gap: 8px; font-weight: 700; color: var(--text); }
    .dot { width: 9px; height: 9px; border-radius: 50%; background: var(--accent); box-shadow: 0 0 12px var(--accent); }
    .pill {
      font-size: 11px; font-weight: 600; padding: 4px 10px; border-radius: 999px;
      background: rgba(255,255,255,0.09); color: var(--accent); border: 1px solid rgba(255,255,255,0.08);
    }
    .card {
      background: var(--surface); backdrop-filter: blur(28px); -webkit-backdrop-filter: blur(28px);
      border: 1px solid var(--border); border-radius: 26px; padding: 22px 20px;
      box-shadow: 0 24px 60px rgba(0, 0, 0, 0.45);
      display: flex; flex-direction: column; gap: 18px;
    }
    .cover-wrap {
      width: min(260px, 72vw); aspect-ratio: 1; margin: 4px auto 0;
      border-radius: 22px; overflow: hidden; position: relative;
      background: linear-gradient(135deg, #274D3A, #14221B);
      box-shadow: 0 18px 42px rgba(0, 0, 0, 0.5);
      transition: transform 0.5s cubic-bezier(0.22, 1, 0.36, 1);
    }
    .cover-wrap.playing { transform: scale(1.03); }
    .cover-wrap img { width: 100%; height: 100%; object-fit: cover; display: block; }
    .meta { text-align: center; display: flex; flex-direction: column; gap: 6px; }
    .title { font-size: 22px; font-weight: 800; letter-spacing: -0.02em; line-height: 1.25; }
    .artist { font-size: 14px; color: var(--muted); }
    .badges { display: flex; justify-content: center; gap: 8px; flex-wrap: wrap; margin-top: 2px; }
    .badge {
      font-size: 11px; padding: 3px 9px; border-radius: 999px;
      background: rgba(255,255,255,0.08); color: #D7E5DC;
    }
    .badge.accent { background: var(--accent); color: var(--dark); font-weight: 700; }

    .controls { display: flex; flex-direction: column; gap: 10px; }
    .bar-row { display: flex; align-items: center; gap: 10px; font-size: 11px; color: var(--muted); font-variant-numeric: tabular-nums; }
    input[type="range"] {
      flex: 1; -webkit-appearance: none; appearance: none; height: 5px; border-radius: 999px;
      background: rgba(255,255,255,0.16); outline: none; cursor: pointer;
    }
    input[type="range"]::-webkit-slider-thumb {
      -webkit-appearance: none; width: 14px; height: 14px; border-radius: 50%;
      background: var(--accent); box-shadow: 0 0 10px rgba(0,0,0,0.4);
    }
    .btn-row { display: flex; align-items: center; justify-content: center; gap: 14px; }
    .play-btn {
      width: 60px; height: 60px; border-radius: 50%; border: none; cursor: pointer;
      background: var(--accent); color: var(--dark); font-size: 22px; font-weight: 800;
      display: flex; align-items: center; justify-content: center;
      box-shadow: 0 10px 26px rgba(0, 0, 0, 0.35); transition: transform 0.15s ease;
    }
    .play-btn:active { transform: scale(0.93); }
    .play-btn:disabled { opacity: 0.45; cursor: not-allowed; }
    .status-note { text-align: center; font-size: 12px; color: #FFD2A9; min-height: 16px; }

    .lyrics-box {
      height: 220px; overflow-y: auto; scroll-behavior: smooth; padding: 78px 8px;
      text-align: center; scrollbar-width: none;
      -webkit-mask-image: linear-gradient(180deg, transparent 0%, #000 18%, #000 82%, transparent 100%);
      mask-image: linear-gradient(180deg, transparent 0%, #000 18%, #000 82%, transparent 100%);
    }
    .lyrics-box::-webkit-scrollbar { display: none; }
    .lrc-line {
      padding: 7px 6px; font-size: 14px; line-height: 1.55; color: rgba(242,247,244,0.45);
      transition: all 0.25s ease; cursor: pointer;
    }
    .lrc-line.active { color: var(--text); font-size: 17px; font-weight: 700; transform: scale(1.03); }
    .lrc-empty { color: var(--muted); font-size: 13px; padding-top: 20px; }

    .actions { display: flex; gap: 10px; flex-wrap: wrap; }
    .action-btn {
      flex: 1; min-width: 135px; text-decoration: none; text-align: center; cursor: pointer;
      padding: 12px 14px; border-radius: 999px; font-size: 13px; font-weight: 700; border: none;
      transition: opacity 0.15s ease;
    }
    .action-btn:active { opacity: 0.8; }
    .action-primary { background: var(--accent); color: var(--dark); }
    .action-secondary { background: rgba(255,255,255,0.10); color: var(--text); }
    .footer {
      text-align: center; font-size: 12px; color: var(--muted); margin-top: auto; padding-top: 4px;
    }
    .footer a { color: var(--accent); text-decoration: none; }
  </style>
</head>
<body>
  <div class="backdrop">
    ${cover ? `<img src="${escapeHtml(cover)}" alt="" />` : ''}
  </div>
  <main class="shell">
    <header class="brand">
      <div class="brand-left"><span class="dot"></span><span>声屿Music</span></div>
      <span class="pill">${escapeHtml(platName)}</span>
    </header>

    <section class="card">
      <div class="cover-wrap" id="coverWrap">
        ${cover ? `<img src="${escapeHtml(cover)}" alt="${escapeHtml(data.title)}" />` : ''}
      </div>

      <div class="meta">
        <div class="title">${escapeHtml(data.title)}</div>
        <div class="artist">${escapeHtml(data.artist || '未知歌手')}${data.album ? ' · ' + escapeHtml(data.album) : ''}</div>
        <div class="badges">
          ${data.quality ? `<span class="badge accent">${escapeHtml(data.quality)}</span>` : ''}
          <span class="badge">官方元数据</span>
        </div>
      </div>

      <div class="controls">
        <div class="bar-row">
          <span id="curTime">0:00</span>
          <input id="seekBar" type="range" min="0" max="1000" value="0" />
          <span id="durTime">0:00</span>
        </div>
        <div class="btn-row">
          <button id="playBtn" class="play-btn" aria-label="播放或暂停">▶</button>
        </div>
        <div class="status-note" id="statusNote"></div>
      </div>

      <div class="lyrics-box" id="lyricsBox"></div>

      <div class="actions">
        <a class="action-btn action-primary" href="${escapeHtml(officialUrl)}" target="_blank" rel="noopener">在${escapeHtml(platName)}打开</a>
        <button class="action-btn action-secondary" id="copyBtn" type="button">复制分享链接</button>
      </div>
    </section>

    <footer class="footer">
      由 <a href="${escapeHtml(repoUrl)}" target="_blank" rel="noopener">声屿Music (HarmonyOS NEXT 开源播放器)</a> 分享
    </footer>
  </main>

  <audio id="audioEl" preload="metadata" crossorigin="anonymous"></audio>
  <script>
    const DATA = ${safeEmbedJson(clientModel)};
    const audio = document.getElementById('audioEl');
    const playBtn = document.getElementById('playBtn');
    const seekBar = document.getElementById('seekBar');
    const curTime = document.getElementById('curTime');
    const durTime = document.getElementById('durTime');
    const statusNote = document.getElementById('statusNote');
    const coverWrap = document.getElementById('coverWrap');
    const lyricsBox = document.getElementById('lyricsBox');
    const copyBtn = document.getElementById('copyBtn');

    function fmt(sec) {
      if (!isFinite(sec) || sec < 0) return '0:00';
      const s = Math.floor(sec);
      return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
    }

    function parseLrc(raw) {
      if (!raw) return [];
      const lines = [];
      const re = /\\[(\\d{1,2}):(\\d{2})(?:\\.(\\d{1,3}))?\\]/g;
      for (const row of raw.split(/\\r?\\n/)) {
        const times = [];
        let m;
        re.lastIndex = 0;
        while ((m = re.exec(row)) !== null) {
          const min = Number(m[1]);
          const sec = Number(m[2]);
          const ms = m[3] ? Number(m[3].padEnd(3, '0')) : 0;
          times.push(min * 60 + sec + ms / 1000);
        }
        const text = row.replace(re, '').trim();
        if (times.length > 0 && text) {
          for (const t of times) lines.push({ time: t, text });
        }
      }
      lines.sort((a, b) => a.time - b.time);
      return lines;
    }

    const parsedLyrics = parseLrc(DATA.lrc);
    let activeIdx = -1;
    let dragging = false;

    if (parsedLyrics.length > 0) {
      parsedLyrics.forEach((item, idx) => {
        const div = document.createElement('div');
        div.className = 'lrc-line';
        div.textContent = item.text;
        div.dataset.idx = String(idx);
        div.addEventListener('click', () => {
          if (audio.src && isFinite(audio.duration) && audio.duration > 0) {
            audio.currentTime = item.time;
            audio.play().catch(() => {});
          }
        });
        lyricsBox.appendChild(div);
      });
    } else {
      const empty = document.createElement('div');
      empty.className = 'lrc-empty';
      empty.textContent = '暂无同步歌词，可点击下方在原平台查看完整信息';
      lyricsBox.appendChild(empty);
    }

    function syncLyrics(sec) {
      if (parsedLyrics.length === 0) return;
      let idx = -1;
      for (let i = 0; i < parsedLyrics.length; i++) {
        if (sec >= parsedLyrics[i].time) idx = i;
        else break;
      }
      if (idx === activeIdx) return;
      activeIdx = idx;
      const children = lyricsBox.children;
      for (let i = 0; i < children.length; i++) {
        children[i].classList.toggle('active', i === idx);
      }
      if (idx >= 0 && children[idx]) {
        const el = children[idx];
        lyricsBox.scrollTo({
          top: Math.max(0, el.offsetTop - lyricsBox.clientHeight / 2 + el.clientHeight / 2),
          behavior: 'smooth'
        });
      }
    }

    if (DATA.audioEndpoint) {
      audio.src = DATA.audioEndpoint;
    } else {
      playBtn.disabled = true;
      statusNote.textContent = '此分享未附带实时音频流，可点击下方前往 ' + DATA.platformName + ' 收听';
    }

    playBtn.addEventListener('click', () => {
      if (!audio.src) return;
      if (audio.paused) {
        statusNote.textContent = '正在缓冲音频…';
        audio.play().then(() => {
          statusNote.textContent = '';
        }).catch(() => {
          statusNote.textContent = '当前音频直链可能已过期，请点击下方在 ' + DATA.platformName + ' 收听';
        });
      } else {
        audio.pause();
      }
    });

    audio.addEventListener('play', () => {
      playBtn.textContent = '⏸';
      coverWrap.classList.add('playing');
      statusNote.textContent = '';
    });
    audio.addEventListener('pause', () => {
      playBtn.textContent = '▶';
      coverWrap.classList.remove('playing');
    });
    audio.addEventListener('loadedmetadata', () => {
      durTime.textContent = fmt(audio.duration);
    });
    audio.addEventListener('timeupdate', () => {
      if (!dragging && isFinite(audio.duration) && audio.duration > 0) {
        seekBar.value = String(Math.round((audio.currentTime / audio.duration) * 1000));
        curTime.textContent = fmt(audio.currentTime);
        durTime.textContent = fmt(audio.duration);
      }
      syncLyrics(audio.currentTime);
    });
    audio.addEventListener('error', () => {
      playBtn.textContent = '▶';
      coverWrap.classList.remove('playing');
      statusNote.textContent = '音频直链已失效或受版权限制，可点击下方前往 ' + DATA.platformName + ' 收听';
    });

    seekBar.addEventListener('input', () => {
      dragging = true;
      if (isFinite(audio.duration) && audio.duration > 0) {
        curTime.textContent = fmt((Number(seekBar.value) / 1000) * audio.duration);
      }
    });
    seekBar.addEventListener('change', () => {
      dragging = false;
      if (isFinite(audio.duration) && audio.duration > 0) {
        audio.currentTime = (Number(seekBar.value) / 1000) * audio.duration;
      }
    });

    copyBtn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(DATA.shareUrl);
        copyBtn.textContent = '已复制链接 ✓';
        setTimeout(() => { copyBtn.textContent = '复制分享链接'; }, 1800);
      } catch {
        prompt('请复制下方分享链接：', DATA.shareUrl);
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
      background: radial-gradient(circle at top, #1A3629, #0E1411 65%);
      color: #F2F7F4; font-family: -apple-system, BlinkMacSystemFont, "HarmonyOS Sans SC", sans-serif;
      padding: 24px;
    }
    .card {
      max-width: 440px; width: 100%; background: rgba(24,34,29,0.8);
      border: 1px solid rgba(255,255,255,0.1); border-radius: 24px; padding: 28px 24px;
      text-align: center; box-shadow: 0 24px 60px rgba(0,0,0,0.45);
    }
    h1 { margin: 0 0 8px; font-size: 24px; }
    p { margin: 0 0 18px; font-size: 14px; color: #9FB0A6; line-height: 1.6; }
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
    <p>在鸿蒙端 <strong>声屿Music</strong> 点击任意歌曲的「分享 → 声屿Music 网页分享」，即可生成专属播放页（含高清封面、实时同步歌词与在线试听）。</p>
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

  const title = clampText(input.title, 160);
  if (!title) {
    return jsonResponse({ ok: false, error: 'Missing title' }, 400);
  }
  const rawAudio = clampText(input.audioUrl, 2000);
  const data: SharePayload = {
    title,
    artist: clampText(input.artist, 160),
    album: clampText(input.album, 160),
    platform: normalizePlatform(clampText(input.platform, 20)),
    songId: clampText(input.songId, 120),
    songmid: clampText(input.songmid, 120),
    albumMid: clampText(input.albumMid, 120),
    hash: clampText(input.hash, 120),
    copyrightId: clampText(input.copyrightId, 120),
    coverUrl: safeHttps(clampText(input.coverUrl, 1000)),
    audioUrl: isSafeExternalHttpUrl(rawAudio) ? rawAudio : '',
    lrc: clampText(input.lrc, 48000),
    quality: clampText(input.quality, 40),
    durationMs: Math.max(0, Number(input.durationMs || 0) || 0),
    createdAt: Date.now()
  };

  const baseUrl = (env.SHARE_BASE_URL || DEFAULT_BASE_URL).replace(/\/+$/, '');

  if (env.SHARE_KV) {
    const id = generateShareId(8);
    await env.SHARE_KV.put('share:' + id, JSON.stringify(data), { expirationTtl: SHARE_TTL_SECONDS });
    const shareUrl = `${baseUrl}/s/${id}`;
    console.log(JSON.stringify({ message: 'share_created', mode: 'kv', id, platform: data.platform, hasAudio: Boolean(data.audioUrl) }));
    return jsonResponse({ ok: true, id, shareUrl, mode: 'kv' });
  }

  const shareUrl = buildStatelessShareUrl(baseUrl, data);
  console.log(JSON.stringify({ message: 'share_created', mode: 'stateless', platform: data.platform }));
  return jsonResponse({ ok: true, id: '', shareUrl, mode: 'stateless' });
}

async function handleAudioProxy(id: string, request: Request, env: Env): Promise<Response> {
  if (!env.SHARE_KV || !/^[A-Za-z0-9]{6,16}$/.test(id)) {
    return new Response('Not found', { status: 404 });
  }
  const data = (await env.SHARE_KV.get('share:' + id, 'json')) as SharePayload | null;
  if (!data) {
    return new Response('Share expired', { status: 404 });
  }

  const fetchUpstream = async (targetUrl: string): Promise<Response> => {
    const headers = new Headers();
    headers.set('Referer', platformReferer(data.platform));
    headers.set('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36');
    const range = request.headers.get('range');
    if (range) {
      headers.set('Range', range);
    }
    return fetch(targetUrl, { headers, redirect: 'follow' });
  };

  let upstream: Response | null = null;
  if (data.audioUrl && isSafeExternalHttpUrl(data.audioUrl)) {
    try {
      const first = await fetchUpstream(data.audioUrl);
      if (first.ok || first.status === 206) {
        upstream = first;
      } else {
        await first.body?.cancel();
      }
    } catch {
      upstream = null;
    }
  }

  // Optional auto-recovery when original stream URL expired & BACKUP_AUDIO_API is configured
  if (!upstream) {
    const freshUrl = await resolveBackupAudioUrl(data, env);
    if (freshUrl) {
      try {
        const second = await fetchUpstream(freshUrl);
        if (second.ok || second.status === 206) {
          upstream = second;
        } else {
          await second.body?.cancel();
        }
      } catch {
        upstream = null;
      }
    }
  }

  if (!upstream || !upstream.body) {
    return new Response('Audio stream unavailable', { status: 410 });
  }

  const outHeaders = new Headers();
  outHeaders.set('Content-Type', upstream.headers.get('content-type') || 'audio/mpeg');
  const cl = upstream.headers.get('content-length');
  if (cl) outHeaders.set('Content-Length', cl);
  const cr = upstream.headers.get('content-range');
  if (cr) outHeaders.set('Content-Range', cr);
  outHeaders.set('Accept-Ranges', upstream.headers.get('accept-ranges') || 'bytes');
  outHeaders.set('Cache-Control', 'public, max-age=300');
  outHeaders.set('Access-Control-Allow-Origin', '*');

  // Stream response body directly without buffering into Worker memory!
  return new Response(upstream.body, {
    status: upstream.status,
    headers: outHeaders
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
        kvEnabled: Boolean(env.SHARE_KV)
      });
    }

    if (url.pathname === '/api/share' && request.method === 'POST') {
      return handleCreateShare(request, env);
    }

    if (url.pathname.startsWith('/api/audio/') && request.method === 'GET') {
      const id = url.pathname.slice('/api/audio/'.length).trim();
      return handleAudioProxy(id, request, env);
    }

    if (url.pathname.startsWith('/s/') && request.method === 'GET') {
      const id = url.pathname.slice('/s/'.length).trim();
      if (!env.SHARE_KV || !/^[A-Za-z0-9]{6,16}$/.test(id)) {
        return new Response('分享链接无效或已过期', { status: 404, headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
      }
      const data = (await env.SHARE_KV.get('share:' + id, 'json')) as SharePayload | null;
      if (!data) {
        return new Response('该歌曲分享已过期（保留 30 天）', { status: 404, headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
      }
      if (!data.lrc) {
        data.lrc = await fetchOfficialLyricsFallback(data);
      }
      const audioEndpoint = (data.audioUrl || env.BACKUP_AUDIO_API) ? `${baseUrl}/api/audio/${id}` : '';
      const html = renderPlayerHtml(data, `${baseUrl}/s/${id}`, audioEndpoint, repoUrl);
      return new Response(html, {
        status: 200,
        headers: {
          'Content-Type': 'text/html; charset=utf-8',
          'Cache-Control': 'public, max-age=120'
        }
      });
    }

    if (url.pathname === '/play' && request.method === 'GET') {
      const title = clampText(url.searchParams.get('t') || '', 160);
      if (!title) {
        return Response.redirect(baseUrl + '/', 302);
      }
      const data: SharePayload = {
        title,
        artist: clampText(url.searchParams.get('a') || '', 160),
        album: clampText(url.searchParams.get('al') || '', 160),
        platform: normalizePlatform(url.searchParams.get('p') || 'wy'),
        songId: clampText(url.searchParams.get('id') || '', 120),
        songmid: clampText(url.searchParams.get('id') || '', 120),
        albumMid: clampText(url.searchParams.get('amid') || '', 120),
        hash: clampText(url.searchParams.get('h') || '', 120),
        copyrightId: clampText(url.searchParams.get('cid') || '', 120),
        coverUrl: safeHttps(url.searchParams.get('c') || ''),
        audioUrl: '',
        lrc: '',
        quality: clampText(url.searchParams.get('q') || '', 40),
        durationMs: 0,
        createdAt: Date.now()
      };
      data.lrc = await fetchOfficialLyricsFallback(data);
      const audioEndpoint = await resolveBackupAudioUrl(data, env);
      const html = renderPlayerHtml(data, url.toString(), audioEndpoint, repoUrl);
      return new Response(html, {
        status: 200,
        headers: {
          'Content-Type': 'text/html; charset=utf-8',
          'Cache-Control': 'public, max-age=120'
        }
      });
    }

    if (url.pathname === '/' || url.pathname === '') {
      return new Response(renderLandingHtml(baseUrl, repoUrl, Boolean(env.SHARE_KV)), {
        status: 200,
        headers: { 'Content-Type': 'text/html; charset=utf-8' }
      });
    }

    return new Response('Not Found', { status: 404 });
  }
} satisfies ExportedHandler<Env>;
