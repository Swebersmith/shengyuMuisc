import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { LyricLine, parseLyrics } from './Lyrics';
import {
  DEFAULT_STYLE_GROUPS,
  formatSlashDate,
  HotSearchItem,
  NeteaseAlbumDetail,
  NeteaseArtistDetail,
  NeteaseChartItem,
  NeteaseChartTrackPreview,
  NeteasePlaylist,
  NeteasePlaylistSummary,
  NeteaseStyleGroup,
  resizeNeteaseCover,
  SearchAlbumItem,
  SearchArtistItem,
  Song
} from './Songs';

const NETEASE_UA =
  'Mozilla/5.0 (Linux; Android 14; HarmonyOS) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';
const NETEASE_REFERER = 'https://music.163.com/';
const MAX_FETCH_TRACKS = 500;
const DETAIL_BATCH_SIZE = 80;
const LYRIC_CACHE_MAX = 96;

interface NeteaseArtistRaw {
  id?: string | number;
  name?: string;
  picUrl?: string;
  img1v1Url?: string;
  briefDesc?: string;
  musicSize?: number;
  albumSize?: number;
}

interface NeteaseAlbumRaw {
  id?: string | number;
  name?: string;
  picUrl?: string;
  pic_str?: string;
  pic?: string | number;
  company?: string;
  publishTime?: number;
  size?: number;
  description?: string;
  artist?: NeteaseArtistRaw;
}

interface NeteaseHotEntryRaw {
  first?: string;
  iconType?: number;
}

interface NeteaseHotResultRaw {
  hots?: NeteaseHotEntryRaw[];
}

interface NeteaseHotResponse {
  code?: number;
  result?: NeteaseHotResultRaw;
}

interface NeteaseArtistAlbumsResponse {
  code?: number;
  hotAlbums?: NeteaseAlbumRaw[];
}

interface NeteaseSearchPlaylistResultRaw {
  playlists?: NeteasePlaylistRaw[];
}

interface NeteaseSearchPlaylistResponse {
  code?: number;
  result?: NeteaseSearchPlaylistResultRaw;
}

interface NeteaseArtistDetailResponse {
  code?: number;
  artist?: NeteaseArtistRaw;
  hotSongs?: NeteaseTrackRaw[];
}

interface NeteaseAlbumDetailResponse {
  code?: number;
  album?: NeteaseAlbumRaw;
  songs?: NeteaseTrackRaw[];
}

interface NeteaseEntitySearchResultRaw {
  artists?: NeteaseArtistRaw[];
  albums?: NeteaseAlbumRaw[];
}

interface NeteaseEntitySearchResponse {
  code?: number;
  result?: NeteaseEntitySearchResultRaw;
}

export interface ResolvedSongEntityIds {
  artistId: string;
  albumId: string;
}

interface NeteaseTrackRaw {
  id?: string | number;
  name?: string;
  ar?: NeteaseArtistRaw[];
  artists?: NeteaseArtistRaw[];
  al?: NeteaseAlbumRaw;
  album?: NeteaseAlbumRaw;
}

interface NeteaseTrackIdRaw {
  id?: string | number;
}

interface NeteaseCreatorRaw {
  nickname?: string;
}

interface NeteasePlaylistRaw {
  id?: string | number;
  name?: string;
  coverImgUrl?: string;
  description?: string;
  trackCount?: number;
  playCount?: number;
  subscribed?: boolean;
  creator?: NeteaseCreatorRaw;
  tracks?: NeteaseTrackRaw[];
  trackIds?: NeteaseTrackIdRaw[];
}

interface NeteasePlaylistDetailResponse {
  code?: number;
  playlist?: NeteasePlaylistRaw;
  result?: NeteasePlaylistRaw;
}

interface NeteaseSongDetailResponse {
  code?: number;
  songs?: NeteaseTrackRaw[];
}

interface NeteaseUserPlaylistsResponse {
  code?: number;
  playlist?: NeteasePlaylistRaw[];
}

interface NeteaseSearchResultRaw {
  songs?: NeteaseTrackRaw[];
}

interface NeteaseSearchResponse {
  code?: number;
  result?: NeteaseSearchResultRaw;
}

interface NeteaseLyricBlockRaw {
  lyric?: string;
}

interface NeteaseLyricResponse {
  code?: number;
  lrc?: NeteaseLyricBlockRaw;
  tlyric?: NeteaseLyricBlockRaw;
}

interface NeteaseChartTrackRaw {
  first?: string;
  second?: string;
}

interface NeteaseToplistItemRaw {
  id?: string | number;
  name?: string;
  coverImgUrl?: string;
  description?: string;
  updateFrequency?: string;
  playCount?: number;
  trackCount?: number;
  ToplistType?: string;
  tracks?: NeteaseChartTrackRaw[];
}

interface NeteaseToplistResponse {
  code?: number;
  list?: NeteaseToplistItemRaw[];
}

interface NeteaseCatSubRaw {
  name?: string;
  category?: number;
  hot?: boolean;
}

interface NeteaseCatResponse {
  code?: number;
  categories?: Record<string, string>;
  sub?: NeteaseCatSubRaw[];
}

interface NeteaseSquarePlaylistRaw {
  id?: string | number;
  name?: string;
  coverImgUrl?: string;
  picUrl?: string;
  trackCount?: number;
  playCount?: number;
  tags?: string[];
  copywriter?: string;
  creator?: NeteaseCreatorRaw;
}

interface NeteaseSquareListResponse {
  code?: number;
  playlists?: NeteaseSquarePlaylistRaw[];
  result?: NeteaseSquarePlaylistRaw[];
  more?: boolean;
  lasttime?: number;
}

export interface NeteaseSquarePageResult {
  playlists: NeteasePlaylistSummary[];
  hasMore: boolean;
  lastTime: number;
}

interface NeteaseSimiSongResponse {
  code?: number;
  songs?: NeteaseTrackRaw[];
}

interface NeteaseRadioResponse {
  code?: number;
  data?: NeteaseTrackRaw[];
}

