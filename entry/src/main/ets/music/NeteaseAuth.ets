import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { http } from '@kit.NetworkKit';
import { NeteasePlaylistService } from './NeteasePlaylist';
import { NeteasePlaylist, NeteasePlaylistSummary, resizeNeteaseCover, Song } from './Songs';

export interface NeteaseAccount {
  uid: string;
  nickname: string;
  avatarUrl: string;
  cookie: string;
  csrf: string;
  likePlaylistId: string;
  likePlaylistName: string;
  likePlaylistCover: string;
}

export interface QrKeyResult {
  unikey: string;
  qrUrl: string;
}

export interface QrCheckResult {
  code: number; // 800 expired, 801 waiting, 802 confirming, 803 success
  message: string;
  nickname: string;
  avatarUrl: string;
  cookie: string;
}

export interface CloudLikeSyncResult {
  likeIds: string[];
  songs: Song[];
  playlistName: string;
  playlistCover: string;
  totalCount: number;
  authExpired: boolean;
}

export interface CloudLikeWriteResult {
  ok: boolean;
  neteaseId: string;
  authExpired: boolean;
  message: string;
}

interface LikeIdsResult {
  ids: string[];
  authExpired: boolean;
}

interface WeapiEncrypted {
  params: string;
  encSecKey: string;
}

interface QrKeyRaw {
  code?: number;
  unikey?: string;
}

interface QrCheckRaw {
  code?: number;
  message?: string;
  nickname?: string;
  avatarUrl?: string;
}

interface AccountInfoRaw {
  id?: string | number;
}

interface ProfileInfoRaw {
  userId?: string | number;
  nickname?: string;
  avatarUrl?: string;
}

interface AccountStatusRaw {
  code?: number;
  account?: AccountInfoRaw;
  profile?: ProfileInfoRaw;
}

interface UserPlaylistCreatorRaw {
  nickname?: string;
}

interface UserPlaylistMetaRaw {
  id?: string | number;
  name?: string;
  coverImgUrl?: string;
  specialType?: number;
  userId?: string | number;
  trackCount?: number;
  playCount?: number;
  subscribed?: boolean;
  privacy?: number;
  creator?: UserPlaylistCreatorRaw;
}

interface UserPlaylistsListRaw {
  code?: number;
  playlist?: UserPlaylistMetaRaw[];
}

interface LikeListRaw {
  code?: number;
  ids?: Array<string | number>;
}

interface GenericCodeRaw {
  code?: number;
  message?: string;
  msg?: string;
}

interface RadioLikePayload {
  alg: string;
  trackId: number;
  like: boolean;
  time: number;
  csrf_token: string;
}

interface ManipulateTracksPayload {
  op: string;
  pid: string;
  trackIds: string;
  immc: string;
  csrf_token: string;
}

interface LikeListPayload {
  uid: string;
  csrf_token: string;
}

interface EmptyCsrfPayload {
  csrf_token: string;
}

const NETEASE_PC_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
const NETEASE_REFERER = 'https://music.163.com/';
const WEAPI_PRESET_KEY = '0CoJUm6Qyw8W8jud';
const WEAPI_IV = '0102030405060708';
const WEAPI_MODULUS_HEX =
  '00e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7';
const WEAPI_PUB_EXP = BigInt(0x10001);
const WEAPI_MODULUS = BigInt('0x' + WEAPI_MODULUS_HEX);
const SECRET_ALPHABET = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

const textEncoder = util.TextEncoder.create('utf-8');
const base64Helper = new util.Base64Helper();

function asStr(val: string | number | undefined): string {
  return typeof val === 'string' || typeof val === 'number' ? String(val).trim() : '';
}

