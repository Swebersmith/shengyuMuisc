/**
 * SSRF-safe & abuse-hardened Worker bridge endpoints for Browser LX Music Execution:
 *   POST     /api/lx/script      Fetch & parse remote .js LX source script (GitHub blob -> raw)
 *   POST     /api/lx/http        Same-origin CORS bridge for lx.request(...)
 *   POST     /api/lx/play-token  Sign an ephemeral (3h) stateless audio proxy token (zero KV writes)
 *   GET/HEAD /api/lx/play        Verify HMAC token + MIME-verified streaming Range audio proxy
 */

import {
  base64UrlToBytes,
  bytesToBase64,
  bytesToBase64Url,
  clampText,
  DESKTOP_UA,
  isSameOriginOrDirect,
  isSafeExternalHttpUrl,
  jsonResponse,
  normalizePlatform
} from './shared';
import { streamDirectAudioUrl } from './officialMusic';

const MAX_SCRIPT_BYTES = 1200 * 1024; // 1.2 MB
const MAX_HTTP_REQ_BYTES = 256 * 1024;
const MAX_HTTP_RESP_BYTES = 512 * 1024;
const PLAY_TOKEN_TTL_MS = 3 * 60 * 60 * 1000; // 3 hours

const ALLOWED_PROXY_METHODS = new Set(['GET', 'POST', 'PUT', 'DELETE', 'HEAD']);
const BLOCKED_REQ_HEADERS = new Set([
  'host',
  'connection',
  'content-length',
  'transfer-encoding',
  'upgrade',
  'keep-alive',
  'te',
  'trailer',
  'proxy-authorization',
  'proxy-connection'
]);

function normalizeLxScriptUrl(raw: string): string {
  const trimmed = (raw || '').trim();
  if (!/^https?:\/\//i.test(trimmed)) return '';
  const ghBlob = /^https?:\/\/github\.com\/([^/]+)\/([^/]+)\/blob\/(.+)$/i.exec(trimmed);
  if (ghBlob) {
    return `https://raw.githubusercontent.com/${ghBlob[1]}/${ghBlob[2]}/${ghBlob[3]}`;
  }
  return trimmed;
}

function extractTag(headerBlock: string, tagName: string): string {
  const re = new RegExp('@' + tagName + '\\s+([^\\r\\n*]+)', 'i');
  const m = re.exec(headerBlock);
  return m ? m[1].trim() : '';
}

function parseScriptHeader(rawScript: string, fallbackName: string): {
  name: string;
  description: string;
  version: string;
  author: string;
  homepage: string;
} {
  const commentMatch = /\/\*[\s\S]*?\*\//.exec(rawScript.slice(0, 4096));
  const header = commentMatch ? commentMatch[0] : rawScript.slice(0, 1024);
  return {
    name: clampText(extractTag(header, 'name') || fallbackName || '未命名 LX 音源', 60),
    description: clampText(extractTag(header, 'description') || 'LX Music 自定义音乐源', 180),
    version: clampText(extractTag(header, 'version') || '1.0.0', 30),
    author: clampText(extractTag(header, 'author') || '未知作者', 40),
    homepage: clampText(extractTag(header, 'homepage') || '', 200)
  };
}

async function getHmacKey(baseUrl: string): Promise<CryptoKey> {
  const secretSeed = `soundisle-lx-audio-v1|${baseUrl}|shengyu`;
  return crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secretSeed),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign', 'verify']
  );
}

export async function createSignedPlayToken(audioUrl: string, platform: string, baseUrl: string): Promise<string> {
  const payload = JSON.stringify({
    u: audioUrl,
    p: normalizePlatform(platform),
    exp: Date.now() + PLAY_TOKEN_TTL_MS
  });
  const payloadBytes = new TextEncoder().encode(payload);
  const payloadB64 = bytesToBase64Url(payloadBytes);
  const key = await getHmacKey(baseUrl);
  const sigBuf = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(payloadB64));
  const sigB64 = bytesToBase64Url(new Uint8Array(sigBuf));
  return `${payloadB64}.${sigB64}`;
}

