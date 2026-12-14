/**
 * Share Player Page (/s/:id, /m/:platform/:id) & Landing Page (/) HTML renderers.
 * Features:
 *   - Clean, minimal UI (zero manual repair buttons or scary expired-link alerts)
 *   - Strict WeChat anti-XSS security (no 'unsafe-eval' on share page, X-Frame-Options: DENY)
 *   - Seamless auto-recovery on Play: if an audio stream expired, silently pulls the cloud KV
 *     default LX source, resolves a fresh audio stream in the isolated /lx-sandbox iframe,
 *     plays immediately, and silently refreshes /s/:id in SHARE_KV in the background.
 */

import {
  buildOfficialSongUrl,
  decodeHtmlEntities,
  escapeHtml,
  isTrustedCoverUrl,
  normalizePlatform,
  normalizeQualityBadge,
  platformLabel,
  safeEmbedJson,
  SharePayload
} from './shared';
import { LX_CLIENT_JS } from './lxClientRuntime';

export function renderSharePlayerHtml(
  data: SharePayload,
  shareUrl: string,
  audioEndpoint: string,
  repoUrl: string,
  shareId: string = ''
): string {
  const plat = normalizePlatform(data.platform);
  const platName = platformLabel(plat);
  const accent = plat === 'tx' ? '#9EE8E5' : '#A9EFAD';
  const officialUrl = buildOfficialSongUrl(data);
  const cover = isTrustedCoverUrl(data.coverUrl) ||
    (plat === 'tx' && data.albumMid && /^[A-Za-z0-9]{6,24}$/.test(data.albumMid)
      ? `https://y.gtimg.cn/music/photo_new/T002R500x500M000${encodeURIComponent(data.albumMid)}.jpg`
      : '');
  const qualityBadge = normalizeQualityBadge(data.quality);
  const pageTitle = `${data.title} - ${data.artist || platName} · 声屿Music`;
  const pageDesc = `${data.album ? `专辑《${data.album}》· ` : ''}来自 声屿Music（${platName}）`;

  const clientModel = {
    shareId,
    title: data.title,
    artist: data.artist,
    album: data.album,
    platform: plat,
    platformName: platName,
    songId: data.songId || '',
    songmid: data.songmid || '',
    albumMid: data.albumMid || '',
    hash: data.hash || '',
    copyrightId: data.copyrightId || '',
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
    button, input { font-family: inherit; }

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
      max-width: 1060px; margin: 0 auto;
      padding: max(16px, env(safe-area-inset-top)) max(18px, env(safe-area-inset-right)) max(22px, env(safe-area-inset-bottom)) max(18px, env(safe-area-inset-left));
      min-height: 100vh; min-height: 100dvh;
      display: flex; flex-direction: column; gap: 14px;
    }
    @media (max-width: 400px) {
      .shell { padding-left: max(12px, env(safe-area-inset-left)); padding-right: max(12px, env(safe-area-inset-right)); }
    }

    /* Top Header */
    .topbar {
      display: flex; align-items: center; justify-content: space-between; gap: 10px;
    }
    .brand {
      display: inline-flex; align-items: center; gap: 9px; text-decoration: none; color: var(--text);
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

    /* Main Stage: Phone Portrait / Landscape Phone / Tablet / Wide Desktop */
    .stage {
      flex: 1; display: grid; grid-template-columns: minmax(0, 1fr); gap: 16px; align-items: stretch;
    }
    @media (min-width: 820px) {
      .stage { grid-template-columns: 390px minmax(0, 1fr); gap: 26px; align-items: center; }
      .mode-btn { display: none; }
    }
    @media (min-width: 1120px) {
      .stage { grid-template-columns: 420px minmax(0, 1fr); gap: 32px; }
    }
    /* Rotated Phone Landscape: side-by-side compact stage */
    @media (max-height: 520px) and (min-width: 560px) and (max-width: 900px) {
      .stage { grid-template-columns: 290px minmax(0, 1fr); gap: 14px; align-items: stretch; }
      .mode-btn { display: none; }
      .player-panel { padding: 14px; gap: 10px; }
      .cover-wrap { width: 104px !important; border-radius: 16px !important; }
      .title { font-size: 16px !important; }
      .play-btn { width: 50px !important; height: 50px !important; }
      .lyrics-panel { height: calc(100dvh - 108px); min-height: 0; }
      .lyrics-box { height: 100%; padding: 72px 10px; text-align: left; }
    }

    .player-panel, .lyrics-panel {
      background: var(--glass); backdrop-filter: blur(34px); -webkit-backdrop-filter: blur(34px);
      border: 1px solid var(--border); border-radius: 26px;
      box-shadow: 0 24px 64px rgba(0, 0, 0, 0.42);
      min-width: 0; max-width: 100%;
    }
    .player-panel {
      padding: 22px 20px 20px; display: flex; flex-direction: column; gap: 16px;
    }
    @media (max-width: 400px) {
      .player-panel { padding: 18px 15px 16px; gap: 14px; border-radius: 22px; }
      .lyrics-panel { border-radius: 22px; }
    }
    .lyrics-panel {
      padding: 16px 14px; display: flex; flex-direction: column; gap: 10px;
      min-height: 260px;
    }
    @media (min-width: 820px) {
      .lyrics-panel { height: min(650px, calc(100dvh - 146px)); padding: 24px 26px; }
    }

    .stage.lyrics-focus .cover-stage { display: none; }
    .stage.lyrics-focus .lyrics-panel { min-height: min(460px, 56dvh); }

    /* Cover Art */
    .cover-stage { display: flex; flex-direction: column; align-items: center; gap: 15px; }
    .cover-wrap {
      width: min(256px, 64vw); aspect-ratio: 1; border-radius: 22px; overflow: hidden;
      position: relative; background: linear-gradient(135deg, #27533E, #121E18);
      border: 1px solid rgba(255,255,255,0.14);
      box-shadow: 0 20px 48px rgba(0, 0, 0, 0.55);
      transform: scale(0.95);
      transition: transform 0.55s cubic-bezier(0.22, 1, 0.36, 1), box-shadow 0.55s ease;
    }
    @media (min-width: 1120px) { .cover-wrap { width: 276px; } }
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

    /* Transport */
    .transport { display: flex; align-items: center; justify-content: center; gap: 22px; }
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
      text-align: center; font-size: 12px; color: var(--muted); min-height: 16px; line-height: 1.45;
    }

    /* Lyrics Panel */
    .lyrics-head { display: flex; align-items: center; justify-content: space-between; padding: 0 6px; }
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
      text-align: center; font-size: 12px; color: var(--muted); padding-top: 4px; line-height: 1.7;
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
      <a class="brand" href="/player" title="前往声屿Music 网页版播放器">
        <span class="brand-dot">
          <svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
            <path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/>
          </svg>
        </span>
        <span>声屿Music</span>
      </a>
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
              ${qualityBadge ? `<span class="badge accent" id="qualityBadge">${escapeHtml(qualityBadge)}</span>` : '<span class="badge accent" id="qualityBadge" style="display:none;"></span>'}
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
      由 <a href="${escapeHtml(repoUrl)}" target="_blank" rel="noopener">声屿Music · HarmonyOS NEXT 开源音乐播放器</a> 分享 · <a href="/player">网页版播放器</a>
    </footer>
  </main>

  <div class="toast" id="toast"></div>
  <audio id="audioEl" preload="none" playsinline webkit-playsinline="true"></audio>

  <script>${LX_CLIENT_JS}</script>
  <script>
    const DATA = ${safeEmbedJson(clientModel)};
    const LX = window.SoundIsleLx;
    const audio = document.getElementById('audioEl');
    const playBtn = document.getElementById('playBtn');
    const backBtn = document.getElementById('backBtn');
    const fwdBtn = document.getElementById('fwdBtn');
    const seekBar = document.getElementById('seekBar');
    const curTime = document.getElementById('curTime');
    const durTime = document.getElementById('durTime');
    const statusNote = document.getElementById('statusNote');
    const qualityBadgeEl = document.getElementById('qualityBadge');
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
            if (Math.abs(t.time - line.time) <= 0.35) { matched = t.text; break; }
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
      parsedLyrics.forEach((item) => {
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
        navigator.mediaSession.setActionHandler('play', () => startOrResumePlayback());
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

    // ==================== Seamless Auto-Refresh on Play ====================
    let activeRefreshPromise = null;
    let inPlayFlow = false;
    let refreshedInThisTap = false;
    let streamBroken = !DATA.audioEndpoint;
    let userWantsPlay = false;

    if (DATA.audioEndpoint) {
      audio.src = DATA.audioEndpoint;
    }
    setupMediaSession();

    // Silently prefetch KV default LX source metadata in background (JSON only; no sandbox iframe until needed)
    const cloudPrefetchPromise = LX.syncFromCloud({ force: false }).catch(() => null);

    function pickDesiredQuality() {
      const q = String(DATA.quality || '').toLowerCase();
      if (q.includes('24bit') || q.includes('hi-res')) return 'flac24bit';
      if (q.includes('flac') || q.includes('16bit') || q.includes('无损') || q === 'sq') return 'flac';
      if (q.includes('128')) return '128k';
      return '320k';
    }

    async function pickBestLxSource() {
      try {
        const syncRes = (await cloudPrefetchPromise) || (await LX.syncFromCloud({ force: false }));
        if (syncRes && syncRes.activeRecord) return syncRes.activeRecord;
        const cloudList = syncRes && syncRes.cloud && Array.isArray(syncRes.cloud.sources) ? syncRes.cloud.sources : [];
        if (cloudList.length > 0) {
          const activeId = syncRes.cloud.activeSourceId || '';
          const hit = cloudList.find((x) => x.id === activeId) || cloudList[0];
          if (hit) return hit;
        }
      } catch {}
      const localList = LX.listSources();
      if (localList.length === 0) return null;
      const actId = LX.getActiveId();
      return localList.find((x) => x.id === actId) || localList[0];
    }

    function seamlessRefreshAndPlay() {
      if (activeRefreshPromise) return activeRefreshPromise;
      refreshedInThisTap = true;
      setPlayBtnState('loading');
      statusNote.textContent = '正在获取音源…';

      const job = (async () => {
        try {
          const src = await pickBestLxSource();
          if (!src) throw new Error('no_lx_source');

          const st = await LX.loadScript(src);
          if (st.state !== 'ready') throw new Error(st.message || 'init_failed');

          const trackObj = {
            id: DATA.songId || DATA.songmid || DATA.hash || DATA.copyrightId,
            songmid: DATA.songmid || DATA.songId,
            strMediaMid: DATA.songmid || DATA.songId,
            albumMid: DATA.albumMid || '',
            hash: DATA.hash || '',
            copyrightId: DATA.copyrightId || '',
            title: DATA.title,
            artist: DATA.artist,
            album: DATA.album,
            platform: DATA.platform,
            coverUrl: DATA.cover
          };
          const resolved = await LX.resolveTrackAudio(trackObj, pickDesiredQuality());

          // Reset media element cleanly and play immediately via signed streaming proxy
          streamBroken = false;
          audio.src = resolved.proxyUrl;
          audio.load();
          if (resolved.quality && qualityBadgeEl) {
            qualityBadgeEl.textContent = resolved.quality;
            qualityBadgeEl.style.display = 'inline-block';
          }

          // Silently refresh the KV share record in background so the next visitor plays directly
          if (DATA.shareId && resolved.url) {
            fetch('/api/share/' + encodeURIComponent(DATA.shareId) + '/audio', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ audioUrl: resolved.url, quality: resolved.quality || '' })
            }).catch(() => {});
          }

          try {
            await audio.play();
            statusNote.textContent = '';
          } catch (playErr) {
            setPlayBtnState('paused');
            if (playErr && playErr.name === 'NotAllowedError') {
              statusNote.textContent = '音源已就绪，请再轻触一次播放键';
            } else {
              statusNote.textContent = '暂无法获取在线音频，可点击下方前往 ' + DATA.platformName + ' 收听';
            }
          }
        } catch {
          setPlayBtnState('paused');
          statusNote.textContent = '暂无法获取在线音频，可点击下方前往 ' + DATA.platformName + ' 收听';
        } finally {
          activeRefreshPromise = null;
        }
      })();

      activeRefreshPromise = job;
      return job;
    }

    async function startOrResumePlayback() {
      if (activeRefreshPromise) {
        await activeRefreshPromise;
        return;
      }
      if (inPlayFlow) return;
      inPlayFlow = true;
      userWantsPlay = true;
      refreshedInThisTap = false;

      try {
        if (streamBroken || !audio.src) {
          await seamlessRefreshAndPlay();
          return;
        }

        setPlayBtnState('loading');
        statusNote.textContent = '正在缓冲音频…';
        try {
          await audio.play();
          statusNote.textContent = '';
        } catch (err) {
          if (err && err.name === 'NotAllowedError') {
            setPlayBtnState('paused');
            statusNote.textContent = '轻触播放键开始收听';
            return;
          }
          streamBroken = true;
          if (activeRefreshPromise) {
            await activeRefreshPromise;
          } else if (!refreshedInThisTap) {
            await seamlessRefreshAndPlay();
          } else {
            setPlayBtnState('paused');
            statusNote.textContent = '暂无法获取在线音频，可点击下方前往 ' + DATA.platformName + ' 收听';
          }
        }
      } finally {
        inPlayFlow = false;
      }
    }

    playBtn.addEventListener('click', () => {
      if (activeRefreshPromise || inPlayFlow) return;
      if (audio.paused) {
        startOrResumePlayback();
      } else {
        userWantsPlay = false;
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
      streamBroken = false;
      setPlayBtnState('playing');
      coverWrap.classList.add('playing');
      statusNote.textContent = '';
      if (!rafId) rafId = requestAnimationFrame(tickLoop);
    });
    audio.addEventListener('pause', () => {
      if (!activeRefreshPromise && !inPlayFlow) setPlayBtnState('paused');
      coverWrap.classList.remove('playing');
      if (rafId) { cancelAnimationFrame(rafId); rafId = 0; }
    });
    audio.addEventListener('ended', () => {
      userWantsPlay = false;
      setPlayBtnState('paused');
      coverWrap.classList.remove('playing');
      if (rafId) { cancelAnimationFrame(rafId); rafId = 0; }
    });
    audio.addEventListener('loadedmetadata', () => { durTime.textContent = fmt(audio.duration); });
    audio.addEventListener('timeupdate', () => {
      if (!dragging && isFinite(audio.duration) && audio.duration > 0) {
        setScrubVisual((audio.currentTime / audio.duration) * 1000);
        curTime.textContent = fmt(audio.currentTime);
        durTime.textContent = fmt(audio.duration);
      }
      syncLyrics(audio.currentTime, false);
    });
    audio.addEventListener('error', () => {
      streamBroken = true;
      coverWrap.classList.remove('playing');
      // Only auto-recover from mid-playback drops; initial click failures are handled directly by startOrResumePlayback()
      if (userWantsPlay && !inPlayFlow && !activeRefreshPromise && !refreshedInThisTap) {
        seamlessRefreshAndPlay();
      } else if (!activeRefreshPromise && !inPlayFlow) {
        setPlayBtnState('paused');
      }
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

    // Desktop keyboard shortcuts (Space play/pause, Left/Right seek 15s)
    document.addEventListener('keydown', (ev) => {
      if (ev.code === 'Space') {
        ev.preventDefault();
        if (audio.paused) startOrResumePlayback();
        else { userWantsPlay = false; audio.pause(); }
      } else if (ev.key === 'ArrowLeft' && audio.src) {
        ev.preventDefault();
        audio.currentTime = Math.max(0, audio.currentTime - 15);
        syncLyrics(audio.currentTime, true);
      } else if (ev.key === 'ArrowRight' && audio.src && isFinite(audio.duration)) {
        ev.preventDefault();
        audio.currentTime = Math.min(audio.duration, audio.currentTime + 15);
        syncLyrics(audio.currentTime, true);
      }
    });
  </script>
</body>
</html>`;
}

export function renderLandingHtml(baseUrl: string, repoUrl: string, kvEnabled: boolean): string {
  return `<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>声屿Music · 歌曲分享与网页版 LX 播放器</title>
  <style>
    body {
      margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
      background: radial-gradient(circle at top, #1A3629, #0B110E 65%);
      color: #F2F7F4; font-family: -apple-system, BlinkMacSystemFont, "HarmonyOS Sans SC", sans-serif;
      padding: 24px;
    }
    .card {
      max-width: 460px; width: 100%; background: rgba(24,34,29,0.82);
      border: 1px solid rgba(255,255,255,0.1); border-radius: 26px; padding: 32px 24px;
      text-align: center; box-shadow: 0 24px 60px rgba(0,0,0,0.45);
    }
    h1 { margin: 0 0 10px; font-size: 24px; }
    p { margin: 0 0 16px; font-size: 14px; color: #9FB0A6; line-height: 1.65; }
    .tag {
      display: inline-block; font-size: 12px; font-weight: 700; padding: 5px 12px;
      border-radius: 999px; background: rgba(169,239,173,0.16); color: #A9EFAD; margin-bottom: 18px;
    }
    .cta-row { display: flex; flex-direction: column; gap: 10px; margin-top: 8px; }
    a.btn {
      display: inline-flex; align-items: center; justify-content: center; height: 44px; padding: 0 22px;
      border-radius: 999px; text-decoration: none; font-weight: 700; font-size: 14px;
    }
    a.primary { background: #A9EFAD; color: #0E1F15; }
    a.secondary { background: rgba(255,255,255,0.09); color: #F2F7F4; border: 1px solid rgba(255,255,255,0.12); }
  </style>
</head>
<body>
  <div class="card">
    <h1>声屿Music</h1>
    <div class="tag">${kvEnabled ? '短链分享 · 网页版 LX 播放器已就绪' : '无状态分享 · 网页版 LX 播放器已就绪'}</div>
    <p>支持在网页端使用 <strong>LX Music 音源</strong> 与网易云、QQ音乐官方搜索在线听歌；同时为鸿蒙端 <strong>声屿Music</strong> 提供安全短链分享，音频失效时点击播放即可无感自动续链。</p>
    <p style="font-size:12px;opacity:0.78">服务地址：${escapeHtml(baseUrl)}</p>
    <div class="cta-row">
      <a class="btn primary" href="/player">进入网页版 LX 音源播放器</a>
      <a class="btn secondary" href="${escapeHtml(repoUrl)}" target="_blank" rel="noopener">查看 GitHub 开源仓库</a>
    </div>
  </div>
</body>
</html>`;
}
