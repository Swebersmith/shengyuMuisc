/**
 * Admin-protected Cloudflare KV Cloud Sync for LX Music Sources & Backup API Config.
 *
 * Security model ("站长配置 + 全员默认只读"):
 *   - GET  /api/config/sources   Public read-only snapshot of active LX sources & backup API URL
 *                                (auto-loaded by Web Player, Share Pages, and HarmonyOS App).
 *   - POST /api/config/verify    Constant-time verification of Worker Secret `SYNC_ADMIN_PASSWORD`.
 *   - PUT  /api/config/sources   Admin-only write/update to `SHARE_KV` key `config:music_sources_v1`
 *                                (requires `X-Admin-Password` or `Authorization: Bearer <pwd>`).
 *   - Zero secrets stored in Git or KV; `SYNC_ADMIN_PASSWORD` lives strictly in Cloudflare Secrets.
 */

import { clampText, isSafeExternalHttpUrl, jsonResponse } from './shared';

export const CLOUD_CONFIG_KV_KEY = 'config:music_sources_v1';
const MAX_CONFIG_BODY_BYTES = 2600 * 1024; // 2.6 MB max payload
const MAX_CLOUD_SOURCES = 15;
const MAX_SINGLE_SCRIPT_CHARS = 1200 * 1024;

export interface CloudLxSourceItem {
  id: string;
  name: string;
  description: string;
  version: string;
  author: string;
  homepage: string;
  sourceUrl: string;
  importedAt: number;
  code: string;
}

export interface CloudSourceConfig {
  version: number;
  updatedAt: number;
  updatedBy: string;
  activeSourceId: string;
  backupApiUrl: string;
  sources: CloudLxSourceItem[];
}

export type WorkerEnvWithSecret = Env & {
  SYNC_ADMIN_PASSWORD?: string;
};

async function sha256Bytes(text: string): Promise<Uint8Array> {
  const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return new Uint8Array(buf);
}

async function constantTimeEqualString(a: string, b: string): Promise<boolean> {
  const [da, db] = await Promise.all([sha256Bytes(a), sha256Bytes(b)]);
  let diff = 0;
  for (let i = 0; i < da.length; i++) {
    diff |= da[i] ^ db[i];
  }
  return diff === 0;
}

function extractAdminPassword(request: Request, fallbackBodyPwd: string = ''): string {
  const direct = (request.headers.get('x-admin-password') || '').trim();
  if (direct) return direct;
  const auth = (request.headers.get('authorization') || '').trim();
  if (/^bearer\s+/i.test(auth)) {
    return auth.replace(/^bearer\s+/i, '').trim();
  }
  return (fallbackBodyPwd || '').trim();
}

async function verifyAdminAuth(
  request: Request,
  env: WorkerEnvWithSecret,
  fallbackBodyPwd: string = ''
): Promise<{ ok: true } | { ok: false; status: number; error: string }> {
  const expected = (env.SYNC_ADMIN_PASSWORD || '').trim();
  if (!expected) {
    return {
      ok: false,
      status: 503,
      error: '服务端尚未配置管理密码（请在 Cloudflare Workers 设置 Secret: SYNC_ADMIN_PASSWORD）'
    };
  }
  const provided = extractAdminPassword(request, fallbackBodyPwd);
  if (!provided) {
    return { ok: false, status: 401, error: '请输入站长管理密码' };
  }
  const matched = await constantTimeEqualString(provided, expected);
  if (!matched) {
    await new Promise((r) => setTimeout(r, 400));
    console.warn(JSON.stringify({ message: 'cloud_config_auth_failed' }));
    return { ok: false, status: 401, error: '管理密码错误' };
  }
  return { ok: true };
}

export async function readCloudConfig(env: WorkerEnvWithSecret): Promise<CloudSourceConfig | null> {
  if (!env.SHARE_KV) return null;
  try {
    const raw = (await env.SHARE_KV.get(CLOUD_CONFIG_KV_KEY, 'json')) as CloudSourceConfig | null;
    if (!raw || !Array.isArray(raw.sources)) return null;
    return raw;
  } catch {
    return null;
  }
}

export async function getEffectiveBackupApi(env: WorkerEnvWithSecret): Promise<string> {
  const cloud = await readCloudConfig(env);
  if (cloud?.backupApiUrl && isSafeExternalHttpUrl(cloud.backupApiUrl)) {
    return cloud.backupApiUrl;
  }
  return (env.BACKUP_AUDIO_API || '').trim();
}

export async function handleGetCloudConfig(env: WorkerEnvWithSecret): Promise<Response> {
  const adminReady = Boolean((env.SYNC_ADMIN_PASSWORD || '').trim());
  const kvReady = Boolean(env.SHARE_KV);
  const config = await readCloudConfig(env);
  const defaultBackup = (env.BACKUP_AUDIO_API || '').trim();

  if (!config) {
    return jsonResponse({
      ok: true,
      configured: false,
      kvEnabled: kvReady,
      adminReady,
      updatedAt: 0,
      updatedBy: '',
      activeSourceId: '',
      backupApiUrl: defaultBackup,
      sources: []
    }, 200, true);
  }

  return jsonResponse({
    ok: true,
    configured: config.sources.length > 0 || Boolean(config.backupApiUrl),
    kvEnabled: kvReady,
    adminReady,
    updatedAt: Number(config.updatedAt || 0),
    updatedBy: clampText(config.updatedBy, 24),
    activeSourceId: clampText(config.activeSourceId, 80),
    backupApiUrl: config.backupApiUrl || defaultBackup,
    sources: config.sources
  }, 200, true);
}