async function verifySignedPlayToken(
  token: string,
  baseUrl: string
): Promise<{ u: string; p: string; exp: number } | null> {
  const parts = (token || '').split('.');
  if (parts.length !== 2 || !parts[0] || !parts[1]) return null;
  try {
    const key = await getHmacKey(baseUrl);
    const sigBytes = base64UrlToBytes(parts[1]);
    const valid = await crypto.subtle.verify(
      'HMAC',
      key,
      sigBytes,
      new TextEncoder().encode(parts[0])
    );
    if (!valid) return null;
    const jsonStr = new TextDecoder('utf-8').decode(base64UrlToBytes(parts[0]));
    const parsed = JSON.parse(jsonStr) as { u?: string; p?: string; exp?: number };
    if (!parsed?.u || !parsed.exp || parsed.exp < Date.now()) return null;
    if (!isSafeExternalHttpUrl(parsed.u)) return null;
    return { u: parsed.u, p: normalizePlatform(parsed.p || 'wy'), exp: parsed.exp };
  } catch {
    return null;
  }
}

export async function handleLxScriptFetch(request: Request, baseUrl: string): Promise<Response> {
  if (!isSameOriginOrDirect(request, baseUrl)) {
    return jsonResponse({ ok: false, error: 'Cross-origin request forbidden' }, 403, false);
  }
  let input: { url?: unknown };
  try {
    input = (await request.json()) as { url?: unknown };
  } catch {
    return jsonResponse({ ok: false, error: 'Invalid JSON body' }, 400, false);
  }
  const targetUrl = normalizeLxScriptUrl(clampText(input.url, 2000));
  if (!targetUrl || !isSafeExternalHttpUrl(targetUrl)) {
    return jsonResponse({ ok: false, error: '请输入有效的公网 http(s) LX 音源脚本地址' }, 400, false);
  }

  try {
    const resp = await fetch(targetUrl, {
      method: 'GET',
      headers: {
        'User-Agent': DESKTOP_UA,
        'Accept': 'text/javascript, application/javascript, text/plain, */*'
      },
      redirect: 'follow',
      signal: AbortSignal.timeout(15000)
    });
    if (!resp.ok) {
      await resp.body?.cancel();
      return jsonResponse({ ok: false, error: `脚本下载失败（HTTP ${resp.status}）` }, 502, false);
    }
    const buf = await resp.arrayBuffer();
    if (buf.byteLength > MAX_SCRIPT_BYTES) {
      return jsonResponse({ ok: false, error: '脚本文件过大（超过 1.2 MB）' }, 413, false);
    }
    const raw = new TextDecoder('utf-8').decode(buf).replace(/^\uFEFF/, '').trim();
    if (raw.length < 24) {
      return jsonResponse({ ok: false, error: '脚本内容过短，不是有效的 LX Music 音源脚本' }, 400, false);
    }
    const sample = raw.slice(0, 600).toLowerCase();
    if (sample.startsWith('<!doctype html') || sample.startsWith('<html')) {
      return jsonResponse({
        ok: false,
        error: '获取到的是网页 HTML 而非 .js 脚本，请确认填写的是原始脚本直链（Raw URL）'
      }, 400, false);
    }
    const guessName = targetUrl.split('/').pop()?.split('?')[0]?.replace(/\.(js|txt)$/i, '') || '';
    const meta = parseScriptHeader(raw, guessName);
    return jsonResponse({ ok: true, url: targetUrl, code: raw, meta }, 200, false);
  } catch (err) {
    return jsonResponse({ ok: false, error: '拉取远程脚本失败：' + String(err) }, 502, false);
  }
}

