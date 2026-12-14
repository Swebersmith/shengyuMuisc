import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo, picker } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { bitrateToLxQuality, LxQualityInfo, lxQualityToBitrate, Song } from './Songs';

export const LX_NATIVE_BRIDGE_NAME = '__lxNative';

export interface LxSourcePlatformInfo {
  key: string;
  name: string;
  type: string;
  actions: string[];
  qualitys: string[];
}

export interface LxScriptRecord {
  id: string;
  name: string;
  description: string;
  version: string;
  author: string;
  homepage: string;
  sourceUrl?: string;
  importedAt: number;
  rawScript: string;
}

export interface LxRuntimeStatus {
  scriptId: string;
  state: 'idle' | 'loading' | 'ready' | 'error';
  message: string;
  platforms: LxSourcePlatformInfo[];
  updateLog: string;
  updateUrl: string;
}

export interface LxStreamResult {
  url: string;
  quality: string;
  bitrate: number;
  platform: string;
  sourceName: string;
}

export interface LxLyricResult {
  lyric: string;
  tlyric: string;
}

export interface LxProbeResult {
  ok: boolean;
  latencyMs: number;
  detail: string;
  resolvedQuality: string;
}

export interface LxEngineController {
  loadScript: (record: LxScriptRecord) => Promise<LxRuntimeStatus>;
  unload: () => void;
  getMusicUrl: (platform: string, song: Song, requestedBitrate: number) => Promise<LxStreamResult>;
  getLyric: (platform: string, song: Song) => Promise<LxLyricResult>;
  getPic: (platform: string, song: Song) => Promise<string>;
  testActiveSource: () => Promise<LxProbeResult>;
}

export interface LxHttpRequestPayload {
  url: string;
  method: string;
  timeout: number;
  headers: Record<string, string>;
  body: string;
  hasBody: boolean;
}

export function emptyLxRuntimeStatus(): LxRuntimeStatus {
  return {
    scriptId: '',
    state: 'idle',
    message: '未启用 LX 音源',
    platforms: [],
    updateLog: '',
    updateUrl: ''
  };
}

export function utf8ToBase64(text: string): string {
  const encoder = new util.TextEncoder();
  const bytes = encoder.encodeInto(text);
  const helper = new util.Base64Helper();
  return helper.encodeToStringSync(bytes);
}

export function bytesToBase64(bytes: Uint8Array): string {
  const helper = new util.Base64Helper();
  return helper.encodeToStringSync(bytes);
}

export function base64ToUtf8(b64: string): string {
  const clean = b64.replace(/\s+/g, '');
  if (!clean) {
    return '';
  }
  const helper = new util.Base64Helper();
  const bytes = helper.decodeSync(clean);
  const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
  return decoder.decodeToString(bytes);
}

export function normalizeImportScriptUrl(raw: string): string {
  const trimmed = raw.trim();
  if (!/^https?:\/\//i.test(trimmed)) {
    return '';
  }
  // Auto-convert GitHub web blob URL to raw content URL for effortless one-paste import.
  const ghBlob = /^https?:\/\/github\.com\/([^/]+)\/([^/]+)\/blob\/(.+)$/i.exec(trimmed);
  if (ghBlob) {
    return 'https://raw.githubusercontent.com/' + ghBlob[1] + '/' + ghBlob[2] + '/' + ghBlob[3];
  }
  return trimmed;
}

function extractTag(headerBlock: string, tagName: string): string {
  const re = new RegExp('@' + tagName + '\\s+([^\\r\\n*]+)', 'i');
  const match = re.exec(headerBlock);
  return match ? match[1].trim() : '';
}

