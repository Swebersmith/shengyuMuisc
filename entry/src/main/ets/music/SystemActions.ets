import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { systemShare } from '@kit.ShareKit';
import { resizeNeteaseCover, Song, sourceLabel, toLxPlatformId } from './Songs';

export const DEFAULT_SHARE_WEB_BASE = 'https://symusic.531741.xyz';

interface SoundIsleSharePostPayload {
  title: string;
  artist: string;
  album: string;
  platform: string;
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
}

interface SoundIsleShareRespRaw {
  ok?: boolean;
  shareUrl?: string;
}

function sanitizeFileName(raw: string): string {
  const cleaned = raw.replace(/[\\/:*?"<>|]/g, '_').replace(/\s+/g, ' ').trim();
  return cleaned.length > 0 ? cleaned.slice(0, 80) : 'SoundIsle_Track';
}

export function officialSharePlatformName(source: string): string {
  const plat = toLxPlatformId(source);
  switch (plat) {
    case 'tx':
      return 'QQ 音乐';
    case 'kg':
      return '酷狗音乐';
    case 'kw':
      return '酷我音乐';
    case 'mg':
      return '咪咕音乐';
    default:
      return '网易云音乐';
  }
}

export function buildOfficialSongShareUrl(song: Song): string {
  const plat = toLxPlatformId(song.source) || 'wy';
  const id = (song.songmid || song.id || '').trim();
  const keyword = encodeURIComponent((song.title + (song.artist ? ' ' + song.artist : '')).trim());
  if (plat === 'wy') {
    if (/^\d+$/.test(id)) {
      return 'https://y.music.163.com/m/song?id=' + encodeURIComponent(id);
    }
    return 'https://y.music.163.com/m/search?s=' + keyword + '&type=1';
  }
  if (plat === 'tx') {
    if (id) {
      return 'https://y.qq.com/n/ryqq/songDetail/' + encodeURIComponent(id);
    }
    return 'https://y.qq.com/n/ryqq/search?w=' + keyword;
  }
  if (plat === 'kg') {
    const hash = (song.hash || '').trim();
    if (hash) {
      return 'https://www.kugou.com/song/#hash=' + encodeURIComponent(hash);
    }
    return 'https://www.kugou.com/yy/html/search.html#searchType=song&searchKeyWord=' + keyword;
  }
  if (plat === 'kw') {
    if (/^\d+$/.test(id)) {
      return 'https://www.kuwo.cn/play_detail/' + encodeURIComponent(id);
    }
    return 'https://www.kuwo.cn/search/list?key=' + keyword;
  }
  if (plat === 'mg') {
    const cid = (song.copyrightId || id).trim();
    if (cid) {
      return 'https://music.migu.cn/v3/music/song/' + encodeURIComponent(cid);
    }
    return 'https://music.migu.cn/v3/search?keyword=' + keyword;
  }
  return 'https://y.music.163.com/m/search?s=' + keyword + '&type=1';
}

export function buildStatelessSoundIsleShareUrl(
  song: Song,
  coverUrl: string,
  qualityText: string = '',
  baseUrl: string = DEFAULT_SHARE_WEB_BASE
): string {
  const base = (baseUrl || DEFAULT_SHARE_WEB_BASE).trim().replace(/\/+$/, '');
  const plat = toLxPlatformId(song.source) || 'wy';
  const id = (song.songmid || song.id || '').trim();
  const pairs: string[] = [
    'p=' + encodeURIComponent(plat),
    't=' + encodeURIComponent(song.title || '')
  ];
  if (id) {
    pairs.push('id=' + encodeURIComponent(id));
  }
  if (song.albumMid) {
    pairs.push('amid=' + encodeURIComponent(song.albumMid));
  }
  if (song.hash) {
    pairs.push('h=' + encodeURIComponent(song.hash));
  }
  if (song.copyrightId) {
    pairs.push('cid=' + encodeURIComponent(song.copyrightId));
  }
  if (song.artist) {
    pairs.push('a=' + encodeURIComponent(song.artist));
  }
  if (song.album) {
    pairs.push('al=' + encodeURIComponent(song.album));
  }
  const cleanCover = resizeNeteaseCover(coverUrl || song.coverUrl || '', 500);
  if (cleanCover) {
    pairs.push('c=' + encodeURIComponent(cleanCover));
  }
  if (qualityText) {
    pairs.push('q=' + encodeURIComponent(qualityText));
  }
  return base + '/play?' + pairs.join('&');
}

export async function createSoundIsleShareLink(
  song: Song,
  coverUrl: string,
  audioUrl: string,
  lrc: string,
  qualityText: string = '',
  baseUrl: string = DEFAULT_SHARE_WEB_BASE
): Promise<string> {
  const base = (baseUrl || DEFAULT_SHARE_WEB_BASE).trim().replace(/\/+$/, '');
  const fallbackUrl = buildStatelessSoundIsleShareUrl(song, coverUrl, qualityText, base);
  const payload: SoundIsleSharePostPayload = {
    title: song.title || '',
    artist: song.artist || '',
    album: song.album || '',
    platform: toLxPlatformId(song.source) || 'wy',
    songId: song.id || '',
    songmid: song.songmid || song.id || '',
    albumMid: song.albumMid || '',
    hash: song.hash || '',
    copyrightId: song.copyrightId || '',
    coverUrl: resizeNeteaseCover(coverUrl || song.coverUrl || '', 500),
    audioUrl: (audioUrl || '').trim(),
    lrc: (lrc || '').slice(0, 44000),
    quality: qualityText,
    durationMs: song.durationMs ?? 0
  };
  const client = http.createHttp();
  try {
    const response = await client.request(base + '/api/share', {
      method: http.RequestMethod.POST,
      extraData: JSON.stringify(payload),
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 6000,
      readTimeout: 8000,
      header: {
        'Content-Type': 'application/json; charset=utf-8',
        'User-Agent': 'SoundIsle/1.4.0 (HarmonyOS)'
      }
    });
    if (response.responseCode >= 200 && response.responseCode < 300 && typeof response.result === 'string') {
      const parsed = JSON.parse(response.result) as SoundIsleShareRespRaw;
      if (parsed?.ok && typeof parsed.shareUrl === 'string' && parsed.shareUrl.startsWith('http')) {
        return parsed.shareUrl.trim();
      }
    }
  } catch (_) {
    // Gracefully fall back to stateless symusic.531741.xyz/play link.
  } finally {
    client.destroy();
  }
  return fallbackUrl;
}

export async function copyTextToClipboard(text: string): Promise<boolean> {
  if (!text) {
    return false;
  }
  try {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    await pasteboard.getSystemPasteboard().setData(data);
    return true;
  } catch (_) {
    return false;
  }
}

export async function shareUrlViaSystem(
  context: common.UIAbilityContext,
  title: string,
  description: string,
  targetUrl: string,
  coverUrl: string
): Promise<boolean> {
  try {
    const thumbnail = coverUrl ? await fetchThumbnailBytes(coverUrl) : undefined;
    const record: systemShare.SharedRecord = targetUrl
      ? {
        utd: utd.UniformDataType.HYPERLINK,
        content: targetUrl,
        title: title,
        description: description,
        thumbnail: thumbnail
      }
      : {
        utd: utd.UniformDataType.PLAIN_TEXT,
        content: title + (description ? '\n' + description : ''),
        title: title,
        description: description,
        thumbnail: thumbnail
      };
    const sharedData = new systemShare.SharedData(record);
    const controller = new systemShare.ShareController(sharedData);
    await controller.show(context, {
      previewMode: systemShare.SharePreviewMode.DEFAULT,
      selectionMode: systemShare.SelectionMode.SINGLE
    });
    return true;
  } catch (_) {
    await copyTextToClipboard(targetUrl ? (title + '\n' + targetUrl) : title);
    return false;
  }
}

async function fetchThumbnailBytes(coverUrl: string): Promise<Uint8Array | undefined> {
  const thumbUrl = resizeNeteaseCover(coverUrl, 120);
  if (!thumbUrl) {
    return undefined;
  }
  const client = http.createHttp();
  try {
    const response = await client.request(thumbUrl, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 4000,
      readTimeout: 5000
    });
    if (response.responseCode === 200 && response.result instanceof ArrayBuffer) {
      // ShareKit limits thumbnail IPC payload to <= 32KB.
      if (response.result.byteLength > 0 && response.result.byteLength <= 30000) {
        return new Uint8Array(response.result);
      }
    }
  } catch (_) {
    // Ignore thumbnail errors; share sheet works without thumbnail.
  } finally {
    client.destroy();
  }
  return undefined;
}

export async function shareSongViaSystem(
  context: common.UIAbilityContext,
  song: Song,
  coverUrl: string
): Promise<boolean> {
  const link = buildOfficialSongShareUrl(song);
  const title = song.title + ' - ' + song.artist;
  const description = (song.album ? '专辑：' + song.album + ' · ' : '') + '来自声屿Music · ' + sourceLabel(song.source);
  return await shareUrlViaSystem(context, title, description, link, coverUrl);
}

export function buildNeteaseOfficialUrl(kind: 'artist' | 'album', id: string, fallbackName: string): string {
  if (id && /^\d+$/.test(id)) {
    return kind === 'artist'
      ? 'https://y.music.163.com/m/artist?id=' + id
      : 'https://y.music.163.com/m/album?id=' + id;
  }
  const type = kind === 'artist' ? '100' : '10';
  return 'https://y.music.163.com/m/search?s=' + encodeURIComponent(fallbackName.trim()) + '&type=' + type;
}

export function buildQqOfficialUrl(kind: 'artist' | 'album', mid: string, fallbackName: string): string {
  const cleanMid = mid.trim();
  if (cleanMid) {
    return kind === 'artist'
      ? 'https://y.qq.com/n/ryqq/singer/' + encodeURIComponent(cleanMid)
      : 'https://y.qq.com/n/ryqq/albumDetail/' + encodeURIComponent(cleanMid);
  }
  const clean = fallbackName.split('/')[0].trim() || fallbackName.trim();
  return 'https://y.qq.com/n/ryqq/search?w=' + encodeURIComponent(clean);
}

export async function openExternalOfficialUrl(context: common.UIAbilityContext, targetUrl: string): Promise<boolean> {
  if (!targetUrl) {
    return false;
  }
  try {
    await context.openLink(targetUrl, { appLinkingOnly: false });
    return true;
  } catch (_) {
    try {
      await context.startAbility({
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: targetUrl
      });
      return true;
    } catch (_) {
      return false;
    }
  }
}

export interface ApiProbeResult {
  name: string;
  state: 'ok' | 'warn' | 'fail';
  detail: string;
  latencyMs: number;
}

async function probeEndpoint(
  name: string,
  targetUrl: string,
  expectJson: boolean,
  headers: Record<string, string>
): Promise<ApiProbeResult> {
  const start = Date.now();
  const client = http.createHttp();
  try {
    const response = await client.request(targetUrl, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 6000,
      readTimeout: 7000,
      header: headers
    });
    const latency = Math.max(1, Date.now() - start);
    const code = response.responseCode;
    if (code === 429) {
      return { name: name, state: 'warn', detail: '触发频率限制 (HTTP 429)', latencyMs: latency };
    }
    if (code >= 200 && code < 400) {
      if (expectJson) {
        const text = typeof response.result === 'string' ? response.result.trim() : '';
        if (!text.startsWith('{') && !text.startsWith('[')) {
          return { name: name, state: 'warn', detail: '返回非 JSON 数据 (HTTP ' + code + ')', latencyMs: latency };
        }
      }
      return { name: name, state: 'ok', detail: '连通正常 · ' + latency + ' ms', latencyMs: latency };
    }
    return { name: name, state: 'fail', detail: '服务异常 (HTTP ' + code + ')', latencyMs: latency };
  } catch (error) {
    const latency = Math.max(1, Date.now() - start);
    const bizErr = error as BusinessError;
    const errCode = bizErr && bizErr.code !== undefined ? String(bizErr.code) : '';
    const reason = errCode === '2300028' ? '响应超时'
      : errCode === '2300006' ? '域名无法解析'
        : errCode ? ('连接失败 (' + errCode + ')') : '网络连接失败';
    return { name: name, state: 'fail', detail: reason, latencyMs: latency };
  } finally {
    client.destroy();
  }
}

