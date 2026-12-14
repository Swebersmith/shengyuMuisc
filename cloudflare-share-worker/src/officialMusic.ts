/**
 * Official multi-platform Music metadata, search, hot search, lyrics, and
 * SSRF-safe audio streaming helpers for 声屿Music Cloudflare Worker.
 * Supports: NetEase (wy), QQ Music (tx), Kugou (kg), Kuwo (kw), Migu (mg).
 */

import {
  clampText,
  decodeHtmlEntities,
  DESKTOP_UA,
  HotSearchItem,
  isAllowedAudioMime,
  isSafeExternalHttpUrl,
  isTrustedCoverUrl,
  isValidTrackId,
  MOBILE_UA,
  normalizePlatform,
  OfficialLyricBundle,
  OfficialTrackMeta,
  platformReferer,
  SharePayload,
  WebTrackItem,
  WebTrackQuality,
  base64ToBytes
} from './shared';

function fieldStr(v: unknown): string {
  return typeof v === 'string' || typeof v === 'number' ? String(v).trim() : '';
}

function formatIntervalSec(totalSec: number): string {
  const safe = Math.max(0, Math.floor(totalSec));
  const min = Math.floor(safe / 60);
  const sec = safe % 60;
  return String(min).padStart(2, '0') + ':' + String(sec).padStart(2, '0');
}

function formatSizeMb(bytes: number | undefined): string {
  if (!bytes || bytes <= 0) return '';
  return (bytes / (1024 * 1024)).toFixed(2) + ' MB';
}

function resizeNeteaseCover(raw: string | undefined, size: number = 500): string {
  const clean = isTrustedCoverUrl(raw || '');
  if (!clean) return '';
  if (clean.includes('param=')) return clean;
  return clean + (clean.includes('?') ? '&' : '?') + `param=${size}y${size}`;
}

function decodeBase64Utf8(b64: string): string {
  const clean = (b64 || '').replace(/\s+/g, '');
  if (!clean) return '';
  try {
    return new TextDecoder('utf-8').decode(base64ToBytes(clean));
  } catch {
    return '';
  }
}

export async function fetchOfficialTrackMeta(platform: string, trackId: string): Promise<OfficialTrackMeta | null> {
  const p = normalizePlatform(platform);
  const id = (trackId || '').trim();
  if (!isValidTrackId(p, id)) return null;
  try {
    if (p === 'wy') {
      const resp = await fetch(
        `https://music.163.com/api/song/detail/?id=${encodeURIComponent(id)}&ids=%5B${encodeURIComponent(id)}%5D`,
        {
          headers: {
            'Referer': 'https://music.163.com/',
            'User-Agent': DESKTOP_UA
          }
        }
      );
      if (!resp.ok) return null;
      const j = (await resp.json()) as {
        songs?: Array<{
          name?: string;
          duration?: number;
          artists?: Array<{ name?: string }>;
          album?: { name?: string; picUrl?: string };
        }>;
      };
      const song = j?.songs?.[0];
      if (!song?.name) return null;
      const artist = (song.artists || []).map((a) => (a.name || '').trim()).filter(Boolean).join(' / ');
      return {
        title: clampText(song.name, 160),
        artist: clampText(artist, 160),
        album: clampText(song.album?.name || '', 160),
        albumMid: '',
        coverUrl: isTrustedCoverUrl(song.album?.picUrl || ''),
        durationMs: Math.max(0, Number(song.duration || 0) || 0),
        lrc: ''
      };
    }
    if (p === 'tx') {
      const resp = await fetch('https://u.y.qq.com/cgi-bin/musicu.fcg', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Referer': 'https://y.qq.com/',
          'User-Agent': DESKTOP_UA
        },
        body: JSON.stringify({
          comm: { ct: 24, cv: 0 },
          songinfo: {
            method: 'get_song_detail_yqq',
            param: { song_type: 0, song_mid: id, song_id: 0 },
            module: 'music.pf_song_detail_svr'
          }
        })
      });
      if (!resp.ok) return null;
      const j = (await resp.json()) as {
        songinfo?: {
          data?: {
            track_info?: {
              name?: string;
              interval?: number;
              singer?: Array<{ name?: string }>;
              album?: { name?: string; mid?: string };
            };
          };
        };
      };
      const ti = j?.songinfo?.data?.track_info;
      if (!ti?.name) return null;
      const artist = (ti.singer || []).map((s) => (s.name || '').trim()).filter(Boolean).join(' / ');
      const albumMid = clampText(ti.album?.mid || '', 64);
      const coverUrl = albumMid
        ? `https://y.gtimg.cn/music/photo_new/T002R500x500M000${encodeURIComponent(albumMid)}.jpg`
        : '';
      return {
        title: clampText(ti.name, 160),
        artist: clampText(artist, 160),
        album: clampText(ti.album?.name || '', 160),
        albumMid,
        coverUrl: isTrustedCoverUrl(coverUrl),
        durationMs: Math.max(0, (Number(ti.interval || 0) || 0) * 1000),
        lrc: ''
      };
    }
    if (p === 'kw') {
      const resp = await fetch(
        `https://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=${encodeURIComponent(id)}`,
        { headers: { 'Referer': 'https://m.kuwo.cn/', 'User-Agent': MOBILE_UA } }
      );
      if (!resp.ok) return null;
      const j = (await resp.json()) as {
        data?: {
          songinfo?: { songName?: string; artist?: string; album?: string; pic?: string; duration?: string };
          lrclist?: Array<{ time?: string; lineLyric?: string }>;
        };
      };
      const si = j?.data?.songinfo;
      if (!si?.songName) return null;
      const rows = j?.data?.lrclist ?? [];
      const lrc = rows.length > 0
        ? rows.map((r) => {
          const sec = Number(r.time || 0);
          const mm = String(Math.floor(sec / 60)).padStart(2, '0');
          const ss = (sec % 60).toFixed(2).padStart(5, '0');
          return `[${mm}:${ss}]${r.lineLyric || ''}`;
        }).join('\n').slice(0, 48000)
        : '';
      return {
        title: clampText(si.songName, 160),
        artist: clampText(si.artist || '', 160),
        album: clampText(si.album || '', 160),
        albumMid: '',
        coverUrl: isTrustedCoverUrl(si.pic || ''),
        durationMs: Math.max(0, (Number(si.duration || 0) || 0) * 1000),
        lrc
      };
    }
    if (p === 'kg') {
      const resp = await fetch(
        `https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=${encodeURIComponent(id)}`,
        { headers: { 'Referer': 'https://m.kugou.com/', 'User-Agent': MOBILE_UA } }
      );
      if (!resp.ok) return null;
      const j = (await resp.json()) as { songName?: string; singerName?: string; album_img?: string; timeLength?: number };
      if (!j?.songName) return null;
      const rawImg = (j.album_img || '').replace('{size}', '400');
      return {
        title: clampText(j.songName, 160),
        artist: clampText(j.singerName || '', 160),
        album: '',
        albumMid: '',
        coverUrl: isTrustedCoverUrl(rawImg),
        durationMs: Math.max(0, (Number(j.timeLength || 0) || 0) * 1000),
        lrc: ''
      };
    }
  } catch (err) {
    console.error(JSON.stringify({ message: 'official_meta_error', platform: p, error: String(err) }));
  }
  return null;
}

