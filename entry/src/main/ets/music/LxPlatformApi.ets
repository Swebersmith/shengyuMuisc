import { util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';
import { LyricLine, parseLyrics } from './Lyrics';
import { LxQualityInfo, resizeNeteaseCover, Song } from './Songs';

const MOBILE_UA =
  'Mozilla/5.0 (Linux; Android 14; HarmonyOS) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';
const DESKTOP_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
const CACHE_LIMIT = 96;

interface WyArtistRaw {
  id?: string | number;
  name?: string;
}

interface WyAlbumRaw {
  id?: string | number;
  name?: string;
  picUrl?: string;
}

interface WyTrackRaw {
  id?: string | number;
  name?: string;
  ar?: WyArtistRaw[];
  artists?: WyArtistRaw[];
  al?: WyAlbumRaw;
  album?: WyAlbumRaw;
  dt?: number;
  duration?: number;
}

interface WySearchResultRaw {
  songs?: WyTrackRaw[];
}

interface WySearchResponseRaw {
  code?: number;
  result?: WySearchResultRaw;
}

interface WyLyricChunkRaw {
  lyric?: string;
}

interface WyLyricResponseRaw {
  lrc?: WyLyricChunkRaw;
  tlyric?: WyLyricChunkRaw;
}

interface TxSingerRaw {
  id?: number | string;
  mid?: string;
  name?: string;
}

interface TxAlbumRaw {
  id?: number | string;
  mid?: string;
  name?: string;
}

interface TxFileRaw {
  media_mid?: string;
  size_128mp3?: number;
  size_320mp3?: number;
  size_flac?: number;
  size_hires?: number;
}

interface TxSongItemRaw {
  id?: number | string;
  mid?: string;
  name?: string;
  title?: string;
  subtitle?: string;
  interval?: number;
  singer?: TxSingerRaw[];
  album?: TxAlbumRaw;
  file?: TxFileRaw;
}

interface TxSearchSongBodyRaw {
  list?: TxSongItemRaw[];
}

interface TxSearchBodyRaw {
  song?: TxSearchSongBodyRaw;
}

interface TxSearchDataRaw {
  body?: TxSearchBodyRaw;
}

interface TxSearchReqRaw {
  code?: number;
  data?: TxSearchDataRaw;
}

interface TxSearchCommPayload {
  ct: string;
  cv: string;
  uin: string;
}

interface TxSearchParamPayload {
  grp: number;
  num_per_page: number;
  page_num: number;
  query: string;
  search_type: number;
}

interface TxSearchReqPayload {
  method: string;
  module: string;
  param: TxSearchParamPayload;
}

interface TxSearchRootPayload {
  comm: TxSearchCommPayload;
  req: TxSearchReqPayload;
}

interface TxSearchRespRaw {
  code?: number;
  req?: TxSearchReqRaw;
}

interface TxLyricRespRaw {
  code?: number;
  lyric?: string;
  trans?: string;
}

interface KgSongItemRaw {
  FileHash?: string;
  HQFileHash?: string;
  SQFileHash?: string;
  ResFileHash?: string;
  Audioid?: string | number;
  AlbumID?: string | number;
  SongName?: string;
  SingerName?: string;
  AlbumName?: string;
  Duration?: number;
  FileSize?: number;
  HQFileSize?: number;
  SQFileSize?: number;
  ResFileSize?: number;
  Image?: string;
}

interface KgSearchDataRaw {
  lists?: KgSongItemRaw[];
}

interface KgSearchRespRaw {
  status?: number;
  data?: KgSearchDataRaw;
}

interface KgPlayDataInnerRaw {
  img?: string;
  lyrics?: string;
}

interface KgPlayDataRespRaw {
  status?: number;
  data?: KgPlayDataInnerRaw;
}

interface KgLrcCandidateRaw {
  id?: string;
  accesskey?: string;
}

interface KgLrcSearchRespRaw {
  candidates?: KgLrcCandidateRaw[];
}

interface KgLrcDownloadRespRaw {
  content?: string;
}

interface KwSongItemRaw {
  DC_TARGETID?: string | number;
  MUSICRID?: string;
  NAME?: string;
  ARTIST?: string;
  ARTISTID?: string | number;
  ALBUM?: string;
  ALBUMID?: string | number;
  DURATION?: string | number;
  MINFO?: string;
  N_MINFO?: string;
  web_albumpic_short?: string;
  hts_MVPIC?: string;
}

interface KwSearchRespRaw {
  abslist?: KwSongItemRaw[];
}

interface KwLrcLineRaw {
  lineLyric?: string;
  time?: string | number;
}

interface KwLrcDataRaw {
  lrclist?: KwLrcLineRaw[];
}

interface KwLrcRespRaw {
  status?: number;
  data?: KwLrcDataRaw;
}

interface MgSingerRaw {
  id?: string | number;
  name?: string;
}

interface MgAlbumRaw {
  id?: string | number;
  name?: string;
}

interface MgImgItemRaw {
  imgSizeType?: string;
  img?: string;
}

interface MgRateFormatRaw {
  formatType?: string;
  size?: string | number;
}

interface MgSongItemRaw {
  id?: string | number;
  copyrightId?: string;
  name?: string;
  singers?: MgSingerRaw[];
  albums?: MgAlbumRaw[];
  imgItems?: MgImgItemRaw[];
  lyricUrl?: string;
  mrcUrl?: string;
  trcUrl?: string;
  rateFormats?: MgRateFormatRaw[];
  newRateFormats?: MgRateFormatRaw[];
}

interface MgSongResultDataRaw {
  result?: MgSongItemRaw[];
}

interface MgSearchRespRaw {
  code?: string | number;
  songResultData?: MgSongResultDataRaw;
}

function fieldStr(v: string | number | undefined): string {
  return typeof v === 'string' || typeof v === 'number' ? String(v).trim() : '';
}

function decodeHtmlEntities(raw: string): string {
  return raw
    .replace(/<[^>]+>/g, '')
    .replace(/&apos;/g, '\'')
    .replace(/&#39;/g, '\'')
    .replace(/&quot;/g, '"')
    .replace(/&amp;/g, '&')
    .replace(/&nbsp;/g, ' ')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .trim();
}

function formatIntervalSec(totalSec: number): string {
  const safe = Math.max(0, Math.floor(totalSec));
  const min = Math.floor(safe / 60);
  const sec = safe % 60;
  return min.toString().padStart(2, '0') + ':' + sec.toString().padStart(2, '0');
}

function formatSizeMb(bytes: number | undefined): string {
  if (!bytes || bytes <= 0) {
    return '';
  }
  return (bytes / (1024 * 1024)).toFixed(2) + ' MB';
}

function decodeBase64Utf8(b64: string): string {
  const clean = b64.replace(/\s+/g, '');
  if (!clean) {
    return '';
  }
  try {
    const helper = new util.Base64Helper();
    const bytes = helper.decodeSync(clean);
    const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    return decoder.decodeToString(bytes);
  } catch (_) {
    return '';
  }
}

function normalizeTextForMatch(raw: string): string {
  return raw
    .toLowerCase()
    .replace(/（[^）]*）|\([^)]*\)|【[^】]*】|\[[^\]]*\]/g, ' ')
    .replace(/[^a-z0-9\u4e00-\u9fa5]+/g, ' ')
    .trim();
}

