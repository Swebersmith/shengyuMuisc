import { http } from '@kit.NetworkKit';
import { LxScriptRecord } from './LxSourceEngine';
import { DEFAULT_SHARE_WEB_BASE } from './SystemActions';

export interface CloudLxSourceDto {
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

interface CloudConfigGetRespRaw {
  ok?: boolean;
  configured?: boolean;
  kvEnabled?: boolean;
  adminReady?: boolean;
  updatedAt?: number;
  updatedBy?: string;
  activeSourceId?: string;
  backupApiUrl?: string;
  sources?: CloudLxSourceDto[];
  error?: string;
}

interface CloudConfigPushBody {
  updatedBy: string;
  activeSourceId: string;
  backupApiUrl: string;
  sources: CloudLxSourceDto[];
}

interface CloudConfigPushRespRaw {
  ok?: boolean;
  updatedAt?: number;
  updatedBy?: string;
  activeSourceId?: string;
  backupApiUrl?: string;
  count?: number;
  error?: string;
}

export interface CloudSourceConfigSnapshot {
  ok: boolean;
  configured: boolean;
  adminReady: boolean;
  updatedAt: number;
  updatedBy: string;
  activeSourceId: string;
  backupApiUrl: string;
  sources: LxScriptRecord[];
  error: string;
}

export interface CloudPushResult {
  ok: boolean;
  updatedAt: number;
  count: number;
  backupApiUrl: string;
  error: string;
}

function normalizeBase(baseUrl: string): string {
  const clean = (baseUrl || DEFAULT_SHARE_WEB_BASE).trim().replace(/\/+$/, '');
  return /^https?:\/\//i.test(clean) ? clean : DEFAULT_SHARE_WEB_BASE;
}

export async function fetchCloudSourceConfig(baseUrl: string = DEFAULT_SHARE_WEB_BASE): Promise<CloudSourceConfigSnapshot> {
  const endpoint = normalizeBase(baseUrl) + '/api/config/sources';
  const client = http.createHttp();
  try {
    const reqHeaders: Record<string, string> = {
      'Accept': 'application/json',
      'User-Agent': 'SoundIsleHarmony/1.4'
    };
    const resp = await client.request(endpoint, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 10000,
      readTimeout: 15000,
      header: reqHeaders
    });
    const raw = typeof resp.result === 'string' ? resp.result : '';
    const emptyParsed: CloudConfigGetRespRaw = {};
    const parsed: CloudConfigGetRespRaw = raw ? (JSON.parse(raw) as CloudConfigGetRespRaw) : emptyParsed;
    if (resp.responseCode < 200 || resp.responseCode >= 300 || parsed.ok === false) {
      return {
        ok: false,
        configured: false,
        adminReady: false,
        updatedAt: 0,
        updatedBy: '',
        activeSourceId: '',
        backupApiUrl: '',
        sources: [],
        error: parsed.error || ('拉取云端配置失败（HTTP ' + resp.responseCode + '）')
      };
    }
    const list: LxScriptRecord[] = [];
    if (Array.isArray(parsed.sources)) {
      for (let i = 0; i < parsed.sources.length; i++) {
        const s = parsed.sources[i];
        if (!s || !s.code || s.code.trim().length < 24) {
          continue;
        }
        list.push({
          id: (s.id || ('lx_cloud_' + i)).trim(),
          name: (s.name || '云端 LX 音源').trim(),
          description: (s.description || 'LX Music 自定义音乐源').trim(),
          version: (s.version || '1.0.0').trim(),
          author: (s.author || '未知作者').trim(),
          homepage: (s.homepage || '').trim(),
          sourceUrl: s.sourceUrl && s.sourceUrl.trim().length > 0 ? s.sourceUrl.trim() : undefined,
          importedAt: Number(s.importedAt || 0) || Date.now(),
          rawScript: s.code
        });
      }
    }
    return {
      ok: true,
      configured: Boolean(parsed.configured),
      adminReady: Boolean(parsed.adminReady),
      updatedAt: Number(parsed.updatedAt || 0) || 0,
      updatedBy: (parsed.updatedBy || '').trim(),
      activeSourceId: (parsed.activeSourceId || '').trim(),
      backupApiUrl: (parsed.backupApiUrl || '').trim(),
      sources: list,
      error: ''
    };
  } catch (err) {
    return {
      ok: false,
      configured: false,
      adminReady: false,
      updatedAt: 0,
      updatedBy: '',
      activeSourceId: '',
      backupApiUrl: '',
      sources: [],
      error: '无法连接云端同步服务：' + ((err as Error)?.message || '网络异常')
    };
  } finally {
    client.destroy();
  }
}