interface NeteasePersonalizedNewSongItemRaw {
  id?: string | number;
  name?: string;
  picUrl?: string;
  song?: NeteaseTrackRaw;
}

interface NeteasePersonalizedNewSongResponse {
  code?: number;
  result?: NeteasePersonalizedNewSongItemRaw[];
}

export interface DailyRecommendResult {
  dateKey: string;
  subtitle: string;
  songs: Song[];
}

interface SongIdParam {
  id: number;
}

function asText(value: string | number | undefined): string {
  return typeof value === 'string' || typeof value === 'number' ? String(value).trim() : '';
}

function toSong(track: NeteaseTrackRaw): Song | undefined {
  const id = asText(track.id);
  const title = asText(track.name);
  if (!id || !title) {
    return undefined;
  }
  const artistList = track.ar ?? track.artists ?? [];
  const artist = artistList.map((item) => asText(item?.name)).filter((name) => name.length > 0).join(' / ') || '未知歌手';
  const artistId = artistList.length > 0 ? asText(artistList[0]?.id) : '';
  const albumObj = track.al ?? track.album;
  const album = asText(albumObj?.name);
  const albumId = asText(albumObj?.id);
  const picId = asText(albumObj?.pic_str) || asText(albumObj?.pic);
  const coverUrl = resizeNeteaseCover(albumObj?.picUrl, 400);
  return {
    id: id,
    title: title,
    artist: artist,
    album: album,
    source: 'netease',
    coverId: picId,
    lyricId: id,
    coverUrl: coverUrl,
    artistId: artistId,
    albumId: albumId
  };
}

export function extractPlaylistId(raw: string): string {
  const input = raw.trim();
  if (!input) {
    return '';
  }
  if (/^\d{4,16}$/.test(input)) {
    return input;
  }
  const byParam = /[?&]id=(\d{4,16})/i.exec(input);
  if (byParam) {
    return byParam[1];
  }
  const byPath = /playlist\/(\d{4,16})/i.exec(input);
  if (byPath) {
    return byPath[1];
  }
  return '';
}

export function extractUserUid(raw: string): string {
  const input = raw.trim();
  if (!input) {
    return '';
  }
  if (/^\d{1,16}$/.test(input)) {
    return input;
  }
  const byParam = /[?&](?:id|uid)=(\d{1,16})/i.exec(input);
  if (byParam) {
    return byParam[1];
  }
  const byPath = /user\/(?:home\/)?(\d{1,16})/i.exec(input);
  if (byPath) {
    return byPath[1];
  }
  return '';
}

function extractShortLink(raw: string): string {
  const match = /https?:\/\/163cn\.tv\/[A-Za-z0-9_-]+/i.exec(raw);
  return match ? match[0] : '';
}

export class NeteasePlaylistService {
  private lyricCache: Map<string, LyricLine[]> = new Map();
  private chartsCache: NeteaseChartItem[] = [];
  private chartsFetchedAt: number = 0;
  private stylesCache: NeteaseStyleGroup[] = [];
  private playlistDetailCache: Map<string, NeteasePlaylist> = new Map();
  private squareCache: Map<string, NeteaseSquarePageResult> = new Map();
  private hqCache: Map<string, NeteaseSquarePageResult> = new Map();
  private artistCache: Map<string, NeteaseArtistDetail> = new Map();
  private albumCache: Map<string, NeteaseAlbumDetail> = new Map();
  private artistAlbumsCache: Map<string, SearchAlbumItem[]> = new Map();
  private hotSearchCache: HotSearchItem[] = [];
  private simiCache: Map<string, Song[]> = new Map();
  private dailyCache?: DailyRecommendResult;
  private dailyRefreshSalt: number = 0;

  private async requestText(targetUrl: string, cookie: string = ''): Promise<string> {
    const client = http.createHttp();
    try {
      let response: http.HttpResponse;
      const reqHeaders: Record<string, string> = {
        'User-Agent': NETEASE_UA,
        'Referer': NETEASE_REFERER,
        'Accept': 'application/json'
      };
      if (cookie.trim()) {
        reqHeaders['Cookie'] = cookie.trim();
      }
      try {
        response = await client.request(targetUrl, {
          method: http.RequestMethod.GET,
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 8000,
          readTimeout: 12000,
          header: reqHeaders
        });
      } catch (error) {
        const code = (error as BusinessError).code;
        throw new Error('暂时无法连接网易云音乐' + (code ? '（' + code + '）' : '') + '，请检查网络。');
      }
      if (response.responseCode !== 200) {
        throw new Error('网易云音乐返回异常（HTTP ' + response.responseCode + '）。');
      }
      const body = typeof response.result === 'string' ? response.result.trim() : '';
      if (!body.startsWith('{') && !body.startsWith('[')) {
        throw new Error('网易云接口返回格式异常，请稍后重试。');
      }
      return body;
    } finally {
      client.destroy();
    }
  }

  async searchSongs(keyword: string, page: number, pageSize: number): Promise<Song[]> {
    const offset = Math.max(0, (page - 1) * pageSize);
    const body = await this.requestText(
      'https://music.163.com/api/cloudsearch/pc?s=' + encodeURIComponent(keyword) +
        '&type=1&limit=' + pageSize + '&offset=' + offset
    );
    const parsed = JSON.parse(body) as NeteaseSearchResponse;
    const rawList = parsed.result?.songs;
    if (!Array.isArray(rawList)) {
      return [];
    }
    const songs: Song[] = [];
    for (const item of rawList) {
      const song = toSong(item);
      if (song) {
        songs.push(song);
      }
    }
    return songs;
  }

  async fetchLyrics(songId: string): Promise<LyricLine[]> {
    const id = songId.trim();
    if (!id) {
      return [];
    }
    const cached = this.lyricCache.get(id);
    if (cached !== undefined) {
      return cached;
    }
    const body = await this.requestText(
      'https://music.163.com/api/song/lyric?id=' + encodeURIComponent(id) + '&lv=1&tv=1'
    );
    const parsed = JSON.parse(body) as NeteaseLyricResponse;
    const lines = parseLyrics(asText(parsed.lrc?.lyric), asText(parsed.tlyric?.lyric));
    if (this.lyricCache.size >= LYRIC_CACHE_MAX) {
      for (const oldest of this.lyricCache.keys()) {
        this.lyricCache.delete(oldest);
        break;
      }
    }
    this.lyricCache.set(id, lines);
    return lines;
  }

