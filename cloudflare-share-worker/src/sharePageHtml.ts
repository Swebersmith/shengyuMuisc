/**
 * Share Player Page (/s/:id, /m/:platform/:id) & Landing Page (/) HTML renderers.
 * Preserves 100% of existing Share UI & WeChat anti-XSS security while adding:
 *   - Non-intrusive "补充音频 / LX 解析" recovery drawer when an audio stream expires or fails
 *   - Shared localStorage LX source integration (imports from /player work automatically here)
 *   - Manual audio link replacement + optional KV persistence (POST /api/share/:id/audio)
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
      --glass-strong: rgba(24, 36, 30, 0.86);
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
    button, input, select { font-family: inherit; }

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

    /* Main Stage */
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
      padding: 24px 22px 22px; display: flex; flex-direction: column; gap: 16px;
    }
    .lyrics-panel {
      padding: 18px 16px; display: flex; flex-direction: column; gap: 10px;
      min-height: 290px;
    }
    @media (min-width: 820px) {
      .lyrics-panel { height: min(640px, calc(100vh - 150px)); padding: 24px 26px; }
    }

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
      text-align: center; font-size: 12px; color: #FFD3A8; min-height: 16px; line-height: 1.45;
    }

    /* Recovery Highlight Banner (shown when stream missing/expired) */
    .repair-callout {
      display: none; align-items: center; justify-content: space-between; gap: 10px;
      padding: 10px 12px; border-radius: 16px;
      background: rgba(255, 211, 168, 0.12); border: 1px solid rgba(255, 211, 168, 0.32);
      font-size: 12px; color: #FFE3C2; line-height: 1.4;
    }
    .repair-callout.show { display: flex; }
    .repair-callout button {
      flex-shrink: 0; padding: 6px 12px; border-radius: 999px; border: none;
      background: var(--accent); color: var(--dark); font-size: 11.5px; font-weight: 800; cursor: pointer;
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

    .sub-actions {
      display: flex; justify-content: center; gap: 14px; flex-wrap: wrap;
    }
    .sub-link-btn {
      background: none; border: none; padding: 4px 6px; cursor: pointer;
      color: var(--muted); font-size: 12px; font-weight: 600; text-decoration: none;
      display: inline-flex; align-items: center; gap: 5px;
    }
    .sub-link-btn:hover { color: var(--accent); }

    .footer {
      text-align: center; font-size: 12px; color: var(--muted); padding-top: 4px; line-height: 1.7;
    }
    .footer a { color: var(--accent); text-decoration: none; font-weight: 600; }

    /* Recovery Modal */
    .modal-bg {
      position: fixed; inset: 0; z-index: 90; display: none;
      align-items: center; justify-content: center; padding: 16px;
      background: rgba(0, 0, 0, 0.62); backdrop-filter: blur(8px);
    }
    .modal-bg.open { display: flex; }
    .modal {
      width: 100%; max-width: 480px; max-height: 86vh; overflow-y: auto;
      background: #131D18; border: 1px solid rgba(255,255,255,0.12); border-radius: 24px;
      padding: 20px; box-shadow: 0 28px 72px rgba(0,0,0,0.62);
      display: flex; flex-direction: column; gap: 14px;
    }
    .modal-head { display: flex; align-items: center; justify-content: space-between; gap: 10px; }
    .modal-title { font-size: 16px; font-weight: 800; }
    .close-x {
      width: 32px; height: 32px; border-radius: 50%; border: none;
      background: rgba(255,255,255,0.1); color: var(--text); font-size: 18px; cursor: pointer;
    }
    .rec-tabs { display: flex; gap: 6px; }
    .rec-tab {
      flex: 1; padding: 8px; border-radius: 12px; border: 1px solid rgba(255,255,255,0.1);
      background: rgba(255,255,255,0.06); color: var(--muted); font-size: 12.5px; font-weight: 700; cursor: pointer;
    }
    .rec-tab.active { background: var(--accent); color: var(--dark); border-color: transparent; }
    .rec-pane { display: none; flex-direction: column; gap: 10px; }
    .rec-pane.active { display: flex; }
    .field {
      width: 100%; padding: 10px 12px; border-radius: 12px;
      border: 1px solid rgba(255,255,255,0.13); background: rgba(255,255,255,0.06);
      color: var(--text); font-size: 13px; outline: none;
    }
    .field:focus { border-color: var(--accent); }
    .field option { background: #131D18; color: #F4F8F5; }
    .check-row {
      display: flex; align-items: center; gap: 8px; font-size: 12.5px; color: var(--muted); cursor: pointer;
    }
    .rec-note { font-size: 12px; color: var(--muted); line-height: 1.5; }
    .rec-status { font-size: 12px; color: #FFD3A8; min-height: 16px; line-height: 1.45; }
    .rec-btn-row { display: flex; gap: 8px; }
    .rec-btn {
      flex: 1; height: 40px; border-radius: 12px; border: none; cursor: pointer;
      font-size: 13px; font-weight: 800;
    }
    .rec-btn.primary { background: var(--accent); color: var(--dark); }
    .rec-btn.secondary { background: rgba(255,255,255,0.1); color: var(--text); border: 1px solid rgba(255,255,255,0.1); }
    .rec-btn:disabled { opacity: 0.45; cursor: not-allowed; }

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
      <a class="brand" href="/player" title="前往声屿Music Web LX 播放器">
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
            <div class="badges" id="badgesRow">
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

        <div class="repair-callout" id="repairCallout">
          <span>音频直链已失效？可用 LX 音源解析或手动补充新链接</span>
          <button id="calloutRepairBtn" type="button">补充音频</button>
        </div>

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

        <div class="sub-actions">
          <button class="sub-link-btn" id="openRepairBtn" type="button">
            <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M21 2v6h-6"/><path d="M3 12a9 9 0 0 1 15-6.7L21 8"/><path d="M3 22v-6h6"/><path d="M21 12a9 9 0 0 1-15 6.7L3 16"/></svg>
            <span>补充 / 更换音源</span>
          </button>
          <a class="sub-link-btn" href="/player">
            <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>
            <span>网页版 LX 播放器</span>
          </a>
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
      由 <a href="${escapeHtml(repoUrl)}" target="_blank" rel="noopener">声屿Music · HarmonyOS NEXT 开源音乐播放器</a> 分享 · <a href="/player">网页版 LX 播放器</a>
    </footer>
  </main>

  <!-- Audio Recovery Modal -->
  <div class="modal-bg" id="repairModal">
    <div class="modal" role="dialog" aria-modal="true" aria-label="补充或修复音频链接">
      <div class="modal-head">
        <div class="modal-title">补充 / 修复音频源</div>
        <button class="close-x" id="closeRepairBtn" type="button" aria-label="关闭">×</button>
      </div>

      <div class="rec-tabs">
        <button class="rec-tab active" data-rt="lx" type="button">LX 音源解析</button>
        <button class="rec-tab" data-rt="manual" type="button">手动补充直链</button>
      </div>

      <div class="rec-pane active" id="rt-lx">
        <div class="rec-note">使用你在「网页版 LX 播放器」导入的音源（或在此直接导入 .js 链接），实时重新解析本曲音频。</div>
        <select id="recLxSelect" class="field"></select>
        <div style="display:flex;gap:8px;">
          <input id="recLxUrlInput" class="field" type="url" placeholder="或直接输入 LX 音源 .js 链接导入…" style="flex:1;" />
          <button id="recLxImportBtn" class="rec-btn secondary" type="button" style="flex:0 0 88px;">导入</button>
        </div>
        <select id="recLxQuality" class="field">
          <option value="320k">音质：HQ 320k（推荐）</option>
          <option value="flac">音质：无损 FLAC</option>
          <option value="flac24bit">音质：Hi-Res 24bit</option>
          <option value="128k">音质：标准 128k</option>
        </select>
        ${shareId ? `<label class="check-row"><input id="recLxPersist" type="checkbox" checked /><span>同步更新此分享链接，让其他人打开也能直接播放</span></label>` : ''}
        <div class="rec-status" id="recLxStatus"></div>
        <div class="rec-btn-row">
          <button id="recLxRunBtn" class="rec-btn primary" type="button">解析并立即播放</button>
        </div>
      </div>

      <div class="rec-pane" id="rt-manual">
        <div class="rec-note">粘贴任意有效的公网音频直链（mp3 / flac / m4a 等），服务端校验为合法音频后即可播放或更新到当前分享页。</div>
        <input id="recManualUrl" class="field" type="url" placeholder="https://example.com/song.mp3" />
        <select id="recManualQuality" class="field">
          <option value="">音质标签（保持原样）</option>
          <option value="320k">320k</option>
          <option value="FLAC">FLAC</option>
          <option value="24bit">24bit</option>
          <option value="128k">128k</option>
        </select>
        <div class="rec-status" id="recManualStatus"></div>
        <div class="rec-btn-row">
          <button id="recManualLocalBtn" class="rec-btn secondary" type="button">仅本地试听</button>
          ${shareId ? `<button id="recManualSaveBtn" class="rec-btn primary" type="button">校验并更新分享页</button>` : ''}
        </div>
      </div>
    </div>
  </div>

  <div class="toast" id="toast"></div>
  <audio id="audioEl" preload="metadata" playsinline webkit-playsinline="true"></audio>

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
    const repairCallout = document.getElementById('repairCallout');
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
      toastTimer = setTimeout(() => toastEl.classList.remove('show'), 2400);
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

    function applyNewAudioSource(srcUrl, qualityText) {
      audio.src = srcUrl;
      playBtn.disabled = false;
      backBtn.disabled = false;
      fwdBtn.disabled = false;
      repairCallout.classList.remove('show');
      if (qualityText && qualityBadgeEl) {
        qualityBadgeEl.textContent = qualityText;
        qualityBadgeEl.style.display = 'inline-block';
      }
      setupMediaSession();
      audio.play().catch(() => {});
    }

    if (DATA.audioEndpoint) {
      audio.src = DATA.audioEndpoint;
      setupMediaSession();
    } else {
      playBtn.disabled = true;
      backBtn.disabled = true;
      fwdBtn.disabled = true;
      statusNote.textContent = '此分享未附带实时音频流';
      repairCallout.classList.add('show');
    }

    playBtn.addEventListener('click', () => {
      if (!audio.src) return;
      if (audio.paused) {
        setPlayBtnState('loading');
        statusNote.textContent = '正在缓冲音频…';
        audio.play().then(() => {
          statusNote.textContent = '';
          repairCallout.classList.remove('show');
        }).catch(() => {
          setPlayBtnState('paused');
          statusNote.textContent = '当前音频直链可能已过期';
          repairCallout.classList.add('show');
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
      repairCallout.classList.remove('show');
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
      setPlayBtnState('paused');
      coverWrap.classList.remove('playing');
      statusNote.textContent = '音频直链已失效或受限';
      repairCallout.classList.add('show');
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

    // ==================== Expired Share Audio Recovery Drawer ====================
    const repairModal = document.getElementById('repairModal');
    const recLxSelect = document.getElementById('recLxSelect');
    const recLxUrlInput = document.getElementById('recLxUrlInput');
    const recLxImportBtn = document.getElementById('recLxImportBtn');
    const recLxQuality = document.getElementById('recLxQuality');
    const recLxPersist = document.getElementById('recLxPersist');
    const recLxStatus = document.getElementById('recLxStatus');
    const recLxRunBtn = document.getElementById('recLxRunBtn');
    const recManualUrl = document.getElementById('recManualUrl');
    const recManualQuality = document.getElementById('recManualQuality');
    const recManualStatus = document.getElementById('recManualStatus');
    const recManualLocalBtn = document.getElementById('recManualLocalBtn');
    const recManualSaveBtn = document.getElementById('recManualSaveBtn');

    function populateLxSelect() {
      const list = LX.listSources();
      const activeId = LX.getActiveId();
      recLxSelect.innerHTML = '';
      if (list.length === 0) {
        const opt = document.createElement('option');
        opt.value = '';
        opt.textContent = '（暂未导入 LX 音源，请在下方粘贴 .js 链接导入）';
        recLxSelect.appendChild(opt);
      } else {
        list.forEach((src) => {
          const opt = document.createElement('option');
          opt.value = src.id;
          opt.textContent = src.name + (src.version ? ' v' + src.version : '');
          if (src.id === activeId) opt.selected = true;
          recLxSelect.appendChild(opt);
        });
      }
    }

    function openRepairModal() {
      populateLxSelect();
      recLxStatus.textContent = '';
      recManualStatus.textContent = '';
      repairModal.classList.add('open');
      // Hydrate default cloud KV sources so even first-time visitors can 1-click repair expired shares!
      LX.syncFromCloud({ force: false }).then((r) => {
        if (r && r.applied) {
          populateLxSelect();
          if (r.activeRecord) {
            recLxSelect.value = r.activeRecord.id;
            recLxStatus.textContent = '已自动加载站点云端默认音源「' + r.activeRecord.name + '」';
          }
        }
      }).catch(() => {});
    }
    document.getElementById('openRepairBtn').addEventListener('click', openRepairModal);
    document.getElementById('calloutRepairBtn').addEventListener('click', openRepairModal);
    document.getElementById('closeRepairBtn').addEventListener('click', () => repairModal.classList.remove('open'));
    repairModal.addEventListener('click', (ev) => { if (ev.target === repairModal) repairModal.classList.remove('open'); });

    document.querySelectorAll('.rec-tab').forEach((tab) => {
      tab.addEventListener('click', () => {
        const key = tab.getAttribute('data-rt');
        document.querySelectorAll('.rec-tab').forEach((t) => t.classList.toggle('active', t === tab));
        document.querySelectorAll('.rec-pane').forEach((p) => p.classList.toggle('active', p.id === 'rt-' + key));
      });
    });

    async function persistAudioToShare(audioUrl, quality) {
      if (!DATA.shareId) return null;
      const resp = await fetch('/api/share/' + encodeURIComponent(DATA.shareId) + '/audio', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ audioUrl, quality: quality || '' })
      });
      const json = await resp.json();
      if (!resp.ok || !json || !json.ok) {
        throw new Error((json && json.error) || '更新分享页音频失败');
      }
      return json;
    }

    recLxImportBtn.addEventListener('click', async () => {
      const u = recLxUrlInput.value.trim();
      if (!u) { recLxStatus.textContent = '请先输入 LX 音源 .js 链接'; return; }
      recLxImportBtn.disabled = true;
      recLxStatus.textContent = '正在拉取 LX 音源脚本…';
      try {
        const rec = await LX.importFromUrl(u);
        recLxUrlInput.value = '';
        populateLxSelect();
        recLxSelect.value = rec.id;
        recLxStatus.textContent = '已导入「' + rec.name + '」，点击下方按钮即可解析播放';
      } catch (e) {
        recLxStatus.textContent = (e && e.message) || '导入失败';
      } finally {
        recLxImportBtn.disabled = false;
      }
    });

    recLxRunBtn.addEventListener('click', async () => {
      const pickedId = recLxSelect.value;
      const src = LX.listSources().find((x) => x.id === pickedId);
      if (!src) {
        recLxStatus.textContent = '请先导入一个有效的 LX 音源脚本';
        return;
      }
      recLxRunBtn.disabled = true;
      recLxStatus.textContent = '正在启动隔离沙箱并初始化「' + src.name + '」…';
      try {
        const st = await LX.loadScript(src);
        if (st.state !== 'ready') throw new Error(st.message || '音源初始化失败');
        recLxStatus.textContent = '正在解析「' + DATA.title + '」(' + recLxQuality.value + ')…';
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
        const resolved = await LX.resolveTrackAudio(trackObj, recLxQuality.value);
        let playUrl = resolved.proxyUrl;
        let updatedShare = false;
        if (DATA.shareId && recLxPersist && recLxPersist.checked) {
          recLxStatus.textContent = '解析成功，正在同步更新分享链接音频流…';
          try {
            const saved = await persistAudioToShare(resolved.url, resolved.quality);
            if (saved && saved.audioEndpoint) {
              playUrl = saved.audioEndpoint;
              updatedShare = true;
            }
          } catch (saveErr) {
            recLxStatus.textContent = '本地可播，但更新分享页失败：' + ((saveErr && saveErr.message) || '');
          }
        }
        applyNewAudioSource(playUrl, resolved.quality);
        repairModal.classList.remove('open');
        showToast(updatedShare ? '已解析并同步更新此分享链接！' : '已通过 LX 音源解析播放（' + resolved.quality + '）');
      } catch (e) {
        recLxStatus.textContent = (e && e.message) || '解析失败';
      } finally {
        recLxRunBtn.disabled = false;
      }
    });

    recManualLocalBtn.addEventListener('click', async () => {
      const u = recManualUrl.value.trim();
      if (!/^https?:\\/\\//i.test(u)) {
        recManualStatus.textContent = '请输入以 http:// 或 https:// 开头的音频直链';
        return;
      }
      recManualLocalBtn.disabled = true;
      recManualStatus.textContent = '正在生成安全代理播放链接…';
      try {
        const proxyUrl = await LX.wrapAudioUrlForPlayback(u, DATA.platform);
        applyNewAudioSource(proxyUrl, recManualQuality.value);
        repairModal.classList.remove('open');
        showToast('已切换为手动补充音频');
      } catch (e) {
        recManualStatus.textContent = (e && e.message) || '切换失败';
      } finally {
        recManualLocalBtn.disabled = false;
      }
    });

    if (recManualSaveBtn) {
      recManualSaveBtn.addEventListener('click', async () => {
        const u = recManualUrl.value.trim();
        if (!/^https?:\\/\\//i.test(u)) {
          recManualStatus.textContent = '请输入以 http:// 或 https:// 开头的音频直链';
          return;
        }
        recManualSaveBtn.disabled = true;
        recManualStatus.textContent = '服务端正在校验音频有效性并更新分享页…';
        try {
          const saved = await persistAudioToShare(u, recManualQuality.value);
          applyNewAudioSource(saved.audioEndpoint, saved.quality || recManualQuality.value);
          repairModal.classList.remove('open');
          showToast('校验通过，已更新此分享链接的音频流！');
        } catch (e) {
          recManualStatus.textContent = (e && e.message) || '校验或更新失败';
        } finally {
          recManualSaveBtn.disabled = false;
        }
      });
    }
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
    <p>支持在网页端导入自定义 <strong>LX Music 音源脚本</strong>，接入网易云、QQ音乐等官方实时搜索与同步歌词；同时为鸿蒙端 <strong>声屿Music</strong> 提供安全短链分享，音频失效时可一键重新解析或手动补充直链。</p>
    <p style="font-size:12px;opacity:0.78">服务地址：${escapeHtml(baseUrl)}</p>
    <div class="cta-row">
      <a class="btn primary" href="/player">进入网页版 LX 音源播放器</a>
      <a class="btn secondary" href="${escapeHtml(repoUrl)}" target="_blank" rel="noopener">查看 GitHub 开源仓库</a>
    </div>
  </div>
</body>
</html>`;
}