export async function handleLxHttpBridge(request: Request, baseUrl: string): Promise<Response> {
  if (!isSameOriginOrDirect(request, baseUrl)) {
    return jsonResponse({ ok: false, error: 'Cross-origin request forbidden' }, 403, false);
  }
  const contentLen = Number(request.headers.get('content-length') || '0');
  if (contentLen > MAX_HTTP_REQ_BYTES) {
    return jsonResponse({ ok: false, error: 'Request payload too large' }, 413, false);
  }
  let payload: {
    url?: unknown;
    method?: unknown;
    timeout?: unknown;
    headers?: Record<string, unknown>;
    body?: unknown;
    hasBody?: unknown;
  };
  try {
    const raw = await request.text();
    if (raw.length > MAX_HTTP_REQ_BYTES) {
      return jsonResponse({ ok: false, error: 'Request payload too large' }, 413, false);
    }
    payload = JSON.parse(raw) as typeof payload;
  } catch {
    return jsonResponse({ ok: false, error: 'Invalid JSON body' }, 400, false);
  }

  const targetUrl = clampText(payload.url, 2000);
  if (!isSafeExternalHttpUrl(targetUrl)) {
    return jsonResponse({ ok: false, error: 'Blocked or invalid URL' }, 400, false);
  }

  const method = String(payload.method || 'GET').toUpperCase();
  if (!ALLOWED_PROXY_METHODS.has(method)) {
    return jsonResponse({ ok: false, error: 'Unsupported HTTP method' }, 400, false);
  }

  const reqHeaders = new Headers();
  if (payload.headers && typeof payload.headers === 'object') {
    for (const [k, v] of Object.entries(payload.headers)) {
      const lower = k.toLowerCase().trim();
      if (!lower || BLOCKED_REQ_HEADERS.has(lower) || lower.startsWith('cf-') || lower.startsWith('x-forwarded-')) {
        continue;
      }
      if (v !== undefined && v !== null) {
        reqHeaders.set(k, String(v).slice(0, 2000));
      }
    }
  }
  if (!reqHeaders.has('user-agent')) {
    reqHeaders.set('User-Agent', DESKTOP_UA);
  }

  const timeoutMs = Math.max(3000, Math.min(20000, Number(payload.timeout) || 15000));
  const init: RequestInit = {
    method,
    headers: reqHeaders,
    redirect: 'follow',
    signal: AbortSignal.timeout(timeoutMs)
  };
  if (payload.hasBody && method !== 'GET' && method !== 'HEAD' && typeof payload.body === 'string') {
    init.body = payload.body;
  }

  try {
    const resp = await fetch(targetUrl, init);
    const respHeaders: Record<string, string> = {};
    resp.headers.forEach((value, key) => {
      respHeaders[key.toLowerCase()] = value;
    });

    // Read body with strict size cap
    const reader = resp.body?.getReader();
    const chunks: Uint8Array[] = [];
    let total = 0;
    if (reader) {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (value) {
          total += value.byteLength;
          if (total > MAX_HTTP_RESP_BYTES) {
            await reader.cancel();
            return jsonResponse({ ok: false, error: 'Upstream response too large' }, 413, false);
          }
          chunks.push(value);
        }
      }
    }
    const merged = new Uint8Array(total);
    let offset = 0;
    for (const c of chunks) {
      merged.set(c, offset);
      offset += c.byteLength;
    }

    return jsonResponse({
      ok: true,
      statusCode: resp.status,
      statusMessage: resp.statusText || '',
      headers: respHeaders,
      bodyBase64: bytesToBase64(merged)
    }, 200, false);
  } catch (err) {
    return jsonResponse({ ok: false, error: 'LX HTTP request failed: ' + String(err) }, 502, false);
  }
}

export async function handleLxPlayToken(request: Request, baseUrl: string): Promise<Response> {
  if (!isSameOriginOrDirect(request, baseUrl)) {
    return jsonResponse({ ok: false, error: 'Cross-origin request forbidden' }, 403, false);
  }
  let input: { audioUrl?: unknown; platform?: unknown };
  try {
    input = (await request.json()) as { audioUrl?: unknown; platform?: unknown };
  } catch {
    return jsonResponse({ ok: false, error: 'Invalid JSON body' }, 400, false);
  }
  const audioUrl = clampText(input.audioUrl, 2000);
  if (!isSafeExternalHttpUrl(audioUrl)) {
    return jsonResponse({ ok: false, error: '音频链接不合法或指向受限地址' }, 400, false);
  }
  const platform = normalizePlatform(clampText(input.platform, 16));
  const token = await createSignedPlayToken(audioUrl, platform, baseUrl);
  const proxyUrl = `${baseUrl}/api/lx/play?t=${encodeURIComponent(token)}`;
  return jsonResponse({ ok: true, proxyUrl }, 200, false);
}

export async function handleLxPlayStream(request: Request, url: URL, baseUrl: string): Promise<Response> {
  const token = (url.searchParams.get('t') || '').trim();
  const decoded = await verifySignedPlayToken(token, baseUrl);
  if (!decoded) {
    return new Response('Invalid or expired audio token', {
      status: 403,
      headers: { 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'no-store' }
    });
  }
  const proxied = await streamDirectAudioUrl(decoded.u, decoded.p, request, 'private, max-age=120');
  if (!proxied) {
    return new Response('Audio stream unavailable or invalid MIME', {
      status: 410,
      headers: { 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'no-store' }
    });
  }
  return proxied;
}
