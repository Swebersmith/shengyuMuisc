/**
 * 声屿Music · 网页版 LX 音源播放器 (/player, /web)
 * Multi-device responsive design:
 *   - Small & Standard Phones (< 768px): compact 1-row floating mini-bar while browsing,
 *     full scrubber + controls in Now Playing view, 16px inputs (no iOS zoom), bottom-sheet modals,
 *     safe-area insets for notches/home bars & rotated landscape phones.
 *   - Foldables & Portrait Tablets (640px - 919px): spacious 2-col hot charts, full-dvh lyrics.
 *   - Landscape Tablets, Laptops & Wide Desktop (>= 920px / >= 1360px): dual-pane independent
 *     scrolling workspace, ambient artwork backdrop, full 3-column player bar with mute/volume,
 *     and desktop keyboard shortcuts (Space, Left/Right, Up/Down, /, Esc).
 */

import { escapeHtml, safeEmbedJson } from './shared';
import { LX_CLIENT_JS } from './lxClientRuntime';

export function renderWebPlayerHtml(baseUrl: string, repoUrl: string, backupAudioEnabled: boolean): string {
  const cfg = { baseUrl, repoUrl, backupAudioEnabled };

  return `<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
  <title>声屿Music Web · LX 音源在线播放器</title>
  <meta name="description" content="声屿Music 网页版 LX 音源播放器，支持导入自定义 LX 音源脚本、网易云与 QQ 音乐官方搜索、实时同步歌词与一键生成歌曲分享页。" />
  <meta id="themeColorMeta" name="theme-color" content="#0B110E" />
  <style>
    :root {
      --bg: #0B110E;
      --bg-grad: radial-gradient(circle at 18% 8%, rgba(42, 114, 78, 0.42), #0B110E 58%);
      --panel: rgba(20, 30, 25, 0.74);
      --panel-solid: #141E19;
      --panel-hover: rgba(255, 255, 255, 0.06);
      --input-bg: rgba(255, 255, 255, 0.075);
      --border: rgba(255, 255, 255, 0.10);
      --text: #F2F7F4;
      --muted: rgba(226, 238, 231, 0.64);
      --faint: rgba(226, 238, 231, 0.38);
      --accent: #A9EFAD;
      --accent-2: #9EE8E5;
      --accent-ink: #0A1B12;
      --warn: #FFD39E;
      --danger: #FF8C8C;
      --shadow: 0 18px 50px rgba(0, 0, 0, 0.42);
      --ambient-opacity: 0.24;
      --pct: 0%;
      --topbar-h: 58px;
      --bar-h: 82px;
    }
    html[data-theme="light"] {
      --bg: #F3F7F4;
      --bg-grad: radial-gradient(circle at 18% 8%, rgba(169, 239, 173, 0.36), #F3F7F4 62%);
      --panel: rgba(255, 255, 255, 0.84);
      --panel-solid: #FFFFFF;
      --panel-hover: rgba(16, 40, 28, 0.05);
      --input-bg: rgba(16, 40, 28, 0.06);
      --border: rgba(16, 40, 28, 0.10);
      --text: #102018;
      --muted: rgba(16, 32, 24, 0.62);
      --faint: rgba(16, 32, 24, 0.40);
      --accent: #188B4E;
      --accent-2: #0E7E8A;
      --accent-ink: #FFFFFF;
      --warn: #B85D00;
      --danger: #C93535;
      --shadow: 0 14px 38px rgba(16, 40, 28, 0.10);
      --ambient-opacity: 0.14;
    }
    * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
    html, body {
      margin: 0; padding: 0; min-height: 100%; min-height: 100dvh;
      background: var(--bg); color: var(--text);
      font-family: -apple-system, BlinkMacSystemFont, "HarmonyOS Sans SC", "SF Pro Display", "PingFang SC", "Microsoft YaHei", sans-serif;
      overflow-x: hidden;
    }
    button, input, textarea, select { font-family: inherit; }

    /* Fixed Ambient Backdrop (avoids mobile background-attachment: fixed jank) */
    .bg-layer {
      position: fixed; inset: 0; z-index: 0; pointer-events: none; overflow: hidden;
      background: var(--bg-grad);
    }
    .bg-layer img {
      width: 100%; height: 100%; object-fit: cover;
      transform: scale(1.28); filter: blur(80px) saturate(1.3);
      opacity: 0; transition: opacity 0.7s ease;
    }
    .bg-layer img.visible { opacity: var(--ambient-opacity); }

    /* Subtle Custom Scrollbar for Desktop */
    ::-webkit-scrollbar { width: 6px; height: 6px; }
    ::-webkit-scrollbar-track { background: transparent; }
    ::-webkit-scrollbar-thumb { background: rgba(128, 150, 138, 0.25); border-radius: 999px; }
    ::-webkit-scrollbar-thumb:hover { background: rgba(128, 150, 138, 0.45); }

    /* Top Bar */
    .topbar {
      position: sticky; top: 0; z-index: 30;
      display: flex; align-items: center; justify-content: space-between; gap: 10px;
      padding: max(10px, env(safe-area-inset-top)) max(16px, env(safe-area-inset-right)) 10px max(16px, env(safe-area-inset-left));
      min-height: var(--topbar-h);
      background: color-mix(in srgb, var(--panel-solid) 82%, transparent);
      backdrop-filter: blur(22px); -webkit-backdrop-filter: blur(22px);
      border-bottom: 1px solid var(--border);
    }
    .brand {
      display: inline-flex; align-items: center; gap: 8px;
      text-decoration: none; color: var(--text); font-weight: 800; font-size: 15px;
      letter-spacing: -0.01em; flex-shrink: 0;
    }
    .brand-dot {
      width: 28px; height: 28px; border-radius: 50%;
      background: var(--accent); color: var(--accent-ink);
      display: inline-flex; align-items: center; justify-content: center;
      box-shadow: 0 0 18px color-mix(in srgb, var(--accent) 35%, transparent);
    }
    .brand-sub {
      font-size: 10.5px; font-weight: 700; padding: 2px 7px; border-radius: 999px;
      background: var(--input-bg); color: var(--accent);
    }
    .top-actions { display: flex; align-items: center; gap: 8px; min-width: 0; }
    .lx-pill {
      display: inline-flex; align-items: center; gap: 7px;
      height: 36px; padding: 0 13px; border-radius: 999px;
      border: 1px solid var(--border); background: var(--input-bg); color: var(--text);
      font-size: 12.5px; font-weight: 700; cursor: pointer; max-width: 240px;
      transition: transform 0.14s ease, border-color 0.2s ease, background 0.2s ease;
    }
    @media (hover: hover) { .lx-pill:hover { border-color: var(--accent); } }
    .lx-pill:active { transform: scale(0.97); }
    .lx-pill span.lbl { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .dot { width: 8px; height: 8px; border-radius: 50%; flex-shrink: 0; background: var(--faint); }
    .dot.ready { background: #36D97A; box-shadow: 0 0 10px rgba(54, 217, 122, 0.7); }
    .dot.loading { background: #F5B841; animation: pulse 1s infinite; }
    .dot.error { background: var(--danger); }
    @keyframes pulse { 0%, 100% { opacity: 1; } 50% { opacity: 0.35; } }

    .icon-pill {
      width: 36px; height: 36px; border-radius: 50%; border: 1px solid var(--border);
      background: var(--input-bg); color: var(--text); cursor: pointer;
      display: inline-flex; align-items: center; justify-content: center; flex-shrink: 0;
      transition: transform 0.14s ease, background 0.2s ease;
    }
    @media (hover: hover) { .icon-pill:hover { background: var(--panel-hover); } }
    .icon-pill:active { transform: scale(0.92); }

    @media (max-width: 460px) {
      .topbar { padding-left: max(12px, env(safe-area-inset-left)); padding-right: max(12px, env(safe-area-inset-right)); }
      .brand-sub { display: none; }
      .lx-pill { max-width: min(46vw, 172px); height: 34px; padding: 0 10px; font-size: 12px; }
      .icon-pill { width: 34px; height: 34px; }
    }

    /* Mobile / Portrait-Tablet Sticky View Switcher */
    .mobile-tabs {
      position: sticky; top: var(--topbar-h); z-index: 25;
      display: flex; gap: 6px;
      padding: 8px max(12px, env(safe-area-inset-right)) 8px max(12px, env(safe-area-inset-left));
      background: color-mix(in srgb, var(--bg) 76%, transparent);
      backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px);
      border-bottom: 1px solid var(--border);
    }
    .m-tab {
      flex: 1; height: 36px; border-radius: 12px; border: 1px solid transparent;
      background: var(--input-bg); color: var(--muted); font-size: 13px; font-weight: 700;
      cursor: pointer; display: inline-flex; align-items: center; justify-content: center; gap: 6px;
      transition: all 0.18s ease;
    }
    .m-tab.active { background: var(--accent); color: var(--accent-ink); }
    .m-tab-dot {
      width: 6px; height: 6px; border-radius: 50%; background: var(--accent); display: none;
    }
    .m-tab.has-track:not(.active) .m-tab-dot { display: inline-block; }
    @media (min-width: 920px) { .mobile-tabs { display: none; } }

    /* Main Workspace Grid */
    .workspace {
      position: relative; z-index: 1;
      max-width: 1320px; width: 100%; margin: 0 auto;
      padding: 12px max(12px, env(safe-area-inset-right)) calc(90px + env(safe-area-inset-bottom)) max(12px, env(safe-area-inset-left));
      display: grid; grid-template-columns: minmax(0, 1fr); gap: 14px;
    }
    .workspace[data-view="now"] {
      padding-bottom: calc(136px + env(safe-area-inset-bottom));
    }

    /* Dual-Pane Independent-Scroll Desktop Layout (>= 920px) */
    @media (min-width: 920px) {
      .workspace {
        grid-template-columns: minmax(0, 1.18fr) minmax(360px, 0.82fr);
        padding: 16px max(20px, env(safe-area-inset-right)) 16px max(20px, env(safe-area-inset-left));
        height: calc(100dvh - var(--topbar-h) - var(--bar-h));
        gap: 18px; align-items: stretch; overflow: hidden;
      }
      .workspace[data-view="now"] { padding-bottom: 16px; }
    }
    @media (min-width: 1360px) {
      .workspace {
        max-width: 1480px;
        grid-template-columns: minmax(0, 1.2fr) minmax(430px, 0.8fr);
        gap: 22px;
      }
    }

    .card {
      background: var(--panel);
      backdrop-filter: blur(28px); -webkit-backdrop-filter: blur(28px);
      border: 1px solid var(--border); border-radius: 22px;
      box-shadow: var(--shadow);
      min-width: 0; max-width: 100%;
    }

    /* Mobile / Portrait-Tablet Pane Visibility */
    @media (max-width: 919px) {
      .workspace[data-view="search"] .right-col { display: none; }
      .workspace[data-view="now"] .left-col { display: none; }
    }

    /* Left Column: Search & Discovery */
    .search-card {
      padding: 14px; display: flex; flex-direction: column; gap: 12px; min-height: 0; min-width: 0; max-width: 100%;
    }
    .left-scroll { min-width: 0; max-width: 100%; }
    @media (min-width: 640px) { .search-card { padding: 18px; gap: 14px; } }
    @media (min-width: 920px) {
      .search-card { height: 100%; overflow: hidden; }
      .left-scroll { flex: 1; min-height: 0; overflow-y: auto; padding-right: 4px; }
    }
    .plat-tabs {
      display: flex; gap: 6px; width: 100%; min-width: 0; max-width: 100%;
      overflow-x: auto; scrollbar-width: none; padding-bottom: 2px;
      -webkit-overflow-scrolling: touch; flex-shrink: 0;
    }
    .plat-tabs::-webkit-scrollbar { display: none; }
    .plat-btn {
      padding: 7px 14px; border-radius: 999px; border: 1px solid var(--border);
      background: var(--input-bg); color: var(--muted); font-size: 12.5px; font-weight: 700;
      cursor: pointer; white-space: nowrap; transition: all 0.16s ease; flex-shrink: 0;
    }
    .plat-btn.active { background: var(--accent); color: var(--accent-ink); border-color: transparent; }

    .search-row { display: flex; gap: 8px; flex-shrink: 0; }
    .search-input-wrap { flex: 1; position: relative; display: flex; align-items: center; min-width: 0; }
    .search-input {
      width: 100%; height: 42px; padding: 0 36px 0 38px; border-radius: 14px;
      border: 1px solid var(--border); background: var(--input-bg); color: var(--text);
      font-size: 14px; outline: none; transition: border-color 0.2s ease;
    }
    .search-input:focus { border-color: var(--accent); }
    .search-ico {
      position: absolute; left: 12px; color: var(--muted); pointer-events: none;
      display: inline-flex; align-items: center;
    }
    .clear-btn {
      position: absolute; right: 6px; width: 28px; height: 28px; border-radius: 50%;
      border: none; background: transparent; color: var(--muted); cursor: pointer;
      display: none; align-items: center; justify-content: center;
    }
    .clear-btn.show { display: inline-flex; }
    .search-go {
      height: 42px; padding: 0 18px; border-radius: 14px; border: none;
      background: var(--accent); color: var(--accent-ink); font-size: 13.5px; font-weight: 800;
      cursor: pointer; flex-shrink: 0; transition: transform 0.14s ease, opacity 0.2s ease;
    }
    .search-go:active { transform: scale(0.96); }

    .notice-banner {
      display: flex; align-items: center; justify-content: space-between; gap: 10px;
      padding: 10px 13px; border-radius: 14px; flex-shrink: 0;
      background: color-mix(in srgb, var(--accent) 12%, transparent);
      border: 1px solid color-mix(in srgb, var(--accent) 28%, transparent);
      font-size: 12px; line-height: 1.45;
    }
    .notice-banner button {
      flex-shrink: 0; padding: 6px 12px; border-radius: 999px; border: none;
      background: var(--accent); color: var(--accent-ink); font-size: 12px; font-weight: 800; cursor: pointer;
    }

    /* Discovery (History + Hot Search) */
    .section-head { display: flex; align-items: center; justify-content: space-between; margin: 2px 2px 8px; }
    .section-title { font-size: 13px; font-weight: 800; color: var(--muted); letter-spacing: 0.02em; }
    .text-btn {
      background: none; border: none; color: var(--muted); font-size: 12.5px; font-weight: 600; cursor: pointer; padding: 4px 6px;
    }
    @media (hover: hover) { .text-btn:hover { color: var(--accent); } }
    .chips { display: flex; flex-wrap: wrap; gap: 7px; margin-bottom: 14px; }
    .chip {
      padding: 7px 12px; border-radius: 999px; border: 1px solid var(--border);
      background: var(--input-bg); color: var(--text); font-size: 12.5px; cursor: pointer;
      transition: all 0.15s ease;
    }
    @media (hover: hover) { .chip:hover { border-color: var(--accent); color: var(--accent); } }

    .hot-grid { display: grid; grid-template-columns: minmax(0, 1fr); gap: 12px; }
    @media (min-width: 580px) { .hot-grid { grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); } }
    .hot-box {
      padding: 13px; border-radius: 18px; border: 1px solid var(--border); background: var(--input-bg);
      min-width: 0; max-width: 100%;
    }
    .hot-box-title { font-size: 13px; font-weight: 800; margin-bottom: 8px; display: flex; align-items: center; gap: 6px; }
    .hot-list { display: flex; flex-direction: column; gap: 2px; }
    .hot-row {
      display: flex; align-items: center; gap: 8px; padding: 8px; border-radius: 10px;
      border: none; background: transparent; color: var(--text); cursor: pointer;
      text-align: left; font-size: 13px; transition: background 0.14s ease;
    }
    @media (hover: hover) { .hot-row:hover { background: var(--panel-hover); } }
    .hot-row:active { background: var(--panel-hover); }
    .hot-num { width: 18px; font-size: 12px; font-weight: 800; color: var(--faint); text-align: center; flex-shrink: 0; }
    .hot-num.top { color: var(--accent); }
    .hot-word { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .hot-badge {
      font-size: 10px; font-weight: 800; padding: 1px 5px; border-radius: 5px; flex-shrink: 0;
      background: color-mix(in srgb, var(--accent) 22%, transparent); color: var(--accent);
    }

    /* Track Results */
    .track-list { display: flex; flex-direction: column; gap: 4px; }
    .track-row {
      display: flex; align-items: center; gap: 10px; padding: 9px 10px;
      border-radius: 14px; cursor: pointer; transition: background 0.15s ease;
      border: 1px solid transparent;
    }
    @media (hover: hover) { .track-row:hover { background: var(--panel-hover); } }
    .track-row:active { background: var(--panel-hover); }
    .track-row.active {
      background: color-mix(in srgb, var(--accent) 13%, transparent);
      border-color: color-mix(in srgb, var(--accent) 30%, transparent);
    }
    .track-cover {
      width: 44px; height: 44px; border-radius: 10px; overflow: hidden; flex-shrink: 0;
      background: linear-gradient(135deg, #27533E, #121E18);
      display: flex; align-items: center; justify-content: center; color: var(--accent);
    }
    .track-cover img { width: 100%; height: 100%; object-fit: cover; display: block; }
    .track-info { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px; }
    .track-title { font-size: 14px; font-weight: 700; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .track-row.active .track-title { color: var(--accent); }
    .track-sub {
      font-size: 12px; color: var(--muted); overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
      display: flex; align-items: center; gap: 6px;
    }
    .q-mini {
      font-size: 10px; font-weight: 700; padding: 1px 5px; border-radius: 4px;
      background: var(--input-bg); color: var(--accent-2); flex-shrink: 0;
    }
    .track-dur { font-size: 11.5px; color: var(--faint); font-variant-numeric: tabular-nums; flex-shrink: 0; }
    .row-actions { display: flex; align-items: center; gap: 2px; flex-shrink: 0; }
    .mini-btn {
      width: 34px; height: 34px; border-radius: 50%; border: none;
      background: transparent; color: var(--muted); cursor: pointer;
      display: inline-flex; align-items: center; justify-content: center;
      transition: background 0.14s ease, color 0.14s ease;
    }
    @media (hover: hover) { .mini-btn:hover { background: var(--input-bg); color: var(--accent); } }
    .mini-btn:active { background: var(--input-bg); color: var(--accent); }
    @media (max-width: 480px) {
      .track-row { padding: 8px 6px; gap: 9px; }
      .track-dur { display: none; }
      .mini-btn { width: 36px; height: 36px; }
    }

    .load-more-btn {
      width: 100%; height: 42px; border-radius: 14px; border: 1px solid var(--border);
      background: var(--input-bg); color: var(--text); font-size: 13px; font-weight: 700;
      cursor: pointer; margin-top: 8px;
    }
    @media (hover: hover) { .load-more-btn:hover { border-color: var(--accent); color: var(--accent); } }
    .empty-state {
      text-align: center; padding: 36px 16px; color: var(--muted); font-size: 13.5px; line-height: 1.6;
    }

    /* Right Column: Now Playing + Lyrics + Queue */
    .now-card {
      padding: 16px; display: flex; flex-direction: column; gap: 12px; min-height: 0;
    }
    @media (min-width: 640px) { .now-card { padding: 20px; gap: 14px; } }
    @media (min-width: 920px) { .now-card { height: 100%; overflow: hidden; } }

    .now-switch { display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-shrink: 0; }
    .seg-tabs { display: inline-flex; padding: 3px; border-radius: 12px; background: var(--input-bg); }
    .seg-btn {
      padding: 6px 13px; border-radius: 9px; border: none; background: transparent;
      color: var(--muted); font-size: 12.5px; font-weight: 700; cursor: pointer;
    }
    .seg-btn.active { background: var(--accent); color: var(--accent-ink); }

    .now-hero { display: flex; align-items: center; gap: 14px; flex-shrink: 0; }
    .now-cover {
      width: 72px; height: 72px; border-radius: 16px; overflow: hidden; flex-shrink: 0;
      background: linear-gradient(135deg, #27533E, #121E18);
      border: 1px solid var(--border); box-shadow: 0 10px 26px rgba(0,0,0,0.34);
      display: flex; align-items: center; justify-content: center; color: var(--accent);
      transition: transform 0.4s cubic-bezier(0.22, 1, 0.36, 1);
    }
    @media (min-width: 640px) { .now-cover { width: 86px; height: 86px; border-radius: 18px; } }
    @media (min-width: 1360px) { .now-cover { width: 100px; height: 100px; border-radius: 20px; } }
    .now-cover.playing { transform: scale(1.04); }
    .now-cover img { width: 100%; height: 100%; object-fit: cover; display: block; }
    .now-meta { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 4px; }
    .now-title { font-size: 16.5px; font-weight: 800; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    @media (min-width: 1360px) { .now-title { font-size: 19px; } }
    .now-artist { font-size: 12.5px; color: var(--muted); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .now-badges { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 2px; }
    .badge {
      font-size: 10.5px; font-weight: 700; padding: 2px 8px; border-radius: 999px;
      background: var(--input-bg); color: var(--text);
    }
    .badge.accent { background: color-mix(in srgb, var(--accent) 20%, transparent); color: var(--accent); }

    .now-toolbar {
      display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-wrap: wrap; flex-shrink: 0;
    }
    .qual-pills { display: inline-flex; gap: 4px; flex-wrap: wrap; }
    .qual-btn {
      padding: 5px 10px; border-radius: 9px; border: 1px solid var(--border);
      background: var(--input-bg); color: var(--muted); font-size: 11.5px; font-weight: 700; cursor: pointer;
    }
    .qual-btn.active { background: var(--accent); color: var(--accent-ink); border-color: transparent; }
    .share-now-btn {
      display: inline-flex; align-items: center; gap: 5px;
      padding: 6px 12px; border-radius: 999px; border: none;
      background: var(--accent); color: var(--accent-ink); font-size: 12px; font-weight: 800;
      cursor: pointer; transition: opacity 0.15s ease;
    }
    .share-now-btn:disabled { opacity: 0.4; cursor: not-allowed; }

    .status-line {
      font-size: 12px; color: var(--warn); min-height: 0; line-height: 1.45; flex-shrink: 0;
    }
    .status-line:empty { display: none; }

    /* Synced Lyrics Box (fills available vertical height cleanly on every screen) */
    .lyrics-box {
      position: relative; flex: 1; min-height: 220px;
      height: clamp(260px, calc(100dvh - 410px), 540px);
      overflow-y: auto; padding: 110px 8px; text-align: center; scrollbar-width: none;
      overscroll-behavior: contain;
      -webkit-mask-image: linear-gradient(180deg, transparent 0%, #000 16%, #000 84%, transparent 100%);
      mask-image: linear-gradient(180deg, transparent 0%, #000 16%, #000 84%, transparent 100%);
    }
    @media (min-width: 920px) { .lyrics-box { height: auto; min-height: 0; padding: 140px 14px; } }
    .lyrics-box::-webkit-scrollbar { display: none; }
    .lrc-line {
      padding: 8px 10px; border-radius: 12px; cursor: pointer;
      color: var(--faint); transition: color 0.25s ease, transform 0.25s cubic-bezier(0.22, 1, 0.36, 1);
    }
    @media (hover: hover) { .lrc-line:hover { color: var(--muted); background: var(--panel-hover); } }
    .lrc-main { font-size: 14.5px; font-weight: 500; line-height: 1.52; }
    .lrc-trans { font-size: 12px; margin-top: 2px; opacity: 0.8; }
    .lrc-line.active { color: var(--text); transform: scale(1.03); }
    .lrc-line.active .lrc-main { font-size: 17px; font-weight: 800; color: var(--accent); }
    @media (min-width: 1360px) {
      .lrc-main { font-size: 15.5px; }
      .lrc-line.active .lrc-main { font-size: 19px; }
    }

    .queue-box {
      display: none; flex-direction: column; gap: 4px;
      flex: 1; min-height: 200px; max-height: calc(100dvh - 380px); overflow-y: auto;
    }
    @media (min-width: 920px) { .queue-box { max-height: none; min-height: 0; } }
    .queue-box.show { display: flex; }

    /* Adaptive Bottom Player Bar */
    .player-bar {
      position: fixed; left: 0; right: 0; bottom: 0; z-index: 40;
      padding: 8px max(12px, env(safe-area-inset-right)) max(10px, env(safe-area-inset-bottom)) max(12px, env(safe-area-inset-left));
      background: color-mix(in srgb, var(--panel-solid) 90%, transparent);
      backdrop-filter: blur(26px); -webkit-backdrop-filter: blur(26px);
      border-top: 1px solid var(--border);
      box-shadow: 0 -10px 30px rgba(0, 0, 0, 0.22);
    }
    /* Slim top progress line visible in compact mobile browse mode */
    .bar-mini-progress {
      position: absolute; left: 0; right: 0; top: 0; height: 2.5px;
      background: var(--input-bg); overflow: hidden; display: none;
    }
    .bar-mini-progress > i {
      display: block; height: 100%; width: var(--pct); background: var(--accent);
      transition: width 0.1s linear;
    }
    .bar-inner {
      max-width: 1440px; margin: 0 auto;
      display: grid; grid-template-columns: minmax(0, 1fr) auto; gap: 8px 12px; align-items: center;
    }
    .bar-track { display: flex; align-items: center; gap: 10px; min-width: 0; cursor: pointer; }
    .bar-cover {
      width: 44px; height: 44px; border-radius: 10px; overflow: hidden; flex-shrink: 0;
      background: linear-gradient(135deg, #27533E, #121E18);
      display: flex; align-items: center; justify-content: center; color: var(--accent);
    }
    .bar-cover img { width: 100%; height: 100%; object-fit: cover; display: block; }
    .bar-meta { min-width: 0; }
    .bar-title { font-size: 13.5px; font-weight: 800; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .bar-artist { font-size: 11.5px; color: var(--muted); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }

    .bar-center { display: flex; flex-direction: column; gap: 5px; }
    .bar-controls { display: flex; align-items: center; justify-content: center; gap: 10px; }
    .ctrl-btn {
      width: 36px; height: 36px; border-radius: 50%; border: none;
      background: transparent; color: var(--text); cursor: pointer;
      display: inline-flex; align-items: center; justify-content: center;
      transition: background 0.14s ease, transform 0.14s ease;
    }
    @media (hover: hover) { .ctrl-btn:hover { background: var(--input-bg); } }
    .ctrl-btn:active { transform: scale(0.9); background: var(--input-bg); }
    .ctrl-play {
      width: 42px; height: 42px; border-radius: 50%; border: none;
      background: var(--accent); color: var(--accent-ink); cursor: pointer;
      display: inline-flex; align-items: center; justify-content: center; flex-shrink: 0;
      box-shadow: 0 6px 18px color-mix(in srgb, var(--accent) 30%, transparent);
    }
    .ctrl-play svg { width: 20px; height: 20px; }
    .spin { animation: spin 0.9s linear infinite; }
    @keyframes spin { to { transform: rotate(360deg); } }

    .scrub-row { display: flex; align-items: center; gap: 8px; }
    .t-lbl { font-size: 11px; color: var(--muted); font-variant-numeric: tabular-nums; min-width: 34px; text-align: center; }
    .seek {
      flex: 1; -webkit-appearance: none; appearance: none; height: 4px; border-radius: 999px; outline: none; cursor: pointer;
      background: linear-gradient(90deg, var(--accent) var(--pct), var(--input-bg) var(--pct));
    }
    .seek::-webkit-slider-thumb {
      -webkit-appearance: none; width: 13px; height: 13px; border-radius: 50%;
      background: #FFF; border: 2px solid var(--accent);
    }
    .seek::-moz-range-thumb {
      width: 13px; height: 13px; border-radius: 50%;
      background: #FFF; border: 2px solid var(--accent);
    }

    .bar-right { display: none; align-items: center; justify-content: flex-end; gap: 6px; }
    .vol-range { width: 90px; accent-color: var(--accent); cursor: pointer; }
    .kbd-hint {
      font-size: 10.5px; color: var(--faint); padding: 2px 6px; border-radius: 6px;
      border: 1px solid var(--border); display: none;
    }

    /* Mobile (< 768px): Compact 1-row mini bar in Search view, expanded scrubber in Now view */
    @media (max-width: 767px) {
      body[data-view="search"] .bar-mini-progress { display: block; }
      body[data-view="search"] .bar-center .scrub-row,
      body[data-view="search"] #modeBtn { display: none; }
      body[data-view="search"] .bar-controls { gap: 2px; }
      body[data-view="search"] .ctrl-btn { width: 34px; height: 34px; }
      body[data-view="search"] .ctrl-play { width: 38px; height: 38px; }

      body[data-view="now"] .bar-track { display: none; }
      body[data-view="now"] .bar-inner { grid-template-columns: 1fr; }
      body[data-view="now"] .bar-center { width: 100%; }
      body[data-view="now"] .bar-controls { gap: 18px; }
    }

    /* Tablet & Desktop (>= 768px): Balanced 3-column bar */
    @media (min-width: 768px) {
      .player-bar { height: var(--bar-h); display: flex; align-items: center; padding-top: 0; padding-bottom: 0; }
      .bar-inner { width: 100%; grid-template-columns: minmax(190px, 270px) minmax(0, 1fr) minmax(150px, 220px); gap: 16px; }
      .bar-right { display: flex; }
      .bar-controls { gap: 14px; }
    }
    @media (min-width: 1200px) { .kbd-hint { display: inline-block; } }

    /* iOS Safari anti-zoom: inputs must be >= 16px on touch phones */
    @media (max-width: 767px) {
      .search-input, .field { font-size: 16px; }
    }

    /* Landscape Mobile Adaptation (short height screens) */
    @media (max-height: 520px) and (orientation: landscape) {
      :root { --topbar-h: 48px; }
      .topbar { padding-top: 6px; padding-bottom: 6px; }
      .mobile-tabs { padding-top: 5px; padding-bottom: 5px; }
      .m-tab { height: 30px; font-size: 12px; }
      .now-cover { width: 56px; height: 56px; border-radius: 12px; }
      .lyrics-box { height: calc(100dvh - 250px); padding: 60px 8px; }
    }

    /* Modal Backdrop & Adaptive Sheet (Bottom Sheet on Phone, Dialog on Tablet/Desktop) */
    .modal-bg {
      position: fixed; inset: 0; z-index: 80; display: none;
      align-items: center; justify-content: center; padding: 16px;
      background: rgba(0, 0, 0, 0.58); backdrop-filter: blur(8px);
    }
    .modal-bg.open { display: flex; }
    .modal {
      width: 100%; max-width: 560px; max-height: 88dvh; overflow-y: auto;
      background: var(--panel-solid); border: 1px solid var(--border); border-radius: 24px;
      padding: 20px; box-shadow: 0 28px 80px rgba(0, 0, 0, 0.55);
      display: flex; flex-direction: column; gap: 14px;
      animation: modalPop 0.22s cubic-bezier(0.22, 1, 0.36, 1);
    }
    .sheet-handle {
      width: 38px; height: 4px; border-radius: 999px; background: var(--border);
      margin: -6px auto 2px; display: none; flex-shrink: 0;
    }
    @keyframes modalPop { from { opacity: 0; transform: scale(0.96); } to { opacity: 1; transform: scale(1); } }
    @keyframes sheetUp { from { transform: translateY(36px); opacity: 0.7; } to { transform: translateY(0); opacity: 1; } }

    @media (max-width: 639px) {
      .modal-bg { align-items: flex-end; padding: 0; }
      .modal {
        max-width: 100%; max-height: 90dvh;
        border-radius: 24px 24px 0 0; border-bottom: none;
        padding: 16px 16px max(22px, env(safe-area-inset-bottom));
        animation: sheetUp 0.26s cubic-bezier(0.22, 1, 0.36, 1);
      }
      .sheet-handle { display: block; }
    }

    .modal-head { display: flex; align-items: center; justify-content: space-between; gap: 10px; }
    .modal-title { font-size: 17px; font-weight: 800; }
    .close-x {
      width: 34px; height: 34px; border-radius: 50%; border: none;
      background: var(--input-bg); color: var(--text); font-size: 18px; cursor: pointer;
    }

    .status-card {
      padding: 12px 14px; border-radius: 16px; border: 1px solid var(--border); background: var(--input-bg);
      display: flex; flex-direction: column; gap: 8px;
    }
    .status-top { display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-wrap: wrap; }
    .status-msg { font-size: 12.5px; color: var(--muted); line-height: 1.5; }
    .btn-sm {
      padding: 6px 12px; border-radius: 999px; border: 1px solid var(--border);
      background: var(--panel); color: var(--text); font-size: 12px; font-weight: 700; cursor: pointer;
    }
    .btn-sm.primary { background: var(--accent); color: var(--accent-ink); border-color: transparent; }
    .btn-sm.danger { color: var(--danger); }

    .import-tabs { display: flex; gap: 6px; }
    .imp-tab {
      flex: 1; padding: 8px 6px; border-radius: 10px; border: 1px solid var(--border);
      background: var(--input-bg); color: var(--muted); font-size: 12.5px; font-weight: 700; cursor: pointer;
    }
    .imp-tab.active { background: var(--accent); color: var(--accent-ink); border-color: transparent; }
    .imp-pane { display: none; flex-direction: column; gap: 10px; }
    .imp-pane.active { display: flex; }

    .field {
      width: 100%; padding: 10px 12px; border-radius: 12px;
      border: 1px solid var(--border); background: var(--input-bg); color: var(--text);
      font-size: 13px; outline: none;
    }
    .field:focus { border-color: var(--accent); }
    textarea.field { min-height: 110px; resize: vertical; font-family: ui-monospace, SFMono-Regular, Consolas, monospace; font-size: 12px; }

    .src-list { display: flex; flex-direction: column; gap: 8px; }
    .src-item {
      padding: 11px 13px; border-radius: 14px; border: 1px solid var(--border); background: var(--input-bg);
      display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap;
    }
    .src-item.active { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 10%, transparent); }
    .src-meta { min-width: 140px; flex: 1; }
    .src-name { font-size: 13.5px; font-weight: 800; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .src-sub { font-size: 11.5px; color: var(--muted); margin-top: 2px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .src-btns { display: flex; gap: 6px; flex-shrink: 0; }

    .share-link-box {
      padding: 12px; border-radius: 14px; background: var(--input-bg); border: 1px solid var(--border);
      word-break: break-all; font-size: 13px; font-family: ui-monospace, monospace; color: var(--accent);
    }

    .toast {
      position: fixed; left: 50%; bottom: max(96px, calc(env(safe-area-inset-bottom) + 88px));
      transform: translateX(-50%) translateY(14px); opacity: 0; pointer-events: none; z-index: 120;
      padding: 9px 18px; border-radius: 999px; max-width: calc(100vw - 32px);
      background: rgba(18, 28, 23, 0.94); color: #F2F7F4; font-size: 13px; font-weight: 600;
      border: 1px solid rgba(169, 239, 173, 0.35); box-shadow: 0 10px 28px rgba(0,0,0,0.42);
      transition: all 0.22s cubic-bezier(0.22, 1, 0.36, 1); text-align: center;
    }
    .toast.show { opacity: 1; transform: translateX(-50%) translateY(0); }
  </style>
</head>
<body data-view="search">
  <div class="bg-layer"><img id="ambientBg" alt="" /></div>

  <header class="topbar">
    <a class="brand" href="/">
      <span class="brand-dot">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg>
      </span>
      <span>声屿Music</span>
      <span class="brand-sub">LX Web</span>
    </a>
    <div class="top-actions">
      <button id="openLxBtn" class="lx-pill" type="button" title="管理 LX 自定义音源">
        <span class="dot" id="lxDot"></span>
        <span class="lbl" id="lxPillText">导入 LX 音源</span>
      </button>
      <button id="themeBtn" class="icon-pill" type="button" aria-label="切换明暗主题" title="切换浅色 / 深色主题"></button>
    </div>
  </header>

  <nav class="mobile-tabs">
    <button class="m-tab active" data-view="search" type="button">搜索与热榜</button>
    <button class="m-tab" id="mTabNow" data-view="now" type="button">
      <span>正在播放</span>
      <span class="m-tab-dot"></span>
    </button>
  </nav>

  <main class="workspace" id="workspace" data-view="search">
    <!-- Left Column: Official Multi-Platform Search -->
    <section class="card search-card left-col">
      <div class="plat-tabs" id="platTabs">
        <button class="plat-btn active" data-plat="wy" type="button">网易云音乐</button>
        <button class="plat-btn" data-plat="tx" type="button">QQ音乐</button>
        <button class="plat-btn" data-plat="kg" type="button">酷狗音乐</button>
        <button class="plat-btn" data-plat="kw" type="button">酷我音乐</button>
        <button class="plat-btn" data-plat="mg" type="button">咪咕音乐</button>
      </div>

      <div class="search-row">
        <div class="search-input-wrap">
          <span class="search-ico">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>
          </span>
          <input id="searchInput" class="search-input" type="search" placeholder="搜索歌名、歌手或专辑…" autocomplete="off" />
          <button id="clearSearchBtn" class="clear-btn" type="button" aria-label="清空">✕</button>
        </div>
        <button id="searchBtn" class="search-go" type="button">搜索</button>
      </div>

      <div class="notice-banner" id="lxHintBanner">
        <span>未配置 LX 自定义音源时将尝试使用备用线路；导入 LX .js 音源可解锁全平台无损音质。</span>
        <button id="bannerImportBtn" type="button">导入音源</button>
      </div>

      <div class="left-scroll">
        <!-- Discovery (History + Hot Search) -->
        <div id="discoveryPane">
          <div id="historySection" style="display:none;">
            <div class="section-head">
              <span class="section-title">搜索历史</span>
              <button id="clearHistoryBtn" class="text-btn" type="button">清空</button>
            </div>
            <div class="chips" id="historyChips"></div>
          </div>

          <div class="hot-grid">
            <div class="hot-box">
              <div class="hot-box-title">网易云热搜榜</div>
              <div class="hot-list" id="hotWy"><div class="empty-state" style="padding:18px 0;">加载中…</div></div>
            </div>
            <div class="hot-box">
              <div class="hot-box-title">QQ音乐热搜榜</div>
              <div class="hot-list" id="hotTx"><div class="empty-state" style="padding:18px 0;">加载中…</div></div>
            </div>
          </div>
        </div>

        <!-- Search Results -->
        <div id="resultsPane" style="display:none;">
          <div class="section-head">
            <span class="section-title" id="resultsTitle">搜索结果</span>
            <button id="backDiscoveryBtn" class="text-btn" type="button">返回热搜</button>
          </div>
          <div class="track-list" id="trackList"></div>
          <button id="loadMoreBtn" class="load-more-btn" type="button" style="display:none;">加载更多歌曲</button>
        </div>
      </div>
    </section>

    <!-- Right Column: Now Playing + Synced Lyrics + Queue -->
    <section class="card now-card right-col">
      <div class="now-switch">
        <div class="seg-tabs">
          <button id="tabLyrics" class="seg-btn active" type="button">同步歌词</button>
          <button id="tabQueue" class="seg-btn" type="button">播放队列 (<span id="queueCount">0</span>)</button>
        </div>
        <button id="clearQueueBtn" class="text-btn" type="button" style="display:none;">清空队列</button>
      </div>

      <div class="now-hero">
        <div class="now-cover" id="nowCover">
          <svg width="28" height="28" viewBox="0 0 24 24" fill="currentColor"><path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg>
        </div>
        <div class="now-meta">
          <div class="now-title" id="nowTitle">等待播放歌曲</div>
          <div class="now-artist" id="nowArtist">搜索并点击任意歌曲开始试听</div>
          <div class="now-badges" id="nowBadges"></div>
        </div>
      </div>

      <div class="now-toolbar">
        <div class="qual-pills" id="qualPills">
          <button class="qual-btn" data-q="128k" type="button">128k</button>
          <button class="qual-btn active" data-q="320k" type="button">320k</button>
          <button class="qual-btn" data-q="flac" type="button">FLAC</button>
          <button class="qual-btn" data-q="flac24bit" type="button">24bit</button>
        </div>
        <button id="shareNowBtn" class="share-now-btn" type="button" disabled>
          <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><line x1="8.59" y1="13.51" x2="15.42" y2="17.49"/><line x1="15.41" y1="6.51" x2="8.59" y2="10.49"/></svg>
          <span>生成分享页</span>
        </button>
      </div>

      <div class="status-line" id="statusLine"></div>

      <div class="lyrics-box" id="lyricsBox">
        <div class="empty-state">播放歌曲后将自动匹配官方双语同步歌词</div>
      </div>

      <div class="queue-box" id="queueBox"></div>
    </section>
  </main>

  <!-- Adaptive Sticky Bottom Player Bar -->
  <footer class="player-bar" id="playerBar">
    <div class="bar-mini-progress"><i></i></div>
    <div class="bar-inner">
      <div class="bar-track" id="barTrack" title="点击展开歌词与队列">
        <div class="bar-cover" id="barCover">
          <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor"><path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg>
        </div>
        <div class="bar-meta">
          <div class="bar-title" id="barTitle">声屿Music Web</div>
          <div class="bar-artist" id="barArtist">LX 音源在线播放器</div>
        </div>
      </div>

      <div class="bar-center">
        <div class="bar-controls">
          <button id="modeBtn" class="ctrl-btn" type="button" title="列表循环">
            <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/></svg>
          </button>
          <button id="prevBtn" class="ctrl-btn" type="button" title="上一首">
            <svg width="19" height="19" viewBox="0 0 24 24" fill="currentColor"><path d="M6 6h2v12H6zm3.5 6l8.5 6V6z"/></svg>
          </button>
          <button id="playBtn" class="ctrl-play" type="button" aria-label="播放或暂停">
            <svg viewBox="0 0 24 24" fill="currentColor"><path d="M8.5 5.4c0-1.15 1.25-1.86 2.24-1.28l9.28 5.45c.98.58.98 2.0 0 2.58l-9.28 5.45c-.99.58-2.24-.13-2.24-1.28V5.4z"/></svg>
          </button>
          <button id="nextBtn" class="ctrl-btn" type="button" title="下一首">
            <svg width="19" height="19" viewBox="0 0 24 24" fill="currentColor"><path d="M6 18l8.5-6L6 6v12zM16 6v12h2V6h-2z"/></svg>
          </button>
        </div>
        <div class="scrub-row">
          <span class="t-lbl" id="curTime">0:00</span>
          <input id="seekBar" class="seek" type="range" min="0" max="1000" value="0" aria-label="播放进度" />
          <span class="t-lbl" id="durTime">0:00</span>
        </div>
      </div>

      <div class="bar-right">
        <span class="kbd-hint" title="Space 播放/暂停 · ←/→ 快进退 · / 搜索">Space</span>
        <button id="muteBtn" class="ctrl-btn" type="button" aria-label="静音或取消静音" title="静音">
          <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/></svg>
        </button>
        <input id="volBar" class="vol-range" type="range" min="0" max="100" value="90" aria-label="音量" />
      </div>
    </div>
  </footer>

  <!-- LX Source Manager Modal / Mobile Bottom Sheet -->
  <div class="modal-bg" id="lxModal">
    <div class="modal" role="dialog" aria-modal="true" aria-label="LX 音源管理">
      <div class="sheet-handle"></div>
      <div class="modal-head">
        <div class="modal-title">LX Music 自定义音源管理</div>
        <button class="close-x" id="closeLxBtn" type="button" aria-label="关闭">×</button>
      </div>

      <div class="status-card">
        <div class="status-top">
          <div style="display:flex;align-items:center;gap:8px;font-weight:800;font-size:13.5px;">
            <span class="dot" id="modalDot"></span>
            <span id="modalStatusTitle">未启用 LX 音源</span>
          </div>
          <div style="display:flex;gap:6px;">
            <button class="btn-sm primary" id="testLxBtn" type="button">测试解析</button>
            <button class="btn-sm" id="disableLxBtn" type="button">停用</button>
          </div>
        </div>
        <div class="status-msg" id="modalStatusMsg">导入的 LX 脚本仅保存在你的浏览器本地 localStorage，并在隔离沙箱内运行。</div>
      </div>

      <div class="import-tabs">
        <button class="imp-tab active" data-imp="url" type="button">在线脚本链接</button>
        <button class="imp-tab" data-imp="file" type="button">本地 .js 文件</button>
        <button class="imp-tab" data-imp="paste" type="button">粘贴源码</button>
      </div>

      <div class="imp-pane active" id="imp-url">
        <input id="lxUrlInput" class="field" type="url" placeholder="粘贴 LX 音源 .js 链接（支持 GitHub blob / raw 直链）" />
        <button id="lxUrlBtn" class="search-go" type="button" style="width:100%;">拉取并启用音源</button>
      </div>

      <div class="imp-pane" id="imp-file">
        <input id="lxFileInput" class="field" type="file" accept=".js,.txt,text/javascript,application/javascript" />
        <div class="status-msg">选择本地 LX Music 自定义源脚本（.js），将在浏览器本地解析并保存。</div>
      </div>

      <div class="imp-pane" id="imp-paste">
        <input id="lxPasteName" class="field" type="text" placeholder="音源名称（可选，留空自动识别 @name）" />
        <textarea id="lxPasteCode" class="field" placeholder="粘贴完整 LX Music .js 脚本代码…"></textarea>
        <button id="lxPasteBtn" class="search-go" type="button" style="width:100%;">导入并启用</button>
      </div>

      <div>
        <div class="section-head"><span class="section-title">已保存的音源</span></div>
        <div class="src-list" id="savedSrcList"></div>
      </div>

      <div class="status-card" style="gap:10px;">
        <div class="status-top">
          <div style="font-weight:800;font-size:13.5px;">云端 KV 默认音源与 API 同步</div>
          <button class="btn-sm" id="pullCloudBtn" type="button">从 KV 拉取最新</button>
        </div>
        <div class="status-msg" id="cloudSyncInfo">正在读取云端 KV 配置…</div>
        <input id="cloudBackupApiInput" class="field" type="url" placeholder="云端备用音频 API 地址（可选，与鸿蒙端共用）" />
        <div style="display:flex;gap:8px;">
          <input id="cloudAdminPwdInput" class="field" type="password" placeholder="站长管理密码（仅用于推送更新到 KV）" autocomplete="current-password" style="flex:1;" />
          <button class="btn-sm primary" id="pushCloudBtn" type="button" style="border-radius:12px;padding:0 14px;white-space:nowrap;">推送到 KV</button>
        </div>
        <div class="status-msg" style="font-size:11.5px;">说明：站长使用管理密码推送后，所有打开网页版、分享页及鸿蒙端的设备均可默认只读加载该音源与备用 API 配置。</div>
      </div>
    </div>
  </div>

  <!-- Share Link Result Modal / Mobile Bottom Sheet -->
  <div class="modal-bg" id="shareModal">
    <div class="modal" role="dialog" aria-modal="true" aria-label="声屿分享链接">
      <div class="sheet-handle"></div>
      <div class="modal-head">
        <div class="modal-title">声屿分享页已生成</div>
        <button class="close-x" id="closeShareBtn" type="button" aria-label="关闭">×</button>
      </div>
      <div class="status-msg" id="shareModalDesc">任何人在手机或电脑打开下方链接即可收听，音频过期时点击播放将自动无感续链。</div>
      <div class="share-link-box" id="shareLinkBox"></div>
      <div style="display:flex;gap:10px;">
        <button class="search-go" id="copyShareUrlBtn" type="button" style="flex:1;">复制分享链接</button>
        <a class="btn-sm" id="openShareUrlBtn" href="#" target="_blank" rel="noopener" style="display:inline-flex;align-items:center;justify-content:center;padding:0 16px;text-decoration:none;border-radius:14px;">打开预览</a>
      </div>
    </div>
  </div>

  <div class="toast" id="toast"></div>
  <audio id="audioEl" preload="metadata" playsinline webkit-playsinline="true"></audio>

  <script>${LX_CLIENT_JS}</script>
  <script>
    (function () {
      'use strict';
      var CFG = ${safeEmbedJson(cfg)};
      var LX = window.SoundIsleLx;

      var STORAGE_HISTORY = 'soundisle_web_history_v1';
      var STORAGE_THEME = 'soundisle_web_theme';
      var STORAGE_QUALITY = 'soundisle_web_quality';

      var audio = document.getElementById('audioEl');
      var workspace = document.getElementById('workspace');
      var playerBar = document.getElementById('playerBar');
      var ambientBg = document.getElementById('ambientBg');
      var themeColorMeta = document.getElementById('themeColorMeta');
      var themeBtn = document.getElementById('themeBtn');
      var mTabNow = document.getElementById('mTabNow');

      var searchInput = document.getElementById('searchInput');
      var clearSearchBtn = document.getElementById('clearSearchBtn');
      var searchBtn = document.getElementById('searchBtn');
      var platTabs = document.getElementById('platTabs');
      var discoveryPane = document.getElementById('discoveryPane');
      var resultsPane = document.getElementById('resultsPane');
      var resultsTitle = document.getElementById('resultsTitle');
      var trackList = document.getElementById('trackList');
      var loadMoreBtn = document.getElementById('loadMoreBtn');
      var historySection = document.getElementById('historySection');
      var historyChips = document.getElementById('historyChips');
      var hotWy = document.getElementById('hotWy');
      var hotTx = document.getElementById('hotTx');
      var lxHintBanner = document.getElementById('lxHintBanner');

      var nowCover = document.getElementById('nowCover');
      var nowTitle = document.getElementById('nowTitle');
      var nowArtist = document.getElementById('nowArtist');
      var nowBadges = document.getElementById('nowBadges');
      var qualPills = document.getElementById('qualPills');
      var shareNowBtn = document.getElementById('shareNowBtn');
      var statusLine = document.getElementById('statusLine');
      var lyricsBox = document.getElementById('lyricsBox');
      var queueBox = document.getElementById('queueBox');
      var queueCount = document.getElementById('queueCount');
      var tabLyrics = document.getElementById('tabLyrics');
      var tabQueue = document.getElementById('tabQueue');
      var clearQueueBtn = document.getElementById('clearQueueBtn');

      var barTrack = document.getElementById('barTrack');
      var barCover = document.getElementById('barCover');
      var barTitle = document.getElementById('barTitle');
      var barArtist = document.getElementById('barArtist');
      var playBtn = document.getElementById('playBtn');
      var prevBtn = document.getElementById('prevBtn');
      var nextBtn = document.getElementById('nextBtn');
      var modeBtn = document.getElementById('modeBtn');
      var seekBar = document.getElementById('seekBar');
      var curTime = document.getElementById('curTime');
      var durTime = document.getElementById('durTime');
      var volBar = document.getElementById('volBar');
      var muteBtn = document.getElementById('muteBtn');

      var lxDot = document.getElementById('lxDot');
      var lxPillText = document.getElementById('lxPillText');
      var lxModal = document.getElementById('lxModal');
      var modalDot = document.getElementById('modalDot');
      var modalStatusTitle = document.getElementById('modalStatusTitle');
      var modalStatusMsg = document.getElementById('modalStatusMsg');
      var savedSrcList = document.getElementById('savedSrcList');
      var cloudSyncInfo = document.getElementById('cloudSyncInfo');
      var cloudBackupApiInput = document.getElementById('cloudBackupApiInput');
      var cloudAdminPwdInput = document.getElementById('cloudAdminPwdInput');
      var pullCloudBtn = document.getElementById('pullCloudBtn');
      var pushCloudBtn = document.getElementById('pushCloudBtn');
      var shareModal = document.getElementById('shareModal');
      var shareLinkBox = document.getElementById('shareLinkBox');
      var openShareUrlBtn = document.getElementById('openShareUrlBtn');
      var toastEl = document.getElementById('toast');

      var SVG_PLAY = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8.5 5.4c0-1.15 1.25-1.86 2.24-1.28l9.28 5.45c.98.58.98 2.0 0 2.58l-9.28 5.45c-.99.58-2.24-.13-2.24-1.28V5.4z"/></svg>';
      var SVG_PAUSE = '<svg viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="4.5" width="4.4" height="15" rx="2.2"/><rect x="13.6" y="4.5" width="4.4" height="15" rx="2.2"/></svg>';
      var SVG_SPIN = '<svg class="spin" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"><path d="M21 12a9 9 0 1 1-6.22-8.56"/></svg>';
      var SVG_NOTE = '<svg width="24" height="24" viewBox="0 0 24 24" fill="currentColor"><path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg>';
      var SVG_SUN = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="5"/><line x1="12" y1="1" x2="12" y2="3"/><line x1="12" y1="21" x2="12" y2="23"/><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/><line x1="1" y1="12" x2="3" y2="12"/><line x1="21" y1="12" x2="23" y2="12"/><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/></svg>';
      var SVG_MOON = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>';
      var SVG_VOL_ON = '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/></svg>';
      var SVG_VOL_OFF = '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><line x1="23" y1="9" x2="17" y2="15"/><line x1="17" y1="9" x2="23" y2="15"/></svg>';

      var state = {
        platform: 'wy',
        query: '',
        page: 1,
        searching: false,
        results: [],
        queue: [],
        queueIdx: -1,
        playMode: 'list',
        quality: localStorage.getItem(STORAGE_QUALITY) || '320k',
        currentTrack: null,
        currentResolvedAudioUrl: '',
        currentResolvedQuality: '',
        currentResolvedSource: '',
        currentLrc: '',
        currentTlyric: '',
        parsedLyrics: [],
        activeLrcIdx: -1,
        dragging: false,
        userManualScrollUntil: 0,
        rafId: 0,
        playTokenSeq: 0,
        lastVolume: 0.9
      };

      // ==================== Theme ====================
      function applyTheme(t) {
        var mode = t === 'light' ? 'light' : 'dark';
        document.documentElement.setAttribute('data-theme', mode);
        themeBtn.innerHTML = mode === 'light' ? SVG_MOON : SVG_SUN;
        if (themeColorMeta) themeColorMeta.setAttribute('content', mode === 'light' ? '#F3F7F4' : '#0B110E');
        try { localStorage.setItem(STORAGE_THEME, mode); } catch (_) {}
      }
      applyTheme(localStorage.getItem(STORAGE_THEME) || (window.matchMedia && window.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark'));
      themeBtn.addEventListener('click', function () {
        applyTheme(document.documentElement.getAttribute('data-theme') === 'light' ? 'dark' : 'light');
      });

      // ==================== Toast & Helpers ====================
      var toastTimer = 0;
      function showToast(msg) {
        toastEl.textContent = msg;
        toastEl.classList.add('show');
        clearTimeout(toastTimer);
        toastTimer = setTimeout(function () { toastEl.classList.remove('show'); }, 2400);
      }

      function fmt(sec) {
        if (!isFinite(sec) || sec < 0) return '0:00';
        var s = Math.floor(sec);
        return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
      }

      function setScrubVisual(permille) {
        var c = Math.max(0, Math.min(1000, permille));
        var pct = (c / 10).toFixed(2) + '%';
        seekBar.value = String(Math.round(c));
        seekBar.style.setProperty('--pct', pct);
        playerBar.style.setProperty('--pct', pct);
      }

      function setPlayBtn(st) {
        if (st === 'loading') playBtn.innerHTML = SVG_SPIN;
        else if (st === 'playing') playBtn.innerHTML = SVG_PAUSE;
        else playBtn.innerHTML = SVG_PLAY;
      }

      function setCoverEl(el, url, alt) {
        el.innerHTML = '';
        if (url) {
          var img = document.createElement('img');
          img.src = url;
          img.alt = alt || '';
          img.loading = 'lazy';
          img.onerror = function () { el.innerHTML = SVG_NOTE; };
          el.appendChild(img);
        } else {
          el.innerHTML = SVG_NOTE;
        }
      }

      function trackKey(t) {
        return t ? (t.platform + ':' + (t.songmid || t.hash || t.id)) : '';
      }

      function setMobileView(v) {
        var mode = v === 'now' ? 'now' : 'search';
        workspace.setAttribute('data-view', mode);
        document.body.setAttribute('data-view', mode);
        document.querySelectorAll('.m-tab').forEach(function (b) {
          b.classList.toggle('active', b.getAttribute('data-view') === mode);
        });
        if (mode === 'now' && state.activeLrcIdx >= 0 && lyricsBox.children[state.activeLrcIdx]) {
          setTimeout(function () { centerLyric(lyricsBox.children[state.activeLrcIdx], false); }, 60);
        }
      }

      function lockBodyScroll(locked) {
        document.body.style.overflow = locked ? 'hidden' : '';
      }

      // ==================== Mobile Tabs & Right Panel Switch ====================
      document.querySelectorAll('.m-tab').forEach(function (btn) {
        btn.addEventListener('click', function () {
          setMobileView(btn.getAttribute('data-view'));
        });
      });
      barTrack.addEventListener('click', function () {
        if (window.innerWidth < 920) {
          setMobileView(workspace.getAttribute('data-view') === 'now' ? 'search' : 'now');
        }
      });

      tabLyrics.addEventListener('click', function () {
        tabLyrics.classList.add('active');
        tabQueue.classList.remove('active');
        lyricsBox.style.display = 'block';
        queueBox.classList.remove('show');
        clearQueueBtn.style.display = 'none';
      });
      tabQueue.addEventListener('click', function () {
        tabQueue.classList.add('active');
        tabLyrics.classList.remove('active');
        lyricsBox.style.display = 'none';
        queueBox.classList.add('show');
        clearQueueBtn.style.display = state.queue.length > 0 ? 'inline-block' : 'none';
        renderQueue();
      });
      clearQueueBtn.addEventListener('click', function () {
        state.queue = [];
        state.queueIdx = -1;
        renderQueue();
        showToast('已清空播放队列');
      });

      // ==================== Quality Selector ====================
      function syncQualityButtons() {
        qualPills.querySelectorAll('.qual-btn').forEach(function (b) {
          b.classList.toggle('active', b.getAttribute('data-q') === state.quality);
        });
      }
      syncQualityButtons();
      qualPills.addEventListener('click', function (ev) {
        var btn = ev.target.closest('.qual-btn');
        if (!btn) return;
        var q = btn.getAttribute('data-q');
        if (!q || q === state.quality) return;
        state.quality = q;
        try { localStorage.setItem(STORAGE_QUALITY, q); } catch (_) {}
        syncQualityButtons();
        if (state.currentTrack) {
          var resumeSec = audio.currentTime || 0;
          playTrack(state.currentTrack, { resumeSec: resumeSec, keepQueue: true });
        }
      });

      // ==================== LX Source Status & Modal ====================
      function renderLxStatus(st) {
        lxDot.className = 'dot ' + (st.state || '');
        modalDot.className = 'dot ' + (st.state || '');
        if (st.state === 'ready') {
          lxPillText.textContent = st.scriptName || 'LX 音源就绪';
          modalStatusTitle.textContent = (st.scriptName || 'LX 音源') + ' · 已就绪';
          modalStatusMsg.textContent = st.message;
          lxHintBanner.style.display = 'none';
        } else if (st.state === 'loading') {
          lxPillText.textContent = '初始化音源…';
          modalStatusTitle.textContent = '正在加载音源';
          modalStatusMsg.textContent = st.message;
        } else if (st.state === 'error') {
          lxPillText.textContent = 'LX 音源异常';
          modalStatusTitle.textContent = (st.scriptName || 'LX 音源') + ' · 加载失败';
          modalStatusMsg.textContent = st.message;
          lxHintBanner.style.display = 'flex';
        } else {
          lxPillText.textContent = '导入 LX 音源';
          modalStatusTitle.textContent = '未启用 LX 音源';
          modalStatusMsg.textContent = '导入的 LX 脚本仅保存在你的浏览器本地 localStorage，并在隔离沙箱内运行。';
          lxHintBanner.style.display = 'flex';
        }
        renderSavedSources();
      }

      LX.onStatus(renderLxStatus);

      function renderSavedSources() {
        var list = LX.listSources();
        var activeId = LX.getActiveId();
        savedSrcList.innerHTML = '';
        if (list.length === 0) {
          var empty = document.createElement('div');
          empty.className = 'status-msg';
          empty.textContent = '暂无已保存的 LX 音源，可通过上方链接、本地 .js 文件或粘贴源码导入。';
          savedSrcList.appendChild(empty);
          return;
        }
        list.forEach(function (src) {
          var isAct = src.id === activeId;
          var row = document.createElement('div');
          row.className = 'src-item' + (isAct ? ' active' : '');

          var meta = document.createElement('div');
          meta.className = 'src-meta';
          var name = document.createElement('div');
          name.className = 'src-name';
          name.textContent = src.name + (src.version ? ' v' + src.version : '');
          var sub = document.createElement('div');
          sub.className = 'src-sub';
          sub.textContent = (src.author || '未知作者') + (src.description ? ' · ' + src.description : '');
          meta.appendChild(name);
          meta.appendChild(sub);

          var btns = document.createElement('div');
          btns.className = 'src-btns';

          var useBtn = document.createElement('button');
          useBtn.type = 'button';
          useBtn.className = 'btn-sm' + (isAct ? ' primary' : '');
          useBtn.textContent = isAct ? '已启用' : '启用';
          useBtn.addEventListener('click', function () {
            LX.setActiveId(src.id);
            LX.loadScript(src).then(function (st) {
              showToast(st.state === 'ready' ? '已启用：' + src.name : st.message);
            });
          });
          btns.appendChild(useBtn);

          if (src.sourceUrl) {
            var updBtn = document.createElement('button');
            updBtn.type = 'button';
            updBtn.className = 'btn-sm';
            updBtn.textContent = '更新';
            updBtn.addEventListener('click', async function () {
              updBtn.disabled = true;
              updBtn.textContent = '更新中';
              try {
                var fresh = await LX.importFromUrl(src.sourceUrl);
                var st = await LX.loadScript(fresh);
                showToast(st.state === 'ready' ? '已更新并启用：' + fresh.name : st.message);
              } catch (e) {
                showToast((e && e.message) || '更新失败');
              } finally {
                updBtn.disabled = false;
                updBtn.textContent = '更新';
              }
            });
            btns.appendChild(updBtn);
          }

          var delBtn = document.createElement('button');
          delBtn.type = 'button';
          delBtn.className = 'btn-sm danger';
          delBtn.textContent = '删除';
          delBtn.addEventListener('click', function () {
            var wasAct = LX.getActiveId() === src.id;
            var rem = LX.removeSource(src.id);
            if (wasAct) {
              if (rem.length > 0) LX.loadScript(rem[0]);
              else LX.unload();
            }
            renderSavedSources();
            showToast('已删除：' + src.name);
          });
          btns.appendChild(delBtn);

          row.appendChild(meta);
          row.appendChild(btns);
          savedSrcList.appendChild(row);
        });
      }

      function openLxModal() {
        renderSavedSources();
        refreshCloudInfo();
        lxModal.classList.add('open');
        lockBodyScroll(true);
      }
      function closeAllModals() {
        lxModal.classList.remove('open');
        shareModal.classList.remove('open');
        lockBodyScroll(false);
      }

      function fmtCloudTime(ts) {
        if (!ts) return '';
        try {
          var d = new Date(ts);
          return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0') + ' ' +
            String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
        } catch (_) { return ''; }
      }

      async function refreshCloudInfo() {
        try {
          var c = await LX.fetchCloudConfig();
          if (c.backupApiUrl && !cloudBackupApiInput.value.trim()) {
            cloudBackupApiInput.value = c.backupApiUrl;
          }
          var cnt = Array.isArray(c.sources) ? c.sources.length : 0;
          if (!c.adminReady) {
            cloudSyncInfo.textContent = '当前云端有 ' + cnt + ' 个默认音源；尚未在 Cloudflare 设置管理密码（SYNC_ADMIN_PASSWORD），暂为只读。';
          } else if (cnt > 0 || c.updatedAt) {
            var fromText = c.updatedBy === 'harmonyos' ? '鸿蒙 App' : (c.updatedBy === 'web' ? '网页版' : 'API');
            cloudSyncInfo.textContent = '云端已同步 ' + cnt + ' 个 LX 音源 · 最近更新：' + (fmtCloudTime(c.updatedAt) || '刚刚') + '（来自 ' + fromText + '）';
          } else {
            cloudSyncInfo.textContent = '云端 KV 已就绪，暂无默认音源；站长输入管理密码后可一键推送当前配置。';
          }
        } catch (e) {
          cloudSyncInfo.textContent = '读取云端配置失败：' + ((e && e.message) || '');
        }
      }

      pullCloudBtn.addEventListener('click', async function () {
        pullCloudBtn.disabled = true;
        pullCloudBtn.textContent = '拉取中…';
        try {
          var r = await LX.syncFromCloud({ force: true });
          if (r.cloud && r.cloud.backupApiUrl) cloudBackupApiInput.value = r.cloud.backupApiUrl;
          renderSavedSources();
          await refreshCloudInfo();
          if (r.activeRecord) {
            var st = await LX.loadScript(r.activeRecord);
            showToast(st.state === 'ready' ? '已从 KV 同步并启用：' + r.activeRecord.name : st.message);
          } else if (r.cloud && Array.isArray(r.cloud.sources) && r.cloud.sources.length === 0) {
            showToast('云端 KV 暂无已保存的 LX 音源');
          } else {
            showToast('已同步最新云端配置');
          }
        } catch (e) {
          showToast((e && e.message) || '拉取云端配置失败');
        } finally {
          pullCloudBtn.disabled = false;
          pullCloudBtn.textContent = '从 KV 拉取最新';
        }
      });

      pushCloudBtn.addEventListener('click', async function () {
        var pwd = cloudAdminPwdInput.value.trim();
        if (!pwd) { showToast('请输入站长管理密码'); cloudAdminPwdInput.focus(); return; }
        pushCloudBtn.disabled = true;
        pushCloudBtn.textContent = '推送中…';
        try {
          var res = await LX.pushToCloud(pwd, cloudBackupApiInput.value.trim());
          try { sessionStorage.setItem('soundisle_admin_pwd', pwd); } catch (_) {}
          await refreshCloudInfo();
          showToast('已推送 ' + res.count + ' 个音源与 API 配置到云端 KV！');
        } catch (e) {
          showToast((e && e.message) || '推送失败');
        } finally {
          pushCloudBtn.disabled = false;
          pushCloudBtn.textContent = '推送到 KV';
        }
      });
      try {
        var savedSessionPwd = sessionStorage.getItem('soundisle_admin_pwd');
        if (savedSessionPwd) cloudAdminPwdInput.value = savedSessionPwd;
      } catch (_) {}

      document.getElementById('openLxBtn').addEventListener('click', openLxModal);
      document.getElementById('bannerImportBtn').addEventListener('click', openLxModal);
      document.getElementById('closeLxBtn').addEventListener('click', closeAllModals);
      lxModal.addEventListener('click', function (ev) { if (ev.target === lxModal) closeAllModals(); });

      document.querySelectorAll('.imp-tab').forEach(function (tab) {
        tab.addEventListener('click', function () {
          var key = tab.getAttribute('data-imp');
          document.querySelectorAll('.imp-tab').forEach(function (t) { t.classList.toggle('active', t === tab); });
          document.querySelectorAll('.imp-pane').forEach(function (p) { p.classList.toggle('active', p.id === 'imp-' + key); });
        });
      });

      document.getElementById('lxUrlBtn').addEventListener('click', async function () {
        var inp = document.getElementById('lxUrlInput');
        var btn = this;
        var u = inp.value.trim();
        if (!u) { showToast('请先输入 LX 音源脚本 URL'); return; }
        btn.disabled = true;
        btn.textContent = '正在拉取并初始化…';
        try {
          var rec = await LX.importFromUrl(u);
          var st = await LX.loadScript(rec);
          inp.value = '';
          showToast(st.state === 'ready' ? '导入成功：' + rec.name : st.message);
        } catch (e) {
          showToast((e && e.message) || '导入失败');
        } finally {
          btn.disabled = false;
          btn.textContent = '拉取并启用音源';
        }
      });

      document.getElementById('lxFileInput').addEventListener('change', function () {
        var f = this.files && this.files[0];
        if (!f) return;
        var reader = new FileReader();
        reader.onload = async function () {
          try {
            var rec = LX.importFromCode(String(reader.result || ''), f.name.replace(/\\.(js|txt)$/i, ''));
            var st = await LX.loadScript(rec);
            showToast(st.state === 'ready' ? '本地导入成功：' + rec.name : st.message);
          } catch (e) {
            showToast((e && e.message) || '脚本解析失败');
          }
        };
        reader.readAsText(f, 'utf-8');
        this.value = '';
      });

      document.getElementById('lxPasteBtn').addEventListener('click', async function () {
        var nameInp = document.getElementById('lxPasteName');
        var codeInp = document.getElementById('lxPasteCode');
        var code = codeInp.value.trim();
        if (!code) { showToast('请先粘贴 LX 音源源码'); return; }
        try {
          var rec = LX.importFromCode(code, nameInp.value.trim());
          var st = await LX.loadScript(rec);
          codeInp.value = '';
          nameInp.value = '';
          showToast(st.state === 'ready' ? '导入成功：' + rec.name : st.message);
        } catch (e) {
          showToast((e && e.message) || '源码无效');
        }
      });

      document.getElementById('testLxBtn').addEventListener('click', async function () {
        var btn = this;
        btn.disabled = true;
        btn.textContent = '测试中…';
        try {
          var r = await LX.testActiveSource();
          modalStatusMsg.textContent = (r.ok ? '✅ ' : '❌ ') + r.detail;
          showToast(r.detail);
        } finally {
          btn.disabled = false;
          btn.textContent = '测试解析';
        }
      });

      document.getElementById('disableLxBtn').addEventListener('click', function () {
        LX.setActiveId('');
        LX.unload();
        showToast('已停用 LX 音源');
      });

      // Auto-boot active local LX source, then silently hydrate newer default config from KV
      (function bootActiveLx() {
        var list = LX.listSources();
        var actId = LX.getActiveId();
        var found = null;
        for (var i = 0; i < list.length; i++) {
          if (list[i].id === actId) { found = list[i]; break; }
        }
        if (found) LX.loadScript(found);
        else renderLxStatus(LX.getStatus());

        LX.syncFromCloud({ force: false }).then(function (r) {
          if (r && r.applied && r.activeRecord) {
            renderSavedSources();
            LX.loadScript(r.activeRecord);
          }
        }).catch(function () {});
      })();

      // ==================== Search History & Hot Search ====================
      function getHistory() {
        try {
          var arr = JSON.parse(localStorage.getItem(STORAGE_HISTORY) || '[]');
          return Array.isArray(arr) ? arr : [];
        } catch (_) { return []; }
      }
      function pushHistory(q) {
        var clean = String(q || '').trim();
        if (!clean) return;
        var list = getHistory().filter(function (x) { return x !== clean; });
        list.unshift(clean);
        try { localStorage.setItem(STORAGE_HISTORY, JSON.stringify(list.slice(0, 12))); } catch (_) {}
        renderHistory();
      }
      function renderHistory() {
        var list = getHistory();
        historyChips.innerHTML = '';
        historySection.style.display = list.length > 0 ? 'block' : 'none';
        list.forEach(function (word) {
          var btn = document.createElement('button');
          btn.type = 'button';
          btn.className = 'chip';
          btn.textContent = word;
          btn.addEventListener('click', function () { triggerSearch(word); });
          historyChips.appendChild(btn);
        });
      }
      document.getElementById('clearHistoryBtn').addEventListener('click', function () {
        try { localStorage.removeItem(STORAGE_HISTORY); } catch (_) {}
        renderHistory();
      });
      renderHistory();

      async function loadHotList(plat, container) {
        try {
          var resp = await fetch('/api/music/hot?p=' + encodeURIComponent(plat));
          var json = await resp.json();
          var items = (json && json.items) || [];
          container.innerHTML = '';
          if (items.length === 0) {
            container.innerHTML = '<div class="empty-state" style="padding:14px 0;">暂无热搜数据</div>';
            return;
          }
          items.slice(0, 10).forEach(function (it, idx) {
            var row = document.createElement('button');
            row.type = 'button';
            row.className = 'hot-row';
            var num = document.createElement('span');
            num.className = 'hot-num' + (idx < 3 ? ' top' : '');
            num.textContent = String(idx + 1);
            var w = document.createElement('span');
            w.className = 'hot-word';
            w.textContent = it.word;
            row.appendChild(num);
            row.appendChild(w);
            if (it.badge) {
              var b = document.createElement('span');
              b.className = 'hot-badge';
              b.textContent = it.badge;
              row.appendChild(b);
            }
            row.addEventListener('click', function () {
              switchPlatform(plat, false);
              triggerSearch(it.query || it.word);
            });
            container.appendChild(row);
          });
        } catch (_) {
          container.innerHTML = '<div class="empty-state" style="padding:14px 0;">热搜加载失败</div>';
        }
      }
      loadHotList('wy', hotWy);
      loadHotList('tx', hotTx);

      // ==================== Official Search ====================
      function switchPlatform(p, rerun) {
        state.platform = p;
        platTabs.querySelectorAll('.plat-btn').forEach(function (b) {
          b.classList.toggle('active', b.getAttribute('data-plat') === p);
        });
        if (rerun && state.query) {
          runSearch(state.query, 1, false);
        }
      }
      platTabs.addEventListener('click', function (ev) {
        var btn = ev.target.closest('.plat-btn');
        if (!btn) return;
        switchPlatform(btn.getAttribute('data-plat'), true);
      });

      searchInput.addEventListener('input', function () {
        clearSearchBtn.classList.toggle('show', Boolean(searchInput.value.trim()));
      });
      clearSearchBtn.addEventListener('click', function () {
        searchInput.value = '';
        clearSearchBtn.classList.remove('show');
        state.query = '';
        discoveryPane.style.display = 'block';
        resultsPane.style.display = 'none';
        searchInput.focus();
      });
      document.getElementById('backDiscoveryBtn').addEventListener('click', function () {
        discoveryPane.style.display = 'block';
        resultsPane.style.display = 'none';
      });
      searchBtn.addEventListener('click', function () { triggerSearch(searchInput.value); });
      searchInput.addEventListener('keydown', function (ev) {
        if (ev.key === 'Enter') {
          ev.preventDefault();
          searchInput.blur();
          triggerSearch(searchInput.value);
        }
      });
      loadMoreBtn.addEventListener('click', function () {
        if (!state.searching && state.query) runSearch(state.query, state.page + 1, true);
      });

      function triggerSearch(keyword) {
        var q = String(keyword || '').trim();
        if (!q) { showToast('请输入搜索关键词'); return; }
        searchInput.value = q;
        clearSearchBtn.classList.add('show');
        pushHistory(q);
        runSearch(q, 1, false);
      }

      async function runSearch(q, page, append) {
        state.query = q;
        state.page = page;
        state.searching = true;
        discoveryPane.style.display = 'none';
        resultsPane.style.display = 'block';
        if (!append) {
          state.results = [];
          trackList.innerHTML = '<div class="empty-state">正在从 ' + LX.platformLabel(state.platform) + ' 官方接口搜索…</div>';
          loadMoreBtn.style.display = 'none';
        } else {
          loadMoreBtn.textContent = '加载中…';
          loadMoreBtn.disabled = true;
        }
        try {
          var url = '/api/music/search?p=' + encodeURIComponent(state.platform) + '&q=' + encodeURIComponent(q) + '&page=' + page + '&limit=25';
          var resp = await fetch(url);
          var json = await resp.json();
          var items = (json && json.items) || [];
          state.results = append ? state.results.concat(items) : items;
          resultsTitle.textContent = LX.platformLabel(state.platform) + ' · “' + q + '” 共 ' + state.results.length + ' 首';
          renderResults();
          loadMoreBtn.style.display = items.length >= 20 ? 'block' : 'none';
        } catch (e) {
          if (!append) trackList.innerHTML = '<div class="empty-state">搜索请求失败，请稍后重试</div>';
          showToast('搜索失败');
        } finally {
          state.searching = false;
          loadMoreBtn.textContent = '加载更多歌曲';
          loadMoreBtn.disabled = false;
        }
      }

      function renderResults() {
        trackList.innerHTML = '';
        if (state.results.length === 0) {
          trackList.innerHTML = '<div class="empty-state">未找到相关歌曲，试试切换平台或调整关键词</div>';
          return;
        }
        var activeKey = trackKey(state.currentTrack);
        state.results.forEach(function (track, idx) {
          var row = document.createElement('div');
          row.className = 'track-row' + (trackKey(track) === activeKey ? ' active' : '');

          var cov = document.createElement('div');
          cov.className = 'track-cover';
          setCoverEl(cov, track.coverUrl, track.title);

          var info = document.createElement('div');
          info.className = 'track-info';
          var title = document.createElement('div');
          title.className = 'track-title';
          title.textContent = track.title;
          var sub = document.createElement('div');
          sub.className = 'track-sub';
          var hasFlac = Array.isArray(track.qualitys) && track.qualitys.some(function (q) { return q.type === 'flac' || q.type === 'flac24bit'; });
          if (hasFlac) {
            var qTag = document.createElement('span');
            qTag.className = 'q-mini';
            qTag.textContent = 'SQ';
            sub.appendChild(qTag);
          }
          var txt = document.createElement('span');
          txt.textContent = track.artist + (track.album ? ' · ' + track.album : '');
          sub.appendChild(txt);
          info.appendChild(title);
          info.appendChild(sub);

          var dur = document.createElement('span');
          dur.className = 'track-dur';
          dur.textContent = track.interval || '';

          var acts = document.createElement('div');
          acts.className = 'row-actions';

          var addBtn = document.createElement('button');
          addBtn.type = 'button';
          addBtn.className = 'mini-btn';
          addBtn.title = '加入播放队列';
          addBtn.innerHTML = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>';
          addBtn.addEventListener('click', function (ev) {
            ev.stopPropagation();
            enqueueTrack(track);
            showToast('已加入播放队列：' + track.title);
          });

          var shareBtn = document.createElement('button');
          shareBtn.type = 'button';
          shareBtn.className = 'mini-btn';
          shareBtn.title = '生成声屿分享页';
          shareBtn.innerHTML = '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><line x1="8.59" y1="13.51" x2="15.42" y2="17.49"/><line x1="15.41" y1="6.51" x2="8.59" y2="10.49"/></svg>';
          shareBtn.addEventListener('click', function (ev) {
            ev.stopPropagation();
            createShareForTrack(track, trackKey(track) === activeKey ? state.currentResolvedAudioUrl : '', trackKey(track) === activeKey ? state.currentResolvedQuality : '');
          });

          acts.appendChild(addBtn);
          acts.appendChild(shareBtn);

          row.appendChild(cov);
          row.appendChild(info);
          if (track.interval) row.appendChild(dur);
          row.appendChild(acts);

          row.addEventListener('click', function () {
            state.queue = state.results.slice();
            state.queueIdx = idx;
            renderQueue();
            playTrack(track, { keepQueue: true });
          });

          trackList.appendChild(row);
        });
      }

      // ==================== Queue ====================
      function enqueueTrack(track) {
        var key = trackKey(track);
        for (var i = 0; i < state.queue.length; i++) {
          if (trackKey(state.queue[i]) === key) return i;
        }
        state.queue.push(track);
        renderQueue();
        return state.queue.length - 1;
      }

      function renderQueue() {
        queueCount.textContent = String(state.queue.length);
        if (tabQueue.classList.contains('active')) {
          clearQueueBtn.style.display = state.queue.length > 0 ? 'inline-block' : 'none';
        }
        queueBox.innerHTML = '';
        if (state.queue.length === 0) {
          queueBox.innerHTML = '<div class="empty-state">播放队列为空</div>';
          return;
        }
        var curKey = trackKey(state.currentTrack);
        state.queue.forEach(function (t, i) {
          var row = document.createElement('div');
          row.className = 'track-row' + (trackKey(t) === curKey ? ' active' : '');
          var info = document.createElement('div');
          info.className = 'track-info';
          var ti = document.createElement('div');
          ti.className = 'track-title';
          ti.textContent = (i + 1) + '. ' + t.title;
          var sb = document.createElement('div');
          sb.className = 'track-sub';
          sb.textContent = t.artist + ' · ' + LX.platformLabel(t.platform);
          info.appendChild(ti);
          info.appendChild(sb);

          var rm = document.createElement('button');
          rm.type = 'button';
          rm.className = 'mini-btn';
          rm.textContent = '×';
          rm.addEventListener('click', function (ev) {
            ev.stopPropagation();
            state.queue.splice(i, 1);
            if (state.queueIdx >= i) state.queueIdx = Math.max(-1, state.queueIdx - 1);
            renderQueue();
          });

          row.appendChild(info);
          row.appendChild(rm);
          row.addEventListener('click', function () {
            state.queueIdx = i;
            playTrack(t, { keepQueue: true });
          });
          queueBox.appendChild(row);
        });
      }

      // ==================== Lyrics ====================
      function parseRawLrc(raw) {
        var clean = String(raw || '');
        if (!clean.trim()) return [];
        var out = [];
        var re = /\\[(\\d{1,2}):(\\d{2})(?:[.:](\\d{1,3}))?\\]/g;
        var rows = clean.split(/\\r?\\n/);
        for (var r = 0; r < rows.length; r++) {
          var row = rows[r];
          var times = [];
          var m;
          re.lastIndex = 0;
          while ((m = re.exec(row)) !== null) {
            var frac = m[3] ? Number(m[3].padEnd(3, '0')) / 1000 : 0;
            times.push(Number(m[1]) * 60 + Number(m[2]) + frac);
          }
          var text = row.replace(re, '').trim();
          if (times.length > 0 && text && text.indexOf('//') !== 0) {
            for (var t = 0; t < times.length; t++) out.push({ time: times[t], text: text });
          }
        }
        out.sort(function (a, b) { return a.time - b.time; });
        return out;
      }

      function renderLyrics(lrc, tlyric) {
        state.currentLrc = lrc || '';
        state.currentTlyric = tlyric || '';
        var main = parseRawLrc(lrc);
        var trans = parseRawLrc(tlyric);
        state.parsedLyrics = main.map(function (line) {
          var matched = '';
          for (var i = 0; i < trans.length; i++) {
            if (Math.abs(trans[i].time - line.time) <= 0.35) { matched = trans[i].text; break; }
          }
          return { time: line.time, text: line.text, trans: matched };
        });
        state.activeLrcIdx = -1;
        lyricsBox.innerHTML = '';
        if (state.parsedLyrics.length === 0) {
          lyricsBox.innerHTML = '<div class="empty-state">暂无同步歌词</div>';
          return;
        }
        state.parsedLyrics.forEach(function (item) {
          var div = document.createElement('div');
          div.className = 'lrc-line';
          var mDiv = document.createElement('div');
          mDiv.className = 'lrc-main';
          mDiv.textContent = item.text;
          div.appendChild(mDiv);
          if (item.trans) {
            var tDiv = document.createElement('div');
            tDiv.className = 'lrc-trans';
            tDiv.textContent = item.trans;
            div.appendChild(tDiv);
          }
          div.addEventListener('click', function () {
            state.userManualScrollUntil = 0;
            if (audio.src) {
              audio.currentTime = item.time;
              syncLyrics(item.time, true);
              audio.play().catch(function () {});
            }
          });
          lyricsBox.appendChild(div);
        });
      }

      function centerLyric(el, smooth) {
        if (!el) return;
        var boxRect = lyricsBox.getBoundingClientRect();
        if (boxRect.height <= 0) return;
        var elRect = el.getBoundingClientRect();
        var top = lyricsBox.scrollTop + (elRect.top - boxRect.top) - (boxRect.height / 2) + (elRect.height / 2);
        lyricsBox.scrollTo({ top: Math.max(0, top), behavior: smooth ? 'smooth' : 'auto' });
      }

      function syncLyrics(sec, force) {
        if (state.parsedLyrics.length === 0) return;
        var idx = -1;
        for (var i = 0; i < state.parsedLyrics.length; i++) {
          if (sec + 0.12 >= state.parsedLyrics[i].time) idx = i;
          else break;
        }
        if (idx === state.activeLrcIdx && !force) return;
        state.activeLrcIdx = idx;
        var children = lyricsBox.children;
        for (var j = 0; j < children.length; j++) {
          children[j].classList.toggle('active', j === idx);
        }
        if (idx >= 0 && children[idx] && (force || Date.now() >= state.userManualScrollUntil)) {
          centerLyric(children[idx], true);
        }
      }
      var markScroll = function () { state.userManualScrollUntil = Date.now() + 3500; };
      lyricsBox.addEventListener('touchstart', markScroll, { passive: true });
      lyricsBox.addEventListener('wheel', markScroll, { passive: true });

      async function fetchTrackLyrics(track, token) {
        lyricsBox.innerHTML = '<div class="empty-state">加载官方歌词中…</div>';
        try {
          var id = track.platform === 'kg' ? (track.hash || track.id) : (track.songmid || track.id);
          var u = '/api/music/lyrics?p=' + encodeURIComponent(track.platform) + '&id=' + encodeURIComponent(id);
          if (track.durationMs) u += '&dur=' + encodeURIComponent(String(track.durationMs));
          if (track.lrcUrl) u += '&lrcUrl=' + encodeURIComponent(track.lrcUrl);
          var resp = await fetch(u);
          var json = await resp.json();
          if (token !== state.playTokenSeq) return;
          renderLyrics((json && json.lrc) || '', (json && json.tlyric) || '');
        } catch (_) {
          if (token === state.playTokenSeq) renderLyrics('', '');
        }
      }

      // ==================== Playback Engine ====================
      function updateAmbientBackdrop(coverUrl) {
        if (!ambientBg) return;
        if (coverUrl) {
          ambientBg.src = coverUrl;
          ambientBg.classList.add('visible');
        } else {
          ambientBg.classList.remove('visible');
        }
      }

      function updateNowHeader(track, sourceLabelText, qualityText) {
        nowTitle.textContent = track.title;
        nowArtist.textContent = track.artist + (track.album ? ' · ' + track.album : '');
        barTitle.textContent = track.title;
        barArtist.textContent = track.artist;
        setCoverEl(nowCover, track.coverUrl, track.title);
        setCoverEl(barCover, track.coverUrl, track.title);
        updateAmbientBackdrop(track.coverUrl);
        mTabNow.classList.add('has-track');
        nowBadges.innerHTML = '';
        var pBadge = document.createElement('span');
        pBadge.className = 'badge';
        pBadge.textContent = LX.platformLabel(track.platform);
        nowBadges.appendChild(pBadge);
        if (qualityText) {
          var qBadge = document.createElement('span');
          qBadge.className = 'badge accent';
          qBadge.textContent = qualityText.toUpperCase();
          nowBadges.appendChild(qBadge);
        }
        if (sourceLabelText) {
          var sBadge = document.createElement('span');
          sBadge.className = 'badge';
          sBadge.textContent = sourceLabelText;
          nowBadges.appendChild(sBadge);
        }
        shareNowBtn.disabled = false;
      }

      function setupMediaSession(track) {
        if (!('mediaSession' in navigator)) return;
        try {
          navigator.mediaSession.metadata = new MediaMetadata({
            title: track.title,
            artist: track.artist,
            album: track.album || '声屿Music Web',
            artwork: track.coverUrl ? [{ src: track.coverUrl, sizes: '500x500', type: 'image/jpeg' }] : []
          });
          navigator.mediaSession.setActionHandler('play', function () { audio.play().catch(function () {}); });
          navigator.mediaSession.setActionHandler('pause', function () { audio.pause(); });
          navigator.mediaSession.setActionHandler('previoustrack', function () { stepTrack(-1); });
          navigator.mediaSession.setActionHandler('nexttrack', function () { stepTrack(1); });
        } catch (_) {}
      }

      async function playTrack(track, opts) {
        opts = opts || {};
        var myToken = ++state.playTokenSeq;
        state.currentTrack = track;
        state.currentResolvedAudioUrl = '';
        state.currentResolvedQuality = '';
        state.currentResolvedSource = '';
        if (!opts.keepQueue) {
          state.queueIdx = enqueueTrack(track);
        }
        renderResults();
        renderQueue();
        updateNowHeader(track, '解析中…', '');
        setupMediaSession(track);
        setPlayBtn('loading');
        if (!opts.resumeSec) {
          setScrubVisual(0);
          curTime.textContent = '0:00';
          durTime.textContent = track.interval || '0:00';
          fetchTrackLyrics(track, myToken);
        }

        var st = LX.getStatus();
        var resolvedProxy = '';
        var lxErr = '';

        if (st.state === 'ready') {
          statusLine.textContent = '正在通过「' + st.scriptName + '」解析 ' + state.quality + ' 音频…';
          try {
            var res = await LX.resolveTrackAudio(track, state.quality);
            if (myToken !== state.playTokenSeq) return;
            state.currentResolvedAudioUrl = res.url;
            state.currentResolvedQuality = res.quality;
            state.currentResolvedSource = res.sourceName;
            resolvedProxy = res.proxyUrl;
            updateNowHeader(track, res.sourceName, res.quality);
          } catch (e) {
            lxErr = (e && e.message) ? e.message : 'LX 音源解析失败';
          }
        }

        if (!resolvedProxy && CFG.backupAudioEnabled) {
          var cid = track.platform === 'kg' ? (track.hash || track.id) : (track.songmid || track.id);
          resolvedProxy = '/api/stream/' + encodeURIComponent(track.platform) + '/' + encodeURIComponent(cid);
          state.currentResolvedSource = '备用线路';
          state.currentResolvedQuality = '320k';
          updateNowHeader(track, '备用线路', '320k');
          statusLine.textContent = lxErr ? ('LX 音源解析失败（' + lxErr + '），已回退备用线路…') : '未启用 LX 音源，正在尝试备用线路…';
        }

        if (myToken !== state.playTokenSeq) return;
        if (!resolvedProxy) {
          setPlayBtn('paused');
          statusLine.textContent = lxErr || '请先点击右上角「导入 LX 音源」后再播放';
          return;
        }

        audio.src = resolvedProxy;
        if (opts.resumeSec && opts.resumeSec > 0) {
          audio.addEventListener('loadedmetadata', function onResume() {
            audio.removeEventListener('loadedmetadata', onResume);
            if (isFinite(audio.duration) && opts.resumeSec < audio.duration) {
              audio.currentTime = opts.resumeSec;
            }
          });
        }
        audio.play().then(function () {
          if (myToken === state.playTokenSeq) statusLine.textContent = '';
        }).catch(function () {
          if (myToken === state.playTokenSeq) {
            setPlayBtn('paused');
            statusLine.textContent = '浏览器阻止自动播放或音频流不可用，请点击播放键重试';
          }
        });
      }

      function stepTrack(delta) {
        if (state.queue.length === 0) return;
        if (state.playMode === 'shuffle' && state.queue.length > 1) {
          var nextIdx = state.queueIdx;
          while (nextIdx === state.queueIdx) nextIdx = Math.floor(Math.random() * state.queue.length);
          state.queueIdx = nextIdx;
        } else {
          state.queueIdx = (state.queueIdx + delta + state.queue.length) % state.queue.length;
        }
        playTrack(state.queue[state.queueIdx], { keepQueue: true });
      }

      function tickLoop() {
        if (!audio.paused && !audio.ended) {
          if (!state.dragging && isFinite(audio.duration) && audio.duration > 0) {
            setScrubVisual((audio.currentTime / audio.duration) * 1000);
            curTime.textContent = fmt(audio.currentTime);
            durTime.textContent = fmt(audio.duration);
          }
          syncLyrics(audio.currentTime, false);
          state.rafId = requestAnimationFrame(tickLoop);
        } else {
          state.rafId = 0;
        }
      }

      function togglePlayPause() {
        if (!audio.src) {
          if (state.results.length > 0) {
            state.queue = state.results.slice();
            state.queueIdx = 0;
            playTrack(state.queue[0], { keepQueue: true });
          } else {
            showToast('请先搜索并选择一首歌曲');
          }
          return;
        }
        if (audio.paused) audio.play().catch(function () {});
        else audio.pause();
      }

      playBtn.addEventListener('click', togglePlayPause);
      prevBtn.addEventListener('click', function () { stepTrack(-1); });
      nextBtn.addEventListener('click', function () { stepTrack(1); });

      var MODE_ICONS = {
        list: { title: '列表循环', svg: '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/></svg>' },
        single: { title: '单曲循环', svg: '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/><text x="12" y="15" text-anchor="middle" fill="currentColor" stroke="none" font-size="8.5" font-weight="800">1</text></svg>' },
        shuffle: { title: '随机播放', svg: '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="16 3 21 3 21 8"/><line x1="4" y1="20" x2="21" y2="3"/><polyline points="21 16 21 21 16 21"/><line x1="15" y1="15" x2="21" y2="21"/><line x1="4" y1="4" x2="9" y2="9"/></svg>' }
      };
      modeBtn.addEventListener('click', function () {
        state.playMode = state.playMode === 'list' ? 'single' : (state.playMode === 'single' ? 'shuffle' : 'list');
        modeBtn.title = MODE_ICONS[state.playMode].title;
        modeBtn.innerHTML = MODE_ICONS[state.playMode].svg;
        showToast('已切换：' + MODE_ICONS[state.playMode].title);
      });

      function syncVolumeUi() {
        var v = audio.muted ? 0 : audio.volume;
        volBar.value = String(Math.round(v * 100));
        muteBtn.innerHTML = v <= 0.001 ? SVG_VOL_OFF : SVG_VOL_ON;
      }
      audio.volume = 0.9;
      syncVolumeUi();
      volBar.addEventListener('input', function () {
        var v = Math.max(0, Math.min(1, Number(volBar.value) / 100));
        audio.muted = v <= 0.001;
        audio.volume = v;
        if (v > 0.01) state.lastVolume = v;
        syncVolumeUi();
      });
      muteBtn.addEventListener('click', function () {
        if (audio.muted || audio.volume <= 0.001) {
          audio.muted = false;
          audio.volume = state.lastVolume || 0.9;
        } else {
          state.lastVolume = audio.volume;
          audio.muted = true;
        }
        syncVolumeUi();
      });

      audio.addEventListener('waiting', function () { setPlayBtn('loading'); });
      audio.addEventListener('playing', function () {
        setPlayBtn('playing');
        nowCover.classList.add('playing');
        statusLine.textContent = '';
        if (!state.rafId) state.rafId = requestAnimationFrame(tickLoop);
      });
      audio.addEventListener('pause', function () {
        setPlayBtn('paused');
        nowCover.classList.remove('playing');
        if (state.rafId) { cancelAnimationFrame(state.rafId); state.rafId = 0; }
      });
      audio.addEventListener('ended', function () {
        if (state.playMode === 'single') {
          audio.currentTime = 0;
          audio.play().catch(function () {});
        } else {
          stepTrack(1);
        }
      });
      audio.addEventListener('loadedmetadata', function () { durTime.textContent = fmt(audio.duration); });
      audio.addEventListener('timeupdate', function () {
        if (!state.dragging && isFinite(audio.duration) && audio.duration > 0) {
          setScrubVisual((audio.currentTime / audio.duration) * 1000);
          curTime.textContent = fmt(audio.currentTime);
          durTime.textContent = fmt(audio.duration);
        }
        syncLyrics(audio.currentTime, false);
      });
      audio.addEventListener('error', function () {
        setPlayBtn('paused');
        nowCover.classList.remove('playing');
        statusLine.textContent = '音频加载失败：请切换音质、更换 LX 音源，或点击右上角重新导入可用脚本';
      });

      seekBar.addEventListener('input', function () {
        state.dragging = true;
        var v = Number(seekBar.value);
        setScrubVisual(v);
        if (isFinite(audio.duration) && audio.duration > 0) curTime.textContent = fmt((v / 1000) * audio.duration);
      });
      seekBar.addEventListener('change', function () {
        state.dragging = false;
        if (isFinite(audio.duration) && audio.duration > 0) {
          var sec = (Number(seekBar.value) / 1000) * audio.duration;
          audio.currentTime = sec;
          state.userManualScrollUntil = 0;
          syncLyrics(sec, true);
        }
      });

      // ==================== Desktop Keyboard Shortcuts ====================
      document.addEventListener('keydown', function (ev) {
        if (ev.key === 'Escape') {
          closeAllModals();
          return;
        }
        var tag = (ev.target && ev.target.tagName) ? ev.target.tagName.toLowerCase() : '';
        var typing = tag === 'input' || tag === 'textarea' || tag === 'select';
        if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === 'k') {
          ev.preventDefault();
          setMobileView('search');
          searchInput.focus();
          searchInput.select();
          return;
        }
        if (typing) return;
        if (ev.key === '/') {
          ev.preventDefault();
          setMobileView('search');
          searchInput.focus();
        } else if (ev.code === 'Space') {
          ev.preventDefault();
          togglePlayPause();
        } else if (ev.key === 'ArrowRight') {
          if (ev.ctrlKey || ev.metaKey) { ev.preventDefault(); stepTrack(1); }
          else if (audio.src && isFinite(audio.duration)) {
            ev.preventDefault();
            audio.currentTime = Math.min(audio.duration, audio.currentTime + 5);
            syncLyrics(audio.currentTime, true);
          }
        } else if (ev.key === 'ArrowLeft') {
          if (ev.ctrlKey || ev.metaKey) { ev.preventDefault(); stepTrack(-1); }
          else if (audio.src) {
            ev.preventDefault();
            audio.currentTime = Math.max(0, audio.currentTime - 5);
            syncLyrics(audio.currentTime, true);
          }
        } else if (ev.key === 'ArrowUp') {
          ev.preventDefault();
          audio.muted = false;
          audio.volume = Math.min(1, audio.volume + 0.05);
          state.lastVolume = audio.volume;
          syncVolumeUi();
        } else if (ev.key === 'ArrowDown') {
          ev.preventDefault();
          audio.volume = Math.max(0, audio.volume - 0.05);
          audio.muted = audio.volume <= 0.001;
          syncVolumeUi();
        }
      });

      // ==================== One-Click Generate Share Page ====================
      async function createShareForTrack(track, audioUrl, quality) {
        if (!track) return;
        showToast('正在生成声屿分享页…');
        try {
          var finalAudio = audioUrl || '';
          var finalQual = quality || '';
          if (!finalAudio && LX.getStatus().state === 'ready') {
            try {
              var resolved = await LX.resolveTrackAudio(track, state.quality);
              finalAudio = resolved.url;
              finalQual = resolved.quality;
            } catch (_) {}
          }
          var payload = {
            title: track.title,
            artist: track.artist,
            album: track.album || '',
            platform: track.platform,
            songId: track.id,
            songmid: track.songmid || '',
            albumMid: track.albumMid || '',
            hash: track.hash || '',
            copyrightId: track.copyrightId || '',
            coverUrl: track.coverUrl || '',
            audioUrl: finalAudio,
            lrc: trackKey(track) === trackKey(state.currentTrack) ? state.currentLrc : '',
            tlyric: trackKey(track) === trackKey(state.currentTrack) ? state.currentTlyric : '',
            quality: finalQual,
            durationMs: track.durationMs || 0
          };
          var resp = await fetch('/api/share', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(payload)
          });
          var json = await resp.json();
          if (!resp.ok || !json || !json.ok || !json.shareUrl) {
            throw new Error((json && json.error) || '生成分享链接失败');
          }
          shareLinkBox.textContent = json.shareUrl;
          openShareUrlBtn.href = json.shareUrl;
          shareModal.classList.add('open');
          lockBodyScroll(true);
        } catch (e) {
          showToast((e && e.message) || '生成分享失败');
        }
      }

      shareNowBtn.addEventListener('click', function () {
        if (state.currentTrack) {
          createShareForTrack(state.currentTrack, state.currentResolvedAudioUrl, state.currentResolvedQuality);
        }
      });
      document.getElementById('closeShareBtn').addEventListener('click', closeAllModals);
      shareModal.addEventListener('click', function (ev) { if (ev.target === shareModal) closeAllModals(); });
      document.getElementById('copyShareUrlBtn').addEventListener('click', async function () {
        var text = shareLinkBox.textContent || '';
        try {
          await navigator.clipboard.writeText(text);
          showToast('已复制分享链接');
        } catch (_) {
          var ta = document.createElement('textarea');
          ta.value = text;
          ta.style.cssText = 'position:fixed;opacity:0;';
          document.body.appendChild(ta);
          ta.select();
          document.execCommand('copy');
          document.body.removeChild(ta);
          showToast('已复制分享链接');
        }
      });
    })();
  </script>
</body>
</html>`;
}