export async function testAllApisConnectivity(gdEndpoint: string): Promise<ApiProbeResult[]> {
  const gdUrl = gdEndpoint + '?types=search&source=netease&name=%E6%99%B4%E5%A4%A9&count=1&pages=1';
  const neteaseUrl = 'https://music.163.com/api/v3/song/detail?c=%5B%7B%22id%22%3A186016%7D%5D';
  const qqUrl = 'https://c.y.qq.com/splcloud/fcgi-bin/fcg_get_diss_by_tag.fcg?picmid=1&format=json&inCharset=utf8&outCharset=utf-8&categoryId=10000000&sortId=5&sin=0&ein=1';
  const gdHeaders: Record<string, string> = { 'Accept': 'application/json' };
  const neteaseHeaders: Record<string, string> = {
    'Referer': 'https://music.163.com/',
    'User-Agent': 'Mozilla/5.0 (Linux; Android 14; HarmonyOS) AppleWebKit/537.36'
  };
  const qqHeaders: Record<string, string> = {
    'Referer': 'https://y.qq.com/',
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36'
  };
  return await Promise.all([
    probeEndpoint('备用音频 API 通道', gdUrl, true, gdHeaders),
    probeEndpoint('网易云官方直连', neteaseUrl, true, neteaseHeaders),
    probeEndpoint('QQ 音乐官方直连', qqUrl, true, qqHeaders)
  ]);
}