function scoreMatch(target: Song, candidate: Song): number {
  const tTitle = normalizeTextForMatch(target.title);
  const cTitle = normalizeTextForMatch(candidate.title);
  if (!tTitle || !cTitle) {
    return 0;
  }
  let score = 0;
  if (cTitle === tTitle) {
    score += 65;
  } else if (cTitle.includes(tTitle) || tTitle.includes(cTitle)) {
    score += 42;
  } else {
    return 0;
  }
  const tArtist = normalizeTextForMatch(target.artist);
  const cArtist = normalizeTextForMatch(candidate.artist);
  if (tArtist && cArtist) {
    if (cArtist === tArtist) {
      score += 35;
    } else {
      const parts = tArtist.split(' ').filter((p) => p.length > 0);
      let hits = 0;
      for (const p of parts) {
        if (cArtist.includes(p)) {
          hits++;
        }
      }
      if (hits > 0) {
        score += Math.min(30, hits * 18);
      }
    }
  }
  const rawLower = candidate.title.toLowerCase();
  if ((rawLower.includes('dj') || rawLower.includes('伴奏') || rawLower.includes('翻唱') || rawLower.includes('cover')) &&
    !target.title.toLowerCase().includes('dj') && !target.title.toLowerCase().includes('伴奏')) {
    score -= 22;
  }
  return score;
}

