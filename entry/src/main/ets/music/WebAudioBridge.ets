export const WEB_BRIDGE_NAME = 'soundIsleWebBridge';

export interface WebQueueItem {
  index: number;
  trackId: string;
  title: string;
  artist: string;
  album: string;
  cover: string;
  durationMs: number;
  source?: string;
  hasHires?: boolean;
  picId?: string;
  lyricId?: string;
}

export interface WebSheetSummary {
  sheetIndex: number;
  id: string;
  name: string;
  cover: string;
  creator: string;
  trackCount: number;
  loaded: boolean;
}

export interface WebSheetDetailPayload {
  sheetIndex: number;
  id: string;
  name: string;
  cover: string;
  creator: string;
  loading: boolean;
  error: string;
  tracks: WebQueueItem[];
}

export interface WebSearchPayload {
  reqId: number;
  keyword: string;
  source: string;
  searchType: string;
  loading: boolean;
  hasMore: boolean;
  error: string;
  items: WebQueueItem[];
}

export interface WebSheetImportPayload {
  id: string;
  name: string;
  cover: string;
  creator: string;
  uid: string;
  uname: string;
  tracks: WebQueueItem[];
}

export interface WebPlaybackState {
  trackId: string;
  title: string;
  artist: string;
  album: string;
  cover: string;
  lyric: string;
  lyricChanged: boolean;
  playing: boolean;
  buffering: boolean;
  ended: boolean;
  currentTimeMs: number;
  durationMs: number;
  bufferedTimeMs: number;
  hasAudio: boolean;
  hasPrev: boolean;
  hasNext: boolean;
  prevId: string;
  nextId: string;
  pageUrl: string;
  audioUrl: string;
  loopMode: number;
  bitrate: number;
  actualBitrate: number;
  queueChanged: boolean;
  queue: WebQueueItem[];
  queueIndex: number;
  queueName: string;
}

export interface WebPlaybackController {
  play: () => void;
  pause: () => void;
  stop: () => void;
  previous: () => void;
  next: () => void;
  seek: (positionMs: number) => void;
  playIndex: (index: number) => void;
  setLoopMode: (mode: number) => void;
  setBitrate: (bitrate: number) => void;
  setSleepStopAfterTrack: (enabled: boolean) => void;
  sleepStopNow: () => void;
  listSheets: () => void;
  loadSheet: (sheetIndex: number, forceReload?: boolean) => void;
  importSheet: (payload: WebSheetImportPayload) => void;
  playSheetTrack: (sheetIndex: number, trackIndex: number) => void;
  playCustomQueue: (tracks: WebQueueItem[], targetIndex: number, queueName: string) => void;
  appendQueueTracks: (tracks: WebQueueItem[]) => void;
  searchWeb: (reqId: number, keyword: string, source: string, searchType: string) => void;
  searchWebMore: (reqId: number) => void;
  sleep: () => void;
  wake: () => void;
  goBack: () => boolean;
  reloadHome: () => void;
}

interface RawWebQueueItem {
  index?: number;
  trackId?: string;
  title?: string;
  artist?: string;
  album?: string;
  cover?: string;
  durationMs?: number;
  source?: string;
  hasHires?: boolean;
}

interface RawWebSheetSummary {
  sheetIndex?: number;
  id?: string | number;
  name?: string;
  cover?: string;
  creator?: string;
  trackCount?: number;
  loaded?: boolean;
}

interface RawWebSheetsPayload {
  sheets?: RawWebSheetSummary[];
}

interface RawWebSheetDetailPayload {
  sheetIndex?: number;
  id?: string | number;
  name?: string;
  cover?: string;
  creator?: string;
  loading?: boolean;
  error?: string;
  tracks?: RawWebQueueItem[];
}

interface RawWebSearchPayload {
  reqId?: number;
  keyword?: string;
  source?: string;
  searchType?: string;
  loading?: boolean;
  hasMore?: boolean;
  error?: string;
  items?: RawWebQueueItem[];
}

interface RawWebPlaybackPayload {
  trackId?: string;
  title?: string;
  artist?: string;
  album?: string;
  cover?: string;
  lyric?: string;
  lyricChanged?: boolean;
  playing?: boolean;
  buffering?: boolean;
  ended?: boolean;
  currentTimeMs?: number;
  durationMs?: number;
  bufferedTimeMs?: number;
  hasAudio?: boolean;
  hasPrev?: boolean;
  hasNext?: boolean;
  prevId?: string;
  nextId?: string;
  pageUrl?: string;
  audioUrl?: string;
  loopMode?: number;
  bitrate?: number;
  actualBitrate?: number;
  queueChanged?: boolean;
  queue?: RawWebQueueItem[];
  queueIndex?: number;
  queueName?: string;
}

export function emptyWebPlaybackState(): WebPlaybackState {
  return {
    trackId: '',
    title: '',
    artist: '',
    album: '',
    cover: '',
    lyric: '',
    lyricChanged: false,
    playing: false,
    buffering: false,
    ended: false,
    currentTimeMs: 0,
    durationMs: 0,
    bufferedTimeMs: 0,
    hasAudio: false,
    hasPrev: false,
    hasNext: false,
    prevId: '',
    nextId: '',
    pageUrl: '',
    audioUrl: '',
    loopMode: 0,
    bitrate: 320,
    actualBitrate: 0,
    queueChanged: false,
    queue: [],
    queueIndex: -1,
    queueName: ''
  };
}

function cleanText(value: string | undefined): string {
  return typeof value === 'string' ? value.trim() : '';
}

function cleanLyric(value: string | undefined): string {
  if (typeof value !== 'string') {
    return '';
  }
  const trimmed = value.trim();
  if (!trimmed || !trimmed.includes('[')) {
    return '';
  }
  return trimmed.length > 24576 ? trimmed.slice(0, 24576) : trimmed;
}

function cleanMs(value: number | undefined): number {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0) {
    return 0;
  }
  return Math.round(value);
}

function cleanHttpUrl(value: string | undefined): string {
  const str = cleanText(value);
  return /^https?:\/\/[^\s]+$/i.test(str) ? str : '';
}

function cleanLoopMode(value: number | undefined): number {
  if (value === 1 || value === 2) {
    return value;
  }
  return 0;
}

function cleanBitrate(value: number | undefined, fallback: number): number {
  if (typeof value === 'number' && Number.isFinite(value) && value > 0) {
    return Math.round(value);
  }
  return fallback;
}

function parseWebQueue(items: RawWebQueueItem[] | undefined): WebQueueItem[] {
  if (!Array.isArray(items) || items.length === 0) {
    return [];
  }
  const out: WebQueueItem[] = [];
  for (let i = 0; i < items.length; i++) {
    const raw = items[i];
    if (!raw) {
      continue;
    }
    const title = cleanText(raw.title);
    if (!title) {
      continue;
    }
    const idx = typeof raw.index === 'number' && Number.isFinite(raw.index) && raw.index >= 0
      ? Math.round(raw.index)
      : i;
    out.push({
      index: idx,
      trackId: cleanText(raw.trackId) || ('gdweb:' + String(idx)),
      title: title,
      artist: cleanText(raw.artist) || '未知歌手',
      album: cleanText(raw.album),
      cover: cleanHttpUrl(raw.cover),
      durationMs: cleanMs(raw.durationMs),
      source: cleanText(raw.source),
      hasHires: raw.hasHires === true
    });
  }
  return out;
}

export function parseWebPlaybackPayload(rawJson: string): WebPlaybackState | undefined {
  if (!rawJson || !rawJson.startsWith('{')) {
    return undefined;
  }
  try {
    const parsed = JSON.parse(rawJson) as RawWebPlaybackPayload;
    const rawQueueIndex = typeof parsed.queueIndex === 'number' && Number.isFinite(parsed.queueIndex)
      ? Math.round(parsed.queueIndex)
      : -1;
    return {
      trackId: cleanText(parsed.trackId),
      title: cleanText(parsed.title),
      artist: cleanText(parsed.artist),
      album: cleanText(parsed.album),
      cover: cleanHttpUrl(parsed.cover),
      lyric: cleanLyric(parsed.lyric),
      lyricChanged: parsed.lyricChanged === true,
      playing: parsed.playing === true,
      buffering: parsed.buffering === true,
      ended: parsed.ended === true,
      currentTimeMs: cleanMs(parsed.currentTimeMs),
      durationMs: cleanMs(parsed.durationMs),
      bufferedTimeMs: cleanMs(parsed.bufferedTimeMs),
      hasAudio: parsed.hasAudio === true,
      hasPrev: parsed.hasPrev === true,
      hasNext: parsed.hasNext === true,
      prevId: cleanText(parsed.prevId),
      nextId: cleanText(parsed.nextId),
      pageUrl: cleanHttpUrl(parsed.pageUrl),
      audioUrl: cleanHttpUrl(parsed.audioUrl),
      loopMode: cleanLoopMode(parsed.loopMode),
      bitrate: cleanBitrate(parsed.bitrate, 320),
      actualBitrate: cleanBitrate(parsed.actualBitrate, 0),
      queueChanged: parsed.queueChanged === true,
      queue: parsed.queueChanged === true ? parseWebQueue(parsed.queue) : [],
      queueIndex: rawQueueIndex,
      queueName: cleanText(parsed.queueName)
    };
  } catch (_) {
    return undefined;
  }
}

