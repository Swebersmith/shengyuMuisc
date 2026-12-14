import { http } from '@kit.NetworkKit';
import {
  DEFAULT_QQ_TAG_GROUPS,
  formatSlashDate,
  HotSearchItem,
  LxQualityInfo,
  NeteaseAlbumDetail,
  NeteaseArtistDetail,
  NeteaseChartItem,
  NeteaseChartTrackPreview,
  NeteasePlaylist,
  NeteasePlaylistSummary,
  QqTagGroup,
  QqTagItem,
  SearchAlbumItem,
  SearchArtistItem,
  Song
} from './Songs';

export interface QqPlaylistPageResult {
  playlists: NeteasePlaylistSummary[];
  total: number;
  hasMore: boolean;
}

const QQ_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
const QQ_DESKTOP_UA =
  'Mozilla/5.0 (compatible; MSIE 9.0; Windows NT 6.1; WOW64; Trident/5.0)';
const QQ_REFERER = 'https://y.qq.com/';
const MAX_PLAYLIST_TRACKS = 500;

interface QqSingerRaw {
  id?: number | string;
  mid?: string;
  name?: string;
}

interface QqAlbumRaw {
  id?: number | string;
  mid?: string;
  name?: string;
}

interface QqFileRaw {
  media_mid?: string;
  size_128mp3?: number;
  size_320mp3?: number;
  size_flac?: number;
  size_hires?: number;
}

interface QqSongRaw {
  id?: number | string;
  mid?: string;
  songmid?: string;
  name?: string;
  title?: string;
  songname?: string;
  interval?: number;
  singer?: QqSingerRaw[];
  album?: QqAlbumRaw;
  albummid?: string;
  albumid?: number | string;
  albumname?: string;
  strMediaMid?: string;
  file?: QqFileRaw;
  size128?: number;
  size320?: number;
  sizeflac?: number;
}

interface QqCdItemRaw {
  disstid?: string | number;
  dissname?: string;
  logo?: string;
  nickname?: string;
  desc?: string;
  songnum?: number;
  visitnum?: number;
  songlist?: QqSongRaw[];
}

interface QqCdInfoRespRaw {
  code?: number;
  cdlist?: QqCdItemRaw[];
}

interface QqCommPayload {
  ct: number;
  cv: number;
}

interface QqDissParamPayload {
  disstid: number;
  userinfo: number;
  tag: number;
  orderlist: number;
  song_begin: number;
  song_num: number;
  onlysonglist: number;
}

interface QqDissReqPayload {
  module: string;
  method: string;
  param: QqDissParamPayload;
}

interface QqDissRootPayload {
  comm: QqCommPayload;
  diss: QqDissReqPayload;
}

interface QqDissCreatorRaw {
  nick?: string;
}

interface QqDissDirInfoRaw {
  id?: number | string;
  title?: string;
  picurl?: string;
  desc?: string;
  songnum?: number;
  listennum?: number;
  creator?: QqDissCreatorRaw;
}

interface QqDissDataRaw {
  dirinfo?: QqDissDirInfoRaw;
  songlist?: QqSongRaw[];
}

interface QqDissInnerRaw {
  code?: number;
  data?: QqDissDataRaw;
}

interface QqDissRespRaw {
  code?: number;
  diss?: QqDissInnerRaw;
}

interface QqToplistAllReqPayload {
  module: string;
  method: string;
  param: QqEmptyParam;
}

interface QqEmptyParam {}

interface QqToplistAllRootPayload {
  comm: QqCommPayload;
  toplist: QqToplistAllReqPayload;
}

interface QqToplistSongPreviewRaw {
  title?: string;
  singerName?: string;
}

interface QqToplistEntryRaw {
  topId?: number;
  title?: string;
  headPicUrl?: string;
  frontPicUrl?: string;
  intro?: string;
  period?: string;
  updateTips?: string;
  listenNum?: number;
  totalNum?: number;
  song?: QqToplistSongPreviewRaw[];
}

interface QqToplistGroupRaw {
  groupId?: number;
  groupName?: string;
  toplist?: QqToplistEntryRaw[];
}

interface QqToplistAllDataRaw {
  group?: QqToplistGroupRaw[];
}

interface QqToplistAllInnerRaw {
  data?: QqToplistAllDataRaw;
}

interface QqToplistAllRespRaw {
  toplist?: QqToplistAllInnerRaw;
}

interface QqToplistDetailParam {
  topId: number;
  offset: number;
  num: number;
  period: string;
}

interface QqToplistDetailReq {
  module: string;
  method: string;
  param: QqToplistDetailParam;
}

interface QqToplistDetailRoot {
  comm: QqCommPayload;
  toplist: QqToplistDetailReq;
}

interface QqToplistDetailInfoRaw {
  title?: string;
  headPicUrl?: string;
  frontPicUrl?: string;
  intro?: string;
  listenNum?: number;
  totalNum?: number;
}

interface QqToplistDetailDataRaw {
  data?: QqToplistDetailInfoRaw;
  songInfoList?: QqSongRaw[];
}

interface QqToplistDetailInnerRaw {
  data?: QqToplistDetailDataRaw;
}

interface QqToplistDetailRespRaw {
  toplist?: QqToplistDetailInnerRaw;
}

interface QqHotCreatorRaw {
  name?: string;
}

interface QqHotDissItemRaw {
  dissid?: string | number;
  dissname?: string;
  imgurl?: string;
  listennum?: number;
  creator?: QqHotCreatorRaw;
}

interface QqHotDissDataRaw {
  sum?: number;
  list?: QqHotDissItemRaw[];
}

interface QqHotDissRespRaw {
  code?: number;
  data?: QqHotDissDataRaw;
}

interface QqTagEntryRaw {
  categoryId?: number;
  categoryName?: string;
}

interface QqTagGroupRaw {
  categoryGroupName?: string;
  items?: QqTagEntryRaw[];
}

interface QqTagConfDataRaw {
  categories?: QqTagGroupRaw[];
}

interface QqTagConfRespRaw {
  code?: number;
  data?: QqTagConfDataRaw;
}

interface QqHotkeyParam {
  searchid: string;
  remoteplace: string;
}

interface QqHotkeyReq {
  module: string;
  method: string;
  param: QqHotkeyParam;
}

interface QqHotkeyRoot {
  comm: QqCommPayload;
  hotkey: QqHotkeyReq;
}

interface QqHotkeyEntryRaw {
  title?: string;
  query?: string;
  description?: string;
}