export class LxPlatformApi {
  private lyricCache: Map<string, LyricLine[]> = new Map();
  private coverCache: Map<string, string> = new Map();

  private async httpGetText(targetUrl: string, headers: Record<string, string>, timeoutMs: number = 9000): Promise<string> {
    const client = http.createHttp();
    try {
      const response = await client.request(targetUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs,
        header: headers
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error('HTTP ' + response.responseCode);
      }
      return typeof response.result === 'string' ? response.result : '';
    } finally {
      client.destroy();
    }
  }

  private async httpPostJson(
    targetUrl: string,
    payload: string,
    headers: Record<string, string>,
    timeoutMs: number = 9000
  ): Promise<string> {
    const client = http.createHttp();
    try {
      const response = await client.request(targetUrl, {
        method: http.RequestMethod.POST,
        extraData: payload,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs,
        header: headers
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error('HTTP ' + response.responseCode);
      }
      return typeof response.result === 'string' ? response.result : '';
    } finally {
      client.destroy();
    }
  }

  async search(platform: string, keyword: string, page: number = 1, limit: number = 20): Promise<Song[]> {
    const clean = keyword.trim();
    if (!clean) {
      return [];
    }
    switch (platform) {
      case 'wy':
        return await this.searchWy(clean, page, limit);
      case 'tx':
        return await this.searchTx(clean, page, limit);
      case 'kg':
        return await this.searchKg(clean, page, limit);
      case 'kw':
        return await this.searchKw(clean, page, limit);
      case 'mg':
        return await this.searchMg(clean, page, limit);
      default:
        return await this.searchWy(clean, page, limit);
    }
  }

  private async searchWy(keyword: string, page: number, limit: number): Promise<Song[]> {
    const offset = Math.max(0, (page - 1) * limit);
    const body = 's=' + encodeURIComponent(keyword) + '&type=1&offset=' + offset + '&limit=' + limit + '&total=true';
    const headers: Record<string, string> = {
      'User-Agent': MOBILE_UA,
      'Referer': 'https://music.163.com/',
      'Content-Type': 'application/x-www-form-urlencoded'
    };
    let text = '';
    try {
      text = await this.httpPostJson('https://music.163.com/api/cloudsearch/pc', body, headers);
    } catch (_) {
      text = await this.httpGetText(
        'https://music.163.com/api/search/get/web?s=' + encodeURIComponent(keyword) +
          '&type=1&offset=' + offset + '&limit=' + limit + '&total=true',
        { 'User-Agent': MOBILE_UA, 'Referer': 'https://music.163.com/' }
      );
    }
    const parsed = JSON.parse(text) as WySearchResponseRaw;
    const list = parsed?.result?.songs ?? [];
    const out: Song[] = [];
    for (const item of list) {
      const id = fieldStr(item?.id);
      const name = fieldStr(item?.name);
      if (!id || !name) {
        continue;
      }
      const artistsRaw = item.ar ?? item.artists ?? [];
      const artistNames: string[] = [];
      let artistId = '';
      for (const a of artistsRaw) {
        const n = fieldStr(a?.name);
        if (n) {
          artistNames.push(n);
        }
        if (!artistId && a?.id !== undefined) {
          artistId = fieldStr(a.id);
        }
      }
      const alb = item.al ?? item.album;
      const durMs = Math.max(0, Number(item.dt ?? item.duration ?? 0));
      const cover = resizeNeteaseCover(alb?.picUrl, 500);
      out.push({
        id: id,
        songmid: id,
        title: name,
        artist: artistNames.join(' / ') || '未知歌手',
        album: fieldStr(alb?.name),
        source: 'wy',
        coverId: id,
        lyricId: id,
        coverUrl: cover,
        artistId: artistId,
        albumId: fieldStr(alb?.id),
        durationMs: durMs,
        interval: durMs > 0 ? formatIntervalSec(durMs / 1000) : '',
        qualitys: [
          { type: '128k' },
          { type: '320k' },
          { type: 'flac' },
          { type: 'flac24bit' }
        ]
      });
    }
    return out;
  }

  private async searchTx(keyword: string, page: number, limit: number): Promise<Song[]> {
    const reqObj: TxSearchRootPayload = {
      comm: { ct: '19', cv: '1859', uin: '0' },
      req: {
        method: 'DoSearchForQQMusicDesktop',
        module: 'music.search.SearchCgiService',
        param: {
          grp: 1,
          num_per_page: limit,
          page_num: Math.max(1, page),
          query: keyword,
          search_type: 0
        }
      }
    };
    const payload = JSON.stringify(reqObj);
    const text = await this.httpPostJson('https://u.y.qq.com/cgi-bin/musicu.fcg', payload, {
      'User-Agent': 'Mozilla/5.0 (compatible; MSIE 9.0; Windows NT 6.1; WOW64; Trident/5.0)',
      'Referer': 'https://y.qq.com/',
      'Content-Type': 'application/json;charset=utf-8'
    });
    const parsed = JSON.parse(text) as TxSearchRespRaw;
    const list = parsed?.req?.data?.body?.song?.list ?? [];
    const out: Song[] = [];
    for (const item of list) {
      const mid = fieldStr(item?.mid);
      const numId = fieldStr(item?.id);
      const name = decodeHtmlEntities(fieldStr(item?.title) || fieldStr(item?.name));
      if ((!mid && !numId) || !name) {
        continue;
      }
      const singers: string[] = [];
      let firstSingerMid = '';
      for (const s of (item.singer ?? [])) {
        if (!firstSingerMid) {
          const sm = fieldStr(s?.mid);
          if (sm) {
            firstSingerMid = sm;
          }
        }
        const sn = decodeHtmlEntities(fieldStr(s?.name));
        if (sn) {
          singers.push(sn);
        }
      }
      const albMid = fieldStr(item.album?.mid);
      const albId = fieldStr(item.album?.id);
      const albName = decodeHtmlEntities(fieldStr(item.album?.name));
      const mediaMid = fieldStr(item.file?.media_mid) || mid;
      const cover = albMid
        ? 'https://y.gtimg.cn/music/photo_new/T002R500x500M000' + albMid + '.jpg'
        : '';
      const sec = Math.max(0, Number(item.interval ?? 0));
      const quals: LxQualityInfo[] = [];
      if (item.file && Number(item.file.size_128mp3 ?? 0) > 0) {
        quals.push({ type: '128k', size: formatSizeMb(item.file.size_128mp3) });
      }
      if (item.file && Number(item.file.size_320mp3 ?? 0) > 0) {
        quals.push({ type: '320k', size: formatSizeMb(item.file.size_320mp3) });
      }
      if (item.file && Number(item.file.size_flac ?? 0) > 0) {
        quals.push({ type: 'flac', size: formatSizeMb(item.file.size_flac) });
      }
      if (item.file && Number(item.file.size_hires ?? 0) > 0) {
        quals.push({ type: 'flac24bit', size: formatSizeMb(item.file.size_hires) });
      }
      if (quals.length === 0) {
        quals.push({ type: '128k' }, { type: '320k' }, { type: 'flac' });
      }
      out.push({
        id: mid || numId,
        songmid: mid || numId,
        strMediaMid: mediaMid,
        albumMid: albMid,
        title: name,
        artist: singers.join(' / ') || '未知歌手',
        album: albName,
        source: 'tx',
        coverId: albMid,
        lyricId: mid || numId,
        coverUrl: cover,
        artistId: firstSingerMid,
        albumId: albId,
        durationMs: sec * 1000,
        interval: sec > 0 ? formatIntervalSec(sec) : '',
        qualitys: quals
      });
    }
    return out;
  }

  private async searchKg(keyword: string, page: number, limit: number): Promise<Song[]> {
    const queryUrl = 'https://songsearch.kugou.com/song_search_v2?keyword=' + encodeURIComponent(keyword) +
      '&page=' + Math.max(1, page) + '&pagesize=' + limit +
      '&userid=0&clientver=&platform=WebFilter&filter=2&iscorrection=1&privilege_filter=0';
    let text = '';
    try {
      text = await this.httpGetText(queryUrl, { 'User-Agent': DESKTOP_UA, 'Referer': 'https://www.kugou.com/' });
    } catch (_) {
      text = await this.httpGetText(queryUrl.replace(/^https:/, 'http:'), { 'User-Agent': DESKTOP_UA });
    }
    const parsed = JSON.parse(text) as KgSearchRespRaw;
    const list = parsed?.data?.lists ?? [];
    const out: Song[] = [];
    for (const item of list) {
      const hash = fieldStr(item?.FileHash);
      const name = decodeHtmlEntities(fieldStr(item?.SongName));
      if (!hash || !name) {
        continue;
      }
      const quals: LxQualityInfo[] = [];
      quals.push({ type: '128k', size: formatSizeMb(item.FileSize), hash: hash });
      const hqHash = fieldStr(item.HQFileHash);
      if (hqHash) {
        quals.push({ type: '320k', size: formatSizeMb(item.HQFileSize), hash: hqHash });
      }
      const sqHash = fieldStr(item.SQFileHash);
      if (sqHash) {
        quals.push({ type: 'flac', size: formatSizeMb(item.SQFileSize), hash: sqHash });
      }
      const resHash = fieldStr(item.ResFileHash);
      if (resHash) {
        quals.push({ type: 'flac24bit', size: formatSizeMb(item.ResFileSize), hash: resHash });
      }
      const sec = Math.max(0, Number(item.Duration ?? 0));
      const rawImg = fieldStr(item.Image).replace('{size}', '400').replace(/^http:\/\//i, 'https://');
      out.push({
        id: hash,
        hash: hash,
        songmid: fieldStr(item.Audioid) || hash,
        title: name,
        artist: decodeHtmlEntities(fieldStr(item.SingerName)) || '未知歌手',
        album: decodeHtmlEntities(fieldStr(item.AlbumName)),
        source: 'kg',
        coverId: hash,
        lyricId: hash,
        coverUrl: rawImg.startsWith('https://') ? rawImg : '',
        albumId: fieldStr(item.AlbumID),
        durationMs: sec * 1000,
        interval: sec > 0 ? formatIntervalSec(sec) : '',
        qualitys: quals
      });
    }
    return out;
  }

  private async searchKw(keyword: string, page: number, limit: number): Promise<Song[]> {
    const pn = Math.max(0, page - 1);
    const queryUrl = 'http://search.kuwo.cn/r.s?client=kt&all=' + encodeURIComponent(keyword) +
      '&pn=' + pn + '&rn=' + limit +
      '&uid=794762570&ver=kwplayer_ar_9.2.2.1&vipver=1&show_copyright_off=1&newver=1&ft=music' +
      '&cluster=0&strategy=2012&encoding=utf8&rformat=json&vermerge=1&mobi=1&issubtitle=1';
    const text = await this.httpGetText(queryUrl, { 'User-Agent': DESKTOP_UA });
    const parsed = JSON.parse(text) as KwSearchRespRaw;
    const list = parsed?.abslist ?? [];
    const out: Song[] = [];
    for (const item of list) {
      const rawId = fieldStr(item?.DC_TARGETID) || fieldStr(item?.MUSICRID).replace(/^MUSIC_/i, '');
      const name = decodeHtmlEntities(fieldStr(item?.NAME));
      if (!rawId || !name) {
        continue;
      }
      const sec = Math.max(0, Number(item.DURATION ?? 0));
      const shortPic = fieldStr(item.web_albumpic_short);
      let cover = '';
      if (shortPic) {
        const cleanShort = shortPic.replace(/^120\//, '500/');
        cover = cleanShort.startsWith('http')
          ? cleanShort.replace(/^http:\/\//i, 'https://')
          : 'https://img4.kuwo.cn/star/albumcover/' + cleanShort;
      } else {
        const mvPic = fieldStr(item.hts_MVPIC).replace(/^http:\/\//i, 'https://');
        if (mvPic.startsWith('https://')) {
          cover = mvPic;
        }
      }
      const minfo = fieldStr(item.N_MINFO) || fieldStr(item.MINFO);
      const quals: LxQualityInfo[] = [];
      if (minfo.includes('bitrate:128')) {
        quals.push({ type: '128k' });
      }
      if (minfo.includes('bitrate:320')) {
        quals.push({ type: '320k' });
      }
      if (minfo.includes('format:flac') || minfo.includes('bitrate:2000')) {
        quals.push({ type: 'flac' });
      }
      if (minfo.includes('bitrate:4000') || minfo.includes('level:hr')) {
        quals.push({ type: 'flac24bit' });
      }
      if (quals.length === 0) {
        quals.push({ type: '128k' }, { type: '320k' }, { type: 'flac' });
      }
      out.push({
        id: rawId,
        songmid: rawId,
        title: name,
        artist: decodeHtmlEntities(fieldStr(item.ARTIST)).replace(/\s*&\s*/g, ' / ') || '未知歌手',
        album: decodeHtmlEntities(fieldStr(item.ALBUM)),
        source: 'kw',
        coverId: rawId,
        lyricId: rawId,
        coverUrl: cover,
        artistId: fieldStr(item.ARTISTID),
        albumId: fieldStr(item.ALBUMID),
        durationMs: sec * 1000,
        interval: sec > 0 ? formatIntervalSec(sec) : '',
        qualitys: quals
      });
    }
    return out;
  }

  private async searchMg(keyword: string, page: number, limit: number): Promise<Song[]> {
    const queryUrl = 'https://pd.musicapp.migu.cn/MIGUM3.0/v1.0/content/search_all.do?text=' +
      encodeURIComponent(keyword) + '&pageNo=' + Math.max(1, page) + '&pageSize=' + limit +
      '&searchSwitch=' + encodeURIComponent('{"song":1}');
    const text = await this.httpGetText(queryUrl, {
      'User-Agent': MOBILE_UA,
      'Referer': 'https://m.music.migu.cn/',
      'channel': '0140210'
    });
    const parsed = JSON.parse(text) as MgSearchRespRaw;
    const list = parsed?.songResultData?.result ?? [];
    const out: Song[] = [];
    for (const item of list) {
      const copyrightId = fieldStr(item?.copyrightId);
      const songId = fieldStr(item?.id) || copyrightId;
      const name = decodeHtmlEntities(fieldStr(item?.name));
      if (!songId || !name) {
        continue;
      }
      const singers: string[] = [];
      for (const s of (item.singers ?? [])) {
        const sn = decodeHtmlEntities(fieldStr(s?.name));
        if (sn) {
          singers.push(sn);
        }
      }
      const alb = (item.albums && item.albums.length > 0) ? item.albums[0] : undefined;
      let cover = '';
      for (const img of (item.imgItems ?? [])) {
        const u = fieldStr(img?.img).replace(/^http:\/\//i, 'https://');
        if (u.startsWith('https://')) {
          cover = u;
        }
      }
      const quals: LxQualityInfo[] = [];
      const rates = item.newRateFormats ?? item.rateFormats ?? [];
      for (const r of rates) {
        const ft = fieldStr(r?.formatType).toUpperCase();
        if (ft === 'PQ') {
          quals.push({ type: '128k', size: formatSizeMb(Number(r.size ?? 0)) });
        } else if (ft === 'HQ') {
          quals.push({ type: '320k', size: formatSizeMb(Number(r.size ?? 0)) });
        } else if (ft === 'SQ') {
          quals.push({ type: 'flac', size: formatSizeMb(Number(r.size ?? 0)) });
        } else if (ft === 'ZQ' || ft === 'ZQ24') {
          quals.push({ type: 'flac24bit', size: formatSizeMb(Number(r.size ?? 0)) });
        }
      }
      if (quals.length === 0) {
        quals.push({ type: '128k' }, { type: '320k' }, { type: 'flac' });
      }
      out.push({
        id: copyrightId || songId,
        songmid: songId,
        copyrightId: copyrightId || songId,
        lrcUrl: fieldStr(item.lyricUrl).replace(/^http:\/\//i, 'https://'),
        title: name,
        artist: singers.join(' / ') || '未知歌手',
        album: decodeHtmlEntities(fieldStr(alb?.name)),
        source: 'mg',
        coverId: copyrightId || songId,
        lyricId: copyrightId || songId,
        coverUrl: cover,
        albumId: fieldStr(alb?.id),
        qualitys: quals
      });
    }
    return out;
  }

  async fetchCover(platform: string, song: Song): Promise<string> {
    if (song.coverUrl && song.coverUrl.startsWith('http')) {
      return song.coverUrl.replace(/^http:\/\//i, 'https://');
    }
    const cacheKey = platform + ':' + song.id;
    const cached = this.coverCache.get(cacheKey);
    if (cached !== undefined) {
      return cached;
    }
    let resolved = '';
    try {
      if (platform === 'tx' && song.albumMid) {
        resolved = 'https://y.gtimg.cn/music/photo_new/T002R500x500M000' + song.albumMid + '.jpg';
      } else if (platform === 'kg' && (song.hash || song.id)) {
        const h = song.hash || song.id;
        const text = await this.httpGetText(
          'https://wwwapi.kugou.com/yy/index.php?r=play/getdata&hash=' + encodeURIComponent(h) +
            (song.albumId ? '&album_id=' + encodeURIComponent(song.albumId) : ''),
          {
            'User-Agent': DESKTOP_UA,
            'Referer': 'https://www.kugou.com/',
            'Cookie': 'kg_mid=2333; kg_dfid=2333'
          }
        );
        const parsed = JSON.parse(text) as KgPlayDataRespRaw;
        const img = fieldStr(parsed?.data?.img).replace(/^http:\/\//i, 'https://');
        if (img.startsWith('https://')) {
          resolved = img;
        }
        const bonusLrc = fieldStr(parsed?.data?.lyrics);
        if (bonusLrc) {
          const lines = parseLyrics(bonusLrc, '');
          if (lines.length > 0) {
            this.putCache(this.lyricCache, cacheKey, lines);
          }
        }
      } else if (platform === 'kw') {
        const rid = song.songmid || song.id;
        const text = await this.httpGetText(
          'http://artistpicserver.kuwo.cn/pic.web?corp=kuwo&type=rid_pic&pictype=500&size=500&rid=' +
            encodeURIComponent(rid),
          { 'User-Agent': DESKTOP_UA }
        );
        const clean = text.trim().replace(/^http:\/\//i, 'https://');
        if (clean.startsWith('https://')) {
          resolved = clean;
        }
      }
    } catch (_) {
      resolved = '';
    }
    this.putCache(this.coverCache, cacheKey, resolved);
    return resolved;
  }

  async fetchLyrics(platform: string, song: Song): Promise<LyricLine[]> {
    const cacheKey = platform + ':' + song.id;
    const cached = this.lyricCache.get(cacheKey);
    if (cached !== undefined) {
      return cached;
    }
    let lines: LyricLine[] = [];
    try {
      if (platform === 'wy' || platform === 'netease') {
        const id = song.songmid || song.id;
        const text = await this.httpGetText(
          'https://music.163.com/api/song/lyric?id=' + encodeURIComponent(id) + '&lv=1&kv=1&tv=-1',
          { 'User-Agent': MOBILE_UA, 'Referer': 'https://music.163.com/' }
        );
        const parsed = JSON.parse(text) as WyLyricResponseRaw;
        lines = parseLyrics(fieldStr(parsed?.lrc?.lyric), fieldStr(parsed?.tlyric?.lyric));
      } else if (platform === 'tx') {
        const mid = song.songmid || song.id;
        const text = await this.httpGetText(
          'https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=' + encodeURIComponent(mid) +
            '&g_tk=5381&format=json&inCharset=utf8&outCharset=utf-8&nobase64=1',
          { 'User-Agent': DESKTOP_UA, 'Referer': 'https://y.qq.com/' }
        );
        const parsed = JSON.parse(text) as TxLyricRespRaw;
        let mainLrc = fieldStr(parsed?.lyric);
        let transLrc = fieldStr(parsed?.trans);
        if (mainLrc && !mainLrc.includes('[')) {
          const decoded = decodeBase64Utf8(mainLrc);
          if (decoded.includes('[')) {
            mainLrc = decoded;
          }
        }
        if (transLrc && !transLrc.includes('[')) {
          const decoded = decodeBase64Utf8(transLrc);
          if (decoded.includes('[')) {
            transLrc = decoded;
          }
        }
        lines = parseLyrics(decodeHtmlEntities(mainLrc), decodeHtmlEntities(transLrc));
      } else if (platform === 'kg') {
        const hash = song.hash || song.id;
        const searchText = await this.httpGetText(
          'http://krcs.kugou.com/search?ver=1&man=yes&client=mobi&keyword=&duration=' +
            Math.max(0, song.durationMs ?? 0) + '&hash=' + encodeURIComponent(hash),
          { 'User-Agent': DESKTOP_UA }
        );
        const searchResp = JSON.parse(searchText) as KgLrcSearchRespRaw;
        const cand = searchResp?.candidates && searchResp.candidates.length > 0 ? searchResp.candidates[0] : undefined;
        if (cand && cand.id && cand.accesskey) {
          const dlText = await this.httpGetText(
            'http://lyrics.kugou.com/download?ver=1&client=pc&id=' + encodeURIComponent(cand.id) +
              '&accesskey=' + encodeURIComponent(cand.accesskey) + '&fmt=lrc&charset=utf8',
            { 'User-Agent': DESKTOP_UA }
          );
          const dlResp = JSON.parse(dlText) as KgLrcDownloadRespRaw;
          const decoded = decodeBase64Utf8(fieldStr(dlResp?.content));
          lines = parseLyrics(decoded, '');
        }
      } else if (platform === 'kw') {
        const rid = song.songmid || song.id;
        const text = await this.httpGetText(
          'http://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=' + encodeURIComponent(rid),
          { 'User-Agent': MOBILE_UA, 'Referer': 'http://m.kuwo.cn/' }
        );
        const parsed = JSON.parse(text) as KwLrcRespRaw;
        const rawList = parsed?.data?.lrclist ?? [];
        const converted: LyricLine[] = [];
        for (const row of rawList) {
          const lyricText = fieldStr(row?.lineLyric);
          const sec = Number(row?.time ?? 0);
          if (lyricText && Number.isFinite(sec) && sec >= 0) {
            converted.push({ time: Math.round(sec * 1000), text: lyricText, translation: '' });
          }
        }
        converted.sort((a, b) => a.time - b.time);
        lines = converted;
      } else if (platform === 'mg' && song.lrcUrl) {
        const text = await this.httpGetText(song.lrcUrl, { 'User-Agent': MOBILE_UA });
        lines = parseLyrics(text, '');
      }
    } catch (_) {
      lines = [];
    }
    if (lines.length > 0) {
      this.putCache(this.lyricCache, cacheKey, lines);
    }
    return lines;
  }

  // Smart cross-platform track matcher (LX Music "换源播放" equivalent)
  async matchSongOnPlatform(song: Song, targetPlatform: string): Promise<Song | undefined> {
    const cleanArtist = song.artist.split('/')[0].trim();
    const query = (song.title + ' ' + cleanArtist).trim();
    if (!query) {
      return undefined;
    }
    try {
      const candidates = await this.search(targetPlatform, query, 1, 8);
      let best: Song | undefined = undefined;
      let bestScore = 38;
      for (const cand of candidates) {
        const s = scoreMatch(song, cand);
        if (s > bestScore) {
          bestScore = s;
          best = cand;
        }
      }
      return best;
    } catch (_) {
      return undefined;
    }
  }

  private putCache<T>(map: Map<string, T>, key: string, value: T): void {
    if (map.size >= CACHE_LIMIT) {
      for (const first of map.keys()) {
        map.delete(first);
        break;
      }
    }
    map.set(key, value);
  }
}