export function parseWebSheetsPayload(rawJson: string): WebSheetSummary[] | undefined {
  if (!rawJson || !rawJson.startsWith('{')) {
    return undefined;
  }
  try {
    const parsed = JSON.parse(rawJson) as RawWebSheetsPayload;
    const list = Array.isArray(parsed.sheets) ? parsed.sheets : [];
    const out: WebSheetSummary[] = [];
    for (let i = 0; i < list.length; i++) {
      const s = list[i];
      if (!s) {
        continue;
      }
      const name = cleanText(s.name);
      if (!name) {
        continue;
      }
      const sheetIndex = typeof s.sheetIndex === 'number' && Number.isFinite(s.sheetIndex)
        ? Math.round(s.sheetIndex)
        : -1;
      if (sheetIndex < 0) {
        continue;
      }
      out.push({
        sheetIndex: sheetIndex,
        id: typeof s.id === 'number' || typeof s.id === 'string' ? String(s.id).trim() : '',
        name: name,
        cover: cleanHttpUrl(s.cover),
        creator: cleanText(s.creator) || 'GD 音乐台网页版',
        trackCount: typeof s.trackCount === 'number' && Number.isFinite(s.trackCount) && s.trackCount >= 0
          ? Math.round(s.trackCount)
          : 0,
        loaded: s.loaded === true
      });
    }
    return out;
  } catch (_) {
    return undefined;
  }
}

export function parseWebSheetDetailPayload(rawJson: string): WebSheetDetailPayload | undefined {
  if (!rawJson || !rawJson.startsWith('{')) {
    return undefined;
  }
  try {
    const parsed = JSON.parse(rawJson) as RawWebSheetDetailPayload;
    return {
      sheetIndex: typeof parsed.sheetIndex === 'number' && Number.isFinite(parsed.sheetIndex)
        ? Math.round(parsed.sheetIndex)
        : -1,
      id: typeof parsed.id === 'number' || typeof parsed.id === 'string' ? String(parsed.id).trim() : '',
      name: cleanText(parsed.name) || '网页歌单',
      cover: cleanHttpUrl(parsed.cover),
      creator: cleanText(parsed.creator) || 'GD 音乐台网页版',
      loading: parsed.loading === true,
      error: cleanText(parsed.error),
      tracks: parseWebQueue(parsed.tracks)
    };
  } catch (_) {
    return undefined;
  }
}

export function parseWebSearchPayload(rawJson: string): WebSearchPayload | undefined {
  if (!rawJson || !rawJson.startsWith('{')) {
    return undefined;
  }
  try {
    const parsed = JSON.parse(rawJson) as RawWebSearchPayload;
    return {
      reqId: typeof parsed.reqId === 'number' && Number.isFinite(parsed.reqId) ? Math.round(parsed.reqId) : 0,
      keyword: cleanText(parsed.keyword),
      source: cleanText(parsed.source),
      searchType: cleanText(parsed.searchType) || 'track',
      loading: parsed.loading === true,
      hasMore: parsed.hasMore === true,
      error: cleanText(parsed.error),
      items: parseWebQueue(parsed.items)
    };
  } catch (_) {
    return undefined;
  }
}

export class WebAudioJsProxy {
  private readonly onState: (state: WebPlaybackState) => void;
  private readonly onSheets: (sheets: WebSheetSummary[]) => void;
  private readonly onSheetDetail: (detail: WebSheetDetailPayload) => void;
  private readonly onSearch: (result: WebSearchPayload) => void;

  constructor(
    onState: (state: WebPlaybackState) => void,
    onSheets: (sheets: WebSheetSummary[]) => void,
    onSheetDetail: (detail: WebSheetDetailPayload) => void,
    onSearch: (result: WebSearchPayload) => void
  ) {
    this.onState = onState;
    this.onSheets = onSheets;
    this.onSheetDetail = onSheetDetail;
    this.onSearch = onSearch;
  }

  reportState(rawJson: string): void {
    const parsed = parseWebPlaybackPayload(rawJson);
    if (parsed) {
      this.onState(parsed);
    }
  }

  reportSheets(rawJson: string): void {
    const parsed = parseWebSheetsPayload(rawJson);
    if (parsed) {
      this.onSheets(parsed);
    }
  }

  reportSheetTracks(rawJson: string): void {
    const parsed = parseWebSheetDetailPayload(rawJson);
    if (parsed) {
      this.onSheetDetail(parsed);
    }
  }

  reportSearch(rawJson: string): void {
    const parsed = parseWebSearchPayload(rawJson);
    if (parsed) {
      this.onSearch(parsed);
    }
  }
}

export function buildWebControlScript(command: string, argNum: number = 0): string {
  if (
    command === 'seek' ||
    command === 'playIndex' ||
    command === 'setLoopMode' ||
    command === 'setBitrate' ||
    command === 'setSleepStopAfterTrack' ||
    command === 'setSuspended' ||
    command === 'loadSheet' ||
    command === 'reloadSheet' ||
    command === 'searchWebMore'
  ) {
    const safeVal = Number.isFinite(argNum) ? Math.round(argNum) : 0;
    return '(function(){try{if(window.__soundIsleControl&&typeof window.__soundIsleControl["' + command +
      '"]==="function"){window.__soundIsleControl["' + command + '"](' + safeVal + ');}}catch(e){}})();';
  }
  return '(function(){try{if(window.__soundIsleControl&&typeof window.__soundIsleControl["' + command +
    '"]==="function"){window.__soundIsleControl["' + command + '"]();}}catch(e){}})();';
}

export function buildWebImportSheetScript(payload: WebSheetImportPayload): string {
  return '(function(){try{if(window.__soundIsleControl&&typeof window.__soundIsleControl.importSheet==="function"){' +
    'window.__soundIsleControl.importSheet(' + JSON.stringify(payload) + ');}}catch(e){}})();';
}

export function buildWebPlaySheetTrackScript(sheetIndex: number, trackIndex: number): string {
  const s = Number.isFinite(sheetIndex) ? Math.round(sheetIndex) : 0;
  const t = Number.isFinite(trackIndex) ? Math.round(trackIndex) : 0;
  return '(function(){try{if(window.__soundIsleControl&&typeof window.__soundIsleControl.playSheetTrack==="function"){' +
    'window.__soundIsleControl.playSheetTrack(' + s + ',' + t + ');}}catch(e){}})();';
}

export function buildWebPlayCustomQueueScript(tracks: WebQueueItem[], targetIndex: number, queueName: string): string {
  const safeIdx = Number.isFinite(targetIndex) && targetIndex >= 0 ? Math.round(targetIndex) : 0;
  return '(function(){try{if(window.__soundIsleControl&&typeof window.__soundIsleControl.playCustomQueue==="function"){' +
    'window.__soundIsleControl.playCustomQueue(' + JSON.stringify(tracks) + ',' + safeIdx + ',' +
    JSON.stringify(queueName || '无感播放队列') + ');}}catch(e){}})();';
}

export function buildWebAppendQueueScript(tracks: WebQueueItem[]): string {
  return '(function(){try{if(window.__soundIsleControl&&typeof window.__soundIsleControl.appendQueueTracks==="function"){' +
    'window.__soundIsleControl.appendQueueTracks(' + JSON.stringify(tracks) + ');}}catch(e){}})();';
}

export function buildWebSearchScript(reqId: number, keyword: string, source: string, searchType: string): string {
  const safeReq = Number.isFinite(reqId) ? Math.round(reqId) : 0;
  return '(function(){try{if(window.__soundIsleControl&&typeof window.__soundIsleControl.searchWeb==="function"){' +
    'window.__soundIsleControl.searchWeb(' + safeReq + ',' + JSON.stringify(keyword || '') + ',' +
    JSON.stringify(source || 'netease') + ',' + JSON.stringify(searchType || 'track') + ');}}catch(e){}})();';
}

