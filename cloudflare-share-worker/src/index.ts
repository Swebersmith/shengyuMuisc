/**
 * 声屿Music — Cloudflare Workers 歌曲分享与网页版 LX 音源播放器服务
 * Domain: https://symusic.531741.xyz
 *
 * Share routes (security-hardened, zero reflected query params, strict CSP & official metadata verification):
 *   GET       /                       Branded landing page
 *   GET       /api/health             Health, KV, and capability status
 *   POST      /api/share              Create a verified share short link (/s/:id via SHARE_KV, or /m/:p/:id fallback)
 *   POST      /api/share/:id/audio    Update ONLY audioUrl (+ quality) on an existing KV share after live audio-MIME verification
 *   GET       /s/:id                  Render interactive share player from KV record (with expired audio recovery)
 *   GET       /m/:platform/:id        Render verified stateless share player (zero query params)
 *   GET       /play                   Legacy stateless route (strictly ignores untrusted text/image query params)
 *   GET/HEAD  /api/audio/:id          SSRF-safe & MIME-verified streaming Range audio proxy for KV records
 *   GET/HEAD  /api/stream/:plat/:id   SSRF-safe & MIME-verified streaming Range audio proxy for stateless records
 *
 * Web LX Player & Official Search routes:
 *   GET       /player, /web           Web LX Music custom-source player UI
 *   GET       /lx-sandbox             Isolated same-origin iframe sandbox for user LX .js scripts
 *   GET       /api/music/search       Official multi-platform search (wy, tx, kg, kw, mg)
 *   GET       /api/music/hot          Official hot search rankings (wy, tx)
 *   GET       /api/music/lyrics       Official bilingual lyrics lookup (wy, tx, kg, kw, mg)
 *   POST      /api/lx/script          SSRF-safe remote .js LX source fetcher (GitHub blob -> raw)
 *   POST      /api/lx/http            Same-origin SSRF-safe CORS bridge for lx.request(...)
 *   POST      /api/lx/play-token      Same-origin stateless HMAC audio proxy token signer (zero KV writes)
 *   GET/HEAD  /api/lx/play            Signature-verified & MIME-verified Range audio stream proxy
 */

import {
  clampText,
  corsHeaders,
  DEFAULT_BASE_URL,
  DEFAULT_REPO_URL,
  generateShareId,
  htmlSecurityHeaders,
  isSafeExternalHttpUrl,
  isTrustedCoverUrl,
  isValidTrackId,
  jsonResponse,
  lxSandboxSecurityHeaders,
  MAX_SHARE_BODY_BYTES,
  normalizePlatform,
  normalizeQualityBadge,
  SHARE_TTL_SECONDS,
  SharePayload
} from './shared';
import {
  fetchOfficialHotSearch,
  fetchOfficialLyricsByTrack,
  fetchOfficialLyricsFallback,
  fetchOfficialTrackMeta,
  probeAudioUrl,
  searchOfficialSongs,
  streamAudioFromCandidates
} from './officialMusic';
import {
  handleLxHttpBridge,
  handleLxPlayStream,
  handleLxPlayToken,
  handleLxScriptFetch
} from './lxProxy';
import { renderLxSandboxHtml } from './lxSandboxHtml';
import { renderWebPlayerHtml } from './webPlayerHtml';
import { renderLandingHtml, renderSharePlayerHtml } from './sharePageHtml';
import {
  getEffectiveBackupApi,
  handleGetCloudConfig,
  handlePutCloudConfig,
  handleVerifyCloudAdmin,
  WorkerEnvWithSecret
} from './configSync';