export async function fetchOfficialLyricsByTrack(
  platform: string,
  trackId: string,
  options?: { hash?: string; durationMs?: number; lrcUrl?: string }
): Promise<OfficialLyricBundle> {
  const p = normalizePlatform(platform);
  const id = (trackId || '').trim();
  if (!id && !options?.lrcUrl) return { lrc: '', tlyric: '' };
  try {
    if (p === 'wy' && /^\d+$/.test(id)) {
      const resp = await fetch(
        `https://music.163.com/api/song/lyric?id=${encodeURIComponent(id)}&lv=1&tv=1`,
        { headers: { 'Referer': 'https://music.163.com/', 'User-Agent': DESKTOP_UA } }
      );
      if (resp.ok) {
        const j = (await resp.json()) as { lrc?: { lyric?: string }; tlyric?: { lyric?: string } };
        return {
          lrc: clampText(decodeHtmlEntities(j?.lrc?.lyric || ''), 48000),
          tlyric: clampText(decodeHtmlEntities(j?.tlyric?.lyric || ''), 48000)
        };
      }
    } else if (p === 'tx' && id) {
      const resp = await fetch(
        `https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=${encodeURIComponent(id)}&format=json&nobase64=1&g_tk=5381`,
        { headers: { 'Referer': 'https://y.qq.com/', 'User-Agent': DESKTOP_UA } }
      );
      if (resp.ok) {
        const j = (await resp.json()) as { lyric?: string; trans?: string };
        let main = j?.lyric || '';
        let trans = j?.trans || '';
        if (main && !main.includes('[')) {
          const decoded = decodeBase64Utf8(main);
          if (decoded.includes('[')) main = decoded;
        }
        if (trans && !trans.includes('[')) {
          const decoded = decodeBase64Utf8(trans);
          if (decoded.includes('[')) trans = decoded;
        }
        return {
          lrc: clampText(decodeHtmlEntities(main), 48000),
          tlyric: clampText(decodeHtmlEntities(trans), 48000)
        };
      }
    } else if (p === 'kw' && /^\d+$/.test(id)) {
      const resp = await fetch(
        `https://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=${encodeURIComponent(id)}`,
        { headers: { 'Referer': 'https://m.kuwo.cn/', 'User-Agent': MOBILE_UA } }
      );
      if (resp.ok) {
        const j = (await resp.json()) as { data?: { lrclist?: Array<{ time?: string; lineLyric?: string }> } };
        const rows = j?.data?.lrclist ?? [];
        if (rows.length > 0) {
          const lrc = rows
            .map((r) => {
              const sec = Number(r.time || 0);
              const mm = String(Math.floor(sec / 60)).padStart(2, '0');
              const ss = (sec % 60).toFixed(2).padStart(5, '0');
              return `[${mm}:${ss}]${r.lineLyric || ''}`;
            })
            .join('\n')
            .slice(0, 48000);
          return { lrc, tlyric: '' };
        }
      }
    } else if (p === 'kg') {
      const hash = (options?.hash || id).trim();
      if (hash) {
        const dur = Math.max(0, Number(options?.durationMs || 0) || 0);
        const searchResp = await fetch(
          `http://krcs.kugou.com/search?ver=1&man=yes&client=mobi&keyword=&duration=${dur}&hash=${encodeURIComponent(hash)}`,
          { headers: { 'User-Agent': DESKTOP_UA } }
        );
        if (searchResp.ok) {
          const sr = (await searchResp.json()) as { candidates?: Array<{ id?: string; accesskey?: string }> };
          const cand = sr?.candidates?.[0];
          if (cand?.id && cand?.accesskey) {
            const dlResp = await fetch(
              `http://lyrics.kugou.com/download?ver=1&client=pc&id=${encodeURIComponent(cand.id)}&accesskey=${encodeURIComponent(cand.accesskey)}&fmt=lrc&charset=utf8`,
              { headers: { 'User-Agent': DESKTOP_UA } }
            );
            if (dlResp.ok) {
              const dr = (await dlResp.json()) as { content?: string };
              return { lrc: clampText(decodeBase64Utf8(dr?.content || ''), 48000), tlyric: '' };
            }
          }
        }
      }
    } else if (p === 'mg' && options?.lrcUrl && isSafeExternalHttpUrl(options.lrcUrl)) {
      const host = new URL(options.lrcUrl).hostname.toLowerCase();
      if (host.endsWith('.migu.cn') || host.endsWith('.migucloud.com')) {
        const resp = await fetch(options.lrcUrl, { headers: { 'User-Agent': MOBILE_UA } });
        if (resp.ok) {
          const text = await resp.text();
          return { lrc: clampText(text, 48000), tlyric: '' };
        }
      }
    }
  } catch (err) {
    console.error(JSON.stringify({ message: 'official_lyric_error', platform: p, error: String(err) }));
  }
  return { lrc: '', tlyric: '' };
}