export function normalizeSongMetaKey(title: string, artist: string): string {
  const cleanTitle = (title || '')
    .toLowerCase()
    .replace(/[\s\-_'".,!?()（）【】\[\]]+/g, '')
    .trim();
  const firstArtist = (artist || '')
    .split('/')[0]
    .split(',')[0]
    .toLowerCase()
    .replace(/[\s\-_'".,!?()（）【】\[\]]+/g, '')
    .trim();
  return cleanTitle ? (cleanTitle + '|' + firstArtist) : '';
}

export function extractCsrfFromCookie(rawCookie: string): string {
  const match = /(?:^|;\s*)__csrf=([^;\s]+)/i.exec(rawCookie || '');
  return match ? match[1].trim() : '';
}

export function hasNeteaseLoginCookie(rawCookie: string): boolean {
  return /(?:^|;\s*)MUSIC_U=([^;\s]{12,})/i.test(rawCookie || '');
}

export function normalizeNeteaseCookie(rawCookie: string): string {
  const map = new Map<string, string>();
  const parts = (rawCookie || '').split(/;\s*/);
  for (const part of parts) {
    const eq = part.indexOf('=');
    if (eq <= 0) {
      continue;
    }
    const name = part.slice(0, eq).trim();
    const value = part.slice(eq + 1).trim();
    const lower = name.toLowerCase();
    if (!name || !value) {
      continue;
    }
    if (
      lower === 'path' ||
      lower === 'domain' ||
      lower === 'expires' ||
      lower === 'max-age' ||
      lower === 'samesite' ||
      lower === 'secure' ||
      lower === 'httponly'
    ) {
      continue;
    }
    map.set(name, value);
  }
  if (!map.has('os')) {
    map.set('os', 'pc');
  }
  if (!map.has('appver')) {
    map.set('appver', '3.0.18.203152');
  }
  const out: string[] = [];
  map.forEach((v, k) => {
    out.push(k + '=' + v);
  });
  return out.join('; ');
}

function parseSetCookieHeaders(headerObj: Object | undefined): string {
  if (!headerObj) {
    return '';
  }
  const rec = headerObj as Record<string, Object>;
  const rawVal = rec['set-cookie'] ?? rec['Set-Cookie'];
  const entries: string[] = [];
  if (Array.isArray(rawVal)) {
    const arr = rawVal as Object[];
    for (let i = 0; i < arr.length; i++) {
      const item: Object = arr[i];
      if (typeof item === 'string') {
        entries.push(item as string);
      }
    }
  } else if (typeof rawVal === 'string') {
    // Split multiple cookies carefully without breaking Expires dates (which contain commas).
    const split = rawVal.split(/,(?=\s*[A-Za-z0-9_.-]+=)/);
    for (const item of split) {
      entries.push(item);
    }
  }
  const pairs: string[] = [];
  for (const entry of entries) {
    const first = entry.split(';')[0]?.trim() ?? '';
    if (first && first.includes('=')) {
      pairs.push(first);
    }
  }
  return normalizeNeteaseCookie(pairs.join('; '));
}

function randomSecretKey(): string {
  let key = '';
  for (let i = 0; i < 16; i++) {
    const idx = Math.floor(Math.random() * SECRET_ALPHABET.length);
    key += SECRET_ALPHABET.charAt(idx);
  }
  return key;
}

function modPow(base: bigint, exp: bigint, mod: bigint): bigint {
  let result = BigInt(1);
  let b = base % mod;
  let e = exp;
  const zero = BigInt(0);
  const one = BigInt(1);
  while (e > zero) {
    if ((e & one) === one) {
      result = (result * b) % mod;
    }
    e = e >> one;
    b = (b * b) % mod;
  }
  return result;
}

function rsaEncryptReversedKey(secretKey: string): string {
  let hex = '';
  for (let i = secretKey.length - 1; i >= 0; i--) {
    const code = secretKey.charCodeAt(i) & 0xff;
    hex += code.toString(16).padStart(2, '0');
  }
  const message = BigInt('0x' + hex);
  const cipherBig = modPow(message, WEAPI_PUB_EXP, WEAPI_MODULUS);
  const cipherHex = cipherBig.toString(16);
  if (cipherHex.length >= 256) {
    return cipherHex.slice(cipherHex.length - 256);
  }
  return cipherHex.padStart(256, '0');
}

async function aes128CbcBase64(plainText: string, keyStr: string): Promise<string> {
  const keyBytes = textEncoder.encodeInto(keyStr);
  const ivBytes = textEncoder.encodeInto(WEAPI_IV);
  const plainBytes = textEncoder.encodeInto(plainText);
  const symGen = cryptoFramework.createSymKeyGenerator('AES128');
  const symKey = await symGen.convertKey({ data: keyBytes });
  const cipher = cryptoFramework.createCipher('AES128|CBC|PKCS7');
  const ivSpec: cryptoFramework.IvParamsSpec = {
    algName: 'IvParamsSpec',
    iv: { data: ivBytes }
  };
  await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, ivSpec);
  const encrypted = await cipher.doFinal({ data: plainBytes });
  return base64Helper.encodeToStringSync(encrypted.data);
}

async function encryptWeapi(jsonText: string): Promise<WeapiEncrypted> {
  const secretKey = randomSecretKey();
  const firstPass = await aes128CbcBase64(jsonText, WEAPI_PRESET_KEY);
  const params = await aes128CbcBase64(firstPass, secretKey);
  const encSecKey = rsaEncryptReversedKey(secretKey);
  return {
    params: params,
    encSecKey: encSecKey
  };
}

export class NeteaseAuthService {
  private async requestGetWithResponse(targetUrl: string, cookie: string = ''): Promise<http.HttpResponse> {
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'User-Agent': NETEASE_PC_UA,
        'Referer': NETEASE_REFERER,
        'Origin': 'https://music.163.com',
        'Accept': 'application/json'
      };
      if (cookie.trim()) {
        headers['Cookie'] = cookie.trim();
      }
      return await client.request(targetUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 12000,
        header: headers
      });
    } finally {
      client.destroy();
    }
  }

  private async postWeapi(path: string, jsonText: string, cookie: string): Promise<string> {
    const csrf = extractCsrfFromCookie(cookie);
    const enc = await encryptWeapi(jsonText);
    const formBody = 'params=' + encodeURIComponent(enc.params) + '&encSecKey=' + encodeURIComponent(enc.encSecKey);
    const targetUrl = 'https://music.163.com' + path + (path.includes('?') ? '&' : '?') +
      'csrf_token=' + encodeURIComponent(csrf);
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'User-Agent': NETEASE_PC_UA,
        'Referer': NETEASE_REFERER,
        'Origin': 'https://music.163.com',
        'Content-Type': 'application/x-www-form-urlencoded',
        'Cookie': normalizeNeteaseCookie(cookie)
      };
      const resp = await client.request(targetUrl, {
        method: http.RequestMethod.POST,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 12000,
        header: headers,
        extraData: formBody
      });
      return typeof resp.result === 'string' ? resp.result.trim() : '';
    } finally {
      client.destroy();
    }
  }

  async createQrKey(): Promise<QrKeyResult> {
    const resp = await this.requestGetWithResponse(
      'https://music.163.com/api/login/qrcode/unikey?type=1&t=' + Date.now(),
      'os=pc; appver=3.0.18.203152'
    );
    const body = typeof resp.result === 'string' ? resp.result.trim() : '';
    const parsed = JSON.parse(body) as QrKeyRaw;
    const unikey = asStr(parsed.unikey);
    if (!unikey) {
      throw new Error('未能生成网易云登录二维码，请稍后重试。');
    }
    return {
      unikey: unikey,
      qrUrl: 'https://music.163.com/login?codekey=' + encodeURIComponent(unikey)
    };
  }

  async checkQrStatus(unikey: string): Promise<QrCheckResult> {
    const resp = await this.requestGetWithResponse(
      'https://music.163.com/api/login/qrcode/client/login?key=' + encodeURIComponent(unikey) +
        '&type=1&t=' + Date.now(),
      'os=pc; appver=3.0.18.203152'
    );
    const body = typeof resp.result === 'string' ? resp.result.trim() : '';
    const parsed = JSON.parse(body) as QrCheckRaw;
    const code = Number(parsed.code) || 0;
    const cookie = code === 803 ? parseSetCookieHeaders(resp.header) : '';
    return {
      code: code,
      message: asStr(parsed.message),
      nickname: asStr(parsed.nickname),
      avatarUrl: resizeNeteaseCover(parsed.avatarUrl, 200),
      cookie: cookie
    };
  }

  async fetchAccountWithCookie(rawCookie: string): Promise<NeteaseAccount> {
    const cleanCookie = normalizeNeteaseCookie(rawCookie);
    if (!hasNeteaseLoginCookie(cleanCookie)) {
      throw new Error('未检测到有效的网易云登录凭证（MUSIC_U）。');
    }
    const csrf = extractCsrfFromCookie(cleanCookie);
    const payload: EmptyCsrfPayload = { csrf_token: csrf };
    const statusBody = await this.postWeapi('/weapi/nuser/account/get', JSON.stringify(payload), cleanCookie);
    const statusParsed = JSON.parse(statusBody) as AccountStatusRaw;
    const uid = asStr(statusParsed.profile?.userId) || asStr(statusParsed.account?.id);
    if (!uid) {
      throw new Error('网易云登录已失效或未完成登录，请重新登录。');
    }
    const nickname = asStr(statusParsed.profile?.nickname) || ('网易云用户 ' + uid);
    const avatarUrl = resizeNeteaseCover(statusParsed.profile?.avatarUrl, 240);

    // Discover the user's real "我喜欢的音乐" playlist (specialType === 5)
    let likePlaylistId = '';
    let likePlaylistName = nickname + '喜欢的音乐';
    let likePlaylistCover = '';
    try {
      const plResp = await this.requestGetWithResponse(
        'https://music.163.com/api/user/playlist?uid=' + encodeURIComponent(uid) + '&limit=50&offset=0',
        cleanCookie
      );
      const plBody = typeof plResp.result === 'string' ? plResp.result.trim() : '';
      const plParsed = JSON.parse(plBody) as UserPlaylistsListRaw;
      const list = Array.isArray(plParsed.playlist) ? plParsed.playlist : [];
      let chosen: UserPlaylistMetaRaw | undefined = list.find((item) => item.specialType === 5);
      if (!chosen && list.length > 0) {
        chosen = list[0];
      }
      if (chosen) {
        likePlaylistId = asStr(chosen.id);
        likePlaylistName = asStr(chosen.name) || likePlaylistName;
        likePlaylistCover = resizeNeteaseCover(chosen.coverImgUrl, 400);
      }
    } catch (_) {
      // Fall back to likelist-only if playlist metadata temporarily fails.
    }

    return {
      uid: uid,
      nickname: nickname,
      avatarUrl: avatarUrl,
      cookie: cleanCookie,
      csrf: csrf,
      likePlaylistId: likePlaylistId,
      likePlaylistName: likePlaylistName,
      likePlaylistCover: likePlaylistCover
    };
  }

  async fetchLikeIds(account: NeteaseAccount): Promise<LikeIdsResult> {
    const payload: LikeListPayload = {
      uid: account.uid,
      csrf_token: account.csrf
    };
    const body = await this.postWeapi('/weapi/song/like/get', JSON.stringify(payload), account.cookie);
    const parsed = JSON.parse(body) as LikeListRaw;
    if (parsed.code === 301) {
      return { ids: [], authExpired: true };
    }
    const rawIds = Array.isArray(parsed.ids) ? parsed.ids : [];
    const out: string[] = [];
    for (const id of rawIds) {
      const s = asStr(id);
      if (s) {
        out.push(s);
      }
    }
    return { ids: out, authExpired: false };
  }

  async fetchAccountPlaylists(account: NeteaseAccount): Promise<NeteasePlaylistSummary[]> {
    const resp = await this.requestGetWithResponse(
      'https://music.163.com/api/user/playlist?uid=' + encodeURIComponent(account.uid) + '&limit=100&offset=0',
      account.cookie
    );
    const body = typeof resp.result === 'string' ? resp.result.trim() : '';
    const parsed = JSON.parse(body) as UserPlaylistsListRaw;
    const list = Array.isArray(parsed.playlist) ? parsed.playlist : [];
    const out: NeteasePlaylistSummary[] = [];
    for (const item of list) {
      const id = asStr(item?.id);
      const name = asStr(item?.name);
      if (!id || !name) {
        continue;
      }
      const isPrivate = Number(item.privacy) === 10;
      const rawCreator = asStr(item.creator?.nickname) || account.nickname;
      const creatorLabel = isPrivate ? (rawCreator + ' · 隐私') : rawCreator;
      out.push({
        id: id,
        name: name,
        coverUrl: resizeNeteaseCover(item.coverImgUrl, 300),
        creator: creatorLabel,
        trackCount: Number(item.trackCount) || 0,
        playCount: Number(item.playCount) || 0,
        subscribed: item.subscribed === true
      });
    }
    return out;
  }

  async syncCloudLikedPlaylist(
    account: NeteaseAccount,
    netease: NeteasePlaylistService
  ): Promise<CloudLikeSyncResult> {
    let likeIds: string[] = [];
    let authExpired = false;
    try {
      const idRes = await this.fetchLikeIds(account);
      likeIds = idRes.ids;
      authExpired = idRes.authExpired;
    } catch (_) {
      // Continue trying authenticated playlist fetch.
    }

    let playlist: NeteasePlaylist | undefined = undefined;
    if (account.likePlaylistId && !authExpired) {
      try {
        playlist = await netease.fetchPlaylist(account.likePlaylistId, account.cookie, true);
      } catch (_) {
        playlist = undefined;
      }
    }

    const songs = playlist ? playlist.songs : [];
    const mergedSet = new Set<string>(likeIds);
    for (const s of songs) {
      if (s.source === 'netease' && s.id) {
        mergedSet.add(s.id);
      }
    }
    const mergedIds: string[] = [];
    mergedSet.forEach((id) => mergedIds.push(id));

    return {
      likeIds: mergedIds,
      songs: songs,
      playlistName: playlist?.name || account.likePlaylistName || '我喜欢的音乐',
      playlistCover: playlist?.coverUrl || account.likePlaylistCover || (songs[0]?.coverUrl ?? ''),
      totalCount: Math.max(mergedIds.length, playlist?.trackCount ?? songs.length),
      authExpired: authExpired
    };
  }

  async setCloudSongLike(
    account: NeteaseAccount,
    song: Song,
    like: boolean,
    netease: NeteasePlaylistService
  ): Promise<CloudLikeWriteResult> {
    let targetId = song.source === 'netease' && /^\d{4,16}$/.test(song.id.trim()) ? song.id.trim() : '';
    if (!targetId) {
      targetId = await netease.resolveTrackId(song.title, song.artist);
    }
    if (!targetId) {
      return {
        ok: false,
        neteaseId: '',
        authExpired: false,
        message: '未在网易云曲库匹配到《' + song.title + '》，暂时无法同步红心。'
      };
    }

    // 1. Primary official NetEase endpoint: /weapi/radio/like
    let lastCode = 0;
    let lastMsg = '';
    try {
      const radioPayload: RadioLikePayload = {
        alg: 'itembased',
        trackId: Number(targetId),
        like: like,
        time: 3,
        csrf_token: account.csrf
      };
      const body1 = await this.postWeapi('/weapi/radio/like', JSON.stringify(radioPayload), account.cookie);
      const parsed1 = JSON.parse(body1) as GenericCodeRaw;
      lastCode = Number(parsed1.code) || 0;
      lastMsg = asStr(parsed1.message) || asStr(parsed1.msg);
      if (lastCode === 200) {
        return {
          ok: true,
          neteaseId: targetId,
          authExpired: false,
          message: like ? '已添加到网易云「我喜欢的音乐」' : '已从网易云「我喜欢的音乐」移除'
        };
      }
      if (lastCode === 301) {
        return {
          ok: false,
          neteaseId: targetId,
          authExpired: true,
          message: '网易云登录状态已过期，请重新登录。'
        };
      }
    } catch (e) {
      lastMsg = (e as Error).message || '';
    }

    // 2. Automatic fallback: directly add/remove track in user's real NetEase Liked Playlist!
    if (account.likePlaylistId) {
      try {
        const manPayload: ManipulateTracksPayload = {
          op: like ? 'add' : 'del',
          pid: account.likePlaylistId,
          trackIds: '[' + targetId + ']',
          immc: 'true',
          csrf_token: account.csrf
        };
        const body2 = await this.postWeapi(
          '/weapi/playlist/manipulate/tracks',
          JSON.stringify(manPayload),
          account.cookie
        );
        const parsed2 = JSON.parse(body2) as GenericCodeRaw;
        const code2 = Number(parsed2.code) || 0;
        if (code2 === 200 || code2 === 502) {
          // 502 on add means track already exists in playlist.
          return {
            ok: true,
            neteaseId: targetId,
            authExpired: false,
            message: like ? '已同步到网易云「我喜欢的音乐」' : '已从网易云「我喜欢的音乐」移除'
          };
        }
        if (code2 === 301) {
          return {
            ok: false,
            neteaseId: targetId,
            authExpired: true,
            message: '网易云登录状态已过期，请重新登录。'
          };
        }
        lastCode = code2;
        lastMsg = asStr(parsed2.message) || asStr(parsed2.msg) || lastMsg;
      } catch (e2) {
        lastMsg = (e2 as Error).message || lastMsg;
      }
    }

    return {
      ok: false,
      neteaseId: targetId,
      authExpired: false,
      message: lastMsg || ('网易云同步失败（错误码 ' + lastCode + '），请稍后重试。')
    };
  }
}