export function parseLxScriptMeta(rawScript: string, fallbackName: string = '', sourceUrl: string = ''): LxScriptRecord {
  const cleaned = rawScript.replace(/^\uFEFF/, '').trim();
  if (cleaned.length < 24) {
    throw new Error('脚本内容过短，不是有效的 LX Music 音源脚本。');
  }
  const headSample = cleaned.slice(0, 600).toLowerCase();
  if (headSample.startsWith('<!doctype html') || headSample.startsWith('<html')) {
    throw new Error('获取到的是网页 HTML 而非 .js 脚本，请确认填写的是原始脚本直链（Raw URL）。');
  }
  const commentMatch = /\/\*[\s\S]*?\*\//.exec(cleaned.slice(0, 4096));
  const header = commentMatch ? commentMatch[0] : cleaned.slice(0, 1024);
  const parsedName = extractTag(header, 'name') || fallbackName || '未命名 LX 音源';
  const parsedDesc = extractTag(header, 'description') || 'LX Music 自定义音乐源';
  const parsedVer = extractTag(header, 'version') || '1.0.0';
  const parsedAuthor = extractTag(header, 'author') || '未知作者';
  const parsedHome = extractTag(header, 'homepage') || '';
  const id = 'lx_' + Date.now().toString(36) + '_' + Math.floor(Math.random() * 100000).toString(36);
  return {
    id: id,
    name: parsedName.slice(0, 60),
    description: parsedDesc.slice(0, 180),
    version: parsedVer.slice(0, 30),
    author: parsedAuthor.slice(0, 40),
    homepage: parsedHome.slice(0, 200),
    sourceUrl: sourceUrl || undefined,
    importedAt: Date.now(),
    rawScript: cleaned
  };
}

export async function downloadLxScriptFromUrl(inputUrl: string): Promise<LxScriptRecord> {
  const targetUrl = normalizeImportScriptUrl(inputUrl);
  if (!targetUrl) {
    throw new Error('请输入以 http:// 或 https:// 开头的音源脚本地址。');
  }
  const client = http.createHttp();
  try {
    const response = await client.request(targetUrl, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 10000,
      readTimeout: 15000,
      header: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        'Accept': 'text/javascript, application/javascript, text/plain, */*'
      }
    });
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error('脚本下载失败（HTTP ' + response.responseCode + '）。');
    }
    const body = typeof response.result === 'string' ? response.result : '';
    const fileGuess = targetUrl.split('/').pop()?.split('?')[0]?.replace(/\.js$/i, '') || '';
    return parseLxScriptMeta(body, fileGuess, targetUrl);
  } finally {
    client.destroy();
  }
}

export async function pickLocalLxScriptFile(context: common.UIAbilityContext): Promise<LxScriptRecord | undefined> {
  const options = new picker.DocumentSelectOptions();
  options.maxSelectNumber = 1;
  options.fileSuffixFilters = ['LX 音源脚本 (.js)|.js', '文本脚本 (.txt)|.txt'];
  const docPicker = new picker.DocumentViewPicker(context);
  const uris = await docPicker.select(options);
  if (!Array.isArray(uris) || uris.length === 0 || !uris[0]) {
    return undefined;
  }
  const uri = uris[0];
  const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
  try {
    const chunks: Uint8Array[] = [];
    let totalLen = 0;
    const chunkBuf = new ArrayBuffer(32768);
    let readLen = fileIo.readSync(file.fd, chunkBuf);
    while (readLen > 0) {
      const copy = new Uint8Array(readLen);
      copy.set(new Uint8Array(chunkBuf, 0, readLen));
      chunks.push(copy);
      totalLen += readLen;
      if (totalLen > 5 * 1024 * 1024) {
        throw new Error('脚本文件过大（超过 5 MB）。');
      }
      readLen = fileIo.readSync(file.fd, chunkBuf);
    }
    const merged = new Uint8Array(totalLen);
    let offset = 0;
    for (const part of chunks) {
      merged.set(part, offset);
      offset += part.length;
    }
    const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    const text = decoder.decodeToString(merged);
    const decodedUri = decodeURIComponent(uri);
    const fileName = decodedUri.split('/').pop()?.replace(/\.(js|txt)$/i, '') || '本地导入音源';
    return parseLxScriptMeta(text, fileName);
  } finally {
    fileIo.closeSync(file);
  }
}

interface LxMusicQualityEntry {
  type: string;
  size: string;
  hash?: string;
}

interface LxMusicTypeDetail {
  size: string;
  hash?: string;
}