export async function pushCloudSourceConfig(
  adminPassword: string,
  scripts: LxScriptRecord[],
  activeSourceId: string,
  backupApiUrl: string,
  baseUrl: string = DEFAULT_SHARE_WEB_BASE
): Promise<CloudPushResult> {
  const pwd = (adminPassword || '').trim();
  if (!pwd) {
    return { ok: false, updatedAt: 0, count: 0, backupApiUrl: '', error: '请先输入站长管理密码' };
  }
  const dtoList: CloudLxSourceDto[] = [];
  const capped = scripts.slice(0, 15);
  for (const s of capped) {
    if (!s || !s.rawScript || s.rawScript.trim().length < 24) {
      continue;
    }
    dtoList.push({
      id: s.id,
      name: s.name,
      description: s.description || '',
      version: s.version || '1.0.0',
      author: s.author || '未知作者',
      homepage: s.homepage || '',
      sourceUrl: s.sourceUrl || '',
      importedAt: s.importedAt || Date.now(),
      code: s.rawScript
    });
  }
  const body: CloudConfigPushBody = {
    updatedBy: 'harmonyos',
    activeSourceId: activeSourceId || '',
    backupApiUrl: (backupApiUrl || '').trim(),
    sources: dtoList
  };

  const endpoint = normalizeBase(baseUrl) + '/api/config/sources';
  const client = http.createHttp();
  try {
    const reqHeaders: Record<string, string> = {
      'Content-Type': 'application/json; charset=utf-8',
      'X-Admin-Password': pwd,
      'User-Agent': 'SoundIsleHarmony/1.4'
    };
    const resp = await client.request(endpoint, {
      method: http.RequestMethod.PUT,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 12000,
      readTimeout: 20000,
      extraData: JSON.stringify(body),
      header: reqHeaders
    });
    const raw = typeof resp.result === 'string' ? resp.result : '';
    const emptyParsed: CloudConfigPushRespRaw = {};
    const parsed: CloudConfigPushRespRaw = raw ? (JSON.parse(raw) as CloudConfigPushRespRaw) : emptyParsed;
    if (resp.responseCode < 200 || resp.responseCode >= 300 || parsed.ok === false) {
      return {
        ok: false,
        updatedAt: 0,
        count: 0,
        backupApiUrl: '',
        error: parsed.error || ('推送失败（HTTP ' + resp.responseCode + '）')
      };
    }
    return {
      ok: true,
      updatedAt: Number(parsed.updatedAt || Date.now()),
      count: Number(parsed.count || dtoList.length),
      backupApiUrl: (parsed.backupApiUrl || backupApiUrl || '').trim(),
      error: ''
    };
  } catch (err) {
    return {
      ok: false,
      updatedAt: 0,
      count: 0,
      backupApiUrl: '',
      error: '推送云端 KV 失败：' + ((err as Error)?.message || '网络异常')
    };
  } finally {
    client.destroy();
  }
}

export function mergeCloudLxScripts(
  localScripts: LxScriptRecord[],
  cloudScripts: LxScriptRecord[]
): LxScriptRecord[] {
  const out: LxScriptRecord[] = [];
  const seenIds: Set<string> = new Set();
  for (const c of cloudScripts) {
    if (!c || !c.id || seenIds.has(c.id)) {
      continue;
    }
    seenIds.add(c.id);
    out.push(c);
  }
  for (const local of localScripts) {
    if (!local || !local.id || seenIds.has(local.id)) {
      continue;
    }
    const duplicatedByOrigin = out.some((c) =>
      (local.sourceUrl && c.sourceUrl === local.sourceUrl) ||
      (c.name === local.name && c.author === local.author)
    );
    if (!duplicatedByOrigin) {
      seenIds.add(local.id);
      out.push(local);
    }
  }
  return out.slice(0, 40);
}

export function formatCloudSyncTime(ts: number): string {
  if (!ts || ts <= 0) {
    return '';
  }
  const d = new Date(ts);
  const mm = String(d.getMonth() + 1).padStart(2, '0');
  const dd = String(d.getDate()).padStart(2, '0');
  const hh = String(d.getHours()).padStart(2, '0');
  const mi = String(d.getMinutes()).padStart(2, '0');
  return d.getFullYear() + '-' + mm + '-' + dd + ' ' + hh + ':' + mi;
}