interface QqHotkeyDataRaw {
  vec_hotkey?: QqHotkeyEntryRaw[];
}

interface QqHotkeyInnerRaw {
  data?: QqHotkeyDataRaw;
}

interface QqHotkeyRespRaw {
  hotkey?: QqHotkeyInnerRaw;
}

interface QqSearchSonglistCreatorRaw {
  name?: string;
}

interface QqSearchSonglistItemRaw {
  dissid?: string | number;
  dissname?: string;
  imgurl?: string;
  listennum?: number;
  song_count?: number;
  creator?: QqSearchSonglistCreatorRaw;
}

interface QqSearchSonglistBox {
  list?: QqSearchSonglistItemRaw[];
}

interface QqSingerAlbumListEntryRaw {
  albumMid?: string;
  albumName?: string;
  publishDate?: string;
  singerName?: string;
  totalNum?: number;
}

interface QqSingerAlbumListRoot {
  comm: QqCommPayload;
  albums: QqSingerAlbumsReq;
}

interface QqSingerAlbumListDataRaw {
  total?: number;
  albumList?: QqSingerAlbumListEntryRaw[];
}

interface QqSingerAlbumListInnerRaw {
  data?: QqSingerAlbumListDataRaw;
}

interface QqSingerAlbumListRespRaw {
  albums?: QqSingerAlbumListInnerRaw;
}

interface QqSearchCommPayload {
  ct: string;
  cv: string;
  uin: string;
}

interface QqDesktopSearchParam {
  grp: number;
  query: string;
  search_type: number;
  page_num: number;
  num_per_page: number;
}

interface QqDesktopSearchReq {
  module: string;
  method: string;
  param: QqDesktopSearchParam;
}

interface QqDesktopSearchRoot {
  comm: QqSearchCommPayload;
  req: QqDesktopSearchReq;
}

interface QqSearchSingerItemRaw {
  singerMID?: string;
  singerName?: string;
  singerPic?: string;
  songNum?: number;
  albumNum?: number;
}

interface QqSearchAlbumItemRaw {
  albumMID?: string;
  albumName?: string;
  singerName?: string;
  singerMID?: string;
  albumPic?: string;
  publicTime?: string;
}

interface QqSearchSingerListBox {
  list?: QqSearchSingerItemRaw[];
}

interface QqSearchAlbumListBox {
  list?: QqSearchAlbumItemRaw[];
}

interface QqSearchSongListBox {
  list?: QqSongRaw[];
}

interface QqSearchBodyRaw {
  singer?: QqSearchSingerListBox;
  album?: QqSearchAlbumListBox;
  song?: QqSearchSongListBox;
  songlist?: QqSearchSonglistBox;
}

interface QqSearchDataRaw {
  body?: QqSearchBodyRaw;
}

interface QqSearchInnerRaw {
  data?: QqSearchDataRaw;
}

interface QqDesktopSearchRespRaw {
  req?: QqSearchInnerRaw;
}

interface QqSingerDetailParam {
  singer_mids: string[];
  ex_singer: number;
  wiki_singer: number;
  group_singer: number;
  pic: number;
  photos: number;
}

interface QqSingerDetailReq {
  module: string;
  method: string;
  param: QqSingerDetailParam;
}

interface QqSingerSongsParam {
  singerMid: string;
  order: number;
  begin: number;
  num: number;
}

interface QqSingerSongsReq {
  module: string;
  method: string;
  param: QqSingerSongsParam;
}

interface QqSingerAlbumsParam {
  singerMid: string;
  begin: number;
  num: number;
  order: number;
}

interface QqSingerAlbumsReq {
  module: string;
  method: string;
  param: QqSingerAlbumsParam;
}

interface QqArtistBundleRoot {
  comm: QqCommPayload;
  detail: QqSingerDetailReq;
  songs: QqSingerSongsReq;
  albums: QqSingerAlbumsReq;
}

interface QqSingerBasicInfoRaw {
  singer_mid?: string;
  name?: string;
}

interface QqSingerExInfoRaw {
  desc?: string;
}

interface QqSingerPicRaw {
  pic?: string;
  big_black?: string;
}

interface QqSingerDetailEntryRaw {
  basic_info?: QqSingerBasicInfoRaw;
  ex_info?: QqSingerExInfoRaw;
  pic?: QqSingerPicRaw;
}

interface QqSingerDetailDataRaw {
  singer_list?: QqSingerDetailEntryRaw[];
}

interface QqSingerDetailInnerRaw {
  data?: QqSingerDetailDataRaw;
}

interface QqSongWrapperRaw {
  songInfo?: QqSongRaw;
}

interface QqSingerSongsDataRaw {
  totalNum?: number;
  songList?: QqSongWrapperRaw[];
}

interface QqSingerSongsInnerRaw {
  data?: QqSingerSongsDataRaw;
}

interface QqSingerAlbumsDataRaw {
  total?: number;
}

interface QqSingerAlbumsInnerRaw {
  data?: QqSingerAlbumsDataRaw;
}

interface QqArtistBundleRespRaw {
  detail?: QqSingerDetailInnerRaw;
  songs?: QqSingerSongsInnerRaw;
  albums?: QqSingerAlbumsInnerRaw;
}

interface QqAlbumInfoParam {
  albumMid: string;
}

interface QqAlbumInfoReq {
  module: string;
  method: string;
  param: QqAlbumInfoParam;
}

interface QqAlbumSongsParam {
  albumMid: string;
  begin: number;
  num: number;
  order: number;
}

interface QqAlbumSongsReq {
  module: string;
  method: string;
  param: QqAlbumSongsParam;
}

interface QqAlbumBundleRoot {
  comm: QqCommPayload;
  albumInfo: QqAlbumInfoReq;
  albumSongs: QqAlbumSongsReq;
}

interface QqAlbumBasicInfoRaw {
  albumMid?: string;
  albumName?: string;
  publishDate?: string;
  desc?: string;
}

interface QqAlbumCompanyRaw {
  name?: string;
}

interface QqAlbumSingerBoxRaw {
  singerList?: QqSingerRaw[];
}

interface QqAlbumInfoDataRaw {
  basicInfo?: QqAlbumBasicInfoRaw;
  company?: QqAlbumCompanyRaw;
  singer?: QqAlbumSingerBoxRaw;
}

interface QqAlbumInfoInnerRaw {
  data?: QqAlbumInfoDataRaw;
}

