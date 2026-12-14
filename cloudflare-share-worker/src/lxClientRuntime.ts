/**
 * Shared client-side LX Source Store & Sandbox Controller JavaScript snippet.
 * Embedded cleanly in both `/player` (Web LX Player) and `/s/:id`, `/m/:p/:id` (Share Pages)
 * so user-saved LX sources in browser localStorage work seamlessly across both pages.
 *
 * Exposes `window.SoundIsleLx`:
 *   - storage keys: `soundisle_lx_sources_v1`, `soundisle_lx_active_v1`
 *   - listSources(), getActiveId(), setActiveId(id), saveSource(rec), removeSource(id)
 *   - parseScriptMeta(rawCode, fallbackName, sourceUrl)
 *   - importFromUrl(url), importFromCode(rawCode, fallbackName)
 *   - loadActiveIntoSandbox(record) -> Promise<{ ok, state, message, platforms, scriptId, scriptName }>
 *   - resolveTrackAudio(track, preferredQuality) -> Promise<{ url, proxyUrl, quality, sourceName }>
 *   - wrapAudioUrlForPlayback(rawUrl, platform) -> Promise<string>
 *   - testActiveSource() -> Promise<{ ok, latencyMs, detail, quality }>
 *   - getStatus(), onStatus(fn)
 */