  async resolvePlaylistId(raw: string): Promise<string> {
    const direct = extractPlaylistId(raw);
    if (direct) {
      return direct;
    }
    const shortUrl = extractShortLink(raw);
    if (!shortUrl) {
      return '';
    }
    const client = http.createHttp();
    try {
      const response = await client.request(shortUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 10000,
        header: { 'User-Agent': NETEASE_UA }
      });
      const headerObj = response.header as Record<string, string>;
      const location = headerObj?.['location'] ?? headerObj?.['Location'] ?? '';
      const fromLocation = extractPlaylistId(location);
      if (fromLocation) {
        return fromLocation;
      }
      const html = typeof response.result === 'string' ? response.result : '';
      return extractPlaylistId(html);
    } catch (_) {
      return '';
    } finally {
      client.destroy();
    }
  }

  async fetchPlaylist(rawInput: string, cookie: string = '', allowEmpty: boolean = false): Promise<NeteasePlaylist> {
    const playlistId = await this.resolvePlaylistId(rawInput);
    if (!playlistId) {
      throw new Error('未能识别网易云歌单 ID，请粘贴歌单分享链接或纯数字 ID。');
    }
    const body = await this.requestText(
      'https://music.163.com/api/v6/playlist/detail?id=' + encodeURIComponent(playlistId) + '&n=1000',
      cookie
    );
    const parsed = JSON.parse(body) as NeteasePlaylistDetailResponse;
    const rawPlaylist = parsed.playlist ?? parsed.result;
    if (!rawPlaylist || !asText(rawPlaylist.name)) {
      throw new Error('未找到该网易云歌单，请确认歌单权限或重新登录。');
    }

    const songs: Song[] = [];
    const seen = new Set<string>();
    const initialTracks = Array.isArray(rawPlaylist.tracks) ? rawPlaylist.tracks : [];
    for (const item of initialTracks) {
      const song = toSong(item);
      if (song && !seen.has(song.id)) {
        seen.add(song.id);
        songs.push(song);
      }
    }

    const allTrackIds = Array.isArray(rawPlaylist.trackIds) ? rawPlaylist.trackIds : [];
    if (allTrackIds.length > songs.length && songs.length < MAX_FETCH_TRACKS) {
      const missingIds: number[] = [];
      for (const item of allTrackIds) {
        const idStr = asText(item?.id);
        const numericId = Number(idStr);
        if (idStr && !seen.has(idStr) && Number.isFinite(numericId) && numericId > 0) {
          missingIds.push(numericId);
          if (songs.length + missingIds.length >= MAX_FETCH_TRACKS) {
            break;
          }
        }
      }
      for (let start = 0; start < missingIds.length; start += DETAIL_BATCH_SIZE) {
        const batch = missingIds.slice(start, start + DETAIL_BATCH_SIZE);
        try {
          const extraSongs = await this.fetchTrackDetails(batch);
          for (const song of extraSongs) {
            if (!seen.has(song.id)) {
              seen.add(song.id);
              songs.push(song);
            }
          }
        } catch (_) {
          break;
        }
      }
    }

    if (songs.length === 0 && !allowEmpty) {
      throw new Error('该歌单暂无可读取的歌曲，请确认歌单非私密状态。');
    }

    const result: NeteasePlaylist = {
      id: asText(rawPlaylist.id) || playlistId,
      name: asText(rawPlaylist.name),
      coverUrl: resizeNeteaseCover(rawPlaylist.coverImgUrl, 500) || (songs[0]?.coverUrl ?? ''),
      creator: asText(rawPlaylist.creator?.nickname) || '网易云音乐',
      description: asText(rawPlaylist.description),
      trackCount: Number(rawPlaylist.trackCount) || songs.length,
      playCount: Number(rawPlaylist.playCount) || 0,
      updatedAt: Date.now(),
      songs: songs
    };
    this.playlistDetailCache.set(result.id, result);
    return result;
  }

  async resolveTrackId(title: string, artist: string): Promise<string> {
    return this.searchNeteaseTrackId(title, artist);
  }

  getCachedPlaylist(id: string): NeteasePlaylist | undefined {
    return this.playlistDetailCache.get(id);
  }

  async fetchAllCharts(forceRefresh: boolean = false): Promise<NeteaseChartItem[]> {
    if (!forceRefresh && this.chartsCache.length > 0 && Date.now() - this.chartsFetchedAt < 10 * 60 * 1000) {
      return this.chartsCache;
    }
    const body = await this.requestText('https://music.163.com/api/toplist/detail');
    const parsed = JSON.parse(body) as NeteaseToplistResponse;
    const rawList = Array.isArray(parsed.list) ? parsed.list : [];
    const charts: NeteaseChartItem[] = [];
    for (const item of rawList) {
      const id = asText(item?.id);
      const name = asText(item?.name);
      if (!id || !name) {
        continue;
      }
      const tracks: NeteaseChartTrackPreview[] = [];
      if (Array.isArray(item.tracks)) {
        for (const t of item.tracks) {
          const title = asText(t?.first);
          const artist = asText(t?.second);
          if (title) {
            tracks.push({ title: title, artist: artist });
          }
        }
      }
      charts.push({
        id: id,
        name: name,
        coverUrl: resizeNeteaseCover(item.coverImgUrl, 360),
        description: asText(item.description),
        updateFrequency: asText(item.updateFrequency) || '每日更新',
        playCount: Number(item.playCount) || 0,
        trackCount: Number(item.trackCount) || 0,
        toplistType: asText(item.ToplistType),
        tracks: tracks
      });
    }
    if (charts.length > 0) {
      this.chartsCache = charts;
      this.chartsFetchedAt = Date.now();
    }
    return charts;
  }

  async fetchStyleCatalogue(): Promise<NeteaseStyleGroup[]> {
    if (this.stylesCache.length > 0) {
      return this.stylesCache;
    }
    try {
      const body = await this.requestText('https://music.163.com/api/playlist/catalogue');
      const parsed = JSON.parse(body) as NeteaseCatResponse;
      const cats = parsed.categories;
      const subs = Array.isArray(parsed.sub) ? parsed.sub : [];
      if (!cats || subs.length === 0) {
        return DEFAULT_STYLE_GROUPS;
      }
      const groupMap: Map<number, string[]> = new Map();
      for (const s of subs) {
        const name = asText(s?.name);
        const catId = typeof s?.category === 'number' ? s.category : 4;
        if (!name) {
          continue;
        }
        const arr = groupMap.get(catId) ?? [];
        if (!arr.includes(name)) {
          arr.push(name);
          groupMap.set(catId, arr);
        }
      }
      const groups: NeteaseStyleGroup[] = [];
      for (let i = 0; i <= 4; i++) {
        const label = cats[String(i)];
        const tags = groupMap.get(i);
        if (label && tags && tags.length > 0) {
          groups.push({ id: i, name: label, tags: tags });
        }
      }
      if (groups.length > 0) {
        this.stylesCache = groups;
        return groups;
      }
    } catch (_) {
      // Fallback to built-in NetEase style groups.
    }
    return DEFAULT_STYLE_GROUPS;
  }

  getCachedSquare(cat: string, order: string): NeteaseSquarePageResult | undefined {
    return this.squareCache.get((cat.trim() || '全部') + ':' + order);
  }

  getCachedHighQuality(cat: string): NeteaseSquarePageResult | undefined {
    return this.hqCache.get(cat.trim() || '全部');
  }

  async fetchPlaylistsByCategory(
    cat: string = '全部',
    order: string = 'hot',
    offset: number = 0,
    limit: number = 24
  ): Promise<NeteaseSquarePageResult> {
    const safeCat = cat.trim() || '全部';
    const cacheKey = safeCat + ':' + order;
    if (offset === 0) {
      const cached = this.squareCache.get(cacheKey);
      if (cached && cached.playlists.length > 0) {
        return cached;
      }
    }
    const body = await this.requestText(
      'https://music.163.com/api/playlist/list?cat=' + encodeURIComponent(safeCat) +
        '&order=' + encodeURIComponent(order) + '&limit=' + limit + '&offset=' + Math.max(0, offset)
    );
    const parsed = JSON.parse(body) as NeteaseSquareListResponse;
    const rawList = Array.isArray(parsed.playlists) ? parsed.playlists : [];
    const playlists: NeteasePlaylistSummary[] = [];
    for (const item of rawList) {
      const id = asText(item?.id);
      const name = asText(item?.name);
      if (!id || !name) {
        continue;
      }
      playlists.push({
        id: id,
        name: name,
        coverUrl: resizeNeteaseCover(item.coverImgUrl ?? item.picUrl, 360),
        creator: asText(item.creator?.nickname) || '网易云音乐',
        trackCount: Number(item.trackCount) || 0,
        playCount: Number(item.playCount) || 0,
        subscribed: false,
        tags: Array.isArray(item.tags) ? item.tags : [],
        copywriter: asText(item.copywriter)
      });
    }
    const pageResult: NeteaseSquarePageResult = {
      playlists: playlists,
      hasMore: Boolean(parsed.more) && playlists.length > 0,
      lastTime: Number(parsed.lasttime) || 0
    };
    if (offset === 0 && playlists.length > 0) {
      this.squareCache.set(cacheKey, pageResult);
    }
    return pageResult;
  }

  async fetchHighQualityPlaylists(
    cat: string = '全部',
    limit: number = 24,
    before: number = 0
  ): Promise<NeteaseSquarePageResult> {
    const safeCat = cat.trim() || '全部';
    if (before === 0) {
      const cached = this.hqCache.get(safeCat);
      if (cached && cached.playlists.length > 0) {
        return cached;
      }
    }
    const beforeQuery = before > 0 ? '&before=' + before : '';
    const body = await this.requestText(
      'https://music.163.com/api/playlist/highquality/list?cat=' + encodeURIComponent(safeCat) +
        '&limit=' + limit + beforeQuery
    );
    const parsed = JSON.parse(body) as NeteaseSquareListResponse;
    const rawList = Array.isArray(parsed.playlists) ? parsed.playlists : [];
    const playlists: NeteasePlaylistSummary[] = [];
    for (const item of rawList) {
      const id = asText(item?.id);
      const name = asText(item?.name);
      if (!id || !name) {
        continue;
      }
      playlists.push({
        id: id,
        name: name,
        coverUrl: resizeNeteaseCover(item.coverImgUrl ?? item.picUrl, 360),
        creator: asText(item.creator?.nickname) || '网易云精品',
        trackCount: Number(item.trackCount) || 0,
        playCount: Number(item.playCount) || 0,
        subscribed: false,
        tags: Array.isArray(item.tags) ? item.tags : [],
        copywriter: asText(item.copywriter)
      });
    }
    const pageResult: NeteaseSquarePageResult = {
      playlists: playlists,
      hasMore: Boolean(parsed.more) && playlists.length > 0,
      lastTime: Number(parsed.lasttime) || 0
    };
    if (before === 0 && playlists.length > 0) {
      this.hqCache.set(safeCat, pageResult);
    }
    return pageResult;
  }

  async fetchPersonalizedPlaylists(limit: number = 12): Promise<NeteasePlaylistSummary[]> {
    const body = await this.requestText('https://music.163.com/api/personalized/playlist?limit=' + limit);
    const parsed = JSON.parse(body) as NeteaseSquareListResponse;
    const rawList = Array.isArray(parsed.result) ? parsed.result : [];
    const playlists: NeteasePlaylistSummary[] = [];
    for (const item of rawList) {
      const id = asText(item?.id);
      const name = asText(item?.name);
      if (!id || !name) {
        continue;
      }
      playlists.push({
        id: id,
        name: name,
        coverUrl: resizeNeteaseCover(item.picUrl ?? item.coverImgUrl, 360),
        creator: '网易云推荐',
        trackCount: Number(item.trackCount) || 0,
        playCount: Number(item.playCount) || 0,
        subscribed: false,
        copywriter: asText(item.copywriter)
      });
    }
    return playlists;
  }

  private async fetchTrackDetails(ids: number[]): Promise<Song[]> {
    const params: SongIdParam[] = ids.map((id): SongIdParam => ({ id: id }));
    const query = encodeURIComponent(JSON.stringify(params));
    const body = await this.requestText('https://music.163.com/api/v3/song/detail?c=' + query);
    const parsed = JSON.parse(body) as NeteaseSongDetailResponse;
    const list = Array.isArray(parsed.songs) ? parsed.songs : [];
    const result: Song[] = [];
    for (const item of list) {
      const song = toSong(item);
      if (song) {
        result.push(song);
      }
    }
    return result;
  }

  async fetchUserPlaylists(rawUid: string): Promise<NeteasePlaylistSummary[]> {
    const uid = extractUserUid(rawUid);
    if (!uid) {
      throw new Error('请输入有效的网易云用户 UID 或个人主页链接。');
    }
    const body = await this.requestText(
      'https://music.163.com/api/user/playlist?uid=' + encodeURIComponent(uid) + '&limit=50'
    );
    const parsed = JSON.parse(body) as NeteaseUserPlaylistsResponse;
    const rawList = Array.isArray(parsed.playlist) ? parsed.playlist : [];
    if (rawList.length === 0) {
      throw new Error('未查询到公开歌单，请确认 UID 正确且歌单未设为私密。');
    }
    const summaries: NeteasePlaylistSummary[] = [];
    for (const item of rawList) {
      const id = asText(item?.id);
      const name = asText(item?.name);
      if (!id || !name) {
        continue;
      }
      summaries.push({
        id: id,
        name: name,
        coverUrl: resizeNeteaseCover(item.coverImgUrl, 300),
        creator: asText(item.creator?.nickname) || '网易云用户',
        trackCount: Number(item.trackCount) || 0,
        playCount: Number(item.playCount) || 0,
        subscribed: Boolean(item.subscribed)
      });
    }
    return summaries;
  }

  async resolveSongEntityIds(song: Song): Promise<ResolvedSongEntityIds> {
    let artistId = song.artistId || '';
    let albumId = song.albumId || '';
    if ((!artistId || !albumId) && song.source === 'netease' && /^\d+$/.test(song.id)) {
      try {
        const tracks = await this.fetchTrackDetails([Number(song.id)]);
        if (tracks.length > 0) {
          artistId = artistId || tracks[0].artistId || '';
          albumId = albumId || tracks[0].albumId || '';
        }
      } catch (_) {
        // Fallback to name lookup below.
      }
    }
    return { artistId: artistId, albumId: albumId };
  }

  async searchArtistId(name: string): Promise<string> {
    const firstArtist = name.split('/')[0].split(',')[0].trim();
    if (!firstArtist) {
      return '';
    }
    try {
      const body = await this.requestText(
        'https://music.163.com/api/search/get/web?s=' + encodeURIComponent(firstArtist) + '&type=100&limit=3'
      );
      const parsed = JSON.parse(body) as NeteaseEntitySearchResponse;
      const list = parsed.result?.artists ?? [];
      if (list.length > 0) {
        return asText(list[0].id);
      }
    } catch (_) {
      // Ignore lookup failures.
    }
    return '';
  }

  async searchAlbumId(albumName: string, artistName: string): Promise<string> {
    const query = (albumName || '').trim();
    if (!query) {
      return '';
    }
    const q = artistName ? (query + ' ' + artistName.split('/')[0].trim()) : query;
    try {
      const body = await this.requestText(
        'https://music.163.com/api/search/get/web?s=' + encodeURIComponent(q) + '&type=10&limit=5'
      );
      const parsed = JSON.parse(body) as NeteaseEntitySearchResponse;
      const list = parsed.result?.albums ?? [];
      if (list.length > 0) {
        return asText(list[0].id);
      }
    } catch (_) {
      // Ignore lookup failures.
    }
    return '';
  }

  async fetchArtistDetail(artistId: string): Promise<NeteaseArtistDetail> {
    const cleanId = artistId.trim();
    const cached = this.artistCache.get(cleanId);
    if (cached) {
      return cached;
    }
    const body = await this.requestText('https://music.163.com/api/v1/artist/' + encodeURIComponent(cleanId));
    const parsed = JSON.parse(body) as NeteaseArtistDetailResponse;
    const rawArtist = parsed.artist;
    if (!rawArtist) {
      throw new Error('暂未获取到该艺人的网易云官方信息。');
    }
    const hotRaw = Array.isArray(parsed.hotSongs) ? parsed.hotSongs : [];
    const hotSongs: Song[] = [];
    for (const item of hotRaw) {
      const s = toSong(item);
      if (s) {
        hotSongs.push(s);
      }
    }
    const detail: NeteaseArtistDetail = {
      id: asText(rawArtist.id) || cleanId,
      name: asText(rawArtist.name) || '未知艺人',
      avatarUrl: resizeNeteaseCover(rawArtist.picUrl ?? rawArtist.img1v1Url, 500),
      briefDesc: asText(rawArtist.briefDesc),
      musicSize: Number(rawArtist.musicSize) || hotSongs.length,
      albumSize: Number(rawArtist.albumSize) || 0,
      hotSongs: hotSongs
    };
    this.artistCache.set(cleanId, detail);
    return detail;
  }

  async fetchAlbumDetail(albumId: string): Promise<NeteaseAlbumDetail> {
    const cleanId = albumId.trim();
    const cached = this.albumCache.get(cleanId);
    if (cached) {
      return cached;
    }
    const body = await this.requestText('https://music.163.com/api/v1/album/' + encodeURIComponent(cleanId));
    const parsed = JSON.parse(body) as NeteaseAlbumDetailResponse;
    const rawAlbum = parsed.album;
    if (!rawAlbum) {
      throw new Error('暂未获取到该专辑的网易云官方信息。');
    }
    const songsRaw = Array.isArray(parsed.songs) ? parsed.songs : [];
    const songs: Song[] = [];
    for (const item of songsRaw) {
      const s = toSong(item);
      if (s) {
        songs.push(s);
      }
    }
    const detail: NeteaseAlbumDetail = {
      id: asText(rawAlbum.id) || cleanId,
      name: asText(rawAlbum.name) || '未知专辑',
      artist: asText(rawAlbum.artist?.name) || (songs[0]?.artist ?? ''),
      artistId: asText(rawAlbum.artist?.id),
      coverUrl: resizeNeteaseCover(rawAlbum.picUrl, 500),
      company: asText(rawAlbum.company),
      publishTime: Number(rawAlbum.publishTime) || 0,
      description: asText(rawAlbum.description),
      songs: songs
    };
    this.albumCache.set(cleanId, detail);
    return detail;
  }

  private async searchNeteaseTrackId(title: string, artist: string): Promise<string> {
    const cleanTitle = (title || '').trim();
    if (!cleanTitle) {
      return '';
    }
    const firstArtist = (artist || '').split('/')[0].split(',')[0].trim();
    const q = firstArtist ? (cleanTitle + ' ' + firstArtist) : cleanTitle;
    try {
      const body = await this.requestText(
        'https://music.163.com/api/search/get/web?s=' + encodeURIComponent(q) + '&type=1&limit=3'
      );
      const parsed = JSON.parse(body) as NeteaseSearchResponse;
      const list = parsed.result?.songs ?? [];
      if (list.length > 0) {
        return asText(list[0].id);
      }
    } catch (_) {
      // Ignore search fallback error.
    }
    return '';
  }

  private async fetchDirectSimiSongs(numericId: string): Promise<Song[]> {
    const cleanId = numericId.trim();
    if (!/^\d{4,16}$/.test(cleanId)) {
      return [];
    }
    try {
      const body = await this.requestText(
        'https://music.163.com/api/v1/discovery/simiSong?songid=' + encodeURIComponent(cleanId)
      );
      const parsed = JSON.parse(body) as NeteaseSimiSongResponse;
      const rawSongs = Array.isArray(parsed.songs) ? parsed.songs : [];
      const out: Song[] = [];
      for (const item of rawSongs) {
        const song = toSong(item);
        if (song) {
          out.push(song);
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  async fetchPersonalizedNewSongs(limit: number = 30): Promise<Song[]> {
    try {
      const safeLimit = Math.max(5, Math.min(50, Math.round(limit)));
      const body = await this.requestText(
        'https://music.163.com/api/personalized/newsong?limit=' + String(safeLimit)
      );
      const parsed = JSON.parse(body) as NeteasePersonalizedNewSongResponse;
      const list = Array.isArray(parsed.result) ? parsed.result : [];
      const out: Song[] = [];
      for (const item of list) {
        const inner = item?.song;
        if (inner) {
          const converted = toSong(inner);
          if (converted) {
            if (!converted.coverUrl && item.picUrl) {
              converted.coverUrl = resizeNeteaseCover(item.picUrl, 400);
            }
            out.push(converted);
          }
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  private async fetchRadioOnce(): Promise<Song[]> {
    try {
      const body = await this.requestText('https://music.163.com/api/v1/radio/get');
      const parsed = JSON.parse(body) as NeteaseRadioResponse;
      const list = Array.isArray(parsed.data) ? parsed.data : [];
      const out: Song[] = [];
      for (const item of list) {
        const converted = toSong(item);
        if (converted) {
          out.push(converted);
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  async fetchSimilarSongs(songId: string, artistName: string = '', songTitle: string = ''): Promise<Song[]> {
    let targetId = /^\d{4,16}$/.test(songId.trim()) ? songId.trim() : '';
    if (!targetId && songTitle.trim()) {
      targetId = await this.searchNeteaseTrackId(songTitle, artistName);
    }
    const cacheKey = targetId || (songTitle + '|' + artistName);
    const cached = this.simiCache.get(cacheKey);
    if (cached && cached.length > 0) {
      return cached;
    }
    const seen = new Set<string>();
    if (targetId) {
      seen.add(targetId);
    }
    const merged: Song[] = [];
    const appendUnique = (list: Song[]): void => {
      for (const item of list) {
        if (!item.id || seen.has(item.id)) {
          continue;
        }
        seen.add(item.id);
        merged.push(item);
      }
    };

    if (targetId) {
      const firstHop = await this.fetchDirectSimiSongs(targetId);
      appendUnique(firstHop);
      // Second-hop similarity expansion for a fuller 12-18 track discovery list.
      const hopSeeds = firstHop.slice(0, 2);
      if (hopSeeds.length > 0) {
        const secondBatches = await Promise.all(hopSeeds.map((s) => this.fetchDirectSimiSongs(s.id)));
        for (const batch of secondBatches) {
          appendUnique(batch);
        }
      }
    }

    if (merged.length < 10 && artistName.trim()) {
      try {
        const aid = await this.searchArtistId(artistName);
        if (aid) {
          const detail = await this.fetchArtistDetail(aid);
          appendUnique(detail.hotSongs.slice(0, 12));
        }
      } catch (_) {
        // Ignore artist fallback errors.
      }
    }

    const finalList = merged.slice(0, 20);
    if (finalList.length > 0) {
      this.simiCache.set(cacheKey, finalList);
    }
    return finalList;
  }

  private todayDateKey(): string {
    const now = new Date();
    const y = now.getFullYear();
    const m = String(now.getMonth() + 1).padStart(2, '0');
    const d = String(now.getDate()).padStart(2, '0');
    return `${y}-${m}-${d}`;
  }

  async fetchDailyRecommendations(
    favoriteSongs: Song[],
    seedSongs: Song[],
    forceRefresh: boolean = false
  ): Promise<DailyRecommendResult> {
    const dateKey = this.todayDateKey();
    if (!forceRefresh && this.dailyCache && this.dailyCache.dateKey === dateKey && this.dailyCache.songs.length > 0) {
      return this.dailyCache;
    }
    if (forceRefresh) {
      this.dailyRefreshSalt++;
    }
    const candidateSeeds: Song[] = [];
    const seedSeen = new Set<string>();
    const addCandidate = (list: Song[]): void => {
      for (const s of list) {
        if (s.source === 'netease' && /^\d{4,16}$/.test(s.id) && !seedSeen.has(s.id)) {
          seedSeen.add(s.id);
          candidateSeeds.push(s);
        }
      }
    };
    addCandidate(favoriteSongs);
    addCandidate(seedSongs);

    const dayHash = Number(dateKey.replace(/-/g, '')) + this.dailyRefreshSalt * 7;
    const pickedSeeds: Song[] = [];
    if (candidateSeeds.length > 0) {
      const maxSeeds = Math.min(4, candidateSeeds.length);
      for (let i = 0; i < maxSeeds; i++) {
        const idx = (dayHash + i * 3) % candidateSeeds.length;
        const item = candidateSeeds[idx];
        if (item && !pickedSeeds.some((x) => x.id === item.id)) {
          pickedSeeds.push(item);
        }
      }
    }

    const simiPromises: Promise<Song[]>[] = pickedSeeds.map((seed) => this.fetchDirectSimiSongs(seed.id));
    const newsongPromise = this.fetchPersonalizedNewSongs(30);
    const simiResults = await Promise.all(simiPromises);
    const newSongs = await newsongPromise;

    const personalPool: Song[] = [];
    const seen = new Set<string>();
    for (const batch of simiResults) {
      for (const item of batch) {
        if (item.id && !seen.has(item.id)) {
          seen.add(item.id);
          personalPool.push(item);
        }
      }
    }
    const freshPool: Song[] = [];
    for (const item of newSongs) {
      if (item.id && !seen.has(item.id)) {
        seen.add(item.id);
        freshPool.push(item);
      }
    }

    // Rotate freshPool slightly on refresh so daily refresh visibly rotates picks.
    if (freshPool.length > 1 && this.dailyRefreshSalt > 0) {
      const shift = (this.dailyRefreshSalt * 5) % freshPool.length;
      const rotated = freshPool.slice(shift).concat(freshPool.slice(0, shift));
      freshPool.length = 0;
      for (const r of rotated) {
        freshPool.push(r);
      }
    }

    // Interleave personalized taste picks with NetEase daily personalized new songs.
    const combined: Song[] = [];
    let pIdx = 0;
    let fIdx = 0;
    while (combined.length < 30 && (pIdx < personalPool.length || fIdx < freshPool.length)) {
      if (pIdx < personalPool.length) {
        combined.push(personalPool[pIdx++]);
      }
      if (combined.length < 30 && pIdx < personalPool.length) {
        combined.push(personalPool[pIdx++]);
      }
      if (combined.length < 30 && fIdx < freshPool.length) {
        combined.push(freshPool[fIdx++]);
      }
    }

    const favCount = favoriteSongs.filter((s) => s.source === 'netease').length;
    const subtitle = favCount > 0
      ? `基于你的 ${favCount} 首红心与听歌品味生成 · 每日 30 首`
      : '网易云每日个性化好歌推荐 · 每日 30 首';

    const result: DailyRecommendResult = {
      dateKey: dateKey,
      subtitle: subtitle,
      songs: combined
    };
    if (combined.length > 0) {
      this.dailyCache = result;
    }
    return result;
  }

  async fetchPrivateFmBatch(
    seedSongIds: string[],
    dislikedIds: Set<string>,
    seenIds: Set<string>
  ): Promise<Song[]> {
    const validSeeds = seedSongIds.filter((id) => /^\d{4,16}$/.test(id.trim()));
    const chosenSeeds: string[] = [];
    if (validSeeds.length > 0) {
      const offset = Math.floor(Math.random() * validSeeds.length);
      chosenSeeds.push(validSeeds[offset]);
      if (validSeeds.length > 1) {
        chosenSeeds.push(validSeeds[(offset + 1) % validSeeds.length]);
      }
    }

    const tasks: Promise<Song[]>[] = [this.fetchRadioOnce(), this.fetchRadioOnce()];
    for (const sid of chosenSeeds) {
      tasks.push(this.fetchDirectSimiSongs(sid));
    }
    const batches = await Promise.all(tasks);
    const merged: Song[] = [];
    const localSeen = new Set<string>();
    const appendEligible = (list: Song[]): void => {
      for (const s of list) {
        if (!s.id || localSeen.has(s.id) || dislikedIds.has(s.id) || seenIds.has(s.id)) {
          continue;
        }
        localSeen.add(s.id);
        merged.push(s);
      }
    };
    for (const batch of batches) {
      appendEligible(batch);
    }

    if (merged.length < 6) {
      const fallback = await this.fetchPersonalizedNewSongs(25);
      for (let i = fallback.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1));
        const tmp = fallback[i];
        fallback[i] = fallback[j];
        fallback[j] = tmp;
      }
      appendEligible(fallback);
    }
    return merged.slice(0, 10);
  }

  private async postFormText(targetUrl: string, formBody: string): Promise<string> {
    const client = http.createHttp();
    try {
      const response = await client.request(targetUrl, {
        method: http.RequestMethod.POST,
        extraData: formBody,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 12000,
        header: {
          'User-Agent': NETEASE_UA,
          'Referer': NETEASE_REFERER,
          'Content-Type': 'application/x-www-form-urlencoded',
          'Accept': 'application/json'
        }
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error('网易云服务响应异常（HTTP ' + response.responseCode + '）');
      }
      return typeof response.result === 'string' ? response.result : '';
    } finally {
      client.destroy();
    }
  }

  async fetchHotSearch(forceRefresh: boolean = false): Promise<HotSearchItem[]> {
    if (!forceRefresh && this.hotSearchCache.length > 0) {
      return this.hotSearchCache;
    }
    const text = await this.postFormText('https://music.163.com/api/search/hot', 'type=1111');
    const parsed = JSON.parse(text) as NeteaseHotResponse;
    const list = parsed?.result?.hots ?? [];
    const out: HotSearchItem[] = [];
    for (const item of list) {
      const word = typeof item?.first === 'string' ? item.first.trim() : '';
      if (!word) {
        continue;
      }
      const badge = item.iconType === 1 ? '热' : (item.iconType === 2 ? '新' : '');
      out.push({ word: word, query: word, badge: badge });
    }
    if (out.length > 0) {
      this.hotSearchCache = out;
    }
    return out;
  }

  async searchArtists(keyword: string, page: number = 1, pageSize: number = 20): Promise<SearchArtistItem[]> {
    const clean = keyword.trim();
    if (!clean) {
      return [];
    }
    const offset = Math.max(0, (page - 1) * pageSize);
    const url = 'https://music.163.com/api/cloudsearch/pc?s=' + encodeURIComponent(clean) +
      '&type=100&limit=' + pageSize + '&offset=' + offset;
    const body = await this.requestText(url);
    const parsed = JSON.parse(body) as NeteaseEntitySearchResponse;
    const rawList = parsed?.result?.artists ?? [];
    const out: SearchArtistItem[] = [];
    for (const item of rawList) {
      const id = item?.id !== undefined && item?.id !== null ? String(item.id) : '';
      const name = typeof item?.name === 'string' ? item.name.trim() : '';
      if (!id || !name) {
        continue;
      }
      out.push({
        id: id,
        name: name,
        avatarUrl: resizeNeteaseCover(item.picUrl || item.img1v1Url || '', 240),
        musicSize: Number(item.musicSize ?? 0) || 0,
        albumSize: Number(item.albumSize ?? 0) || 0,
        platform: 'wy'
      });
    }
    return out;
  }

  async searchAlbums(keyword: string, page: number = 1, pageSize: number = 20): Promise<SearchAlbumItem[]> {
    const clean = keyword.trim();
    if (!clean) {
      return [];
    }
    const offset = Math.max(0, (page - 1) * pageSize);
    const url = 'https://music.163.com/api/cloudsearch/pc?s=' + encodeURIComponent(clean) +
      '&type=10&limit=' + pageSize + '&offset=' + offset;
    const body = await this.requestText(url);
    const parsed = JSON.parse(body) as NeteaseEntitySearchResponse;
    const rawList = parsed?.result?.albums ?? [];
    const out: SearchAlbumItem[] = [];
    for (const item of rawList) {
      const id = item?.id !== undefined && item?.id !== null ? String(item.id) : '';
      const name = typeof item?.name === 'string' ? item.name.trim() : '';
      if (!id || !name) {
        continue;
      }
      const pubMs = Number(item.publishTime ?? 0) || 0;
      out.push({
        id: id,
        name: name,
        artist: typeof item.artist?.name === 'string' ? item.artist.name.trim() : '',
        artistId: item.artist?.id !== undefined && item.artist?.id !== null ? String(item.artist.id) : '',
        coverUrl: resizeNeteaseCover(item.picUrl || '', 300),
        publishTime: pubMs,
        publishDate: formatSlashDate(pubMs),
        songCount: Number(item.size ?? 0) || 0,
        platform: 'wy'
      });
    }
    return out;
  }

  async searchPlaylists(keyword: string, page: number = 1, pageSize: number = 20): Promise<NeteasePlaylistSummary[]> {
    const clean = keyword.trim();
    if (!clean) {
      return [];
    }
    const offset = Math.max(0, (page - 1) * pageSize);
    const url = 'https://music.163.com/api/cloudsearch/pc?s=' + encodeURIComponent(clean) +
      '&type=1000&limit=' + pageSize + '&offset=' + offset;
    const body = await this.requestText(url);
    const parsed = JSON.parse(body) as NeteaseSearchPlaylistResponse;
    const rawList = parsed?.result?.playlists ?? [];
    const out: NeteasePlaylistSummary[] = [];
    for (const item of rawList) {
      const id = item?.id !== undefined && item?.id !== null ? String(item.id) : '';
      const name = typeof item?.name === 'string' ? item.name.trim() : '';
      if (!id || !name) {
        continue;
      }
      out.push({
        id: id,
        name: name,
        coverUrl: resizeNeteaseCover(item.coverImgUrl || '', 300),
        creator: typeof item.creator?.nickname === 'string' ? item.creator.nickname.trim() : '网易云用户',
        trackCount: Number(item.trackCount ?? 0) || 0,
        playCount: Number(item.playCount ?? 0) || 0,
        subscribed: Boolean(item.subscribed)
      });
    }
    return out;
  }

  async fetchArtistLatestAlbums(artistId: string, limit: number = 3): Promise<SearchAlbumItem[]> {
    const cleanId = artistId.trim();
    if (!cleanId) {
      return [];
    }
    const cached = this.artistAlbumsCache.get(cleanId);
    if (cached && cached.length > 0) {
      return cached.slice(0, limit);
    }
    const body = await this.requestText('https://music.163.com/api/artist/albums/' + cleanId + '?limit=' + Math.max(3, limit) + '&offset=0');
    const parsed = JSON.parse(body) as NeteaseArtistAlbumsResponse;
    const rawList = parsed?.hotAlbums ?? [];
    const out: SearchAlbumItem[] = [];
    for (const item of rawList) {
      const id = item?.id !== undefined && item?.id !== null ? String(item.id) : '';
      const name = typeof item?.name === 'string' ? item.name.trim() : '';
      if (!id || !name) {
        continue;
      }
      const pubMs = Number(item.publishTime ?? 0) || 0;
      out.push({
        id: id,
        name: name,
        artist: typeof item.artist?.name === 'string' ? item.artist.name.trim() : '',
        artistId: cleanId,
        coverUrl: resizeNeteaseCover(item.picUrl || '', 300),
        publishTime: pubMs,
        publishDate: formatSlashDate(pubMs),
        songCount: Number(item.size ?? 0) || 0,
        platform: 'wy'
      });
    }
    if (out.length > 0) {
      this.artistAlbumsCache.set(cleanId, out);
    }
    return out.slice(0, limit);
  }
}