// Standard HTML5 Audio + MediaSession + Web Player UI bridge injected into ArkWeb.
// Syncs track title, artist, album, cover, lyrics, queue, loop mode, progress, buffered time,
// sleep-stop guard, and prev/next/seek/playIndex with HarmonyOS AVSession & native UI.
export const WEB_AUDIO_BRIDGE_SCRIPT: string = `(function() {
  if (window.__soundIsleBridgeInstalledV3) {
    if (window.__soundIsleControl && window.__soundIsleControl.sync) {
      window.__soundIsleControl.sync(true);
    }
    return;
  }
  window.__soundIsleBridgeInstalledV3 = true;

  var lastSig = '';
  var lastLyricKey = '';
  var lastQueueSig = '';
  var lastTimePush = 0;
  var switchingUntil = 0;
  var autoPlayUntil = 0;
  var coverElBound = null;
  var orderBtnBound = null;
  var sleepStopAfterTrack = false;
  var sleepHardStopUntil = 0;
  var pendingEndedFlag = false;
  var activeSheetTitle = '';
  var pollTimer = -1;
  var suspended = false;
  var preferredBitrate = 0;
  var customQueueSeq = 0;
  var lastObservedAudio = null;
  var lastObservedSrc = '';
  var lastObservedTimeSec = -1;
  var lastTimeAdvanceWall = 0;
  var stallRecoveryStage = 0;
  var lastRecoveryWall = 0;
  var pendingResumeTimeSec = -1;
  var pendingResumeTrackKey = '';

  function resetStallWatch(clearPendingResume) {
    lastObservedTimeSec = -1;
    lastTimeAdvanceWall = Date.now();
    stallRecoveryStage = 0;
    lastRecoveryWall = 0;
    if (clearPendingResume) {
      pendingResumeTimeSec = -1;
      pendingResumeTrackKey = '';
    }
  }

  function currentTrackObjAndKey() {
    try {
      if (!window.rem || !window.musicList) { return null; }
      var plIdx = (window.rem.playlist !== void 0 && window.musicList[window.rem.playlist]) ? window.rem.playlist : 1;
      var sheet = window.musicList[plIdx];
      var playIdx = window.rem.playid;
      if (!sheet || !Array.isArray(sheet.item) || playIdx === void 0 || !sheet.item[playIdx]) { return null; }
      var cur = sheet.item[playIdx];
      return {
        cur: cur,
        key: (cur.source ? String(cur.source) : 'netease') + ':' + String(cur.id || playIdx)
      };
    } catch (e) {
      return null;
    }
  }

  function applyPendingResumeIfNeeded(el) {
    if (!el || pendingResumeTimeSec <= 0.5) { return; }
    var info = currentTrackObjAndKey();
    if (pendingResumeTrackKey && info && info.key !== pendingResumeTrackKey) {
      pendingResumeTimeSec = -1;
      pendingResumeTrackKey = '';
      return;
    }
    var target = pendingResumeTimeSec;
    pendingResumeTimeSec = -1;
    pendingResumeTrackKey = '';
    try {
      var dur = isFinite(el.duration) && el.duration > 0 ? el.duration : 0;
      var safeTarget = dur > 1.5 ? Math.min(target, dur - 1.0) : target;
      if (Math.abs((el.currentTime || 0) - safeTarget) > 0.6) {
        el.currentTime = Math.max(0, safeTarget);
      }
      lastObservedTimeSec = el.currentTime || safeTarget;
      lastTimeAdvanceWall = Date.now();
      if (Date.now() >= sleepHardStopUntil && el.paused) {
        var rp = el.play();
        if (rp && typeof rp.catch === 'function') { rp.catch(function() {}); }
      }
    } catch (e) {}
  }

  function reloadStreamWithFreshUrl(audio, resumeSec, force320) {
    var info = currentTrackObjAndKey();
    var now = Date.now();
    switchingUntil = now + 8500;
    autoPlayUntil = now + 10000;
    lastTimeAdvanceWall = now;
    if (info && info.cur && typeof window.ajaxUrl === 'function') {
      var cur = info.cur;
      var savedBr = (window.rem && typeof window.rem.br === 'number') ? window.rem.br : 320;
      pendingResumeTimeSec = resumeSec > 0.5 ? resumeSec : -1;
      pendingResumeTrackKey = info.key;
      cur.url = null;
      if (force320 && window.rem && savedBr > 320) {
        window.rem.br = 320;
      }
      var restored = false;
      var restoreBr = function() {
        if (!restored && force320 && window.rem) {
          restored = true;
          window.rem.br = savedBr;
        }
      };
      setTimeout(restoreBr, 6000);
      try {
        window.ajaxUrl(cur, function(fresh) {
          restoreBr();
          if (Date.now() < sleepHardStopUntil) { return; }
          var nextUrl = (fresh && fresh.url) ? String(fresh.url) : '';
          if (!nextUrl) { return; }
          try {
            audio.src = nextUrl;
            audio.load();
            var p = audio.play();
            if (p && typeof p.catch === 'function') { p.catch(function() {}); }
          } catch (e) {}
          report(true);
        });
      } catch (e) {
        restoreBr();
      }
    } else {
      var oldSrc = audio.currentSrc || audio.src || '';
      if (oldSrc) {
        pendingResumeTimeSec = resumeSec > 0.5 ? resumeSec : -1;
        pendingResumeTrackKey = info ? info.key : '';
        try {
          audio.src = oldSrc;
          audio.load();
          var p2 = audio.play();
          if (p2 && typeof p2.catch === 'function') { p2.catch(function() {}); }
        } catch (e) {}
      }
    }
    report(true);
  }

  function recoverStalledAudio(audio, resumeSec, hadMediaError) {
    if (!audio || Date.now() < sleepHardStopUntil) { return; }
    var now = Date.now();
    if (now - lastRecoveryWall < 3600) { return; }
    if (hadMediaError && stallRecoveryStage === 0) {
      stallRecoveryStage = 1;
    }
    if (stallRecoveryStage === 0) {
      // Stage 1: Lightweight buffer nudge / play resume
      stallRecoveryStage = 1;
      lastRecoveryWall = now;
      switchingUntil = now + 5000;
      autoPlayUntil = now + 8000;
      try {
        var dur = isFinite(audio.duration) && audio.duration > 0 ? audio.duration : 0;
        if (resumeSec > 0 && (!dur || resumeSec < dur - 1.5)) {
          audio.currentTime = resumeSec + 0.08;
        }
        var p = audio.play();
        if (p && typeof p.catch === 'function') { p.catch(function() {}); }
      } catch (e) {}
      report(true);
    } else if (stallRecoveryStage === 1) {
      // Stage 2: Re-fetch brand-new signed CDN stream URL & seek right back to exact timestamp!
      stallRecoveryStage = 2;
      lastRecoveryWall = now;
      reloadStreamWithFreshUrl(audio, resumeSec, false);
    } else if (stallRecoveryStage === 2) {
      // Stage 3: Lossless FLAC/Hi-Res stream failed -> seamless 320k fallback at exact timestamp
      stallRecoveryStage = 3;
      lastRecoveryWall = now;
      var curBr = (window.rem && typeof window.rem.br === 'number') ? window.rem.br : 320;
      reloadStreamWithFreshUrl(audio, resumeSec, curBr > 320);
    }
  }

  function checkAudioStall(audio) {
    if (!audio || audio.paused || audio.ended || Date.now() < sleepHardStopUntil || !(audio.currentSrc || audio.src)) {
      return;
    }
    var now = Date.now();
    var curSec = isFinite(audio.currentTime) && audio.currentTime >= 0 ? audio.currentTime : 0;
    var durSec = isFinite(audio.duration) && audio.duration > 0 ? audio.duration : 0;
    var srcKey = String(audio.currentSrc || audio.src || '');
    if (audio !== lastObservedAudio || srcKey !== lastObservedSrc) {
      lastObservedAudio = audio;
      lastObservedSrc = srcKey;
      lastObservedTimeSec = curSec;
      lastTimeAdvanceWall = now;
      return;
    }
    if (lastObservedTimeSec < 0) {
      lastObservedTimeSec = curSec;
      lastTimeAdvanceWall = now;
      return;
    }
    if (Math.abs(curSec - lastObservedTimeSec) >= 0.12 && audio.readyState >= 3) {
      lastObservedTimeSec = curSec;
      lastTimeAdvanceWall = now;
      if (stallRecoveryStage > 0 && now - lastRecoveryWall > 8000) {
        stallRecoveryStage = 0;
      }
      return;
    }
    if (durSec > 0 && curSec >= durSec - 0.8) {
      return;
    }
    if (now - lastTimeAdvanceWall >= 3800 && now - lastRecoveryWall >= 3800) {
      recoverStalledAudio(audio, curSec, false);
    }
  }

  function stopPoller() {
    if (pollTimer >= 0) {
      clearInterval(pollTimer);
      pollTimer = -1;
    }
  }

  function startPoller() {
    suspended = false;
    if (pollTimer >= 0) { return; }
    pollTimer = setInterval(function() {
      if (suspended) {
        stopPoller();
        return;
      }
      scanAndBind();
      checkAudioStall(primaryAudio());
      report(false);
    }, 1000);
  }

  function toAbsUrl(raw) {
    if (!raw || typeof raw !== 'string') { return ''; }
    var trimmed = raw.trim();
    if (!trimmed || trimmed.indexOf('data:') === 0 || trimmed.indexOf('blob:') === 0) { return ''; }
    if (trimmed.indexOf('//') === 0) {
      trimmed = window.location.protocol + trimmed;
    }
    try {
      var abs = new URL(trimmed, window.location.href).href;
      if (abs.indexOf('player_cover.png') >= 0) { return ''; }
      return /^https?:\\/\\//i.test(abs) ? abs : '';
    } catch (e) {
      return '';
    }
  }

  function normalizeArtist(val) {
    if (!val) { return ''; }
    if (Object.prototype.toString.call(val) === '[object Array]') {
      return val.join(' / ').trim();
    }
    return String(val).trim();
  }

  function collectAudios() {
    var list = [];
    try {
      var nodes = document.querySelectorAll('audio, video');
      for (var i = 0; i < nodes.length; i++) {
        if (nodes[i] && list.indexOf(nodes[i]) < 0) {
          list.push(nodes[i]);
        }
      }
    } catch (e) {}
    try {
      if (window.rem && window.rem.audio && window.rem.audio[0] && list.indexOf(window.rem.audio[0]) < 0) {
        list.push(window.rem.audio[0]);
      }
    } catch (e) {}
    return list;
  }

  function primaryAudio() {
    var list = collectAudios();
    for (var i = 0; i < list.length; i++) {
      if (!list[i].paused && !list[i].ended) { return list[i]; }
    }
    for (var j = 0; j < list.length; j++) {
      if (list[j].currentSrc || list[j].src) { return list[j]; }
    }
    return list.length > 0 ? list[0] : null;
  }

  // Live GD Studio player.js mapping:
  // rem.order === 1 -> btn-order-single (单曲循环) -> native loopMode 2
  // rem.order === 2 -> btn-order-list   (列表循环) -> native loopMode 0
  // rem.order === 3/4 -> btn-order-random / embeat (随机播放) -> native loopMode 1
  function readWebLoopMode() {
    try {
      if (window.rem && typeof window.rem.order === 'number') {
        if (window.rem.order === 1) { return 2; } // single
        if (window.rem.order === 3 || window.rem.order === 4) { return 1; } // shuffle
        return 0; // list (rem.order === 2)
      }
    } catch (e) {}
    try {
      var orderBtn = document.querySelector('.btn-order');
      if (orderBtn && orderBtn.className) {
        if (orderBtn.className.indexOf('single') >= 0) { return 2; }
        if (orderBtn.className.indexOf('random') >= 0 || orderBtn.className.indexOf('embeat') >= 0) { return 1; }
      }
    } catch (e) {}
    return 0;
  }

  function readQueueTrackContext() {
    try {
      if (!window.rem || !window.musicList) { return null; }
      var plIndex = window.rem.playlist;
      var playIdx = window.rem.playid;
      if (plIndex === void 0 || playIdx === void 0) { return null; }
      var sheet = window.musicList[plIndex];
      if (!sheet || !sheet.item || !sheet.item.length) { return null; }
      var items = sheet.item;
      var cur = items[playIdx];
      if (!cur) { return null; }
      var prevTrack = items.length > 1 ? items[(playIdx - 1 + items.length) % items.length] : null;
      var nextTrack = items.length > 1 ? items[(playIdx + 1) % items.length] : null;
      var trackDurationMs = 0;
      if (typeof cur.duration === 'number' && isFinite(cur.duration) && cur.duration > 0) {
        trackDurationMs = cur.duration > 36000 ? Math.round(cur.duration) : Math.round(cur.duration * 1000);
      }
      var lyricRaw = '';
      if (typeof window.rem.lyric_raw === 'string' && window.rem.lyric_raw.indexOf('[') >= 0) {
        lyricRaw = window.rem.lyric_raw.trim();
      }
      var actualBr = (typeof cur.br === 'number' && isFinite(cur.br) && cur.br > 0) ? Math.round(cur.br) : 0;
      var firstItem = items[0];
      var lastItem = items[items.length - 1];
      var qSig = String(plIndex) + ':' + String(items.length) + ':' +
        String(firstItem ? (firstItem.id || firstItem.name || '') : '') + ':' +
        String(lastItem ? (lastItem.id || lastItem.name || '') : '');
      var qList = [];
      var qChanged = qSig !== lastQueueSig;
      if (qChanged) {
        var maxItems = Math.min(items.length, 500);
        for (var k = 0; k < maxItems; k++) {
          var it = items[k];
          if (!it || !it.name) { continue; }
          var itDur = 0;
          if (typeof it.duration === 'number' && isFinite(it.duration) && it.duration > 0) {
            itDur = it.duration > 36000 ? Math.round(it.duration) : Math.round(it.duration * 1000);
          }
          qList.push({
            index: k,
            trackId: (it.source ? String(it.source) + ':' : '') + String(it.id || k),
            title: String(it.name).trim(),
            artist: normalizeArtist(it.artist),
            album: it.album ? String(it.album).trim() : '',
            cover: toAbsUrl(it.pic || ''),
            durationMs: itDur
          });
        }
      }
      return {
        trackId: (cur.source ? String(cur.source) + ':' : '') + String(cur.id || playIdx),
        title: cur.name ? String(cur.name).trim() : '',
        artist: normalizeArtist(cur.artist),
        album: cur.album ? String(cur.album).trim() : '',
        cover: toAbsUrl(cur.pic || ''),
        lyric: lyricRaw,
        durationMs: trackDurationMs,
        hasPrev: items.length > 1,
        hasNext: items.length > 1,
        prevId: prevTrack ? ((prevTrack.source ? String(prevTrack.source) + ':' : '') + String(prevTrack.id || 'prev')) : '',
        nextId: nextTrack ? ((nextTrack.source ? String(nextTrack.source) + ':' : '') + String(nextTrack.id || 'next')) : '',
        queueSig: qSig,
        queueChanged: qChanged,
        queue: qList,
        queueIndex: Number(playIdx),
        queueName: (plIndex === 1 && activeSheetTitle) ? activeSheetTitle : (sheet.name ? String(sheet.name).trim() : '网页播放队列'),
      actualBitrate: actualBr,
      audioUrl: cur && cur.url ? toAbsUrl(String(cur.url)) : ''
      };
    } catch (e) {
      return null;
    }
  }

  function extractMetadata(audio) {
    var ctx = readQueueTrackContext();
    var trackId = ctx ? ctx.trackId : '';
    var title = ctx ? ctx.title : '';
    var artist = ctx ? ctx.artist : '';
    var album = ctx ? ctx.album : '';
    var cover = ctx ? ctx.cover : '';
    var lyric = ctx ? ctx.lyric : '';
    var fallbackDurationMs = ctx ? ctx.durationMs : 0;

    if (!title || !cover) {
      try {
        var ms = navigator.mediaSession && navigator.mediaSession.metadata;
        if (ms) {
          if (!title && ms.title) { title = String(ms.title).trim(); }
          if (!artist && ms.artist) { artist = String(ms.artist).trim(); }
          if (!album && ms.album) { album = String(ms.album).trim(); }
          if (!cover && ms.artwork && ms.artwork.length > 0) {
            for (var i = ms.artwork.length - 1; i >= 0; i--) {
              var art = ms.artwork[i];
              var candidate = toAbsUrl(art && art.src);
              if (candidate) {
                cover = candidate;
                break;
              }
            }
          }
        }
      } catch (e) {}
    }

    if (!cover) {
      try {
        var coverEl = document.getElementById('music-cover');
        if (coverEl) {
          var imgUrl = toAbsUrl(coverEl.currentSrc || coverEl.getAttribute('src') || '');
          if (imgUrl) {
            cover = imgUrl;
          }
        }
      } catch (e) {}
    }

    if (!title) {
      try {
        var barTitleEl = document.querySelector('#music-progress .mkpgb-title');
        var rawLabel = barTitleEl ? String(barTitleEl.textContent || '').trim() : '';
        if (!rawLabel) {
          var docTitle = String(document.title || '').trim();
          if (docTitle && docTitle.indexOf('GD\\u97f3\\u4e50\\u53f0') < 0 && docTitle.indexOf('GD Studio') < 0) {
            rawLabel = docTitle;
          }
        }
        rawLabel = rawLabel.replace(/^\\[EQ\\]\\s*/i, '').trim();
        if (rawLabel) {
          var sepIdx = rawLabel.indexOf(' - ');
          if (sepIdx > 0) {
            artist = artist || rawLabel.slice(0, sepIdx).trim();
            title = rawLabel.slice(sepIdx + 3).trim();
          } else {
            title = rawLabel;
          }
        }
      } catch (e) {}
    }

    return {
      trackId: trackId,
      title: title,
      artist: artist,
      album: album,
      cover: cover,
      lyric: lyric,
      fallbackDurationMs: fallbackDurationMs,
      hasPrev: ctx ? ctx.hasPrev : false,
      hasNext: ctx ? ctx.hasNext : false,
      prevId: ctx ? ctx.prevId : '',
      nextId: ctx ? ctx.nextId : '',
      queueSig: ctx ? ctx.queueSig : '',
      queueChanged: ctx ? ctx.queueChanged : false,
      queue: ctx ? ctx.queue : [],
      queueIndex: ctx ? ctx.queueIndex : -1,
      queueName: ctx ? ctx.queueName : '',
      actualBitrate: ctx ? ctx.actualBitrate : 0,
      audioUrl: ctx ? ctx.audioUrl : ''
    };
  }

  function hasControl(selector, globalFn) {
    try {
      if (document.querySelector(selector)) { return true; }
    } catch (e) {}
    try {
      if (globalFn && typeof window[globalFn] === 'function') { return true; }
    } catch (e) {}
    return false;
  }

  function readBufferedMs(audio, currentSec) {
    if (!audio || !audio.buffered || audio.buffered.length === 0) { return 0; }
    try {
      var bestEnd = 0;
      for (var i = 0; i < audio.buffered.length; i++) {
        var start = audio.buffered.start(i);
        var end = audio.buffered.end(i);
        if (currentSec >= start - 1 && end > bestEnd) {
          bestEnd = end;
        }
      }
      if (bestEnd === 0) {
        bestEnd = audio.buffered.end(audio.buffered.length - 1);
      }
      return isFinite(bestEnd) && bestEnd > 0 ? Math.round(bestEnd * 1000) : 0;
    } catch (e) {
      return 0;
    }
  }

  function bindCoverImage() {
    try {
      var coverEl = document.getElementById('music-cover');
      if (coverEl && coverEl !== coverElBound) {
        coverElBound = coverEl;
        coverEl.addEventListener('load', function() { report(true); }, false);
      }
    } catch (e) {}
    try {
      var ordEl = document.querySelector('.btn-order');
      if (ordEl && ordEl !== orderBtnBound) {
        orderBtnBound = ordEl;
        ordEl.addEventListener('click', function() {
          setTimeout(function() { report(true); }, 90);
        }, false);
      }
    } catch (e) {}
  }

  function report(force) {
    var bridge = window.${WEB_BRIDGE_NAME};
    if (!bridge || typeof bridge.reportState !== 'function') { return; }

    var audio = primaryAudio();
    var now = Date.now();
    var rawPlaying = !!(audio && !audio.paused && !audio.ended && (audio.currentSrc || audio.src));
    var currentSec = audio && isFinite(audio.currentTime) && audio.currentTime > 0 ? audio.currentTime : 0;
    var stalledNow = !!(rawPlaying && lastTimeAdvanceWall > 0 && (now - lastTimeAdvanceWall > 2200) &&
      lastObservedTimeSec >= 0 && Math.abs(currentSec - lastObservedTimeSec) < 0.08);
    var buffering = (!rawPlaying && now < switchingUntil) ||
      !!(rawPlaying && audio && audio.readyState < 3) || stalledNow;
    var effectivePlaying = rawPlaying && !buffering;
    var audioDurSec = audio && isFinite(audio.duration) && audio.duration > 0 ? audio.duration : 0;
    var meta = extractMetadata(audio);
    var durationMs = audioDurSec > 0 ? Math.round(audioDurSec * 1000) : meta.fallbackDurationMs;
    var bufferedTimeMs = readBufferedMs(audio, currentSec);
    var hasAudio = !!(audio && (audio.currentSrc || audio.src)) || !!meta.title;
    var hasPrev = meta.hasPrev || hasControl('.btn-prev', 'prevMusic') || hasAudio;
    var hasNext = meta.hasNext || hasControl('.btn-next', 'nextMusic') || hasAudio;

    var lyricKey = (meta.trackId || meta.title) + ':' + (meta.lyric ? String(meta.lyric.length) : '0');
    var lyricChanged = lyricKey !== lastLyricKey;
    var loopMode = readWebLoopMode();
    var endedNow = pendingEndedFlag;
    var webBr = (window.rem && typeof window.rem.br === 'number' && isFinite(window.rem.br) && window.rem.br > 0)
      ? Math.round(window.rem.br)
      : 320;

    var activeAudioUrl = toAbsUrl((audio && (audio.currentSrc || audio.src)) || meta.audioUrl || '');
    var payload = {
      trackId: meta.trackId,
      title: meta.title,
      artist: meta.artist,
      album: meta.album,
      cover: meta.cover,
      lyric: lyricChanged ? meta.lyric : '',
      lyricChanged: lyricChanged,
      playing: effectivePlaying,
      buffering: buffering,
      ended: endedNow,
      currentTimeMs: Math.round(currentSec * 1000),
      durationMs: durationMs,
      bufferedTimeMs: bufferedTimeMs,
      hasAudio: hasAudio,
      hasPrev: hasPrev,
      hasNext: hasNext,
      prevId: meta.prevId || (hasPrev ? 'gdweb:prev' : ''),
      nextId: meta.nextId || (hasNext ? 'gdweb:next' : ''),
      pageUrl: String(window.location.href || ''),
      audioUrl: activeAudioUrl,
      loopMode: loopMode,
      bitrate: webBr,
      actualBitrate: meta.actualBitrate || 0,
      queueChanged: meta.queueChanged,
      queue: meta.queueChanged ? meta.queue : [],
      queueIndex: meta.queueIndex,
      queueName: meta.queueName
    };

    var sig = [
      payload.trackId,
      payload.title,
      payload.artist,
      payload.album,
      payload.cover,
      lyricKey,
      payload.playing ? '1' : '0',
      payload.buffering ? '1' : '0',
      payload.ended ? '1' : '0',
      payload.durationMs,
      payload.hasAudio ? '1' : '0',
      payload.loopMode,
      payload.bitrate,
      payload.actualBitrate,
      payload.queueIndex,
      meta.queueSig
    ].join('|');

    if (!force && !endedNow && !meta.queueChanged && sig === lastSig && (!rawPlaying || now - lastTimePush < 2200)) {
      return;
    }
    pendingEndedFlag = false;
    lastSig = sig;
    if (lyricChanged) {
      lastLyricKey = lyricKey;
    }
    if (meta.queueChanged && meta.queueSig) {
      lastQueueSig = meta.queueSig;
    }
    lastTimePush = now;
    try {
      bridge.reportState(JSON.stringify(payload));
    } catch (e) {}
  }

  function scheduleMetadataRefresh() {
    var delays = [300, 900, 1800, 3000];
    for (var i = 0; i < delays.length; i++) {
      setTimeout(function() {
        scanAndBind();
        report(true);
      }, delays[i]);
    }
  }

  function pauseAllAudiosNow() {
    var list = collectAudios();
    for (var i = 0; i < list.length; i++) {
      try {
        if (!list[i].paused) {
          list[i].pause();
        }
      } catch (e) {}
    }
  }

  function bindAudio(el) {
    if (!el || el.__siAudioBoundV3) { return; }
    el.__siAudioBoundV3 = true;
    var instantEvents = ['pause', 'durationchange', 'seeked', 'waiting', 'stalled', 'emptied'];
    for (var i = 0; i < instantEvents.length; i++) {
      el.addEventListener(instantEvents[i], function(evt) {
        if (evt && evt.type === 'seeked') {
          lastObservedTimeSec = isFinite(el.currentTime) ? el.currentTime : 0;
          lastTimeAdvanceWall = Date.now();
        }
        report(true);
      }, false);
    }
    el.addEventListener('loadedmetadata', function() {
      applyPendingResumeIfNeeded(el);
      report(true);
    }, false);
    el.addEventListener('error', function() {
      if (!el.paused && !el.ended && Date.now() >= sleepHardStopUntil && (el.currentSrc || el.src)) {
        var curPos = isFinite(el.currentTime) && el.currentTime > 0 ? el.currentTime : 0;
        if (curPos > 1) {
          recoverStalledAudio(el, curPos, true);
        }
      }
      report(true);
    }, false);
    el.addEventListener('canplay', function() {
      applyPendingResumeIfNeeded(el);
      if (Date.now() < autoPlayUntil && Date.now() >= sleepHardStopUntil && el.paused) {
        try {
          var cp = el.play();
          if (cp && typeof cp.catch === 'function') { cp.catch(function() {}); }
        } catch (e) {}
      }
      report(true);
    }, false);
    var trackStartEvents = ['play', 'playing', 'loadeddata'];
    for (var j = 0; j < trackStartEvents.length; j++) {
      el.addEventListener(trackStartEvents[j], function(evt) {
        if (Date.now() < sleepHardStopUntil) {
          switchingUntil = 0;
          autoPlayUntil = 0;
          pauseAllAudiosNow();
          report(true);
          return;
        }
        if (evt && evt.type === 'loadeddata' && Date.now() < autoPlayUntil && el.paused) {
          try {
            var lp = el.play();
            if (lp && typeof lp.catch === 'function') { lp.catch(function() {}); }
          } catch (e) {}
        }
        if (evt && evt.type === 'playing') {
          autoPlayUntil = 0;
          lastObservedAudio = el;
          lastObservedSrc = String(el.currentSrc || el.src || '');
          lastObservedTimeSec = isFinite(el.currentTime) ? el.currentTime : 0;
          lastTimeAdvanceWall = Date.now();
          startPoller();
        }
        report(true);
        scheduleMetadataRefresh();
      }, false);
    }
    el.addEventListener('ended', function() {
      pendingEndedFlag = true;
      if (sleepStopAfterTrack) {
        sleepStopAfterTrack = false;
        sleepHardStopUntil = Date.now() + 5000;
        switchingUntil = 0;
        pauseAllAudiosNow();
        setTimeout(function() { pauseAllAudiosNow(); report(true); }, 180);
        setTimeout(function() { pauseAllAudiosNow(); report(true); }, 650);
        report(true);
        return;
      }
      switchingUntil = Date.now() + 4500;
      report(true);
    }, false);
    el.addEventListener('timeupdate', function() {
      if (Date.now() < sleepHardStopUntil && !el.paused) {
        pauseAllAudiosNow();
        return;
      }
      var curPos = isFinite(el.currentTime) ? el.currentTime : 0;
      if (!el.paused && !el.ended && el.readyState >= 3 && Math.abs(curPos - lastObservedTimeSec) >= 0.08) {
        lastObservedAudio = el;
        lastObservedSrc = String(el.currentSrc || el.src || '');
        lastObservedTimeSec = curPos;
        lastTimeAdvanceWall = Date.now();
        if (stallRecoveryStage > 0 && Date.now() - lastRecoveryWall > 8000) {
          stallRecoveryStage = 0;
        }
      }
      report(false);
    }, false);
  }

  function scanAndBind() {
    var list = collectAudios();
    for (var i = 0; i < list.length; i++) {
      bindAudio(list[i]);
    }
    bindCoverImage();
  }

  function scheduleTrackSync() {
    resetStallWatch(true);
    sleepHardStopUntil = 0;
    switchingUntil = Date.now() + 4500;
    autoPlayUntil = Date.now() + 8000;
    report(true);
    var delays = [220, 700, 1400, 2400];
    for (var i = 0; i < delays.length; i++) {
      setTimeout(function() {
        scanAndBind();
        var a = primaryAudio();
        if (a && Date.now() < autoPlayUntil && Date.now() >= sleepHardStopUntil && a.paused && (a.currentSrc || a.src)) {
          try {
            var rp = a.play();
            if (rp && typeof rp.catch === 'function') { rp.catch(function() {}); }
          } catch (e) {}
        }
        report(true);
      }, delays[i]);
    }
  }

  window.__soundIsleControl = {
    setSuspended: function(flag) {
      if (flag) {
        suspended = true;
        stopPoller();
      } else {
        startPoller();
        scanAndBind();
        report(true);
      }
    },
    play: function() {
      startPoller();
      resetStallWatch(true);
      sleepHardStopUntil = 0;
      scanAndBind();
      var audio = primaryAudio();
      if (audio && (audio.currentSrc || audio.src)) {
        var curSec = isFinite(audio.currentTime) && audio.currentTime > 0 ? audio.currentTime : 0;
        if (audio.error || (audio.readyState < 2 && curSec > 1)) {
          reloadStreamWithFreshUrl(audio, curSec, false);
          return;
        }
        try {
          var p = audio.play();
          if (p && typeof p.catch === 'function') { p.catch(function() {}); }
        } catch (e) {}
      } else if (window.musicList && window.musicList[1] && window.musicList[1].item && window.musicList[1].item.length > 0 && typeof window.playList === 'function') {
        try {
          if (window.rem) {
            window.rem.paused = false;
            window.rem.playlist = 1;
          }
          var resumeIdx = (window.rem && typeof window.rem.playid === 'number' && window.rem.playid >= 0 && window.rem.playid < window.musicList[1].item.length)
            ? window.rem.playid
            : 0;
          window.playList(resumeIdx);
          scheduleTrackSync();
          return;
        } catch (e) {}
      } else {
        var btn = document.querySelector('.btn-play');
        if (btn && btn.className.indexOf('btn-state-paused') < 0) {
          btn.click();
        }
      }
      setTimeout(function() { report(true); }, 160);
    },
    pause: function() {
      resetStallWatch(true);
      switchingUntil = 0;
      var list = collectAudios();
      var pausedAny = false;
      for (var i = 0; i < list.length; i++) {
        if (!list[i].paused) {
          try { list[i].pause(); pausedAny = true; } catch (e) {}
        }
      }
      if (!pausedAny) {
        var btn = document.querySelector('.btn-play.btn-state-paused');
        if (btn) { btn.click(); }
      }
      setTimeout(function() { report(true); }, 120);
    },
    sleepStopNow: function() {
      sleepStopAfterTrack = false;
      sleepHardStopUntil = Date.now() + 5000;
      switchingUntil = 0;
      pauseAllAudiosNow();
      var btn = document.querySelector('.btn-play.btn-state-paused');
      if (btn) { try { btn.click(); } catch (e) {} }
      setTimeout(function() { pauseAllAudiosNow(); report(true); }, 160);
      setTimeout(function() { pauseAllAudiosNow(); report(true); }, 700);
      report(true);
    },
    setSleepStopAfterTrack: function(flag) {
      sleepStopAfterTrack = !!flag;
    },
    stop: function() {
      switchingUntil = 0;
      sleepStopAfterTrack = false;
      var list = collectAudios();
      for (var i = 0; i < list.length; i++) {
        try {
          list[i].pause();
          if (isFinite(list[i].duration)) { list[i].currentTime = 0; }
        } catch (e) {}
      }
      setTimeout(function() { report(true); }, 120);
    },
    previous: function() {
      sleepHardStopUntil = 0;
      if (typeof window.prevMusic === 'function') {
        try { window.prevMusic(); } catch (e) {}
      } else {
        var btn = document.querySelector('.btn-prev');
        if (btn) {
          btn.click();
        } else {
          var audio = primaryAudio();
          if (audio) { audio.currentTime = 0; }
        }
      }
      scheduleTrackSync();
    },
    next: function() {
      sleepHardStopUntil = 0;
      if (typeof window.nextMusic === 'function') {
        try { window.nextMusic(); } catch (e) {}
      } else {
        var btn = document.querySelector('.btn-next');
        if (btn) { btn.click(); }
      }
      scheduleTrackSync();
    },
    playIndex: function(idx) {
      sleepHardStopUntil = 0;
      autoPlayUntil = Date.now() + 8000;
      var target = Number(idx);
      if (!isFinite(target) || target < 0) { return; }
      try {
        if (window.rem) {
          window.rem.paused = false;
          if (window.rem.playlist === void 0) {
            window.rem.playlist = 1;
          }
        }
        if (typeof window.playList === 'function') {
          window.playList(target);
        } else {
          var row = document.querySelector('.list-item[data-no="' + String(target) + '"]');
          if (row) {
            var playBtn = row.querySelector('.list-menu-icon-play') || row.querySelector('.music-name') || row;
            playBtn.click();
          }
        }
      } catch (e) {}
      scheduleTrackSync();
    },
    setLoopMode: function(targetMode) {
      // Exact mapping to GD Studio player.js: 2(single)->rem.order=1, 0(list)->rem.order=2, 1(shuffle)->rem.order=3.
      var desired = Number(targetMode);
      if (desired !== 0 && desired !== 1 && desired !== 2) { desired = 0; }
      var gdOrder = desired === 2 ? 1 : (desired === 1 ? 3 : 2);
      try {
        if (window.rem) {
          window.rem.order = gdOrder;
        }
        if (typeof window.playerSavedata === 'function') {
          window.playerSavedata('order', gdOrder);
        }
        var orderBtn = document.querySelector('.btn-order');
        if (orderBtn) {
          if (gdOrder === 1) {
            orderBtn.className = 'player-btn btn-order btn-order-single';
            orderBtn.setAttribute('title', '\u5355\u66f2\u5faa\u73af');
          } else if (gdOrder === 3) {
            orderBtn.className = 'player-btn btn-order btn-order-random';
            orderBtn.setAttribute('title', '\u968f\u673a\u64ad\u653e');
          } else {
            orderBtn.className = 'player-btn btn-order btn-order-list';
            orderBtn.setAttribute('title', '\u5217\u8868\u5faa\u73af');
          }
        }
      } catch (e) {}
      setTimeout(function() { report(true); }, 90);
    },
    setBitrate: function(br) {
      var targetBr = Number(br);
      if ([128, 192, 320, 740, 999].indexOf(targetBr) < 0) { targetBr = 320; }
      preferredBitrate = targetBr;
      try {
        var wasPlaying = false;
        var a = primaryAudio();
        if (a && !a.paused && !a.ended) { wasPlaying = true; }
        if (window.rem) {
          window.rem.br = targetBr;
        }
        if (typeof window.playerSavedata === 'function') {
          window.playerSavedata('br', targetBr);
        }
        var sel = document.querySelector('#music-br select');
        if (sel) { sel.value = String(targetBr); }
        if (wasPlaying && window.rem && window.rem.playid !== void 0 && typeof window.playList === 'function') {
          sleepHardStopUntil = 0;
          autoPlayUntil = Date.now() + 8000;
          window.rem.paused = false;
          window.playList(window.rem.playid);
          scheduleTrackSync();
          return;
        }
      } catch (e) {}
      setTimeout(function() { report(true); }, 100);
    },
    seek: function(ms) {
      scanAndBind();
      var audio = primaryAudio();
      if (audio && isFinite(audio.duration) && audio.duration > 0) {
        var targetSec = Math.max(0, Math.min(Number(ms || 0) / 1000, audio.duration));
        var ratio = targetSec / audio.duration;
        try {
          audio.currentTime = targetSec;
          if (window.music_bar && typeof window.music_bar.goto === 'function') {
            window.music_bar.goto(ratio);
          }
          if (typeof window.refreshLyric === 'function') {
            window.refreshLyric(targetSec);
          }
          if (typeof window.syncMediaSessionState === 'function') {
            window.syncMediaSessionState();
          }
        } catch (e) {}
      }
      report(true);
      setTimeout(function() { report(true); }, 180);
    },
    sync: function(force) {
      if (force) { lastQueueSig = ''; }
      scanAndBind();
      report(!!force);
      pushSheetsSnapshot();
    },
    listSheets: function() {
      pushSheetsSnapshot();
    },
    loadSheet: function(sheetIndex) {
      var idx = Number(sheetIndex);
      if (!isFinite(idx) || idx < 0) { return; }
      loadSheetTracksInternal(idx, false);
    },
    reloadSheet: function(sheetIndex) {
      var idx = Number(sheetIndex);
      if (!isFinite(idx) || idx < 0) { return; }
      loadSheetTracksInternal(idx, true);
    },
    importSheet: function(data) {
      importSheetInternal(data);
    },
    playSheetTrack: function(sheetIndex, trackIndex) {
      sleepHardStopUntil = 0;
      autoPlayUntil = Date.now() + 8000;
      var sIdx = Number(sheetIndex);
      var tIdx = Number(trackIndex);
      if (!isFinite(sIdx) || sIdx < 0 || !isFinite(tIdx) || tIdx < 0) { return; }
      try {
        if (!window.musicList || !window.musicList[sIdx] || !window.musicList[sIdx].item || !window.musicList[sIdx].item[tIdx]) {
          return;
        }
        var sourceSheet = window.musicList[sIdx];
        var fullItems = JSON.parse(JSON.stringify(sourceSheet.item));
        activeSheetTitle = sourceSheet.name ? String(sourceSheet.name).trim() : '';
        if (window.musicList[1]) {
          window.musicList[1].item = fullItems;
        }
        if (window.rem) {
          window.rem.prevPlayIds = [];
          window.rem.paused = false;
          window.rem.dislist = sIdx;
          window.rem.playlist = 1;
          if (window.rem.order === 4) {
            window.rem.order = 2;
          }
        }
        if (typeof window.playerSavedata === 'function') {
          try { window.playerSavedata('playing', fullItems); } catch (e) {}
        }
        if (typeof window.refreshSheet === 'function') {
          try { window.refreshSheet(); } catch (e) {}
        }
        lastQueueSig = '';
        if (typeof window.playList === 'function') {
          window.playList(tIdx);
        } else if (typeof window.listClick === 'function') {
          window.listClick(tIdx);
        }
      } catch (e) {}
      scheduleTrackSync();
    },
    playCustomQueue: function(rawTracks, targetIndex, queueName) {
      startPoller();
      sleepHardStopUntil = 0;
      autoPlayUntil = Date.now() + 8000;
      if (!Array.isArray(rawTracks) || rawTracks.length === 0) {
        return;
      }
      var seq = ++customQueueSeq;
      var runAttempt = function(attempt) {
        if (seq !== customQueueSeq) { return; }
        if (!window.musicList || !window.musicList[1] || typeof window.playList !== 'function') {
          if (attempt < 25) {
            setTimeout(function() { runAttempt(attempt + 1); }, 200);
          }
          return;
        }
        try {
          var converted = [];
          for (var i = 0; i < rawTracks.length; i++) {
            var t = rawTracks[i];
            if (!t || !t.title) { continue; }
            var rawId = String(t.trackId || '');
            var colon = rawId.indexOf(':');
            var src = (t.source && String(t.source)) || (colon > 0 ? rawId.slice(0, colon) : 'netease');
            var pureId = colon > 0 ? rawId.slice(colon + 1) : rawId;
            if (src === 'gdweb' || !src) { src = 'netease'; }
            converted.push({
              id: pureId || String(i),
              name: String(t.title).trim(),
              artist: String(t.artist || '未知歌手').trim(),
              album: String(t.album || '').trim(),
              source: src,
              url_id: pureId || String(i),
              pic_id: t.picId ? String(t.picId) : '',
              lyric_id: t.lyricId ? String(t.lyricId) : (pureId || String(i)),
              pic: t.cover ? String(t.cover) : null,
              pic_size: t.cover ? 300 : 500,
              url: null,
              duration: t.durationMs ? Math.round(Number(t.durationMs) / 1000) : 0,
              has_hires: !!t.hasHires,
              isrc: ''
            });
          }
          if (converted.length === 0) { return; }
          var safeIdx = Number(targetIndex || 0);
          if (!isFinite(safeIdx) || safeIdx < 0 || safeIdx >= converted.length) {
            safeIdx = 0;
          }
          activeSheetTitle = queueName ? String(queueName).trim() : '无感播放队列';
          window.musicList[1].item = converted;
          if (window.rem) {
            if (preferredBitrate > 0) {
              window.rem.br = preferredBitrate;
            }
            window.rem.prevPlayIds = [];
            window.rem.paused = false;
            window.rem.dislist = 1;
            window.rem.playlist = 1;
            if (window.rem.order === 4) {
              window.rem.order = 2;
            }
          }
          if (typeof window.playerSavedata === 'function') {
            try {
              if (preferredBitrate > 0) { window.playerSavedata('br', preferredBitrate); }
              window.playerSavedata('playing', converted);
            } catch (e) {}
          }
          lastQueueSig = '';
          window.playList(safeIdx);
        } catch (e) {}
        scheduleTrackSync();
      };
      runAttempt(0);
    },
    appendQueueTracks: function(rawTracks) {
      if (!Array.isArray(rawTracks) || rawTracks.length === 0 || !window.musicList || !window.musicList[1]) { return; }
      try {
        var plIdx = (window.rem && window.rem.playlist !== void 0) ? window.rem.playlist : 1;
        var baseSheet = window.musicList[plIdx] || window.musicList[1];
        var baseItems = Array.isArray(baseSheet.item) ? JSON.parse(JSON.stringify(baseSheet.item)) : [];
        var seen = {};
        for (var i = 0; i < baseItems.length; i++) {
          var ex = baseItems[i];
          if (ex) {
            seen[(ex.source ? String(ex.source) : 'netease') + ':' + String(ex.id || ex.name || i)] = true;
          }
        }
        var added = 0;
        for (var j = 0; j < rawTracks.length; j++) {
          var t = rawTracks[j];
          if (!t || !t.title) { continue; }
          var rawId = String(t.trackId || '');
          var colon = rawId.indexOf(':');
          var src = (t.source && String(t.source)) || (colon > 0 ? rawId.slice(0, colon) : 'netease');
          var pureId = colon > 0 ? rawId.slice(colon + 1) : rawId;
          if (src === 'gdweb' || !src) { src = 'netease'; }
          var dedupKey = src + ':' + (pureId || String(t.title));
          if (seen[dedupKey]) { continue; }
          seen[dedupKey] = true;
          baseItems.push({
            id: pureId || String(baseItems.length),
            name: String(t.title).trim(),
            artist: String(t.artist || '未知歌手').trim(),
            album: String(t.album || '').trim(),
            source: src,
            url_id: pureId || String(baseItems.length),
            pic_id: t.picId ? String(t.picId) : '',
            lyric_id: t.lyricId ? String(t.lyricId) : (pureId || String(baseItems.length)),
            pic: t.cover ? String(t.cover) : null,
            pic_size: t.cover ? 300 : 500,
            url: null,
            duration: t.durationMs ? Math.round(Number(t.durationMs) / 1000) : 0,
            has_hires: !!t.hasHires,
            isrc: ''
          });
          added++;
        }
        if (added > 0) {
          window.musicList[1].item = baseItems;
          if (window.rem) {
            window.rem.playlist = 1;
          }
          if (typeof window.playerSavedata === 'function') {
            try { window.playerSavedata('playing', baseItems); } catch (e) {}
          }
          lastQueueSig = '';
          report(true);
        }
      } catch (e) {}
    },
    searchWeb: function(reqId, keyword, source, searchType) {
      runWebSearchInternal(Number(reqId || 0), String(keyword || ''), String(source || 'netease'), String(searchType || 'track'), false);
    },
    searchWebMore: function(reqId) {
      runWebSearchInternal(Number(reqId || 0), String((window.rem && window.rem.wd) || ''), String((window.rem && window.rem.source) || 'netease'), String((window.rem && window.rem.type) || 'track'), true);
    }
  };

  function serializeTrackItems(items, limit) {
    var out = [];
    if (!items || !items.length) { return out; }
    var cap = Math.min(items.length, limit || 500);
    for (var k = 0; k < cap; k++) {
      var it = items[k];
      if (!it || !it.name) { continue; }
      var itDur = 0;
      if (typeof it.duration === 'number' && isFinite(it.duration) && it.duration > 0) {
        itDur = it.duration > 36000 ? Math.round(it.duration) : Math.round(it.duration * 1000);
      }
      out.push({
        index: k,
        trackId: (it.source ? String(it.source) + ':' : '') + String(it.id || k),
        title: String(it.name).trim(),
        artist: normalizeArtist(it.artist),
        album: it.album ? String(it.album).trim() : '',
        cover: toAbsUrl(it.pic || ''),
        durationMs: itDur,
        source: it.source ? String(it.source) : '',
        hasHires: !!it.has_hires
      });
    }
    return out;
  }

  function pushSheetsSnapshot() {
    var bridge = window.${WEB_BRIDGE_NAME};
    if (!bridge || typeof bridge.reportSheets !== 'function') { return; }
    if (!window.musicList || !window.musicList.length) { return; }
    var sheets = [];
    for (var i = 2; i < window.musicList.length; i++) {
      var s = window.musicList[i];
      if (!s || !s.name) { continue; }
      var items = Array.isArray(s.item) ? s.item : [];
      var coverUrl = '';
      if (s.cover) {
        coverUrl = toAbsUrl(s.cover);
      }
      if (!coverUrl && items.length > 0 && items[0] && items[0].pic) {
        coverUrl = toAbsUrl(items[0].pic);
      }
      sheets.push({
        sheetIndex: i,
        id: s.id !== void 0 && s.id !== null ? String(s.id) : '',
        name: String(s.name).trim(),
        cover: coverUrl,
        creator: s.creatorName ? String(s.creatorName).trim() : (i === 2 ? '网页端最近听过' : (i === 3 ? '网页端本地收藏' : 'GD 音乐台榜单')),
        trackCount: items.length,
        loaded: items.length > 0
      });
    }
    try {
      bridge.reportSheets(JSON.stringify({ sheets: sheets }));
    } catch (e) {}
  }

  function persistCustomWebSheets(uid, uname) {
    try {
      if (!window.musicList || typeof window.playerSavedata !== 'function') { return; }
      var effectiveUid = String(uid || (window.rem && window.rem.uid) || 'soundisle');
      var effectiveUname = String(uname || (window.rem && window.rem.uname) || '声屿导入');
      if (window.rem) {
        window.rem.uid = effectiveUid;
        window.rem.uname = effectiveUname;
      }
      window.playerSavedata('uid', effectiveUid);
      window.playerSavedata('uname', effectiveUname);
      var custom = [];
      for (var i = 4; i < window.musicList.length; i++) {
        var s = window.musicList[i];
        if (s && s.creatorID !== void 0 && s.creatorID !== null && String(s.creatorID).length > 0) {
          custom.push(s);
        }
      }
      window.playerSavedata('ulist', custom);
    } catch (e) {}
  }

  function importSheetInternal(data) {
    if (!data || !data.name || !window.musicList) { return; }
    try {
      var idStr = data.id ? String(data.id).trim() : '';
      var uidStr = data.uid ? String(data.uid).trim() : ((window.rem && window.rem.uid) ? String(window.rem.uid) : 'soundisle');
      var unameStr = data.uname ? String(data.uname).trim() : ((window.rem && window.rem.uname) ? String(window.rem.uname) : '声屿导入');
      var converted = [];
      var rawTracks = Array.isArray(data.tracks) ? data.tracks : [];
      for (var i = 0; i < rawTracks.length; i++) {
        var t = rawTracks[i];
        if (!t || !t.title) { continue; }
        var rawId = String(t.trackId || '');
        var colon = rawId.indexOf(':');
        var src = (t.source && String(t.source)) || (colon > 0 ? rawId.slice(0, colon) : 'netease');
        var pureId = colon > 0 ? rawId.slice(colon + 1) : rawId;
        if (src === 'gdweb' || !src) { src = 'netease'; }
        converted.push({
          id: pureId || String(i),
          name: String(t.title).trim(),
          artist: String(t.artist || '未知歌手').trim(),
          album: String(t.album || '').trim(),
          source: src,
          url_id: pureId || String(i),
          pic_id: '',
          lyric_id: pureId || String(i),
          pic: t.cover ? String(t.cover) : null,
          pic_size: t.cover ? 300 : 500,
          url: null,
          duration: t.durationMs ? Math.round(Number(t.durationMs) / 1000) : 0,
          has_hires: !!t.hasHires,
          isrc: ''
        });
      }
      var existingIdx = -1;
      for (var k = 4; k < window.musicList.length; k++) {
        var cur = window.musicList[k];
        if (cur && idStr && String(cur.id || '') === idStr) {
          existingIdx = k;
          break;
        }
      }
      var sheetObj = {
        id: idStr ? (isFinite(Number(idStr)) ? Number(idStr) : idStr) : ('si_' + Date.now()),
        name: String(data.name).trim(),
        cover: data.cover ? String(data.cover) : '',
        creatorID: uidStr,
        creatorName: data.creator ? String(data.creator).trim() : unameStr,
        creatorAvatar: '',
        item: converted
      };
      var finalIdx = existingIdx;
      if (existingIdx >= 0) {
        window.musicList[existingIdx] = sheetObj;
      } else {
        finalIdx = window.musicList.push(sheetObj) - 1;
        if (typeof window.addSheet === 'function') {
          try { window.addSheet(finalIdx, sheetObj.name, sheetObj.cover); } catch (e) {}
        }
      }
      persistCustomWebSheets(uidStr, unameStr);
      pushSheetsSnapshot();
      // Also emit detail immediately if caller has this sheet open.
      if (finalIdx >= 0 && converted.length > 0) {
        var bridge = window.${WEB_BRIDGE_NAME};
        if (bridge && typeof bridge.reportSheetTracks === 'function') {
          bridge.reportSheetTracks(JSON.stringify({
            sheetIndex: finalIdx,
            id: String(sheetObj.id),
            name: sheetObj.name,
            cover: toAbsUrl(sheetObj.cover),
            creator: sheetObj.creatorName,
            loading: false,
            error: '',
            tracks: serializeTrackItems(converted, 500)
          }));
        }
      }
    } catch (e) {}
  }

  var sheetWatchTimer = -1;
  function loadSheetTracksInternal(sheetIndex, forceReload) {
    var bridge = window.${WEB_BRIDGE_NAME};
    if (!bridge || typeof bridge.reportSheetTracks !== 'function') { return; }
    if (!window.musicList || !window.musicList[sheetIndex]) {
      try {
        bridge.reportSheetTracks(JSON.stringify({
          sheetIndex: sheetIndex,
          id: '',
          name: '网页歌单',
          cover: '',
          creator: '',
          loading: false,
          error: '网页歌单尚未初始化，请稍后重试。',
          tracks: []
        }));
      } catch (e) {}
      return;
    }
    if (sheetWatchTimer >= 0) {
      clearInterval(sheetWatchTimer);
      sheetWatchTimer = -1;
    }
    var sheet = window.musicList[sheetIndex];
    var emitSheet = function(loadingFlag, errMsg) {
      var cur = window.musicList[sheetIndex] || sheet;
      var items = Array.isArray(cur.item) ? cur.item : [];
      var coverUrl = toAbsUrl(cur.cover || '') || (items[0] && items[0].pic ? toAbsUrl(items[0].pic) : '');
      try {
        bridge.reportSheetTracks(JSON.stringify({
          sheetIndex: sheetIndex,
          id: cur.id !== void 0 && cur.id !== null ? String(cur.id) : '',
          name: cur.name ? String(cur.name).trim() : '网页歌单',
          cover: coverUrl,
          creator: cur.creatorName ? String(cur.creatorName).trim() : 'GD 音乐台网页版',
          loading: !!loadingFlag,
          error: errMsg || '',
          tracks: serializeTrackItems(items, 500)
        }));
      } catch (e) {}
      pushSheetsSnapshot();
    };

    var existingItems = Array.isArray(sheet.item) ? sheet.item : [];
    if (!forceReload && (existingItems.length > 0 || !sheet.id)) {
      emitSheet(false, existingItems.length === 0 ? '该网页歌单暂无歌曲。' : '');
      return;
    }
    if (!sheet.id) {
      emitSheet(false, existingItems.length === 0 ? '该网页歌单暂无歌曲。' : '');
      return;
    }
    if (forceReload) {
      sheet.item = [];
      sheet.isloading = false;
    }
    emitSheet(true, '');
    try {
      if (typeof window.ajaxPlayList === 'function') {
        window.ajaxPlayList(sheet.id, sheetIndex);
      }
    } catch (e) {
      emitSheet(false, '加载网页歌单失败，请稍后重试。');
      return;
    }
    var startedAt = Date.now();
    sheetWatchTimer = setInterval(function() {
      var cur = window.musicList && window.musicList[sheetIndex];
      var items = cur && Array.isArray(cur.item) ? cur.item : [];
      var stillLoading = !!(cur && cur.isloading === true);
      if (items.length > 0 && !stillLoading) {
        clearInterval(sheetWatchTimer);
        sheetWatchTimer = -1;
        emitSheet(false, '');
      } else if (!stillLoading && Date.now() - startedAt > 900) {
        clearInterval(sheetWatchTimer);
        sheetWatchTimer = -1;
        emitSheet(false, items.length > 0 ? '' : '未能获取到该网页歌单曲目，请稍后重试。');
      } else if (Date.now() - startedAt > 12000) {
        clearInterval(sheetWatchTimer);
        sheetWatchTimer = -1;
        emitSheet(false, '网页歌单加载超时，请检查网络或切换至网页端查看。');
      }
    }, 220);
  }

  var searchWatchTimer = -1;
  var activeSearchReqId = 0;
  function runWebSearchInternal(reqId, keyword, source, searchType, isLoadMore, readyAttempt) {
    var bridge = window.${WEB_BRIDGE_NAME};
    if (!bridge || typeof bridge.reportSearch !== 'function') { return; }
    var kw = String(keyword || '').trim();
    if (!kw) { return; }
    var attempt = Number(readyAttempt || 0);
    if (attempt === 0) {
      activeSearchReqId = reqId;
    } else if (activeSearchReqId !== reqId) {
      return;
    }
    if (!window.rem || !window.musicList || !window.musicList[0] || typeof window.ajaxSearch !== 'function') {
      if (attempt < 15) {
        setTimeout(function() {
          runWebSearchInternal(reqId, kw, source, searchType, isLoadMore, attempt + 1);
        }, 200);
        return;
      }
      try {
        bridge.reportSearch(JSON.stringify({
          reqId: reqId,
          keyword: kw,
          source: source,
          searchType: searchType,
          loading: false,
          hasMore: false,
          error: '网页端搜索引擎尚未就绪，请稍候重试。',
          items: []
        }));
      } catch (e) {}
      return;
    }
    if (searchWatchTimer >= 0) {
      clearInterval(searchWatchTimer);
      searchWatchTimer = -1;
    }
    var prevLen = Array.isArray(window.musicList[0].item) ? window.musicList[0].item.length : 0;
    var effectiveType = searchType || 'track';
    if (source !== 'netease' && effectiveType === 'playlist') {
      effectiveType = 'track';
    }
    if (!isLoadMore) {
      window.rem.source = source;
      window.rem.type = effectiveType;
      window.rem.wd = kw;
      window.rem.loadPage = 1;
      window.musicList[0].item = [];
      prevLen = 0;
      try {
        if (window.layer && typeof window.layer.closeAll === 'function') {
          window.layer.closeAll();
        }
      } catch (e) {}
    }
    var prevPage = Number(window.rem.loadPage || 1);
    var finished = false;
    var finishSearch = function(errText) {
      if (finished || activeSearchReqId !== reqId) { return; }
      finished = true;
      if (searchWatchTimer >= 0) {
        clearInterval(searchWatchTimer);
        searchWatchTimer = -1;
      }
      var list = (window.musicList && window.musicList[0] && Array.isArray(window.musicList[0].item))
        ? window.musicList[0].item
        : [];
      var hasMoreFlag = false;
      try {
        var foot = document.getElementById('list-foot');
        if (foot) {
          var footText = String(foot.textContent || '');
          hasMoreFlag = foot.className.indexOf('list-loadmore') >= 0 ||
            footText.indexOf('\u52a0\u8f7d\u66f4\u591a') >= 0 ||
            footText.indexOf('\u4e0b\u4e00\u9875') >= 0;
        }
      } catch (e) {}
      try {
        bridge.reportSearch(JSON.stringify({
          reqId: reqId,
          keyword: kw,
          source: String(window.rem.source || source),
          searchType: String(window.rem.type || effectiveType),
          loading: false,
          hasMore: hasMoreFlag,
          error: errText || '',
          items: serializeTrackItems(list, 200)
        }));
      } catch (e) {}
    };

    try {
      if (window.$ && typeof window.$(document).one === 'function') {
        window.$(document).one('ajaxComplete', function() {
          setTimeout(function() { finishSearch(''); }, 90);
        });
      }
      window.ajaxSearch('');
    } catch (e) {
      finishSearch('网页端搜索调用失败，请稍后重试。');
      return;
    }

    var startedAt = Date.now();
    searchWatchTimer = setInterval(function() {
      if (finished || activeSearchReqId !== reqId) {
        clearInterval(searchWatchTimer);
        searchWatchTimer = -1;
        return;
      }
      var curPage = Number((window.rem && window.rem.loadPage) || 1);
      var curItems = (window.musicList && window.musicList[0] && Array.isArray(window.musicList[0].item))
        ? window.musicList[0].item
        : [];
      if (curPage > prevPage || curItems.length > prevLen) {
        setTimeout(function() { finishSearch(''); }, 80);
      } else if (Date.now() - startedAt > 12000) {
        finishSearch(curItems.length > 0 ? '' : '网页端搜索超时，请切换其它音乐源或稍后重试。');
      }
    }, 200);
  }

  scanAndBind();
  report(true);
  pushSheetsSnapshot();
  setTimeout(function() { pushSheetsSnapshot(); }, 1200);
  startPoller();
})();`;