export const LX_CLIENT_JS = String.raw`
(function () {
  'use strict';

  var STORAGE_SOURCES = 'soundisle_lx_sources_v1';
  var STORAGE_ACTIVE = 'soundisle_lx_active_v1';
  var STORAGE_CLOUD_TS = 'soundisle_lx_cloud_ts_v1';
  var STORAGE_BACKUP_API = 'soundisle_backup_api_v1';
  var PLATFORM_LABELS = { wy: '网易云', tx: 'QQ音乐', kg: '酷狗', kw: '酷我', mg: '咪咕' };
  var QUALITY_RANK = { '128k': 128, '192k': 192, '320k': 320, 'flac': 740, 'flac24bit': 999, 'hires': 999, 'master': 999 };
  var QUALITY_LADDER = ['hires', 'flac24bit', 'flac', '320k', '192k', '128k'];

  function platformLabel(k) {
    return PLATFORM_LABELS[k] || k;
  }

  function listSources() {
    try {
      var raw = localStorage.getItem(STORAGE_SOURCES);
      var arr = raw ? JSON.parse(raw) : [];
      return Array.isArray(arr) ? arr.filter(function (x) { return x && x.id && x.code; }) : [];
    } catch (_) {
      return [];
    }
  }

  function writeSources(arr) {
    localStorage.setItem(STORAGE_SOURCES, JSON.stringify(arr.slice(0, 20)));
  }

  function getActiveId() {
    try { return localStorage.getItem(STORAGE_ACTIVE) || ''; } catch (_) { return ''; }
  }

  function setActiveId(id) {
    try {
      if (id) localStorage.setItem(STORAGE_ACTIVE, id);
      else localStorage.removeItem(STORAGE_ACTIVE);
    } catch (_) {}
  }

  function extractTag(header, tag) {
    var re = new RegExp('@' + tag + '\\s+([^\\r\\n*]+)', 'i');
    var m = re.exec(header);
    return m ? m[1].trim() : '';
  }

  function parseScriptMeta(rawCode, fallbackName, sourceUrl) {
    var cleaned = String(rawCode || '').replace(/^\uFEFF/, '').trim();
    if (cleaned.length < 24) {
      throw new Error('脚本内容过短，不是有效的 LX Music 音源脚本');
    }
    var head = cleaned.slice(0, 600).toLowerCase();
    if (head.indexOf('<!doctype html') === 0 || head.indexOf('<html') === 0) {
      throw new Error('输入的是 HTML 网页而非 .js 源码，请提供 Raw 原始脚本链接');
    }
    var cm = /\/\*[\s\S]*?\*\//.exec(cleaned.slice(0, 4096));
    var header = cm ? cm[0] : cleaned.slice(0, 1024);
    var id = 'lx_' + Date.now().toString(36) + '_' + Math.random().toString(36).slice(2, 7);
    return {
      id: id,
      name: (extractTag(header, 'name') || fallbackName || '未命名 LX 音源').slice(0, 60),
      description: (extractTag(header, 'description') || 'LX Music 自定义音乐源').slice(0, 180),
      version: (extractTag(header, 'version') || '1.0.0').slice(0, 30),
      author: (extractTag(header, 'author') || '未知作者').slice(0, 40),
      homepage: (extractTag(header, 'homepage') || '').slice(0, 200),
      sourceUrl: sourceUrl || '',
      importedAt: Date.now(),
      code: cleaned
    };
  }

  function saveSource(record) {
    var list = listSources();
    // Deduplicate by identical sourceUrl or identical name+version
    var idx = -1;
    for (var i = 0; i < list.length; i++) {
      if ((record.sourceUrl && list[i].sourceUrl === record.sourceUrl) ||
          (!record.sourceUrl && list[i].name === record.name && list[i].author === record.author)) {
        idx = i;
        break;
      }
    }
    if (idx >= 0) {
      record.id = list[idx].id;
      list[idx] = record;
    } else {
      list.unshift(record);
    }
    writeSources(list);
    setActiveId(record.id);
    return record;
  }

  function removeSource(id) {
    var list = listSources().filter(function (x) { return x.id !== id; });
    writeSources(list);
    if (getActiveId() === id) {
      setActiveId(list.length > 0 ? list[0].id : '');
    }
    return list;
  }

  async function importFromUrl(url) {
    var resp = await fetch('/api/lx/script', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ url: String(url || '').trim() })
    });
    var json = await resp.json();
    if (!resp.ok || !json || !json.ok || !json.code) {
      throw new Error((json && json.error) || '拉取 LX 音源脚本失败');
    }
    var rec = parseScriptMeta(json.code, (json.meta && json.meta.name) || '', json.url || url);
    return saveSource(rec);
  }

  function importFromCode(rawCode, fallbackName) {
    var rec = parseScriptMeta(rawCode, fallbackName || '本地导入音源', '');
    return saveSource(rec);
  }

  // ==================== Sandbox Iframe Controller ====================
  var iframeEl = null;
  var loadSeq = 0;
  var callSeq = 1;
  var pendingCalls = {};
  var pendingInit = null;
  var streamCache = {};
  var listeners = [];
  var currentStatus = {
    scriptId: '',
    scriptName: '',
    state: 'idle',
    message: '未启用 LX 音源',
    platforms: []
  };

  function emitStatus(next) {
    currentStatus = next;
    for (var i = 0; i < listeners.length; i++) {
      try { listeners[i](currentStatus); } catch (_) {}
    }
  }

  function rejectAllCalls(reason) {
    for (var k in pendingCalls) {
      if (Object.prototype.hasOwnProperty.call(pendingCalls, k)) {
        clearTimeout(pendingCalls[k].timer);
        pendingCalls[k].reject(new Error(reason));
        delete pendingCalls[k];
      }
    }
  }

  function destroySandbox() {
    if (iframeEl && iframeEl.parentNode) {
      iframeEl.parentNode.removeChild(iframeEl);
    }
    iframeEl = null;
  }

  function unload() {
    loadSeq++;
    if (pendingInit) {
      clearTimeout(pendingInit.timer);
      pendingInit.resolve({ scriptId: '', scriptName: '', state: 'idle', message: '未启用 LX 音源', platforms: [] });
      pendingInit = null;
    }
    rejectAllCalls('LX 音源已停用');
    destroySandbox();
    streamCache = {};
    emitStatus({ scriptId: '', scriptName: '', state: 'idle', message: '未启用 LX 音源', platforms: [] });
  }

  window.addEventListener('message', function (ev) {
    if (ev.origin !== window.location.origin) return;
    if (!iframeEl || ev.source !== iframeEl.contentWindow) return;
    var msg = ev.data;
    if (!msg || typeof msg !== 'object') return;

    if (msg.type === 'lx:ready') {
      if (pendingInit && pendingInit.waitingReady) {
        pendingInit.waitingReady = false;
        iframeEl.contentWindow.postMessage({
          type: 'lx:load',
          loadId: pendingInit.loadId,
          meta: {
            name: pendingInit.record.name,
            description: pendingInit.record.description,
            version: pendingInit.record.version,
            author: pendingInit.record.author,
            homepage: pendingInit.record.homepage
          },
          code: pendingInit.record.code
        }, window.location.origin);
      }
      return;
    }

    if (msg.type === 'lx:inited') {
      if (!pendingInit || Number(msg.loadId) !== pendingInit.loadId) return;
      var cur = pendingInit;
      pendingInit = null;
      clearTimeout(cur.timer);
      var parsed = msg.data || {};
      var ok = parsed.status !== false;
      var platforms = [];
      if (parsed.sources && typeof parsed.sources === 'object') {
        var keys = Object.keys(parsed.sources);
        for (var i = 0; i < keys.length; i++) {
          var key = keys[i];
          var item = parsed.sources[key];
          if (!item || key === 'local') continue;
          var actions = Array.isArray(item.actions) && item.actions.length > 0 ? item.actions : ['musicUrl'];
          var qualitys = Array.isArray(item.qualitys) ? item.qualitys : [];
          platforms.push({ key: key, name: item.name || platformLabel(key), actions: actions, qualitys: qualitys });
        }
      }
      if (!ok || platforms.length === 0) {
        var errSt = {
          scriptId: cur.record.id,
          scriptName: cur.record.name,
          state: 'error',
          message: parsed.message || (platforms.length === 0 ? '该音源未声明任何可用音乐平台' : '音源初始化失败'),
          platforms: platforms
        };
        emitStatus(errSt);
        cur.resolve(errSt);
        return;
      }
      var readySt = {
        scriptId: cur.record.id,
        scriptName: cur.record.name,
        state: 'ready',
        message: '已就绪 · 支持 ' + platforms.map(function (p) { return platformLabel(p.key); }).join(' / '),
        platforms: platforms
      };
      emitStatus(readySt);
      cur.resolve(readySt);
      return;
    }

    if (msg.type === 'lx:result') {
      var p = pendingCalls[msg.callId];
      if (!p) return;
      clearTimeout(p.timer);
      delete pendingCalls[msg.callId];
      if (msg.ok) p.resolve(msg.data);
      else p.reject(new Error(msg.error || 'LX 音源解析失败'));
    }
  });

  function loadScript(record) {
    if (!record || !record.code) {
      unload();
      return Promise.resolve(currentStatus);
    }
    if (currentStatus.state === 'ready' && currentStatus.scriptId === record.id && iframeEl) {
      return Promise.resolve(currentStatus);
    }
    loadSeq++;
    var myLoadId = loadSeq;
    if (pendingInit) {
      clearTimeout(pendingInit.timer);
      pendingInit.resolve({ scriptId: record.id, scriptName: record.name, state: 'error', message: '已取消加载', platforms: [] });
      pendingInit = null;
    }
    rejectAllCalls('正在切换 LX 音源');
    destroySandbox();
    streamCache = {};

    emitStatus({
      scriptId: record.id,
      scriptName: record.name,
      state: 'loading',
      message: '正在初始化「' + record.name + '」…',
      platforms: []
    });

    return new Promise(function (resolve) {
      var timer = setTimeout(function () {
        if (pendingInit && pendingInit.loadId === myLoadId) {
          pendingInit = null;
          var st = {
            scriptId: record.id,
            scriptName: record.name,
            state: 'error',
            message: '音源初始化超时（12 秒内未收到 inited 回调），请检查网络或脚本有效性',
            platforms: []
          };
          emitStatus(st);
          resolve(st);
        }
      }, 12000);

      pendingInit = {
        loadId: myLoadId,
        record: record,
        waitingReady: true,
        timer: timer,
        resolve: resolve
      };

      var fr = document.createElement('iframe');
      fr.src = '/lx-sandbox';
      fr.setAttribute('aria-hidden', 'true');
      fr.style.cssText = 'position:fixed;width:1px;height:1px;opacity:0;pointer-events:none;border:0;left:-9999px;top:-9999px;';
      iframeEl = fr;
      document.body.appendChild(fr);
    });
  }

  function invokeSandbox(source, action, info) {
    if (!iframeEl || !iframeEl.contentWindow || currentStatus.state !== 'ready') {
      return Promise.reject(new Error('LX 音源尚未就绪'));
    }
    var cid = callSeq++;
    return new Promise(function (resolve, reject) {
      var timer = setTimeout(function () {
        if (pendingCalls[cid]) {
          delete pendingCalls[cid];
          reject(new Error('LX 音源解析超时（18 秒）'));
        }
      }, 18000);
      pendingCalls[cid] = { resolve: resolve, reject: reject, timer: timer };
      iframeEl.contentWindow.postMessage({
        type: 'lx:invoke',
        callId: cid,
        source: source,
        action: action,
        info: info
      }, window.location.origin);
    });
  }

  function buildLxMusicInfo(platform, track, requestedQuality) {
    var songmid = String(track.songmid || track.id || '').trim();
    var primaryHash = platform === 'kg' ? String(track.hash || track.id || '').trim() : String(track.hash || '').trim();
    var typesList = [];
    var typesMap = {};
    var srcQuals = Array.isArray(track.qualitys) && track.qualitys.length > 0
      ? track.qualitys
      : [{ type: '128k' }, { type: '320k' }, { type: 'flac' }, { type: 'flac24bit' }];

    for (var i = 0; i < srcQuals.length; i++) {
      var q = srcQuals[i];
      var entry = { type: q.type, size: q.size || '' };
      var detail = { size: q.size || '' };
      if (q.hash && String(q.hash).trim()) {
        var ch = String(q.hash).trim();
        entry.hash = ch;
        detail.hash = ch;
        if (q.type === requestedQuality && platform === 'kg') primaryHash = ch;
      }
      typesList.push(entry);
      typesMap[q.type] = detail;
    }

    var meta = {
      songId: songmid,
      albumName: track.album || '',
      picUrl: track.coverUrl || '',
      qualitys: typesList,
      _qualitys: typesMap
    };
    var info = {
      id: songmid,
      songmid: songmid,
      name: track.title || '',
      singer: track.artist || '',
      albumName: track.album || '',
      albumId: track.albumId || '',
      img: track.coverUrl || '',
      interval: track.interval || '',
      source: platform,
      types: typesList,
      _types: typesMap,
      meta: meta
    };
    // CRITICAL: Only attach platform-specific fields when non-empty (avoids breaking musicInfo.hash ?? musicInfo.songmid)
    if (platform === 'kg' && primaryHash) {
      info.hash = primaryHash;
      meta.hash = primaryHash;
    }
    if (platform === 'tx') {
      var mediaMid = String(track.strMediaMid || songmid).trim();
      if (mediaMid) { info.strMediaMid = mediaMid; meta.strMediaMid = mediaMid; }
      if (track.albumMid && String(track.albumMid).trim()) {
        info.albumMid = String(track.albumMid).trim();
        meta.albumMid = String(track.albumMid).trim();
      }
    }
    if (platform === 'mg') {
      var cid = String(track.copyrightId || songmid).trim();
      if (cid) { info.copyrightId = cid; meta.copyrightId = cid; }
      if (track.lrcUrl && String(track.lrcUrl).trim()) {
        info.lrcUrl = String(track.lrcUrl).trim();
        meta.lrcUrl = String(track.lrcUrl).trim();
      }
    }
    return info;
  }

  function buildQualityFallback(desired, declared) {
    var declSet = {};
    var hasDecl = Array.isArray(declared) && declared.length > 0;
    if (hasDecl) {
      for (var i = 0; i < declared.length; i++) declSet[declared[i]] = true;
    }
    var out = [];
    var rank = QUALITY_RANK[desired] || 320;
    if (rank >= 999) {
      if (declSet.hires) out.push('hires');
      if (declSet.flac24bit && out.indexOf('flac24bit') < 0) out.push('flac24bit');
    } else if (!hasDecl || declSet[desired]) {
      out.push(desired);
    }
    for (var j = 0; j < QUALITY_LADDER.length; j++) {
      var q = QUALITY_LADDER[j];
      if (out.indexOf(q) >= 0) continue;
      if (hasDecl && !declSet[q]) continue;
      if ((QUALITY_RANK[q] || 128) <= rank) out.push(q);
    }
    if (hasDecl) {
      for (var k = 0; k < declared.length; k++) {
        if (out.indexOf(declared[k]) < 0) out.push(declared[k]);
      }
    }
    if (out.length === 0) out.push('320k', '128k');
    return out;
  }

  async function wrapAudioUrlForPlayback(rawUrl, platform) {
    var resp = await fetch('/api/lx/play-token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ audioUrl: rawUrl, platform: platform || 'wy' })
    });
    var json = await resp.json();
    if (!resp.ok || !json || !json.ok || !json.proxyUrl) {
      throw new Error((json && json.error) || '生成播放代理链接失败');
    }
    return json.proxyUrl;
  }

  async function resolveTrackAudio(track, preferredQuality) {
    var platform = track.platform || 'wy';
    var platInfo = null;
    for (var i = 0; i < currentStatus.platforms.length; i++) {
      if (currentStatus.platforms[i].key === platform) {
        platInfo = currentStatus.platforms[i];
        break;
      }
    }
    if (!platInfo || platInfo.actions.indexOf('musicUrl') < 0) {
      throw new Error('当前 LX 音源不支持「' + platformLabel(platform) + '」平台');
    }
    var desired = preferredQuality || '320k';
    var cacheKey = currentStatus.scriptId + '|' + platform + '|' + (track.songmid || track.hash || track.id) + '|' + desired;
    var cached = streamCache[cacheKey];
    if (cached && cached.expiresAt > Date.now()) {
      return cached.result;
    }

    var qualities = buildQualityFallback(desired, platInfo.qualitys);
    var lastErr = '未能获取到有效音频直链';
    for (var qi = 0; qi < qualities.length; qi++) {
      var q = qualities[qi];
      try {
        var musicInfo = buildLxMusicInfo(platform, track, q);
        var rawRes = await invokeSandbox(platform, 'musicUrl', { type: q, musicInfo: musicInfo });
        var urlStr = '';
        if (typeof rawRes === 'string') urlStr = rawRes.trim();
        else if (rawRes && typeof rawRes.url === 'string') urlStr = rawRes.url.trim();
        if (/^https?:\/\/[^\s]+$/i.test(urlStr)) {
          var proxyUrl = await wrapAudioUrlForPlayback(urlStr, platform);
          var result = {
            url: urlStr,
            proxyUrl: proxyUrl,
            quality: q,
            sourceName: currentStatus.scriptName || 'LX 音源'
          };
          streamCache[cacheKey] = { result: result, expiresAt: Date.now() + 10 * 60 * 1000 };
          return result;
        }
        lastErr = '音源返回空链接（' + q + '）';
      } catch (e) {
        lastErr = (e && e.message) ? e.message : lastErr;
      }
    }
    throw new Error(lastErr);
  }

  async function testActiveSource() {
    var start = Date.now();
    if (currentStatus.state !== 'ready' || currentStatus.platforms.length === 0) {
      return { ok: false, latencyMs: 0, detail: currentStatus.message || '请先导入并启用一个有效 LX 音源', quality: '' };
    }
    var samples = {
      wy: { id: '186016', songmid: '186016', title: '晴天', artist: '周杰伦', album: '叶惠美', platform: 'wy' },
      tx: { id: '0039MnYb0qxYhV', songmid: '0039MnYb0qxYhV', strMediaMid: '0039MnYb0qxYhV', title: '晴天', artist: '周杰伦', album: '叶惠美', platform: 'tx' },
      kw: { id: '228908', songmid: '228908', title: '晴天', artist: '周杰伦', album: '叶惠美', platform: 'kw' },
      kg: { id: 'CB7EE97F4CC11C4EA7A1FA4B516A5D97', hash: 'CB7EE97F4CC11C4EA7A1FA4B516A5D97', songmid: 'CB7EE97F4CC11C4EA7A1FA4B516A5D97', title: '晴天', artist: '周杰伦', album: '叶惠美', platform: 'kg' },
      mg: { id: '60054701934', songmid: '60054701934', copyrightId: '60054701934', title: '晴天', artist: '周杰伦', album: '叶惠美', platform: 'mg' }
    };
    var order = ['wy', 'tx', 'kw', 'kg', 'mg'];
    var picked = currentStatus.platforms[0].key;
    for (var i = 0; i < order.length; i++) {
      for (var j = 0; j < currentStatus.platforms.length; j++) {
        if (currentStatus.platforms[j].key === order[i]) { picked = order[i]; break; }
      }
      if (picked === order[i]) break;
    }
    try {
      var res = await resolveTrackAudio(samples[picked] || samples.wy, '320k');
      var ms = Math.max(1, Date.now() - start);
      return { ok: true, latencyMs: ms, detail: platformLabel(picked) + ' 解析成功（' + res.quality + ' · ' + ms + ' ms）', quality: res.quality };
    } catch (e) {
      var ms2 = Math.max(1, Date.now() - start);
      return { ok: false, latencyMs: ms2, detail: platformLabel(picked) + ' 解析失败：' + ((e && e.message) || '未知错误'), quality: '' };
    }
  }

  function getCloudSyncedTs() {
    try { return Number(localStorage.getItem(STORAGE_CLOUD_TS) || '0') || 0; } catch (_) { return 0; }
  }

  function setCloudSyncedTs(ts) {
    try { localStorage.setItem(STORAGE_CLOUD_TS, String(Number(ts) || 0)); } catch (_) {}
  }

  function getSavedBackupApi() {
    try { return localStorage.getItem(STORAGE_BACKUP_API) || ''; } catch (_) { return ''; }
  }

  function setSavedBackupApi(u) {
    try {
      if (u) localStorage.setItem(STORAGE_BACKUP_API, String(u).trim());
      else localStorage.removeItem(STORAGE_BACKUP_API);
    } catch (_) {}
  }

  async function fetchCloudConfig() {
    var resp = await fetch('/api/config/sources', { cache: 'no-store' });
    var json = await resp.json();
    if (!resp.ok || !json || !json.ok) {
      throw new Error((json && json.error) || '读取云端 KV 配置失败');
    }
    return json;
  }

  function mergeCloudSources(cloudSources, forceReplaceCloud) {
    var local = listSources();
    var cloudMap = {};
    var normalized = [];
    for (var i = 0; i < cloudSources.length; i++) {
      var c = cloudSources[i];
      if (!c || !c.code) continue;
      var rec = {
        id: String(c.id || ('lx_c_' + i)),
        name: String(c.name || '云端 LX 音源'),
        description: String(c.description || ''),
        version: String(c.version || '1.0.0'),
        author: String(c.author || '未知作者'),
        homepage: String(c.homepage || ''),
        sourceUrl: String(c.sourceUrl || ''),
        importedAt: Number(c.importedAt || Date.now()),
        code: String(c.code),
        fromCloud: true
      };
      cloudMap[rec.id] = true;
      normalized.push(rec);
    }
    // Keep non-cloud user-only scripts unless forceReplaceCloud drops stale cloud copies
    var keptLocal = local.filter(function (x) {
      if (cloudMap[x.id]) return false;
      if (forceReplaceCloud && x.fromCloud) return false;
      // Deduplicate by identical sourceUrl or identical name+author
      for (var j = 0; j < normalized.length; j++) {
        if ((x.sourceUrl && normalized[j].sourceUrl === x.sourceUrl) ||
            (x.name === normalized[j].name && x.author === normalized[j].author)) {
          return false;
        }
      }
      return true;
    });
    var merged = normalized.concat(keptLocal);
    writeSources(merged);
    return merged;
  }

  async function syncFromCloud(opts) {
    opts = opts || {};
    var cloud = await fetchCloudConfig();
    if (cloud.backupApiUrl) {
      setSavedBackupApi(cloud.backupApiUrl);
    }
    var cloudSources = Array.isArray(cloud.sources) ? cloud.sources : [];
    var prevTs = getCloudSyncedTs();
    var isNewer = Number(cloud.updatedAt || 0) > prevTs;
    var localNow = listSources();
    var shouldApply = Boolean(opts.force) || (cloudSources.length > 0 && (localNow.length === 0 || isNewer));

    if (shouldApply && cloudSources.length > 0) {
      var merged = mergeCloudSources(cloudSources, Boolean(opts.force || isNewer));
      var targetActive = cloud.activeSourceId || (cloudSources[0] ? cloudSources[0].id : '');
      if (opts.force || !getActiveId() || isNewer) {
        setActiveId(targetActive);
      }
      if (cloud.updatedAt) setCloudSyncedTs(cloud.updatedAt);
      var activeRec = null;
      var curActId = getActiveId();
      for (var i = 0; i < merged.length; i++) {
        if (merged[i].id === curActId) { activeRec = merged[i]; break; }
      }
      return { synced: true, applied: true, cloud: cloud, activeRecord: activeRec };
    }
    return { synced: true, applied: false, cloud: cloud, activeRecord: null };
  }

  async function verifyAdminPassword(password) {
    var resp = await fetch('/api/config/verify', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Admin-Password': String(password || '')
      },
      body: JSON.stringify({ password: String(password || '') })
    });
    var json = await resp.json();
    if (!resp.ok || !json || !json.ok) {
      throw new Error((json && json.error) || '管理密码校验失败');
    }
    return true;
  }

  async function pushToCloud(adminPassword, backupApiUrl) {
    var list = listSources();
    var payload = {
      updatedBy: 'web',
      activeSourceId: getActiveId(),
      backupApiUrl: String(backupApiUrl || '').trim(),
      sources: list.map(function (s) {
        return {
          id: s.id,
          name: s.name,
          description: s.description || '',
          version: s.version || '1.0.0',
          author: s.author || '未知作者',
          homepage: s.homepage || '',
          sourceUrl: s.sourceUrl || '',
          importedAt: s.importedAt || Date.now(),
          code: s.code
        };
      })
    };
    var resp = await fetch('/api/config/sources', {
      method: 'PUT',
      headers: {
        'Content-Type': 'application/json',
        'X-Admin-Password': String(adminPassword || '')
      },
      body: JSON.stringify(payload)
    });
    var json = await resp.json();
    if (!resp.ok || !json || !json.ok) {
      throw new Error((json && json.error) || '推送到云端 KV 失败');
    }
    if (json.updatedAt) setCloudSyncedTs(json.updatedAt);
    if (json.backupApiUrl) setSavedBackupApi(json.backupApiUrl);
    return json;
  }

  window.SoundIsleLx = {
    platformLabel: platformLabel,
    listSources: listSources,
    getActiveId: getActiveId,
    setActiveId: setActiveId,
    saveSource: saveSource,
    removeSource: removeSource,
    parseScriptMeta: parseScriptMeta,
    importFromUrl: importFromUrl,
    importFromCode: importFromCode,
    loadScript: loadScript,
    unload: unload,
    resolveTrackAudio: resolveTrackAudio,
    wrapAudioUrlForPlayback: wrapAudioUrlForPlayback,
    testActiveSource: testActiveSource,
    fetchCloudConfig: fetchCloudConfig,
    syncFromCloud: syncFromCloud,
    verifyAdminPassword: verifyAdminPassword,
    pushToCloud: pushToCloud,
    getSavedBackupApi: getSavedBackupApi,
    getStatus: function () { return currentStatus; },
    onStatus: function (fn) { if (typeof fn === 'function') listeners.push(fn); }
  };
})();
`;