function buildStatelessShareUrl(baseUrl: string, data: SharePayload): string {
  const p = normalizePlatform(data.platform);
  const id = (
    p === 'kg'
      ? (data.hash || data.songId)
      : (p === 'mg' ? (data.copyrightId || data.songId) : (data.songmid || data.songId))
  ).trim();
  if (isValidTrackId(p, id)) {
    return `${baseUrl}/m/${p}/${encodeURIComponent(id)}`;
  }
  return baseUrl + '/';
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

async function handleUpdateShareAudio(id: string, request: Request, env: Env, baseUrl: string): Promise<Response> {
  if (!env.SHARE_KV || !/^[A-Za-z0-9]{6,16}$/.test(id)) {
    return jsonResponse({ ok: false, error: '分享链接无效或不支持更新' }, 404);
  }
  const existing = (await env.SHARE_KV.get('share:' + id, 'json')) as SharePayload | null;
  if (!existing) {
    return jsonResponse({ ok: false, error: '该分享记录不存在或已过期' }, 404);
  }

  let input: { audioUrl?: unknown; quality?: unknown };
  try {
    input = (await request.json()) as { audioUrl?: unknown; quality?: unknown };
  } catch {
    return jsonResponse({ ok: false, error: 'Invalid JSON body' }, 400);
  }

  const newAudioUrl = clampText(input.audioUrl, 2000);
  if (!isSafeExternalHttpUrl(newAudioUrl)) {
    return jsonResponse({ ok: false, error: '请提供合法的公网 http(s) 音频直链' }, 400);
  }

  // Server-side probe to confirm the URL actually serves audio (rejects HTML/fake/dead links)
  const probe = await probeAudioUrl(newAudioUrl, existing.platform);
  if (!probe.ok) {
    return jsonResponse({ ok: false, error: probe.error || '该链接不是可播放的有效音频流' }, 400);
  }

  // Strictly mutate ONLY audioUrl and whitelisted quality — NEVER allow defacing title/artist/album/cover!
  const nextQuality = normalizeQualityBadge(input.quality) || existing.quality;
  const updated: SharePayload = {
    ...existing,
    audioUrl: newAudioUrl,
    quality: nextQuality
  };

  await env.SHARE_KV.put('share:' + id, JSON.stringify(updated), { expirationTtl: SHARE_TTL_SECONDS });
  console.log(JSON.stringify({ message: 'share_audio_updated', id, platform: existing.platform, quality: nextQuality, contentType: probe.contentType }));
  return jsonResponse({
    ok: true,
    id,
    quality: nextQuality,
    audioEndpoint: `${baseUrl}/api/audio/${id}?v=${Date.now()}`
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
  return streamAudioFromCandidates(data, request, env, () => getEffectiveBackupApi(env as WorkerEnvWithSecret));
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
  const html = renderSharePlayerHtml(data, canonicalUrl, audioEndpoint, repoUrl, '');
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

    // ==================== Health ====================
    if (url.pathname === '/api/health') {
      const wEnv = env as WorkerEnvWithSecret;
      return jsonResponse({
        ok: true,
        service: 'shengyu-music-share',
        domain: baseUrl,
        kvEnabled: Boolean(env.SHARE_KV),
        backupAudioEnabled: Boolean(env.BACKUP_AUDIO_API),
        webPlayerEnabled: true,
        cloudSyncEnabled: Boolean(env.SHARE_KV),
        cloudAdminConfigured: Boolean((wEnv.SYNC_ADMIN_PASSWORD || '').trim())
      });
    }

    // ==================== KV Cloud Music Source Config Sync ====================
    if (url.pathname === '/api/config/sources' && request.method === 'GET') {
      return handleGetCloudConfig(env as WorkerEnvWithSecret);
    }

    if (url.pathname === '/api/config/sources' && (request.method === 'PUT' || request.method === 'POST')) {
      return handlePutCloudConfig(request, env as WorkerEnvWithSecret);
    }

    if (url.pathname === '/api/config/verify' && request.method === 'POST') {
      return handleVerifyCloudAdmin(request, env as WorkerEnvWithSecret);
    }

    // ==================== Share Creation & Audio Update ====================
    if (url.pathname === '/api/share' && request.method === 'POST') {
      return handleCreateShare(request, env);
    }

    const shareAudioMatch = /^\/api\/share\/([A-Za-z0-9]{6,16})\/audio$/.exec(url.pathname);
    if (shareAudioMatch && request.method === 'POST') {
      return handleUpdateShareAudio(shareAudioMatch[1], request, env, baseUrl);
    }

    // ==================== Official Music APIs (Search / Hot / Lyrics) ====================
    if (url.pathname === '/api/music/search' && request.method === 'GET') {
      const p = normalizePlatform(url.searchParams.get('p') || 'wy');
      const q = (url.searchParams.get('q') || '').trim();
      const page = Number(url.searchParams.get('page') || '1') || 1;
      const limit = Number(url.searchParams.get('limit') || '25') || 25;
      if (!q) {
        return jsonResponse({ ok: true, platform: p, items: [] }, 200, false);
      }
      try {
        const items = await searchOfficialSongs(p, q, page, limit, (env.BACKUP_AUDIO_API || '').trim());
        return jsonResponse({ ok: true, platform: p, page, items }, 200, false);
      } catch (err) {
        return jsonResponse({ ok: false, error: '官方搜索失败：' + String(err), items: [] }, 502, false);
      }
    }

    if (url.pathname === '/api/music/hot' && request.method === 'GET') {
      const p = normalizePlatform(url.searchParams.get('p') || 'wy');
      const items = await fetchOfficialHotSearch(p);
      return new Response(JSON.stringify({ ok: true, platform: p, items }), {
        status: 200,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Cache-Control': 'public, max-age=600',
          'X-Content-Type-Options': 'nosniff'
        }
      });
    }

    if (url.pathname === '/api/music/lyrics' && request.method === 'GET') {
      const p = normalizePlatform(url.searchParams.get('p') || 'wy');
      const id = (url.searchParams.get('id') || '').trim();
      const dur = Number(url.searchParams.get('dur') || '0') || 0;
      const lrcUrl = (url.searchParams.get('lrcUrl') || '').trim();
      const bundle = await fetchOfficialLyricsByTrack(p, id, { hash: p === 'kg' ? id : '', durationMs: dur, lrcUrl });
      return new Response(JSON.stringify({ ok: true, lrc: bundle.lrc, tlyric: bundle.tlyric }), {
        status: 200,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Cache-Control': 'public, max-age=600',
          'X-Content-Type-Options': 'nosniff'
        }
      });
    }

    // ==================== Browser LX Execution Bridges ====================
    if (url.pathname === '/api/lx/script' && request.method === 'POST') {
      return handleLxScriptFetch(request, baseUrl);
    }

    if (url.pathname === '/api/lx/http' && request.method === 'POST') {
      return handleLxHttpBridge(request, baseUrl);
    }

    if (url.pathname === '/api/lx/play-token' && request.method === 'POST') {
      return handleLxPlayToken(request, baseUrl);
    }

    if (url.pathname === '/api/lx/play' && (request.method === 'GET' || request.method === 'HEAD')) {
      return handleLxPlayStream(request, url, baseUrl);
    }

    // ==================== Share Audio Proxies ====================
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
      return streamAudioFromCandidates(stub, request, env, () => getEffectiveBackupApi(env as WorkerEnvWithSecret));
    }

    // ==================== Web LX Player & Isolated Sandbox ====================
    if ((url.pathname === '/player' || url.pathname === '/web') && request.method === 'GET') {
      return new Response(renderWebPlayerHtml(baseUrl, repoUrl, Boolean(env.BACKUP_AUDIO_API)), {
        status: 200,
        headers: htmlSecurityHeaders('public, max-age=180')
      });
    }

    if (url.pathname === '/lx-sandbox' && request.method === 'GET') {
      return new Response(renderLxSandboxHtml(), {
        status: 200,
        headers: lxSandboxSecurityHeaders()
      });
    }

    // ==================== Share Pages (/s/:id, /m/:plat/:id, /play) ====================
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
      const html = renderSharePlayerHtml(data, `${baseUrl}/s/${id}`, audioEndpoint, repoUrl, id);
      return new Response(html, {
        status: 200,
        headers: htmlSecurityHeaders('private, max-age=60')
      });
    }

    if (url.pathname.startsWith('/m/') && request.method === 'GET') {
      const parts = url.pathname.slice('/m/'.length).split('/').filter(Boolean);
      if (parts.length !== 2) {
        return Response.redirect(baseUrl + '/', 302);
      }
      return renderVerifiedStatelessPage(parts[0], decodeURIComponent(parts[1]), baseUrl, repoUrl, env);
    }

    // Legacy /play route: STRICTLY ignores all untrusted text/image query params!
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