interface QqAlbumSongsDataRaw {
  totalNum?: number;
  songList?: QqSongWrapperRaw[];
}

interface QqAlbumSongsInnerRaw {
  data?: QqAlbumSongsDataRaw;
}

interface QqAlbumBundleRespRaw {
  albumInfo?: QqAlbumInfoInnerRaw;
  albumSongs?: QqAlbumSongsInnerRaw;
}

function parsePublishDateMs(dateStr: string): number {
  const clean = dateStr.trim();
  if (!clean) {
    return 0;
  }
  const m = /^(\d{4})-(\d{1,2})-(\d{1,2})/.exec(clean);
  if (m) {
    const dt = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
    const ms = dt.getTime();
    return Number.isFinite(ms) ? ms : 0;
  }
  const ms = Date.parse(clean);
  return Number.isFinite(ms) ? ms : 0;
}

function normMatchText(s: string): string {
  return s.toLowerCase().replace(/[\s\-_()（）【】\[\]·・,.，。'"]/g, '');
}

function fieldText(v: string | number | undefined): string {
  return typeof v === 'string' || typeof v === 'number' ? String(v).trim() : '';
}

function cleanHtml(raw: string): string {
  return raw
    .replace(/<br\s*\/?>/gi, ' ')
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

function safeHttps(url: string | undefined): string {
  if (!url) {
    return '';
  }
  const clean = url.trim().replace(/^http:\/\//i, 'https://');
  return clean.startsWith('https://') ? clean : '';
}

function formatInterval(sec: number): string {
  const safe = Math.max(0, Math.floor(sec));
  const m = Math.floor(safe / 60);
  const s = safe % 60;
  return m.toString().padStart(2, '0') + ':' + s.toString().padStart(2, '0');
}

function formatSizeMb(bytes: number | undefined): string {
  if (!bytes || bytes <= 0) {
    return '';
  }
  return (bytes / (1024 * 1024)).toFixed(2) + ' MB';
}

function convertQqSong(raw: QqSongRaw): Song | undefined {
  const mid = fieldText(raw?.mid) || fieldText(raw?.songmid);
  const numId = fieldText(raw?.id);
  const title = cleanHtml(fieldText(raw?.title) || fieldText(raw?.name) || fieldText(raw?.songname));
  if ((!mid && !numId) || !title) {
    return undefined;
  }
  const singers: string[] = [];
  let firstSingerMid = '';
  for (const s of (raw.singer ?? [])) {
    if (!firstSingerMid) {
      const sm = fieldText(s?.mid);
      if (sm) {
        firstSingerMid = sm;
      }
    }
    const n = cleanHtml(fieldText(s?.name));
    if (n) {
      singers.push(n);
    }
  }
  const albMid = fieldText(raw.album?.mid) || fieldText(raw.albummid);
  const albId = fieldText(raw.album?.id) || fieldText(raw.albumid);
  const albName = cleanHtml(fieldText(raw.album?.name) || fieldText(raw.albumname));
  const mediaMid = fieldText(raw.file?.media_mid) || fieldText(raw.strMediaMid) || mid;
  const cover = albMid ? 'https://y.gtimg.cn/music/photo_new/T002R500x500M000' + albMid + '.jpg' : '';
  const sec = Math.max(0, Number(raw.interval ?? 0));
  const quals: LxQualityInfo[] = [];
  const s128 = Number(raw.file?.size_128mp3 ?? raw.size128 ?? 0);
  const s320 = Number(raw.file?.size_320mp3 ?? raw.size320 ?? 0);
  const sFlac = Number(raw.file?.size_flac ?? raw.sizeflac ?? 0);
  const sHires = Number(raw.file?.size_hires ?? 0);
  if (s128 > 0) {
    quals.push({ type: '128k', size: formatSizeMb(s128) });
  }
  if (s320 > 0) {
    quals.push({ type: '320k', size: formatSizeMb(s320) });
  }
  if (sFlac > 0) {
    quals.push({ type: 'flac', size: formatSizeMb(sFlac) });
  }
  if (sHires > 0) {
    quals.push({ type: 'flac24bit', size: formatSizeMb(sHires) });
  }
  if (quals.length === 0) {
    quals.push({ type: '128k' }, { type: '320k' }, { type: 'flac' });
  }
  return {
    id: mid || numId,
    songmid: mid || numId,
    strMediaMid: mediaMid || mid || numId,
    albumMid: albMid,
    title: title,
    artist: singers.join(' / ') || '未知歌手',
    album: albName,
    source: 'tx',
    coverId: albMid,
    lyricId: mid || numId,
    coverUrl: cover,
    artistId: firstSingerMid,
    albumId: albId,
    durationMs: sec * 1000,
    interval: sec > 0 ? formatInterval(sec) : '',
    qualitys: quals
  };
}

export function isQqPlaylistLink(raw: string): boolean {
  const clean = raw.trim().toLowerCase();
  return clean.includes('y.qq.com') || clean.includes('qqmusic') || clean.startsWith('qq:') || clean.startsWith('qqtop:');
}

export function extractQqPlaylistIdSync(raw: string): string {
  const clean = raw.trim();
  if (clean.startsWith('qq:')) {
    const sub = clean.slice(3).trim();
    return /^\d{5,}$/.test(sub) ? sub : '';
  }
  if (/^\d{5,}$/.test(clean)) {
    return clean;
  }
  const patterns: RegExp[] = [
    /\/playlist\/(\d{5,})/i,
    /[?&#](?:id|tid|disstid|dissid)=(\d{5,})/i,
    /taoge\.html[^\d]*(\d{5,})/i
  ];
  for (const re of patterns) {
    const m = re.exec(clean);
    if (m && m[1]) {
      return m[1];
    }
  }
  return '';
}

export class QqMusicService {
  private playlistCache: Map<string, NeteasePlaylist> = new Map();
  private artistCache: Map<string, NeteaseArtistDetail> = new Map();
  private albumCache: Map<string, NeteaseAlbumDetail> = new Map();
  private artistAlbumsCache: Map<string, SearchAlbumItem[]> = new Map();
  private categoryPlaylistCache: Map<string, QqPlaylistPageResult> = new Map();
  private tagGroupsCache: QqTagGroup[] = [];
  private hotSearchCache: HotSearchItem[] = [];
  private allToplistsCache: NeteaseChartItem[] = [];
  private hotPlaylistsCache: NeteasePlaylistSummary[] = [];

  getCachedPlaylist(id: string): NeteasePlaylist | undefined {
    return this.playlistCache.get(id);
  }

  private async httpGet(targetUrl: string, timeoutMs: number = 10000): Promise<string> {
    const client = http.createHttp();
    try {
      const response = await client.request(targetUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs,
        header: {
          'User-Agent': QQ_UA,
          'Referer': QQ_REFERER,
          'Accept': 'application/json, text/plain, */*'
        }
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error('QQ 音乐官方接口响应异常（HTTP ' + response.responseCode + '）');
      }
      return typeof response.result === 'string' ? response.result : '';
    } finally {
      client.destroy();
    }
  }

  private async httpPost(targetUrl: string, body: string, timeoutMs: number = 10000, ua: string = QQ_UA): Promise<string> {
    const client = http.createHttp();
    try {
      const response = await client.request(targetUrl, {
        method: http.RequestMethod.POST,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs,
        header: {
          'User-Agent': ua,
          'Referer': QQ_REFERER,
          'Content-Type': 'application/json;charset=utf-8'
        }
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error('QQ 音乐官方接口响应异常（HTTP ' + response.responseCode + '）');
      }
      return typeof response.result === 'string' ? response.result : '';
    } finally {
      client.destroy();
    }
  }

  private async resolveShortShareUrl(raw: string): Promise<string> {
    const direct = extractQqPlaylistIdSync(raw);
    if (direct) {
      return direct;
    }
    const urlMatch = /https?:\/\/[^\s"'<>]+/i.exec(raw);
    if (!urlMatch) {
      return '';
    }
    const targetUrl = urlMatch[0];
    const client = http.createHttp();
    try {
      const response = await client.request(targetUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 8000,
        header: { 'User-Agent': QQ_UA, 'Referer': QQ_REFERER }
      });
      const hdrJson = JSON.stringify(response.header || {});
      const fromHdr = extractQqPlaylistIdSync(hdrJson);
      if (fromHdr) {
        return fromHdr;
      }
      const bodyText = typeof response.result === 'string' ? response.result : '';
      const fromBody = extractQqPlaylistIdSync(bodyText);
      if (fromBody) {
        return fromBody;
      }
    } catch (_) {
      // Ignore redirect inspection error.
    } finally {
      client.destroy();
    }
    return '';
  }

  async fetchPlaylist(input: string, forceRefresh: boolean = false): Promise<NeteasePlaylist> {
    const dissid = await this.resolveShortShareUrl(input);
    if (!dissid) {
      throw new Error('未能识别 QQ 音乐歌单 ID，请粘贴完整 QQ 音乐歌单分享链接或纯数字 ID。');
    }
    const fullId = 'qq:' + dissid;
    if (!forceRefresh) {
      const cached = this.playlistCache.get(fullId);
      if (cached && cached.songs.length > 0) {
        return cached;
      }
    }
    // Primary Official API: c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg
    try {
      const url = 'https://c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg?type=1&json=1&utf8=1&onlysong=0&new_format=1&disstid=' +
        encodeURIComponent(dissid) + '&format=json&inCharset=utf8&outCharset=utf-8';
      const text = await this.httpGet(url, 12000);
      const parsed = JSON.parse(text) as QqCdInfoRespRaw;
      const cd = parsed?.cdlist && parsed.cdlist.length > 0 ? parsed.cdlist[0] : undefined;
      if (cd && Array.isArray(cd.songlist) && cd.songlist.length > 0) {
        const songs: Song[] = [];
        for (const item of cd.songlist) {
          const s = convertQqSong(item);
          if (s) {
            songs.push(s);
            if (songs.length >= MAX_PLAYLIST_TRACKS) {
              break;
            }
          }
        }
        if (songs.length > 0) {
          const playlist: NeteasePlaylist = {
            id: fullId,
            name: cleanHtml(fieldText(cd.dissname)) || ('QQ 音乐歌单 ' + dissid),
            coverUrl: safeHttps(cd.logo) || (songs[0].coverUrl || ''),
            creator: cleanHtml(fieldText(cd.nickname)) || 'QQ 音乐',
            description: cleanHtml(fieldText(cd.desc)),
            trackCount: Number(cd.songnum ?? songs.length) || songs.length,
            playCount: Number(cd.visitnum ?? 0) || 0,
            updatedAt: Date.now(),
            songs: songs,
            platform: 'qq'
          };
          this.playlistCache.set(fullId, playlist);
          return playlist;
        }
      }
    } catch (_) {
      // Fall through to official musicu.fcg uniform_get_Dissinfo endpoint.
    }

    // Secondary Official API: u.y.qq.com/cgi-bin/musicu.fcg uniform_get_Dissinfo
    const payload: QqDissRootPayload = {
      comm: { ct: 24, cv: 0 },
      diss: {
        module: 'music.srfDissInfo.aiDissInfo',
        method: 'uniform_get_Dissinfo',
        param: {
          disstid: Number(dissid),
          userinfo: 1,
          tag: 1,
          orderlist: 1,
          song_begin: 0,
          song_num: 300,
          onlysonglist: 0
        }
      }
    };
    const text = await this.httpPost('https://u.y.qq.com/cgi-bin/musicu.fcg', JSON.stringify(payload), 12000);
    const parsed = JSON.parse(text) as QqDissRespRaw;
    const d = parsed?.diss?.data;
    const rawList = d?.songlist ?? [];
    const songs: Song[] = [];
    for (const item of rawList) {
      const s = convertQqSong(item);
      if (s) {
        songs.push(s);
      }
    }
    if (songs.length === 0) {
      throw new Error('该 QQ 音乐歌单为空或为私密歌单，请确认已设为公开后重试。');
    }
    const dir = d?.dirinfo;
    const playlist: NeteasePlaylist = {
      id: fullId,
      name: cleanHtml(fieldText(dir?.title)) || ('QQ 音乐歌单 ' + dissid),
      coverUrl: safeHttps(dir?.picurl) || (songs[0].coverUrl || ''),
      creator: cleanHtml(fieldText(dir?.creator?.nick)) || 'QQ 音乐',
      description: cleanHtml(fieldText(dir?.desc)),
      trackCount: Number(dir?.songnum ?? songs.length) || songs.length,
      playCount: Number(dir?.listennum ?? 0) || 0,
      updatedAt: Date.now(),
      songs: songs,
      platform: 'qq'
    };
    this.playlistCache.set(fullId, playlist);
    return playlist;
  }

  async fetchToplistDetail(
    topId: number,
    fallbackTitle: string = '',
    fallbackCover: string = '',
    forceRefresh: boolean = false
  ): Promise<NeteasePlaylist> {
    const fullId = 'qqtop:' + topId;
    if (!forceRefresh) {
      const cached = this.playlistCache.get(fullId);
      if (cached && cached.songs.length > 0 && Date.now() - cached.updatedAt < 10 * 60 * 1000) {
        return cached;
      }
    }
    const payload: QqToplistDetailRoot = {
      comm: { ct: 24, cv: 0 },
      toplist: {
        module: 'musicToplist.ToplistInfoServer',
        method: 'GetDetail',
        param: {
          topId: topId,
          offset: 0,
          num: 100,
          period: ''
        }
      }
    };
    const text = await this.httpPost('https://u.y.qq.com/cgi-bin/musicu.fcg', JSON.stringify(payload), 12000);
    const parsed = JSON.parse(text) as QqToplistDetailRespRaw;
    const rawList = parsed?.toplist?.data?.songInfoList ?? [];
    const info = parsed?.toplist?.data?.data;
    const songs: Song[] = [];
    for (const item of rawList) {
      const s = convertQqSong(item);
      if (s) {
        songs.push(s);
      }
    }
    if (songs.length === 0) {
      throw new Error('暂未获取到 QQ 音乐官方榜单数据。');
    }
    const playlist: NeteasePlaylist = {
      id: fullId,
      name: cleanHtml(fieldText(info?.title)) || fallbackTitle || ('QQ 音乐榜单 ' + topId),
      coverUrl: safeHttps(info?.frontPicUrl) || safeHttps(info?.headPicUrl) || safeHttps(fallbackCover) || (songs[0].coverUrl || ''),
      creator: 'QQ 音乐官方榜',
      description: cleanHtml(fieldText(info?.intro)),
      trackCount: Number(info?.totalNum ?? songs.length) || songs.length,
      playCount: Number(info?.listenNum ?? 0) || 0,
      updatedAt: Date.now(),
      songs: songs,
      platform: 'qq'
    };
    this.playlistCache.set(fullId, playlist);
    return playlist;
  }

  async fetchAllToplists(forceRefresh: boolean = false): Promise<NeteaseChartItem[]> {
    if (!forceRefresh && this.allToplistsCache.length > 0) {
      return this.allToplistsCache;
    }
    const emptyParam: QqEmptyParam = {};
    const payload: QqToplistAllRootPayload = {
      comm: { ct: 24, cv: 0 },
      toplist: {
        module: 'musicToplist.ToplistInfoServer',
        method: 'GetAll',
        param: emptyParam
      }
    };
    const text = await this.httpPost('https://u.y.qq.com/cgi-bin/musicu.fcg', JSON.stringify(payload), 10000);
    const parsed = JSON.parse(text) as QqToplistAllRespRaw;
    const groups = parsed?.toplist?.data?.group ?? [];
    const out: NeteaseChartItem[] = [];
    for (const grp of groups) {
      for (const item of (grp.toplist ?? [])) {
        const topId = Number(item?.topId ?? 0);
        const title = cleanHtml(fieldText(item?.title));
        if (!topId || !title) {
          continue;
        }
        const previews: NeteaseChartTrackPreview[] = [];
        for (const t of (item.song ?? []).slice(0, 3)) {
          const tt = cleanHtml(fieldText(t?.title));
          const ts = cleanHtml(fieldText(t?.singerName));
          if (tt) {
            previews.push({ title: tt, artist: ts });
          }
        }
        out.push({
          id: 'qqtop:' + topId,
          name: title,
          coverUrl: safeHttps(item.frontPicUrl) || safeHttps(item.headPicUrl),
          description: cleanHtml(fieldText(item.intro)),
          updateFrequency: cleanHtml(fieldText(item.updateTips)) || cleanHtml(fieldText(item.period)) || '官方更新',
          playCount: Number(item.listenNum ?? 0) || 0,
          trackCount: Number(item.totalNum ?? 0) || 100,
          toplistType: fieldText(grp.groupName) || 'QQ官方榜',
          tracks: previews
        });
      }
    }
    this.allToplistsCache = out;
    return out;
  }

  async fetchHotPlaylists(limit: number = 18, forceRefresh: boolean = false): Promise<NeteasePlaylistSummary[]> {
    if (!forceRefresh && this.hotPlaylistsCache.length >= limit) {
      return this.hotPlaylistsCache.slice(0, limit);
    }
    const url = 'https://c.y.qq.com/splcloud/fcgi-bin/fcg_get_diss_by_tag.fcg?picmid=1&rnd=0.5&g_tk=5381&loginUin=0&hostUin=0&format=json&inCharset=utf8&outCharset=utf-8&notice=0&platform=yqq.json&needNewCode=0&categoryId=10000000&sortId=5&sin=0&ein=' +
      Math.max(8, limit - 1);
    const text = await this.httpGet(url, 10000);
    const parsed = JSON.parse(text) as QqHotDissRespRaw;
    const rawList = parsed?.data?.list ?? [];
    const out: NeteasePlaylistSummary[] = [];
    for (const item of rawList) {
      const dissid = fieldText(item?.dissid);
      const name = cleanHtml(fieldText(item?.dissname));
      if (!dissid || !name) {
        continue;
      }
      out.push({
        id: 'qq:' + dissid,
        name: name,
        coverUrl: safeHttps(item.imgurl),
        creator: cleanHtml(fieldText(item.creator?.name)) || 'QQ 音乐',
        trackCount: 0,
        playCount: Number(item.listennum ?? 0) || 0,
        subscribed: false
      });
    }
    this.hotPlaylistsCache = out;
    return out;
  }

  private async desktopSearch(query: string, searchType: number, limit: number, page: number = 1): Promise<QqSearchBodyRaw | undefined> {
    const clean = query.trim();
    if (!clean) {
      return undefined;
    }
    const payload: QqDesktopSearchRoot = {
      comm: { ct: '19', cv: '1859', uin: '0' },
      req: {
        module: 'music.search.SearchCgiService',
        method: 'DoSearchForQQMusicDesktop',
        param: {
          grp: 1,
          query: clean,
          search_type: searchType,
          page_num: Math.max(1, page),
          num_per_page: limit
        }
      }
    };
    const text = await this.httpPost('https://u.y.qq.com/cgi-bin/musicu.fcg', JSON.stringify(payload), 10000, QQ_DESKTOP_UA);
    const parsed = JSON.parse(text) as QqDesktopSearchRespRaw;
    return parsed?.req?.data?.body;
  }

  async fetchHotSearch(forceRefresh: boolean = false): Promise<HotSearchItem[]> {
    if (!forceRefresh && this.hotSearchCache.length > 0) {
      return this.hotSearchCache;
    }
    const payload: QqHotkeyRoot = {
      comm: { ct: 24, cv: 0 },
      hotkey: {
        module: 'music.musicsearch.HotkeyService',
        method: 'GetHotkeyForQQMusicMobile',
        param: { searchid: '', remoteplace: 'txt.mqq.all' }
      }
    };
    const text = await this.httpPost('https://u.y.qq.com/cgi-bin/musicu.fcg', JSON.stringify(payload), 10000);
    const parsed = JSON.parse(text) as QqHotkeyRespRaw;
    const vec = parsed?.hotkey?.data?.vec_hotkey ?? [];
    const out: HotSearchItem[] = [];
    for (const item of vec) {
      const title = cleanHtml(fieldText(item?.title));
      const query = cleanHtml(fieldText(item?.query)) || title;
      if (!title) {
        continue;
      }
      const desc = cleanHtml(fieldText(item?.description));
      const badge = desc.includes('新') ? '新' : (desc.includes('热') ? '热' : '');
      out.push({ word: title, query: query, badge: badge });
    }
    if (out.length > 0) {
      this.hotSearchCache = out;
    }
    return out;
  }

  async fetchPlaylistTagGroups(): Promise<QqTagGroup[]> {
    if (this.tagGroupsCache.length > 0) {
      return this.tagGroupsCache;
    }
    try {
      const text = await this.httpGet(
        'https://c.y.qq.com/splcloud/fcgi-bin/fcg_get_diss_tag_conf.fcg?format=json&inCharset=utf8&outCharset=utf-8',
        10000
      );
      const parsed = JSON.parse(text) as QqTagConfRespRaw;
      const groups = parsed?.data?.categories ?? [];
      const out: QqTagGroup[] = [];
      for (const g of groups) {
        const gName = cleanHtml(fieldText(g?.categoryGroupName));
        if (!gName || gName === '热门') {
          continue;
        }
        const items: QqTagItem[] = [];
        for (const it of (g.items ?? [])) {
          const cid = Number(it?.categoryId ?? 0);
          const cname = cleanHtml(fieldText(it?.categoryName));
          if (cid > 0 && cname) {
            items.push({ id: cid, name: cname });
          }
        }
        if (items.length > 0) {
          out.push({ name: gName, items: items });
        }
      }
      if (out.length > 0) {
        this.tagGroupsCache = out;
        return out;
      }
    } catch (_) {
      // Fall back to default official QQ tag groups.
    }
    return DEFAULT_QQ_TAG_GROUPS;
  }

  getCachedCategoryPlaylists(categoryId: number, sortId: number): QqPlaylistPageResult | undefined {
    return this.categoryPlaylistCache.get(categoryId + ':' + sortId);
  }

  async fetchPlaylistsByCategory(
    categoryId: number = 10000000,
    sortId: number = 5,
    offset: number = 0,
    limit: number = 24
  ): Promise<QqPlaylistPageResult> {
    const sin = Math.max(0, offset);
    const ein = sin + Math.max(8, limit) - 1;
    const url = 'https://c.y.qq.com/splcloud/fcgi-bin/fcg_get_diss_by_tag.fcg?picmid=1&rnd=0.5&g_tk=5381&loginUin=0&hostUin=0&format=json&inCharset=utf8&outCharset=utf-8&notice=0&platform=yqq.json&needNewCode=0&categoryId=' +
      categoryId + '&sortId=' + sortId + '&sin=' + sin + '&ein=' + ein;
    const text = await this.httpGet(url, 10000);
    const parsed = JSON.parse(text) as QqHotDissRespRaw;
    const rawList = parsed?.data?.list ?? [];
    const total = Number(parsed?.data?.sum ?? rawList.length) || rawList.length;
    const out: NeteasePlaylistSummary[] = [];
    for (const item of rawList) {
      const dissid = fieldText(item?.dissid);
      const name = cleanHtml(fieldText(item?.dissname));
      if (!dissid || !name) {
        continue;
      }
      out.push({
        id: 'qq:' + dissid,
        name: name,
        coverUrl: safeHttps(item.imgurl),
        creator: cleanHtml(fieldText(item.creator?.name)) || 'QQ 音乐',
        trackCount: 0,
        playCount: Number(item.listennum ?? 0) || 0,
        subscribed: false
      });
    }
    const res: QqPlaylistPageResult = {
      playlists: out,
      total: total,
      hasMore: sin + out.length < total && out.length > 0
    };
    if (sin === 0 && out.length > 0) {
      this.categoryPlaylistCache.set(categoryId + ':' + sortId, res);
    }
    return res;
  }

  async searchArtists(keyword: string, page: number = 1, limit: number = 20): Promise<SearchArtistItem[]> {
    const body = await this.desktopSearch(keyword, 1, limit, page);
    const list = body?.singer?.list ?? [];
    const out: SearchArtistItem[] = [];
    for (const item of list) {
      const mid = fieldText(item?.singerMID);
      const name = cleanHtml(fieldText(item?.singerName));
      if (!mid || !name) {
        continue;
      }
      const pic = safeHttps(item.singerPic) || ('https://y.gtimg.cn/music/photo_new/T001R300x300M000' + mid + '.jpg');
      out.push({
        id: mid,
        name: name,
        avatarUrl: pic.replace('R150x150', 'R300x300'),
        musicSize: Number(item.songNum ?? 0) || 0,
        albumSize: Number(item.albumNum ?? 0) || 0,
        platform: 'tx'
      });
    }
    return out;
  }

  async searchAlbums(keyword: string, page: number = 1, limit: number = 20): Promise<SearchAlbumItem[]> {
    const body = await this.desktopSearch(keyword, 2, limit, page);
    const list = body?.album?.list ?? [];
    const out: SearchAlbumItem[] = [];
    for (const item of list) {
      const mid = fieldText(item?.albumMID);
      const name = cleanHtml(fieldText(item?.albumName));
      if (!mid || !name) {
        continue;
      }
      const rawDate = fieldText(item.publicTime);
      const pubMs = parsePublishDateMs(rawDate);
      out.push({
        id: mid,
        name: name,
        artist: cleanHtml(fieldText(item.singerName)),
        artistId: fieldText(item.singerMID),
        coverUrl: 'https://y.gtimg.cn/music/photo_new/T002R300x300M000' + mid + '.jpg',
        publishTime: pubMs,
        publishDate: formatSlashDate(pubMs, rawDate),
        songCount: 0,
        platform: 'tx'
      });
    }
    return out;
  }

  async searchPlaylists(keyword: string, page: number = 1, limit: number = 20): Promise<NeteasePlaylistSummary[]> {
    const body = await this.desktopSearch(keyword, 3, limit, page);
    const list = body?.songlist?.list ?? [];
    const out: NeteasePlaylistSummary[] = [];
    for (const item of list) {
      const dissid = fieldText(item?.dissid);
      const name = cleanHtml(fieldText(item?.dissname));
      if (!dissid || !name) {
        continue;
      }
      out.push({
        id: 'qq:' + dissid,
        name: name,
        coverUrl: safeHttps(item.imgurl),
        creator: cleanHtml(fieldText(item.creator?.name)) || 'QQ 音乐',
        trackCount: Number(item.song_count ?? 0) || 0,
        playCount: Number(item.listennum ?? 0) || 0,
        subscribed: false
      });
    }
    return out;
  }

  async fetchArtistLatestAlbums(singerMid: string, limit: number = 3): Promise<SearchAlbumItem[]> {
    const cleanMid = singerMid.trim();
    if (!cleanMid) {
      return [];
    }
    const cached = this.artistAlbumsCache.get(cleanMid);
    if (cached && cached.length > 0) {
      return cached.slice(0, limit);
    }
    const payload: QqSingerAlbumListRoot = {
      comm: { ct: 24, cv: 0 },
      albums: {
        module: 'music.musichallAlbum.AlbumListServer',
        method: 'GetAlbumList',
        param: {
          singerMid: cleanMid,
          begin: 0,
          num: Math.max(3, limit),
          order: 0
        }
      }
    };
    const text = await this.httpPost('https://u.y.qq.com/cgi-bin/musicu.fcg', JSON.stringify(payload), 10000);
    const parsed = JSON.parse(text) as QqSingerAlbumListRespRaw;
    const rawList = parsed?.albums?.data?.albumList ?? [];
    const out: SearchAlbumItem[] = [];
    for (const item of rawList) {
      const mid = fieldText(item?.albumMid);
      const name = cleanHtml(fieldText(item?.albumName));
      if (!mid || !name) {
        continue;
      }
      const rawDate = fieldText(item.publishDate);
      const pubMs = parsePublishDateMs(rawDate);
      out.push({
        id: mid,
        name: name,
        artist: cleanHtml(fieldText(item.singerName)),
        artistId: cleanMid,
        coverUrl: 'https://y.gtimg.cn/music/photo_new/T002R300x300M000' + mid + '.jpg',
        publishTime: pubMs,
        publishDate: formatSlashDate(pubMs, rawDate),
        songCount: Number(item.totalNum ?? 0) || 0,
        platform: 'tx'
      });
    }
    if (out.length > 0) {
      this.artistAlbumsCache.set(cleanMid, out);
    }
    return out.slice(0, limit);
  }

  async searchArtistMid(artistName: string, songTitleHint: string = ''): Promise<string> {
    const cleanName = artistName.trim();
    if (!cleanName) {
      return '';
    }
    const targetNorm = normMatchText(cleanName);
    // 1. Direct official QQ Music Singer Search (search_type = 1)
    try {
      const body = await this.desktopSearch(cleanName, 1, 6);
      const list = body?.singer?.list ?? [];
      if (list.length > 0) {
        const exact = list.find((s) => {
          const sn = normMatchText(cleanHtml(fieldText(s?.singerName)));
          return sn === targetNorm || (targetNorm.length >= 2 && sn.includes(targetNorm));
        });
        const best = exact ?? list[0];
        const mid = fieldText(best?.singerMID);
        if (mid) {
          return mid;
        }
      }
    } catch (_) {
      // Fall through to song-based singer matching (handles stage names like 罗言 -> 罗言RollFlash).
    }

    // 2. Fallback official QQ Music Song Search (search_type = 0)
    const queries: string[] = songTitleHint.trim()
      ? [songTitleHint.trim() + ' ' + cleanName, cleanName]
      : [cleanName];
    for (const q of queries) {
      try {
        const body = await this.desktopSearch(q, 0, 8);
        const songs = body?.song?.list ?? [];
        for (const item of songs) {
          for (const sg of (item.singer ?? [])) {
            const sgName = normMatchText(cleanHtml(fieldText(sg?.name)));
            const sgMid = fieldText(sg?.mid);
            if (sgMid && targetNorm.length > 0 && (sgName === targetNorm || sgName.includes(targetNorm) || targetNorm.includes(sgName))) {
              return sgMid;
            }
          }
        }
        const firstMid = fieldText(songs[0]?.singer?.[0]?.mid);
        if (firstMid) {
          return firstMid;
        }
      } catch (_) {
        // Try next query.
      }
    }
    return '';
  }

  async searchAlbumMid(albumName: string, artistHint: string = '', songTitleHint: string = ''): Promise<string> {
    const cleanAlbum = albumName.trim();
    if (!cleanAlbum) {
      return '';
    }
    const albNorm = normMatchText(cleanAlbum);
    const artNorm = normMatchText(artistHint);
    // 1. Direct official QQ Music Album Search (search_type = 2)
    try {
      const body = await this.desktopSearch(cleanAlbum + (artistHint.trim() ? ' ' + artistHint.trim() : ''), 2, 8);
      let list = body?.album?.list ?? [];
      if (list.length === 0 && artistHint.trim()) {
        const bodyOnly = await this.desktopSearch(cleanAlbum, 2, 8);
        list = bodyOnly?.album?.list ?? [];
      }
      if (list.length > 0) {
        const exact = list.find((a) => {
          const an = normMatchText(cleanHtml(fieldText(a?.albumName)));
          const sn = normMatchText(cleanHtml(fieldText(a?.singerName)));
          const albMatch = an === albNorm || (albNorm.length >= 2 && an.includes(albNorm));
          const artMatch = !artNorm || sn.includes(artNorm) || artNorm.includes(sn);
          return albMatch && artMatch;
        });
        const best = exact ?? list[0];
        const mid = fieldText(best?.albumMID);
        if (mid) {
          return mid;
        }
      }
    } catch (_) {
      // Fall through to song search.
    }

    // 2. Fallback official QQ Music Song Search (search_type = 0)
    const fallbackQuery = (songTitleHint.trim() || cleanAlbum) + (artistHint.trim() ? ' ' + artistHint.trim() : '');
    try {
      const body = await this.desktopSearch(fallbackQuery, 0, 8);
      const songs = body?.song?.list ?? [];
      for (const item of songs) {
        const mid = fieldText(item?.album?.mid);
        const an = normMatchText(cleanHtml(fieldText(item?.album?.name)));
        if (mid && albNorm.length >= 2 && (an === albNorm || an.includes(albNorm))) {
          return mid;
        }
      }
      const firstAlbMid = fieldText(songs[0]?.album?.mid);
      if (firstAlbMid) {
        return firstAlbMid;
      }
    } catch (_) {
      // Ignore fallback error.
    }
    return '';
  }

  async fetchArtistDetail(singerMid: string): Promise<NeteaseArtistDetail> {
    const cleanMid = singerMid.trim();
    if (!cleanMid) {
      throw new Error('缺少 QQ 音乐艺人标识');
    }
    const cached = this.artistCache.get(cleanMid);
    if (cached && cached.hotSongs.length > 0) {
      return cached;
    }
    const payload: QqArtistBundleRoot = {
      comm: { ct: 24, cv: 0 },
      detail: {
        module: 'music.musichallSinger.SingerInfoInter',
        method: 'GetSingerDetail',
        param: {
          singer_mids: [cleanMid],
          ex_singer: 1,
          wiki_singer: 1,
          group_singer: 0,
          pic: 1,
          photos: 0
        }
      },
      songs: {
        module: 'music.musichallSong.SongListInter',
        method: 'GetSingerSongList',
        param: {
          singerMid: cleanMid,
          order: 1,
          begin: 0,
          num: 50
        }
      },
      albums: {
        module: 'music.musichallAlbum.AlbumListServer',
        method: 'GetAlbumList',
        param: {
          singerMid: cleanMid,
          begin: 0,
          num: 1,
          order: 0
        }
      }
    };
    const text = await this.httpPost('https://u.y.qq.com/cgi-bin/musicu.fcg', JSON.stringify(payload), 12000);
    const parsed = JSON.parse(text) as QqArtistBundleRespRaw;
    const entry = parsed?.detail?.data?.singer_list?.[0];
    const songWrappers = parsed?.songs?.data?.songList ?? [];
    const hotSongs: Song[] = [];
    for (const w of songWrappers) {
      if (w?.songInfo) {
        const s = convertQqSong(w.songInfo);
        if (s) {
          hotSongs.push(s);
        }
      }
    }
    const rawPic = safeHttps(entry?.pic?.pic) ||
      ('https://y.gtimg.cn/music/photo_new/T001R500x500M000' + cleanMid + '.jpg');
    const hdPic = rawPic.replace('R300x300', 'R500x500').replace('R150x150', 'R500x500');
    const result: NeteaseArtistDetail = {
      id: cleanMid,
      name: cleanHtml(fieldText(entry?.basic_info?.name)) || (hotSongs[0]?.artist.split('/')[0].trim() ?? '艺人主页'),
      avatarUrl: hdPic,
      briefDesc: cleanHtml(fieldText(entry?.ex_info?.desc)),
      musicSize: Number(parsed?.songs?.data?.totalNum ?? hotSongs.length) || hotSongs.length,
      albumSize: Number(parsed?.albums?.data?.total ?? 0) || 0,
      hotSongs: hotSongs
    };
    this.artistCache.set(cleanMid, result);
    return result;
  }

  async fetchAlbumDetail(albumMid: string): Promise<NeteaseAlbumDetail> {
    const cleanMid = albumMid.trim();
    if (!cleanMid) {
      throw new Error('缺少 QQ 音乐专辑标识');
    }
    const cached = this.albumCache.get(cleanMid);
    if (cached && cached.songs.length > 0) {
      return cached;
    }
    const payload: QqAlbumBundleRoot = {
      comm: { ct: 24, cv: 0 },
      albumInfo: {
        module: 'music.musichallAlbum.AlbumInfoServer',
        method: 'GetAlbumDetail',
        param: { albumMid: cleanMid }
      },
      albumSongs: {
        module: 'music.musichallAlbum.AlbumSongList',
        method: 'GetAlbumSongList',
        param: {
          albumMid: cleanMid,
          begin: 0,
          num: 100,
          order: 2
        }
      }
    };
    const text = await this.httpPost('https://u.y.qq.com/cgi-bin/musicu.fcg', JSON.stringify(payload), 12000);
    const parsed = JSON.parse(text) as QqAlbumBundleRespRaw;
    const basic = parsed?.albumInfo?.data?.basicInfo;
    const companyName = cleanHtml(fieldText(parsed?.albumInfo?.data?.company?.name));
    const singers = parsed?.albumInfo?.data?.singer?.singerList ?? [];
    const artistNames: string[] = [];
    let firstArtistMid = '';
    for (const s of singers) {
      if (!firstArtistMid) {
        const sm = fieldText(s?.mid);
        if (sm) {
          firstArtistMid = sm;
        }
      }
      const n = cleanHtml(fieldText(s?.name));
      if (n) {
        artistNames.push(n);
      }
    }
    const songWrappers = parsed?.albumSongs?.data?.songList ?? [];
    const songs: Song[] = [];
    for (const w of songWrappers) {
      if (w?.songInfo) {
        const s = convertQqSong(w.songInfo);
        if (s) {
          songs.push(s);
        }
      }
    }
    const cover = 'https://y.gtimg.cn/music/photo_new/T002R500x500M000' + cleanMid + '.jpg';
    const result: NeteaseAlbumDetail = {
      id: cleanMid,
      name: cleanHtml(fieldText(basic?.albumName)) || (songs[0]?.album || '专辑详情'),
      artist: artistNames.join(' / ') || (songs[0]?.artist || ''),
      artistId: firstArtistMid,
      coverUrl: cover,
      company: companyName,
      publishTime: parsePublishDateMs(fieldText(basic?.publishDate)),
      description: cleanHtml(fieldText(basic?.desc)),
      songs: songs
    };
    this.albumCache.set(cleanMid, result);
    return result;
  }
}