interface LxMusicMetaPayload {
  songId: string;
  albumName: string;
  picUrl: string;
  hash?: string;
  strMediaMid?: string;
  albumMid?: string;
  copyrightId?: string;
  lrcUrl?: string;
  qualitys: LxMusicQualityEntry[];
  _qualitys: Record<string, LxMusicTypeDetail>;
}

interface LxMusicInfoPayload {
  id: string;
  songmid: string;
  name: string;
  singer: string;
  albumName: string;
  albumId: string;
  albumMid?: string;
  img: string;
  interval: string;
  source: string;
  hash?: string;
  strMediaMid?: string;
  copyrightId?: string;
  lrcUrl?: string;
  types: LxMusicQualityEntry[];
  _types: Record<string, LxMusicTypeDetail>;
  meta: LxMusicMetaPayload;
}

export function buildLxMusicInfoJson(platform: string, song: Song, requestedQuality: string): string {
  const songmid = (song.songmid || song.id || '').trim();
  let primaryHash = platform === 'kg' ? (song.hash || song.id || '').trim() : (song.hash || '').trim();
  const typesList: LxMusicQualityEntry[] = [];
  const typesMap: Record<string, LxMusicTypeDetail> = {};
  const defaultQuals: LxQualityInfo[] = [
    { type: '128k', size: '', hash: primaryHash || undefined },
    { type: '320k', size: '', hash: primaryHash || undefined },
    { type: 'flac', size: '', hash: primaryHash || undefined },
    { type: 'flac24bit', size: '', hash: primaryHash || undefined }
  ];
  const sourceQuals: LxQualityInfo[] = (song.qualitys && song.qualitys.length > 0)
    ? song.qualitys
    : defaultQuals;
  for (const q of sourceQuals) {
    const entry: LxMusicQualityEntry = {
      type: q.type,
      size: q.size || ''
    };
    const detail: LxMusicTypeDetail = {
      size: q.size || ''
    };
    if (q.hash && q.hash.trim().length > 0) {
      const cleanHash = q.hash.trim();
      entry.hash = cleanHash;
      detail.hash = cleanHash;
      if (q.type === requestedQuality && platform === 'kg') {
        primaryHash = cleanHash;
      }
    }
    typesList.push(entry);
    typesMap[q.type] = detail;
  }
  const meta: LxMusicMetaPayload = {
    songId: songmid,
    albumName: song.album || '',
    picUrl: song.coverUrl || '',
    qualitys: typesList,
    _qualitys: typesMap
  };
  const info: LxMusicInfoPayload = {
    id: songmid,
    songmid: songmid,
    name: song.title,
    singer: song.artist,
    albumName: song.album || '',
    albumId: song.albumId || '',
    img: song.coverUrl || '',
    interval: song.interval || '',
    source: platform,
    types: typesList,
    _types: typesMap,
    meta: meta
  };
  // CRITICAL: Only attach platform-specific optional fields when non-empty!
  // Real LX scripts (e.g. xinghai) use `musicInfo.hash ?? musicInfo.songmid ?? musicInfo.id`;
  // setting `hash: ""` on wy/tx/kw/mg short-circuits `??` to `""` and fails with "缺少 songId"!
  if (platform === 'kg' && primaryHash.length > 0) {
    info.hash = primaryHash;
    meta.hash = primaryHash;
  }
  if (platform === 'tx') {
    const mediaMid = (song.strMediaMid || songmid).trim();
    if (mediaMid.length > 0) {
      info.strMediaMid = mediaMid;
      meta.strMediaMid = mediaMid;
    }
    if (song.albumMid && song.albumMid.trim().length > 0) {
      info.albumMid = song.albumMid.trim();
      meta.albumMid = song.albumMid.trim();
    }
  }
  if (platform === 'mg') {
    const cId = (song.copyrightId || songmid).trim();
    if (cId.length > 0) {
      info.copyrightId = cId;
      meta.copyrightId = cId;
    }
    if (song.lrcUrl && song.lrcUrl.trim().length > 0) {
      info.lrcUrl = song.lrcUrl.trim();
      meta.lrcUrl = song.lrcUrl.trim();
    }
  }
  return JSON.stringify(info);
}

