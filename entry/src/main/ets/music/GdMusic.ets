import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { url } from '@kit.ArkTS';
import { LyricLine, parseLyrics } from './Lyrics';
import { resizeNeteaseCover, Song } from './Songs';

export const DEFAULT_ENDPOINT = 'https://music-api.gdstudio.xyz/api.php';
export const PAGE_SIZE = 20;
const CACHE_ENTRIES = 128;
const STREAM_TTL_MS = 15 * 60 * 1000; // 15-minute cache for audio URLs
const RATE_WINDOW_MS = 5 * 60 * 1000; // GD Studio official limit: 50 requests per 5 minutes
const SOFT_NON_ESSENTIAL_LIMIT = 36;  // Reserve remaining quota exclusively for playback stream URLs
const HARD_LOCAL_LIMIT = 47;          // Soft guard right below the 50/5min cap
const MIN_REQUEST_GAP_MS = 450;       // Pace requests sequentially to prevent concurrent burst 429s

interface SearchItem {
  id?: string | number;
  name?: string;
  artist?: string[] | string;
  album?: string;
  source?: string;
  pic_id?: string | number;
  lyric_id?: string | number;
}

interface UrlResult {
  url?: string;
  br?: number | string;
}

interface LyricResult {
  lyric?: string;
  tlyric?: string;
}

export interface Stream {
  url: string;
  bitrate: number;
}

interface CachedStream {
  stream: Stream;
  expiresAt: number;
}

function field(value: string | number | undefined): string {
  return typeof value === 'string' || typeof value === 'number' ? String(value).trim() : '';
}

function webUrl(value: string | undefined): string {
  const valueStr = field(value);
  if (valueStr.startsWith('//')) {
    return 'https:' + valueStr;
  }
  return /^https?:\/\/[^\s]+$/i.test(valueStr) ? valueStr : '';
}

export function apiEndpoint(input: string): string {
  const value = input.trim();
  if (!/^https?:\/\//i.test(value) || /[\s?#]/.test(value)) {
    return '';
  }
  try {
    const address = url.URL.parseURL(value);
    return address.hostname && !address.username && !address.password ? address.href : '';
  } catch (_) {
    return '';
  }
}

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(resolve, ms);
  });
}

export class GdMusic {
  private covers: Map<string, string> = new Map();
  private lyrics: Map<string, LyricLine[]> = new Map();
  private streams: Map<string, CachedStream> = new Map();
  private inflight: Map<string, Promise<string>> = new Map();
  private requestHistory: number[] = [];
  private cooldownUntil: number = 0;
  private lastRequestAt: number = 0;
  private queueChain: Promise<void> = Promise.resolve();
  private readonly endpoint: string;

  constructor(endpoint: string = DEFAULT_ENDPOINT) {
    this.endpoint = endpoint;
  }

  recentRequestCount(): number {
    const now = Date.now();
    this.requestHistory = this.requestHistory.filter((t) => now - t < RATE_WINDOW_MS);
    return this.requestHistory.length;
  }

  private serviceName(): string {
    return this.endpoint === DEFAULT_ENDPOINT ? 'GD 音乐台' : '自定义音乐接口';
  }

  private connectionError(error: BusinessError): string {
    const code = error.code;
    const service = this.serviceName();
    switch (code) {
      case 2300005:
        return '系统代理域名无法解析。';
      case 2300006:
        return service + '域名无法解析（' + code + '）。';
      case 2300028:
        return service + '响应超时，请稍后重试。';
      case 2300058:
      case 2300060:
      case 2300077:
        return service + '的 HTTPS 证书验证失败（' + code + '）。';
      default:
        return '暂时无法连接' + service + (code ? '（' + code + '）' : '') + '。';
    }
  }

  private request(path: string, essential: boolean = true): Promise<string> {
    const existing = this.inflight.get(path);
    if (existing) {
      return existing;
    }

    const now = Date.now();
    if (now < this.cooldownUntil) {
      const waitSec = Math.max(1, Math.ceil((this.cooldownUntil - now) / 1000));
      return Promise.reject(new Error('触发接口频率限制，请约 ' + waitSec + ' 秒后再试。'));
    }

    const recent = this.recentRequestCount();
    if (!essential && recent >= SOFT_NON_ESSENTIAL_LIMIT) {
      return Promise.reject(new Error('为避免触发频率限制，已暂停非播放类请求。'));
    }
    if (recent >= HARD_LOCAL_LIMIT) {
      const oldest = this.requestHistory[0] ?? now;
      const waitSec = Math.max(5, Math.ceil((RATE_WINDOW_MS - (now - oldest)) / 1000));
      return Promise.reject(new Error('5 分钟内请求接近上限（50次），请约 ' + waitSec + ' 秒后再试。'));
    }

    const run = this.enqueueRequest(path);
    this.inflight.set(path, run);
    run.finally(() => {
      if (this.inflight.get(path) === run) {
        this.inflight.delete(path);
      }
    }).catch(() => {});
    return run;
  }