export async function handleVerifyCloudAdmin(request: Request, env: WorkerEnvWithSecret): Promise<Response> {
  let bodyPwd = '';
  try {
    const parsed = (await request.json()) as { password?: unknown };
    if (typeof parsed?.password === 'string') bodyPwd = parsed.password;
  } catch {
    // password may be in header only
  }
  const auth = await verifyAdminAuth(request, env, bodyPwd);
  if (!auth.ok) {
    return jsonResponse({ ok: false, error: auth.error }, auth.status, true);
  }
  return jsonResponse({ ok: true, message: '管理密码验证通过' }, 200, true);
}

export async function handlePutCloudConfig(request: Request, env: WorkerEnvWithSecret): Promise<Response> {
  if (!env.SHARE_KV) {
    return jsonResponse({ ok: false, error: '当前 Worker 未绑定 SHARE_KV' }, 503, true);
  }

  const contentLen = Number(request.headers.get('content-length') || '0');
  if (contentLen > MAX_CONFIG_BODY_BYTES) {
    return jsonResponse({ ok: false, error: '配置总大小超出限制（上限 2.5 MB）' }, 413, true);
  }
  const rawText = await request.text();
  if (rawText.length > MAX_CONFIG_BODY_BYTES) {
    return jsonResponse({ ok: false, error: '配置总大小超出限制（上限 2.5 MB）' }, 413, true);
  }

  let input: Record<string, unknown>;
  try {
    input = JSON.parse(rawText) as Record<string, unknown>;
  } catch {
    return jsonResponse({ ok: false, error: '请求 JSON 格式无效' }, 400, true);
  }

  const bodyPwd = typeof input.password === 'string' ? input.password : '';
  const auth = await verifyAdminAuth(request, env, bodyPwd);
  if (!auth.ok) {
    return jsonResponse({ ok: false, error: auth.error }, auth.status, true);
  }

  // Validate backupApiUrl
  const rawBackupApi = clampText(input.backupApiUrl, 500);
  if (rawBackupApi && !isSafeExternalHttpUrl(rawBackupApi)) {
    return jsonResponse({ ok: false, error: '备用 API 地址无效（必须为公网 http/https URL）' }, 400, true);
  }

  // Validate sources list
  const rawSources = Array.isArray(input.sources) ? input.sources : [];
  if (rawSources.length > MAX_CLOUD_SOURCES) {
    return jsonResponse({ ok: false, error: `云端最多同步 ${MAX_CLOUD_SOURCES} 个 LX 音源脚本` }, 400, true);
  }

  const cleanedSources: CloudLxSourceItem[] = [];
  const seenIds = new Set<string>();

  for (let i = 0; i < rawSources.length; i++) {
    const item = rawSources[i] as Record<string, unknown>;
    if (!item || typeof item !== 'object') continue;
    const rawCode = typeof item.code === 'string'
      ? item.code
      : (typeof item.rawScript === 'string' ? item.rawScript : '');
    const code = rawCode.replace(/^\uFEFF/, '').trim();
    if (code.length < 24 || code.length > MAX_SINGLE_SCRIPT_CHARS) {
      return jsonResponse({ ok: false, error: `第 ${i + 1} 个 LX 音源脚本长度异常` }, 400, true);
    }
    const sample = code.slice(0, 500).toLowerCase();
    if (sample.startsWith('<!doctype html') || sample.startsWith('<html')) {
      return jsonResponse({ ok: false, error: `第 ${i + 1} 个脚本内容为 HTML 而非 JS，已拒绝写入` }, 400, true);
    }

    let id = clampText(item.id, 80).replace(/[^A-Za-z0-9_-]/g, '');
    if (!id || seenIds.has(id)) {
      id = 'lx_cloud_' + (i + 1) + '_' + Date.now().toString(36);
    }
    seenIds.add(id);

    const rawSrcUrl = clampText(item.sourceUrl, 1000);
    const safeSrcUrl = rawSrcUrl && isSafeExternalHttpUrl(rawSrcUrl) ? rawSrcUrl : '';

    cleanedSources.push({
      id,
      name: clampText(item.name, 60) || '未命名 LX 音源',
      description: clampText(item.description, 180) || 'LX Music 自定义音乐源',
      version: clampText(item.version, 30) || '1.0.0',
      author: clampText(item.author, 40) || '未知作者',
      homepage: clampText(item.homepage, 200),
      sourceUrl: safeSrcUrl,
      importedAt: Math.max(0, Number(item.importedAt || 0) || Date.now()),
      code
    });
  }

  let activeSourceId = clampText(input.activeSourceId, 80);
  if (activeSourceId && !cleanedSources.some((s) => s.id === activeSourceId)) {
    activeSourceId = cleanedSources.length > 0 ? cleanedSources[0].id : '';
  }

  const updatedByRaw = clampText(input.updatedBy, 24).toLowerCase();
  const updatedBy = updatedByRaw === 'harmonyos' || updatedByRaw === 'web' ? updatedByRaw : 'api';

  const record: CloudSourceConfig = {
    version: 1,
    updatedAt: Date.now(),
    updatedBy,
    activeSourceId,
    backupApiUrl: rawBackupApi,
    sources: cleanedSources
  };

  await env.SHARE_KV.put(CLOUD_CONFIG_KV_KEY, JSON.stringify(record));
  console.log(JSON.stringify({
    message: 'cloud_config_updated',
    updatedBy,
    sourceCount: cleanedSources.length,
    activeSourceId,
    hasBackupApi: Boolean(rawBackupApi)
  }));

  return jsonResponse({
    ok: true,
    updatedAt: record.updatedAt,
    updatedBy: record.updatedBy,
    activeSourceId: record.activeSourceId,
    backupApiUrl: record.backupApiUrl || (env.BACKUP_AUDIO_API || '').trim(),
    count: cleanedSources.length
  }, 200, true);
}