export function buildQualityFallbackList(requestedBitrate: number, declaredQualities: string[]): string[] {
  const desired = bitrateToLxQuality(requestedBitrate);
  const ladder = ['hires', 'flac24bit', 'flac', '320k', '192k', '128k', 'master', 'atmos', 'atmos_plus'];
  const declaredSet = new Set<string>(declaredQualities);
  const out: string[] = [];
  if (requestedBitrate >= 999) {
    if (declaredSet.has('hires')) {
      out.push('hires');
    }
    if (declaredSet.has('flac24bit') && !out.includes('flac24bit')) {
      out.push('flac24bit');
    }
  } else if (declaredSet.size === 0 || declaredSet.has(desired)) {
    out.push(desired);
  }
  const desiredRank = lxQualityToBitrate(desired);
  for (const q of ladder) {
    if (out.includes(q)) {
      continue;
    }
    if (declaredSet.size > 0 && !declaredSet.has(q)) {
      continue;
    }
    if (lxQualityToBitrate(q) <= desiredRank) {
      out.push(q);
    }
  }
  for (const q of declaredQualities) {
    if (!out.includes(q)) {
      out.push(q);
    }
  }
  if (out.length === 0) {
    out.push('320k', '128k');
  }
  return out;
}

export class LxSourceStore {
  private path: string = '';
  private writes: Promise<void> = Promise.resolve();

  load(context: common.UIAbilityContext): LxScriptRecord[] {
    this.path = context.filesDir + '/lx_sources.json';
    try {
      if (this.path && fileIo.accessSync(this.path)) {
        const raw = fileIo.readTextSync(this.path);
        const parsed = JSON.parse(raw) as LxScriptRecord[];
        if (Array.isArray(parsed)) {
          return parsed.filter((item) => Boolean(item && item.id && item.name && item.rawScript));
        }
      }
    } catch (_) {
      return [];
    }
    return [];
  }

  save(records: LxScriptRecord[]): Promise<void> {
    if (!this.path) {
      return Promise.resolve();
    }
    const snapshot = JSON.stringify(records.slice(0, 40));
    const write = this.writes.catch(() => {}).then(async () => {
      if (!this.path) {
        return;
      }
      const file = fileIo.openSync(this.path,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.READ_WRITE);
      try {
        fileIo.writeSync(file.fd, snapshot);
      } finally {
        fileIo.closeSync(file);
      }
    });
    this.writes = write;
    return write;
  }
}

export class LxJsProxy {
  private onReadyCb: () => void;
  private onHttpCb: (reqId: number, payloadJson: string) => void;
  private onInitedCb: (dataJson: string) => void;
  private onResolveCb: (callId: number, resultB64: string) => void;
  private onRejectCb: (callId: number, errMsg: string) => void;
  private onUpdateAlertCb: (dataJson: string) => void;

  constructor(
    onReady: () => void,
    onHttp: (reqId: number, payloadJson: string) => void,
    onInited: (dataJson: string) => void,
    onResolve: (callId: number, resultB64: string) => void,
    onReject: (callId: number, errMsg: string) => void,
    onUpdateAlert: (dataJson: string) => void
  ) {
    this.onReadyCb = onReady;
    this.onHttpCb = onHttp;
    this.onInitedCb = onInited;
    this.onResolveCb = onResolve;
    this.onRejectCb = onReject;
    this.onUpdateAlertCb = onUpdateAlert;
  }

  onSandboxReady(_flag: string): void {
    this.onReadyCb();
  }

  httpRequest(reqId: number, payloadJson: string): void {
    this.onHttpCb(reqId, payloadJson);
  }

  onInited(dataJson: string): void {
    this.onInitedCb(dataJson);
  }

  onResolve(callId: number, resultB64: string): void {
    this.onResolveCb(callId, resultB64);
  }

  onReject(callId: number, errMsg: string): void {
    this.onRejectCb(callId, errMsg);
  }

  onUpdateAlert(dataJson: string): void {
    this.onUpdateAlertCb(dataJson);
  }
}