  private enqueueRequest(path: string): Promise<string> {
    const scheduled = this.queueChain.catch(() => {}).then(async (): Promise<string> => {
      const gap = MIN_REQUEST_GAP_MS - (Date.now() - this.lastRequestAt);
      if (gap > 0) {
        await delay(gap);
      }
      const now = Date.now();
      if (now < this.cooldownUntil) {
        const waitSec = Math.max(1, Math.ceil((this.cooldownUntil - now) / 1000));
        throw new Error('触发接口频率限制，请约 ' + waitSec + ' 秒后再试。');
      }
      this.lastRequestAt = Date.now();
      this.requestHistory.push(this.lastRequestAt);
      return await this.executeHttp(path);
    });
    this.queueChain = scheduled.then(() => {}).catch(() => {});
    return scheduled;
  }

  private async executeHttp(path: string): Promise<string> {
    const client = http.createHttp();
    try {
      let response: http.HttpResponse;
      try {
        response = await client.request(this.endpoint + '?' + path, {
          method: http.RequestMethod.GET,
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 8000,
          readTimeout: 10000,
          header: { 'Accept': 'application/json' }
        });
      } catch (error) {
        throw new Error(this.connectionError(error as BusinessError));
      }
      if (response.responseCode === 429) {
        this.cooldownUntil = Date.now() + 45000;
        throw new Error('请求过于频繁（同 IP 5 分钟限 50 次），请稍候再试或关闭共享代理。');
      }
      if (response.responseCode !== 200) {
        const detail = response.responseCode === 401 || response.responseCode === 403 ? '拒绝访问' : '暂不可用';
        throw new Error(this.serviceName() + detail + '（HTTP ' + response.responseCode + '）。');
      }
      const result = typeof response.result === 'string' ? response.result.trim() : '';
      if (!result.startsWith('[') && !result.startsWith('{')) {
        throw new Error(this.serviceName() + '没有返回兼容的 JSON 数据。');
      }
      return result;
    } finally {
      client.destroy();
    }
  }

  async search(keyword: string, source: string, page: number): Promise<Song[]> {
    const path = 'types=search&source=' + encodeURIComponent(source) + '&name=' + encodeURIComponent(keyword) +
      '&count=' + PAGE_SIZE + '&pages=' + page;
    const items = JSON.parse(await this.request(path, true)) as SearchItem[];
    if (!Array.isArray(items)) {
      throw new Error('这个音乐源暂时无法搜索，请切换音源或稍后重试。');
    }
    const songs: Song[] = [];
    for (const item of items) {
      if (!item || !field(item.id) || !field(item.name)) {
        continue;
      }
      songs.push({
        id: field(item.id),
        title: field(item.name),
        artist: (Array.isArray(item.artist) ? item.artist.map(field).filter((name) => name.length > 0).join(' / ') :
          field(item.artist)) || '未知歌手',
        album: field(item.album),
        source: field(item.source) || source,
        coverId: field(item.pic_id),
        lyricId: field(item.lyric_id) || field(item.id)
      });
    }
    return songs;
  }

  async stream(song: Song, bitrate: number): Promise<Stream> {
    const cacheKey = song.source + ':' + song.id + ':' + bitrate;
    const cached = this.streams.get(cacheKey);
    if (cached && cached.expiresAt > Date.now()) {
      return cached.stream;
    }
    const payload = JSON.parse(await this.request('types=url' + this.trackQuery(song.source, song.id) +
      '&br=' + bitrate, true)) as UrlResult;
    const streamUrl = webUrl(payload?.url);
    if (!streamUrl) {
      throw new Error('这首歌暂无可播放地址。');
    }
    const stream: Stream = { url: streamUrl, bitrate: Number(payload.br) || 0 };
    const entry: CachedStream = { stream: stream, expiresAt: Date.now() + STREAM_TTL_MS };
    this.remember(this.streams, cacheKey, entry);
    return stream;
  }

  async cover(song: Song): Promise<string> {
    if (song.coverUrl) {
      return resizeNeteaseCover(song.coverUrl, 600);
    }
    if (!song.coverId) {
      return '';
    }
    const key = song.source + ':' + song.coverId;
    const cached = this.covers.get(key);
    if (cached !== undefined) {
      return cached;
    }
    const payload = JSON.parse(await this.request('types=pic' + this.trackQuery(song.source, song.coverId) +
      '&size=500', false)) as UrlResult;
    const coverUrl = webUrl(payload?.url);
    this.remember(this.covers, key, coverUrl);
    return coverUrl;
  }

  async lyric(song: Song): Promise<LyricLine[]> {
    const key = song.source + ':' + song.lyricId;
    const cached = this.lyrics.get(key);
    if (cached !== undefined) {
      return cached;
    }
    const payload = JSON.parse(await this.request('types=lyric' +
      this.trackQuery(song.source, song.lyricId), false)) as LyricResult;
    const lines = parseLyrics(field(payload?.lyric), field(payload?.tlyric));
    this.remember(this.lyrics, key, lines);
    return lines;
  }

  private trackQuery(source: string, id: string): string {
    return '&source=' + encodeURIComponent(source) + '&id=' + encodeURIComponent(id);
  }

  private remember<T>(cache: Map<string, T>, key: string, value: T): void {
    if (cache.size >= CACHE_ENTRIES) {
      for (const oldest of cache.keys()) {
        cache.delete(oldest);
        break;
      }
    }
    cache.set(key, value);
  }
}