export async function fetchOfficialLyricsFallback(data: SharePayload): Promise<OfficialLyricBundle> {
  const p = normalizePlatform(data.platform);
  const id = (p === 'kg' ? (data.hash || data.songId) : (data.songmid || data.songId)).trim();
  return fetchOfficialLyricsByTrack(p, id, { hash: data.hash, durationMs: data.durationMs });
}

export async function searchOfficialSongs(
  platform: string,
  keyword: string,
  page: number = 1,
  limit: number = 25,
  backupBase: string = ''
): Promise<WebTrackItem[]> {
  const p = normalizePlatform(platform);
  const q = keyword.trim().slice(0, 100);
  const safePage = Math.max(1, Math.min(20, Math.floor(page) || 1));
  const safeLimit = Math.max(1, Math.min(40, Math.floor(limit) || 25));
  if (!q) return [];

  if (p === 'wy') {
    const offset = (safePage - 1) * safeLimit;
    const body = `s=${encodeURIComponent(q)}&type=1&offset=${offset}&limit=${safeLimit}&total=true`;
    type WyResp = {
      result?: {
        songs?: Array<{
          id?: string | number;
          name?: string;
          ar?: Array<{ id?: string | number; name?: string }>;
          artists?: Array<{ id?: string | number; name?: string }>;
          al?: { id?: string | number; name?: string; picUrl?: string };
          album?: { id?: string | number; name?: string; picUrl?: string };
          dt?: number;
          duration?: number;
        }>;
      };
    };
    let parsed: WyResp = {};
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        const resp = await fetch('https://music.163.com/api/cloudsearch/pc', {
          method: 'POST',
          headers: {
            'User-Agent': attempt === 0 ? DESKTOP_UA : MOBILE_UA,
            'Referer': 'https://music.163.com/',
            'Cookie': 'os=pc; appver=2.9.7',
            'X-Real-IP': '118.88.80.88',
            'Content-Type': 'application/x-www-form-urlencoded'
          },
          body
        });
        if (resp.ok) {
          const j = (await resp.json()) as WyResp;
          if (Array.isArray(j?.result?.songs) && j.result.songs.length > 0) {
            parsed = j;
            break;
          }
        }
      } catch {
        // retry on transient upstream error
      }
    }
    const out: WebTrackItem[] = [];
    for (const item of parsed?.result?.songs ?? []) {
      const id = fieldStr(item?.id);
      const title = fieldStr(item?.name);
      if (!id || !title) continue;
      const artists = item.ar ?? item.artists ?? [];
      const artistNames = artists.map((a) => fieldStr(a?.name)).filter(Boolean);
      const alb = item.al ?? item.album;
      const durMs = Math.max(0, Number(item.dt ?? item.duration ?? 0) || 0);
      out.push({
        id,
        songmid: id,
        title,
        artist: artistNames.join(' / ') || '未知歌手',
        album: fieldStr(alb?.name),
        platform: 'wy',
        coverUrl: resizeNeteaseCover(alb?.picUrl, 500),
        artistId: fieldStr(artists[0]?.id),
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

  if (p === 'tx') {
    const out: WebTrackItem[] = [];
    // Primary: shc6.y.qq.com official mobile/web search API (reliable from Cloudflare global edge IPs)
    try {
      const resp = await fetch(
        `https://shc6.y.qq.com/soso/fcgi-bin/search_for_qq_cp?w=${encodeURIComponent(q)}&p=${safePage}&n=${safeLimit}&format=json`,
        { headers: { 'User-Agent': DESKTOP_UA, 'Referer': 'https://y.qq.com/' } }
      );
      if (resp.ok) {
        const parsed = (await resp.json()) as {
          data?: {
            song?: {
              list?: Array<{
                songid?: number | string;
                songmid?: string;
                songname?: string;
                strMediaMid?: string;
                interval?: number;
                singer?: Array<{ mid?: string; name?: string }>;
                albumid?: number | string;
                albummid?: string;
                albumname?: string;
                size128?: number;
                size320?: number;
                sizeflac?: number;
              }>;
            };
          };
        };
        for (const item of parsed?.data?.song?.list ?? []) {
          const mid = fieldStr(item?.songmid);
          const numId = fieldStr(item?.songid);
          const title = decodeHtmlEntities(fieldStr(item?.songname));
          if ((!mid && !numId) || !title) continue;
          const singers = (item.singer ?? []).map((s) => decodeHtmlEntities(fieldStr(s?.name))).filter(Boolean);
          const albMid = fieldStr(item.albummid);
          const mediaMid = fieldStr(item.strMediaMid) || mid;
          const sec = Math.max(0, Number(item.interval ?? 0) || 0);
          const quals: WebTrackQuality[] = [];
          if (Number(item.size128 ?? 0) > 0) quals.push({ type: '128k', size: formatSizeMb(item.size128) });
          if (Number(item.size320 ?? 0) > 0) quals.push({ type: '320k', size: formatSizeMb(item.size320) });
          if (Number(item.sizeflac ?? 0) > 0) quals.push({ type: 'flac', size: formatSizeMb(item.sizeflac) });
          if (quals.length === 0) quals.push({ type: '128k' }, { type: '320k' }, { type: 'flac' });
          out.push({
            id: mid || numId,
            songmid: mid || numId,
            strMediaMid: mediaMid,
            albumMid: albMid,
            title,
            artist: singers.join(' / ') || '未知歌手',
            album: decodeHtmlEntities(fieldStr(item.albumname)),
            platform: 'tx',
            coverUrl: albMid ? isTrustedCoverUrl(`https://y.gtimg.cn/music/photo_new/T002R500x500M000${albMid}.jpg`) : '',
            artistId: fieldStr(item.singer?.[0]?.mid),
            albumId: fieldStr(item.albumid),
            durationMs: sec * 1000,
            interval: sec > 0 ? formatIntervalSec(sec) : '',
            qualitys: quals
          });
        }
      }
    } catch {
      // fall through to musicu.fcg fallback
    }
    if (out.length > 0) return out;

    // Fallback: u.y.qq.com musicu.fcg
    const resp = await fetch('https://u.y.qq.com/cgi-bin/musicu.fcg', {
      method: 'POST',
      headers: {
        'User-Agent': 'Mozilla/5.0 (compatible; MSIE 9.0; Windows NT 6.1; WOW64; Trident/5.0)',
        'Referer': 'https://y.qq.com/',
        'Content-Type': 'application/json;charset=utf-8'
      },
      body: JSON.stringify({
        comm: { ct: '19', cv: '1859', uin: '0' },
        req: {
          method: 'DoSearchForQQMusicDesktop',
          module: 'music.search.SearchCgiService',
          param: {
            grp: 1,
            num_per_page: safeLimit,
            page_num: safePage,
            query: q,
            search_type: 0
          }
        }
      })
    });
    if (!resp.ok) return [];
    const parsed = (await resp.json()) as {
      req?: {
        data?: {
          body?: {
            song?: {
              list?: Array<{
                id?: number | string;
                mid?: string;
                name?: string;
                title?: string;
                interval?: number;
                singer?: Array<{ mid?: string; name?: string }>;
                album?: { id?: number | string; mid?: string; name?: string };
                file?: {
                  media_mid?: string;
                  size_128mp3?: number;
                  size_320mp3?: number;
                  size_flac?: number;
                  size_hires?: number;
                };
              }>;
            };
          };
        };
      };
    };
    for (const item of parsed?.req?.data?.body?.song?.list ?? []) {
      const mid = fieldStr(item?.mid);
      const numId = fieldStr(item?.id);
      const title = decodeHtmlEntities(fieldStr(item?.title) || fieldStr(item?.name));
      if ((!mid && !numId) || !title) continue;
      const singers = (item.singer ?? []).map((s) => decodeHtmlEntities(fieldStr(s?.name))).filter(Boolean);
      const albMid = fieldStr(item.album?.mid);
      const mediaMid = fieldStr(item.file?.media_mid) || mid;
      const sec = Math.max(0, Number(item.interval ?? 0) || 0);
      const quals: WebTrackQuality[] = [];
      if (Number(item.file?.size_128mp3 ?? 0) > 0) quals.push({ type: '128k', size: formatSizeMb(item.file?.size_128mp3) });
      if (Number(item.file?.size_320mp3 ?? 0) > 0) quals.push({ type: '320k', size: formatSizeMb(item.file?.size_320mp3) });
      if (Number(item.file?.size_flac ?? 0) > 0) quals.push({ type: 'flac', size: formatSizeMb(item.file?.size_flac) });
      if (Number(item.file?.size_hires ?? 0) > 0) quals.push({ type: 'flac24bit', size: formatSizeMb(item.file?.size_hires) });
      if (quals.length === 0) quals.push({ type: '128k' }, { type: '320k' }, { type: 'flac' });
      out.push({
        id: mid || numId,
        songmid: mid || numId,
        strMediaMid: mediaMid,
        albumMid: albMid,
        title,
        artist: singers.join(' / ') || '未知歌手',
        album: decodeHtmlEntities(fieldStr(item.album?.name)),
        platform: 'tx',
        coverUrl: albMid ? isTrustedCoverUrl(`https://y.gtimg.cn/music/photo_new/T002R500x500M000${albMid}.jpg`) : '',
        artistId: fieldStr(item.singer?.[0]?.mid),
        albumId: fieldStr(item.album?.id),
        durationMs: sec * 1000,
        interval: sec > 0 ? formatIntervalSec(sec) : '',
        qualitys: quals
      });
    }
    return out;
  }

  if (p === 'kg') {
    const queryUrl = `https://songsearch.kugou.com/song_search_v2?keyword=${encodeURIComponent(q)}&page=${safePage}&pagesize=${safeLimit}&userid=0&clientver=&platform=WebFilter&filter=2&iscorrection=1&privilege_filter=0`;
    const resp = await fetch(queryUrl, { headers: { 'User-Agent': DESKTOP_UA, 'Referer': 'https://www.kugou.com/' } });
    if (!resp.ok) return [];
    const parsed = (await resp.json()) as {
      data?: {
        lists?: Array<{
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
        }>;
      };
    };
    const out: WebTrackItem[] = [];
    for (const item of parsed?.data?.lists ?? []) {
      const hash = fieldStr(item?.FileHash);
      const title = decodeHtmlEntities(fieldStr(item?.SongName));
      if (!hash || !title) continue;
      const quals: WebTrackQuality[] = [{ type: '128k', size: formatSizeMb(item.FileSize), hash }];
      const hqHash = fieldStr(item.HQFileHash);
      if (hqHash) quals.push({ type: '320k', size: formatSizeMb(item.HQFileSize), hash: hqHash });
      const sqHash = fieldStr(item.SQFileHash);
      if (sqHash) quals.push({ type: 'flac', size: formatSizeMb(item.SQFileSize), hash: sqHash });
      const resHash = fieldStr(item.ResFileHash);
      if (resHash) quals.push({ type: 'flac24bit', size: formatSizeMb(item.ResFileSize), hash: resHash });
      const sec = Math.max(0, Number(item.Duration ?? 0) || 0);
      const rawImg = fieldStr(item.Image).replace('{size}', '400');
      out.push({
        id: hash,
        hash,
        songmid: fieldStr(item.Audioid) || hash,
        title,
        artist: decodeHtmlEntities(fieldStr(item.SingerName)) || '未知歌手',
        album: decodeHtmlEntities(fieldStr(item.AlbumName)),
        platform: 'kg',
        coverUrl: isTrustedCoverUrl(rawImg),
        albumId: fieldStr(item.AlbumID),
        durationMs: sec * 1000,
        interval: sec > 0 ? formatIntervalSec(sec) : '',
        qualitys: quals
      });
    }
    return out;
  }

  if (p === 'kw') {
    const pn = Math.max(0, safePage - 1);
    const queryUrl = `http://search.kuwo.cn/r.s?client=kt&all=${encodeURIComponent(q)}&pn=${pn}&rn=${safeLimit}&uid=794762570&ver=kwplayer_ar_9.2.2.1&vipver=1&show_copyright_off=1&newver=1&ft=music&cluster=0&strategy=2012&encoding=utf8&rformat=json&vermerge=1&mobi=1&issubtitle=1`;
    const resp = await fetch(queryUrl, { headers: { 'User-Agent': DESKTOP_UA } });
    if (!resp.ok) return [];
    const parsed = (await resp.json()) as {
      abslist?: Array<{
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
      }>;
    };
    const out: WebTrackItem[] = [];
    for (const item of parsed?.abslist ?? []) {
      const rawId = fieldStr(item?.DC_TARGETID) || fieldStr(item?.MUSICRID).replace(/^MUSIC_/i, '');
      const title = decodeHtmlEntities(fieldStr(item?.NAME));
      if (!rawId || !title) continue;
      const sec = Math.max(0, Number(item.DURATION ?? 0) || 0);
      const shortPic = fieldStr(item.web_albumpic_short);
      let rawCover = '';
      if (shortPic) {
        const cleanShort = shortPic.replace(/^120\//, '500/');
        rawCover = cleanShort.startsWith('http') ? cleanShort : `https://img4.kuwo.cn/star/albumcover/${cleanShort}`;
      } else {
        rawCover = fieldStr(item.hts_MVPIC);
      }
      const minfo = fieldStr(item.N_MINFO) || fieldStr(item.MINFO);
      const quals: WebTrackQuality[] = [];
      if (minfo.includes('bitrate:128')) quals.push({ type: '128k' });
      if (minfo.includes('bitrate:320')) quals.push({ type: '320k' });
      if (minfo.includes('format:flac') || minfo.includes('bitrate:2000')) quals.push({ type: 'flac' });
      if (minfo.includes('bitrate:4000') || minfo.includes('level:hr')) quals.push({ type: 'flac24bit' });
      if (quals.length === 0) quals.push({ type: '128k' }, { type: '320k' }, { type: 'flac' });
      out.push({
        id: rawId,
        songmid: rawId,
        title,
        artist: decodeHtmlEntities(fieldStr(item.ARTIST)).replace(/\s*&\s*/g, ' / ') || '未知歌手',
        album: decodeHtmlEntities(fieldStr(item.ALBUM)),
        platform: 'kw',
        coverUrl: isTrustedCoverUrl(rawCover),
        artistId: fieldStr(item.ARTISTID),
        albumId: fieldStr(item.ALBUMID),
        durationMs: sec * 1000,
        interval: sec > 0 ? formatIntervalSec(sec) : '',
        qualitys: quals
      });
    }
    return out;
  }

  if (p === 'mg') {
    const queryUrl = `https://pd.musicapp.migu.cn/MIGUM3.0/v1.0/content/search_all.do?text=${encodeURIComponent(q)}&pageNo=${safePage}&pageSize=${safeLimit}&searchSwitch=${encodeURIComponent('{"song":1}')}`;
    const resp = await fetch(queryUrl, {
      headers: { 'User-Agent': MOBILE_UA, 'Referer': 'https://m.music.migu.cn/', 'channel': '0140210' }
    });
    if (!resp.ok) return [];
    const parsed = (await resp.json()) as {
      songResultData?: {
        result?: Array<{
          id?: string | number;
          copyrightId?: string;
          name?: string;
          singers?: Array<{ name?: string }>;
          albums?: Array<{ id?: string | number; name?: string }>;
          imgItems?: Array<{ img?: string }>;
          lyricUrl?: string;
          rateFormats?: Array<{ formatType?: string; size?: string | number }>;
          newRateFormats?: Array<{ formatType?: string; size?: string | number }>;
        }>;
      };
    };
    const out: WebTrackItem[] = [];
    for (const item of parsed?.songResultData?.result ?? []) {
      const copyrightId = fieldStr(item?.copyrightId);
      const songId = fieldStr(item?.id) || copyrightId;
      const title = decodeHtmlEntities(fieldStr(item?.name));
      if (!songId || !title) continue;
      const singers = (item.singers ?? []).map((s) => decodeHtmlEntities(fieldStr(s?.name))).filter(Boolean);
      const alb = item.albums?.[0];
      let cover = '';
      for (const img of item.imgItems ?? []) {
        const safe = isTrustedCoverUrl(fieldStr(img?.img));
        if (safe) cover = safe;
      }
      const quals: WebTrackQuality[] = [];
      for (const r of item.newRateFormats ?? item.rateFormats ?? []) {
        const ft = fieldStr(r?.formatType).toUpperCase();
        if (ft === 'PQ') quals.push({ type: '128k', size: formatSizeMb(Number(r.size ?? 0)) });
        else if (ft === 'HQ') quals.push({ type: '320k', size: formatSizeMb(Number(r.size ?? 0)) });
        else if (ft === 'SQ') quals.push({ type: 'flac', size: formatSizeMb(Number(r.size ?? 0)) });
        else if (ft === 'ZQ' || ft === 'ZQ24') quals.push({ type: 'flac24bit', size: formatSizeMb(Number(r.size ?? 0)) });
      }
      if (quals.length === 0) quals.push({ type: '128k' }, { type: '320k' }, { type: 'flac' });
      out.push({
        id: copyrightId || songId,
        songmid: songId,
        copyrightId: copyrightId || songId,
        lrcUrl: isSafeExternalHttpUrl(fieldStr(item.lyricUrl)) ? fieldStr(item.lyricUrl).replace(/^http:\/\//i, 'https://') : '',
        title,
        artist: singers.join(' / ') || '未知歌手',
        album: decodeHtmlEntities(fieldStr(alb?.name)),
        platform: 'mg',
        coverUrl: cover,
        albumId: fieldStr(alb?.id),
        durationMs: 0,
        interval: '',
        qualitys: quals
      });
    }
    if (out.length === 0 && backupBase && isSafeExternalHttpUrl(backupBase)) {
      try {
        const gdUrl = `${backupBase}${backupBase.includes('?') ? '&' : '?'}types=search&source=migu&name=${encodeURIComponent(q)}&count=${safeLimit}&pages=${safePage}`;
        const gdResp = await fetch(gdUrl, { headers: { 'User-Agent': DESKTOP_UA } });
        if (gdResp.ok) {
          const rows = (await gdResp.json()) as Array<{
            id?: string | number;
            name?: string;
            artist?: string[] | string;
            album?: string;
          }>;
          if (Array.isArray(rows)) {
            for (const r of rows) {
              const id = fieldStr(r?.id);
              const title = decodeHtmlEntities(fieldStr(r?.name));
              if (!id || !title) continue;
              const artist = Array.isArray(r.artist) ? r.artist.join(' / ') : fieldStr(r.artist);
              out.push({
                id,
                songmid: id,
                copyrightId: id,
                title,
                artist: decodeHtmlEntities(artist) || '未知歌手',
                album: decodeHtmlEntities(fieldStr(r.album)),
                platform: 'mg',
                coverUrl: '',
                durationMs: 0,
                interval: '',
                qualitys: [{ type: '128k' }, { type: '320k' }, { type: 'flac' }]
              });
            }
          }
        }
      } catch {
        // ignore fallback errors
      }
    }
    return out;
  }

  return [];
}

export async function fetchOfficialHotSearch(platform: string): Promise<HotSearchItem[]> {
  const p = normalizePlatform(platform);
  try {
    if (p === 'tx') {
      const resp = await fetch('https://u.y.qq.com/cgi-bin/musicu.fcg', {
        method: 'POST',
        headers: {
          'User-Agent': MOBILE_UA,
          'Referer': 'https://y.qq.com/',
          'Content-Type': 'application/json;charset=utf-8'
        },
        body: JSON.stringify({
          comm: { ct: 24, cv: 0 },
          hotkey: {
            module: 'music.musicsearch.HotkeyService',
            method: 'GetHotkeyForQQMusicMobile',
            param: { searchid: '', remoteplace: 'txt.mqq.all' }
          }
        })
      });
      if (resp.ok) {
        const parsed = (await resp.json()) as {
          hotkey?: { data?: { vec_hotkey?: Array<{ title?: string; query?: string; description?: string }> } };
        };
        const out: HotSearchItem[] = [];
        for (const item of (parsed?.hotkey?.data?.vec_hotkey ?? []).slice(0, 18)) {
          const word = decodeHtmlEntities(fieldStr(item?.title));
          const query = decodeHtmlEntities(fieldStr(item?.query)) || word;
          if (!word) continue;
          const desc = fieldStr(item?.description);
          const badge = desc.includes('新') ? '新' : (desc.includes('热') ? '热' : '');
          out.push({ word, query, badge });
        }
        if (out.length > 0) return out;
      }
    }

    // Default / wy hot search (also acts as fallback for kg/kw/mg)
    const resp = await fetch('https://music.163.com/api/search/hot', {
      method: 'POST',
      headers: {
        'User-Agent': MOBILE_UA,
        'Referer': 'https://music.163.com/',
        'Content-Type': 'application/x-www-form-urlencoded'
      },
      body: 'type=1111'
    });
    if (resp.ok) {
      const parsed = (await resp.json()) as {
        result?: { hots?: Array<{ first?: string; iconType?: number }> };
      };
      const out: HotSearchItem[] = [];
      for (const item of (parsed?.result?.hots ?? []).slice(0, 18)) {
        const word = fieldStr(item?.first);
        if (!word) continue;
        const badge = item.iconType === 1 ? '热' : (item.iconType === 2 ? '新' : '');
        out.push({ word, query: word, badge });
      }
      if (out.length > 0) return out;
    }
  } catch (err) {
    console.error(JSON.stringify({ message: 'official_hot_error', platform: p, error: String(err) }));
  }
  return [
    { word: '晴天', query: '晴天', badge: '热' },
    { word: '稻香', query: '稻香', badge: '' },
    { word: '林俊杰', query: '林俊杰', badge: '' },
    { word: '邓紫棋', query: '邓紫棋', badge: '' },
    { word: '陈奕迅', query: '陈奕迅', badge: '' },
    { word: '方大同', query: '方大同', badge: '' }
  ];
}

export async function resolveBackupAudioUrl(
  platform: string,
  trackId: string,
  env: Env,
  br: number = 320,
  backupApiOverride: string = ''
): Promise<string> {
  const backupBase = (backupApiOverride || env.BACKUP_AUDIO_API || '').trim();
  if (!backupBase || !isSafeExternalHttpUrl(backupBase)) return '';
  const sourceMap: Record<string, string> = {
    wy: 'netease',
    tx: 'tencent',
    kg: 'kugou',
    kw: 'kuwo',
    mg: 'migu'
  };
  const src = sourceMap[normalizePlatform(platform)] || 'netease';
  const id = (trackId || '').trim();
  if (!id) return '';
  try {
    const url = `${backupBase}${backupBase.includes('?') ? '&' : '?'}types=url&source=${encodeURIComponent(src)}&id=${encodeURIComponent(id)}&br=${encodeURIComponent(String(br))}`;
    const resp = await fetch(url, { headers: { 'User-Agent': 'SoundIsleShareWorker/1.5' } });
    if (!resp.ok) return '';
    const j = (await resp.json()) as { url?: string };
    const resolved = (j?.url || '').trim();
    return isSafeExternalHttpUrl(resolved) ? resolved : '';
  } catch {
    return '';
  }
}

export async function probeAudioUrl(
  targetUrl: string,
  platform: string
): Promise<{ ok: boolean; status: number; contentType: string; error?: string }> {
  if (!isSafeExternalHttpUrl(targetUrl)) {
    return { ok: false, status: 400, contentType: '', error: '音频链接不合法或指向受限地址' };
  }
  const baseHeaders = {
    'Referer': platformReferer(platform),
    'User-Agent': DESKTOP_UA
  };
  try {
    const rangeResp = await fetch(targetUrl, {
      method: 'GET',
      headers: { ...baseHeaders, 'Range': 'bytes=0-63' },
      redirect: 'follow',
      signal: AbortSignal.timeout(12000)
    });
    const ct = rangeResp.headers.get('content-type') || '';
    const ok = (rangeResp.ok || rangeResp.status === 206) && isAllowedAudioMime(ct);
    await rangeResp.body?.cancel();
    if (ok) {
      return { ok: true, status: rangeResp.status, contentType: ct };
    }
    if (rangeResp.status === 416 || rangeResp.status === 405) {
      const headResp = await fetch(targetUrl, {
        method: 'HEAD',
        headers: baseHeaders,
        redirect: 'follow',
        signal: AbortSignal.timeout(10000)
      });
      const hct = headResp.headers.get('content-type') || '';
      await headResp.body?.cancel();
      if (headResp.ok && isAllowedAudioMime(hct)) {
        return { ok: true, status: headResp.status, contentType: hct };
      }
      return { ok: false, status: headResp.status, contentType: hct, error: `上游返回非音频内容（${hct || headResp.status}）` };
    }
    return {
      ok: false,
      status: rangeResp.status,
      contentType: ct,
      error: !isAllowedAudioMime(ct)
        ? `目标链接不是有效音频文件（Content-Type: ${ct || 'unknown'}）`
        : `音频链接不可访问（HTTP ${rangeResp.status}）`
    };
  } catch (err) {
    return { ok: false, status: 0, contentType: '', error: '无法连接该音频链接：' + String(err) };
  }
}

export async function streamDirectAudioUrl(
  targetUrl: string,
  platform: string,
  request: Request,
  cacheControl: string = 'private, max-age=60'
): Promise<Response | null> {
  if (!targetUrl || !isSafeExternalHttpUrl(targetUrl)) return null;
  const isHead = request.method === 'HEAD';
  const headers = new Headers();
  headers.set('Referer', platformReferer(platform));
  headers.set('User-Agent', DESKTOP_UA);
  const range = request.headers.get('range');
  if (range) {
    headers.set('Range', range);
  }
  try {
    const upstream = await fetch(targetUrl, {
      method: isHead ? 'HEAD' : 'GET',
      headers,
      redirect: 'follow'
    });
    const ct = upstream.headers.get('content-type') || '';
    if (!(upstream.ok || upstream.status === 206) || !isAllowedAudioMime(ct)) {
      await upstream.body?.cancel();
      return null;
    }
    const outHeaders = new Headers();
    const upstreamCt = ct.trim();
    outHeaders.set('Content-Type', upstreamCt && upstreamCt !== 'application/octet-stream' ? upstreamCt : 'audio/mpeg');
    const cl = upstream.headers.get('content-length');
    if (cl) outHeaders.set('Content-Length', cl);
    const cr = upstream.headers.get('content-range');
    if (cr) outHeaders.set('Content-Range', cr);
    outHeaders.set('Accept-Ranges', upstream.headers.get('accept-ranges') || 'bytes');
    outHeaders.set('Cache-Control', cacheControl);
    outHeaders.set('Access-Control-Allow-Origin', '*');
    outHeaders.set('X-Content-Type-Options', 'nosniff');

    return new Response(isHead ? null : upstream.body, {
      status: upstream.status,
      headers: outHeaders
    });
  } catch {
    return null;
  }
}

export async function streamAudioFromCandidates(
  data: SharePayload,
  request: Request,
  env: Env,
  resolveEffectiveBackup?: () => Promise<string>
): Promise<Response> {
  const urlObj = new URL(request.url);
  const cacheControl = urlObj.searchParams.has('v') ? 'private, max-age=30' : 'public, max-age=180';

  let proxied = await streamDirectAudioUrl(data.audioUrl, data.platform, request, cacheControl);
  if (!proxied) {
    const canonicalId = (data.songmid || data.hash || data.copyrightId || data.songId || '').trim();
    const overrideBase = resolveEffectiveBackup ? await resolveEffectiveBackup() : '';
    const freshUrl = await resolveBackupAudioUrl(data.platform, canonicalId, env, 320, overrideBase);
    proxied = await streamDirectAudioUrl(freshUrl, data.platform, request, cacheControl);
  }

  if (!proxied) {
    return new Response('Audio stream unavailable', {
      status: 410,
      headers: { 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'no-store' }
    });
  }
  return proxied;
}