export async function downloadAudioToDevice(
  context: common.UIAbilityContext,
  song: Song,
  streamUrl: string,
  bitrate: number
): Promise<string> {
  const lowerUrl = streamUrl.toLowerCase();
  const ext = lowerUrl.includes('.flac') || bitrate >= 740 ? 'flac'
    : lowerUrl.includes('.m4a') ? 'm4a'
      : 'mp3';
  const fileName = sanitizeFileName(song.artist + ' - ' + song.title) + '.' + ext;

  // 1. Download audio binary into memory buffer.
  const client = http.createHttp();
  let audioBuffer: ArrayBuffer;
  try {
    const response = await client.request(streamUrl, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 12000,
      readTimeout: 60000
    });
    if (response.responseCode !== 200 || !(response.result instanceof ArrayBuffer) || response.result.byteLength < 1024) {
      throw new Error('音频文件下载失败（HTTP ' + response.responseCode + '）。');
    }
    audioBuffer = response.result;
  } finally {
    client.destroy();
  }

  // 2. Ask user where to save via official HarmonyOS DocumentViewPicker (zero storage permission hassle).
  const saveOptions = new picker.DocumentSaveOptions();
  saveOptions.newFileNames = [fileName];
  saveOptions.fileSuffixChoices = ['音频文件|.' + ext];
  const documentPicker = new picker.DocumentViewPicker(context);
  const uris = await documentPicker.save(saveOptions);
  if (!Array.isArray(uris) || uris.length === 0 || !uris[0]) {
    throw new Error('CANCELLED');
  }
  const targetUri = uris[0];
  const file = fileIo.openSync(targetUri, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
  try {
    fileIo.writeSync(file.fd, audioBuffer);
  } finally {
    fileIo.closeSync(file);
  }
  return fileName;
}
