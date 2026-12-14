import { webview } from '@kit.ArkWeb';
import { deviceInfo } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';
import {
  base64ToUtf8,
  buildLxMusicInfoJson,
  buildQualityFallbackList,
  bytesToBase64,
  emptyLxRuntimeStatus,
  LX_NATIVE_BRIDGE_NAME,
  LxEngineController,
  LxHttpRequestPayload,
  LxJsProxy,
  LxLyricResult,
  LxProbeResult,
  LxRuntimeStatus,
  LxScriptRecord,
  LxSourcePlatformInfo,
  LxStreamResult,
  utf8ToBase64
} from '../music/LxSourceEngine';
import { lxQualityToBitrate, Song, sourceLabel } from '../music/Songs';

const STREAM_CACHE_TTL_MS = 12 * 60 * 1000;
const INIT_TIMEOUT_MS = 12000;
const CALL_TIMEOUT_MS = 18000;

interface CachedLxStream {
  result: LxStreamResult;
  expiresAt: number;
}

interface PendingLxCall {
  resolve: (value: string) => void;
  reject: (err: Error) => void;
  timer: number;
}

interface InitedSourceRaw {
  name?: string;
  type?: string;
  actions?: string[];
  qualitys?: string[];
}

interface InitedPayloadRaw {
  status?: boolean;
  message?: string;
  sources?: Record<string, InitedSourceRaw>;
}

interface UpdateAlertRaw {
  log?: string;
  updateUrl?: string;
}

interface UrlObjRaw {
  url?: string;
}

interface LxLyricObjRaw {
  lyric?: string;
  tlyric?: string;
}

interface LxScriptMetaJson {
  name: string;
  description: string;
  version: string;
  author: string;
  homepage: string;
}

interface LxInitedErrJson {
  status: boolean;
  message: string;
}

interface LxHttpErrJson {
  error: string;
}

interface LxHttpOkJson {
  statusCode: number;
  statusMessage: string;
  headers: Object;
  bodyBase64: string;
}

class LxSandboxWebModifier implements AttributeModifier<WebAttribute> {
  applyNormalAttribute(instance: WebAttribute): void {
    if (deviceInfo.apiAvailable(18)) {
      instance.enableWebAVSession(false);
    }
  }
}

function toHttpMethod(raw: string): http.RequestMethod {
  switch (raw.toUpperCase()) {
    case 'POST':
      return http.RequestMethod.POST;
    case 'PUT':
      return http.RequestMethod.PUT;
    case 'DELETE':
      return http.RequestMethod.DELETE;
    case 'HEAD':
      return http.RequestMethod.HEAD;
    case 'OPTIONS':
      return http.RequestMethod.OPTIONS;
    default:
      return http.RequestMethod.GET;
  }
}

@Component
export struct LxSandboxHost {
  onStatusChanged: (status: LxRuntimeStatus) => void = () => {};
  onUpdateAlert: (scriptName: string, log: string, updateUrl: string) => void = () => {};
  onRegisterController: (controller: LxEngineController) => void = () => {};

  private webController: webview.WebviewController = new webview.WebviewController();
  private readonly webModifier: LxSandboxWebModifier = new LxSandboxWebModifier();
  private sandboxReady: boolean = false;
  private hasExecutedOnce: boolean = false;
  private activeRecord?: LxScriptRecord = undefined;
  private pendingLoadRecord?: LxScriptRecord = undefined;
  private currentStatus: LxRuntimeStatus = emptyLxRuntimeStatus();
  private initResolvers: Array<(st: LxRuntimeStatus) => void> = [];
  private initTimer: number = -1;
  private callSeq: number = 1;
  private pendingCalls: Map<number, PendingLxCall> = new Map();
  private streamCache: Map<string, CachedLxStream> = new Map();
  private disposed: boolean = false;

  private jsProxy: LxJsProxy = new LxJsProxy(
    () => this.handleSandboxReady(),
    (reqId: number, payloadJson: string) => this.handleNativeHttpRequest(reqId, payloadJson),
    (dataJson: string) => this.handleScriptInited(dataJson),
    (callId: number, resultB64: string) => this.handleCallResolve(callId, resultB64),
    (callId: number, errMsg: string) => this.handleCallReject(callId, errMsg),
    (dataJson: string) => this.handleUpdateAlert(dataJson)
  );

  aboutToAppear(): void {
    this.disposed = false;
    this.onRegisterController({
      loadScript: (record: LxScriptRecord) => this.loadScript(record),
      unload: () => this.unload(),
      getMusicUrl: (platform: string, song: Song, requestedBitrate: number) =>
        this.getMusicUrl(platform, song, requestedBitrate),
      getLyric: (platform: string, song: Song) => this.getLyric(platform, song),
      getPic: (platform: string, song: Song) => this.getPic(platform, song),
      testActiveSource: () => this.testActiveSource()
    });
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.clearInitTimer();
    this.rejectAllCalls('LX 音源运行环境已释放');
    this.streamCache.clear();
  }

  private clearInitTimer(): void {
    if (this.initTimer >= 0) {
      clearTimeout(this.initTimer);
      this.initTimer = -1;
    }
  }

  private rejectAllCalls(reason: string): void {
    this.pendingCalls.forEach((pending) => {
      clearTimeout(pending.timer);
      pending.reject(new Error(reason));
    });
    this.pendingCalls.clear();
  }

  private publishStatus(next: LxRuntimeStatus): void {
    this.currentStatus = next;
    this.onStatusChanged(next);
  }

  private flushInitResolvers(status: LxRuntimeStatus): void {
    const waiting = this.initResolvers.slice();
    this.initResolvers = [];
    for (const resolve of waiting) {
      resolve(status);
    }
  }

  private handleSandboxReady(): void {
    this.sandboxReady = true;
    if (this.pendingLoadRecord) {
      const next = this.pendingLoadRecord;
      this.pendingLoadRecord = undefined;
      this.executeLoadInSandbox(next);
    }
  }

  private loadScript(record: LxScriptRecord): Promise<LxRuntimeStatus> {
    this.activeRecord = record;
    this.streamCache.clear();
    this.rejectAllCalls('正在切换 LX 音源');
    const loadingStatus: LxRuntimeStatus = {
      scriptId: record.id,
      state: 'loading',
      message: '正在初始化「' + record.name + '」…',
      platforms: [],
      updateLog: '',
      updateUrl: ''
    };
    this.publishStatus(loadingStatus);
    return new Promise<LxRuntimeStatus>((resolve) => {
      this.initResolvers.push(resolve);
      if (this.sandboxReady && !this.hasExecutedOnce) {
        this.executeLoadInSandbox(record);
      } else if (this.sandboxReady && this.hasExecutedOnce) {
        // Reload pristine local rawfile sandbox so previously loaded scripts cannot leak globals or timers.
        this.sandboxReady = false;
        this.pendingLoadRecord = record;
        try {
          this.webController.loadUrl($rawfile('lx_sandbox.html'));
        } catch (_) {
          this.sandboxReady = true;
          this.pendingLoadRecord = undefined;
          this.executeLoadInSandbox(record);
        }
      } else {
        this.pendingLoadRecord = record;
      }
    });
  }

  private unload(): void {
    this.activeRecord = undefined;
    this.pendingLoadRecord = undefined;
    this.clearInitTimer();
    this.rejectAllCalls('LX 音源已停用');
    this.streamCache.clear();
    const idle = emptyLxRuntimeStatus();
    this.publishStatus(idle);
    this.flushInitResolvers(idle);
  }

  private executeLoadInSandbox(record: LxScriptRecord): void {
    this.clearInitTimer();
    const expectedId = record.id;
    this.initTimer = setTimeout(() => {
      this.initTimer = -1;
      if (this.activeRecord && this.activeRecord.id === expectedId && this.currentStatus.state === 'loading') {
        const timeoutStatus: LxRuntimeStatus = {
          scriptId: expectedId,
          state: 'error',
          message: '音源初始化超时（12 秒内未收到 inited 回调），请检查网络或脚本是否失效。',
          platforms: [],
          updateLog: this.currentStatus.updateLog,
          updateUrl: this.currentStatus.updateUrl
        };
        this.publishStatus(timeoutStatus);
        this.flushInitResolvers(timeoutStatus);
      }
    }, INIT_TIMEOUT_MS);

    const metaObj: LxScriptMetaJson = {
      name: record.name,
      description: record.description,
      version: record.version,
      author: record.author,
      homepage: record.homepage
    };
    const metaJson = JSON.stringify(metaObj);
    const metaB64 = utf8ToBase64(metaJson);
    const scriptB64 = utf8ToBase64(record.rawScript);
    this.hasExecutedOnce = true;
    try {
      this.webController.runJavaScript(
        'window.__lxLoadScript(' + JSON.stringify(metaB64) + ',' + JSON.stringify(scriptB64) + ');'
      ).catch((err: Object) => {
        const msg = (err as Error)?.message || '无法加载脚本到沙箱';
        const errPayload: LxInitedErrJson = { status: false, message: msg };
        this.handleScriptInited(JSON.stringify(errPayload));
      });
    } catch (err) {
      const msg = (err as Error)?.message || '沙箱控制器尚未就绪';
      const errPayload: LxInitedErrJson = { status: false, message: msg };
      this.handleScriptInited(JSON.stringify(errPayload));
    }
  }

  private handleScriptInited(dataJson: string): void {
    this.clearInitTimer();
    const record = this.activeRecord;
    if (!record) {
      return;
    }
    try {
      const parsed = JSON.parse(dataJson) as InitedPayloadRaw;
      const ok = parsed.status !== false;
      const platforms: LxSourcePlatformInfo[] = [];
      if (parsed.sources && typeof parsed.sources === 'object') {
        const keys = Object.keys(parsed.sources);
        for (const key of keys) {
          const item = parsed.sources[key];
          if (!item || key === 'local') {
            continue;
          }
          const actions = Array.isArray(item.actions) && item.actions.length > 0
            ? item.actions.filter((a) => typeof a === 'string')
            : ['musicUrl'];
          const qualitys = Array.isArray(item.qualitys)
            ? item.qualitys.filter((q) => typeof q === 'string')
            : [];
          platforms.push({
            key: key,
            name: item.name || sourceLabel(key),
            type: item.type || 'music',
            actions: actions,
            qualitys: qualitys
          });
        }
      }
      if (!ok || platforms.length === 0) {
        const errStatus: LxRuntimeStatus = {
          scriptId: record.id,
          state: 'error',
          message: parsed.message || (platforms.length === 0 ? '该音源未声明任何可用音乐平台' : '音源初始化失败'),
          platforms: platforms,
          updateLog: this.currentStatus.updateLog,
          updateUrl: this.currentStatus.updateUrl
        };
        this.publishStatus(errStatus);
        this.flushInitResolvers(errStatus);
        return;
      }
      const readyStatus: LxRuntimeStatus = {
        scriptId: record.id,
        state: 'ready',
        message: '已就绪 · 支持 ' + platforms.map((p) => sourceLabel(p.key)).join(' / '),
        platforms: platforms,
        updateLog: this.currentStatus.updateLog,
        updateUrl: this.currentStatus.updateUrl
      };
      this.publishStatus(readyStatus);
      this.flushInitResolvers(readyStatus);
    } catch (_) {
      const errStatus: LxRuntimeStatus = {
        scriptId: record.id,
        state: 'error',
        message: '解析音源初始化响应失败',
        platforms: [],
        updateLog: '',
        updateUrl: ''
      };
      this.publishStatus(errStatus);
      this.flushInitResolvers(errStatus);
    }
  }

  private handleUpdateAlert(dataJson: string): void {
    try {
      const parsed = JSON.parse(dataJson) as UpdateAlertRaw;
      const log = (parsed.log || '').trim().slice(0, 1024);
      const updateUrl = (parsed.updateUrl || '').trim();
      if (!log) {
        return;
      }
      const next: LxRuntimeStatus = {
        scriptId: this.currentStatus.scriptId,
        state: this.currentStatus.state,
        message: this.currentStatus.message,
        platforms: this.currentStatus.platforms,
        updateLog: log,
        updateUrl: updateUrl
      };
      this.publishStatus(next);
      this.onUpdateAlert(this.activeRecord ? this.activeRecord.name : 'LX 音源', log, updateUrl);
    } catch (_) {
      // Ignore malformed update alert payloads.
    }
  }

  private handleNativeHttpRequest(reqId: number, payloadJson: string): void {
    let payload: LxHttpRequestPayload;
    try {
      payload = JSON.parse(payloadJson) as LxHttpRequestPayload;
    } catch (_) {
      const badParam: LxHttpErrJson = { error: '无效的请求参数' };
      this.sendHttpBackToSandbox(reqId, JSON.stringify(badParam));
      return;
    }
    const targetUrl = (payload.url || '').trim();
    if (!/^https?:\/\//i.test(targetUrl)) {
      const badUrl: LxHttpErrJson = { error: '无效的请求 URL: ' + targetUrl };
      this.sendHttpBackToSandbox(reqId, JSON.stringify(badUrl));
      return;
    }
    const client = http.createHttp();
    const timeout = Math.max(3000, Math.min(35000, Number(payload.timeout) || 15000));
    const emptyHeaders: Record<string, string> = {};
    const options: http.HttpRequestOptions = {
      method: toHttpMethod(payload.method || 'GET'),
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: timeout,
      readTimeout: timeout,
      header: payload.headers ?? emptyHeaders
    };
    if (payload.hasBody && options.method !== http.RequestMethod.GET && options.method !== http.RequestMethod.HEAD) {
      options.extraData = payload.body;
    }
    client.request(targetUrl, options).then((response: http.HttpResponse) => {
      let bodyBase64 = '';
      if (response.result instanceof ArrayBuffer) {
        bodyBase64 = bytesToBase64(new Uint8Array(response.result));
      } else if (typeof response.result === 'string') {
        bodyBase64 = utf8ToBase64(response.result);
      }
      const fallbackHeaders: Record<string, string> = {};
      const okPayload: LxHttpOkJson = {
        statusCode: response.responseCode,
        statusMessage: '',
        headers: response.header ?? fallbackHeaders,
        bodyBase64: bodyBase64
      };
      this.sendHttpBackToSandbox(reqId, JSON.stringify(okPayload));
    }).catch((err: Object) => {
      const msg = (err as Error)?.message || '网络请求失败';
      const netErr: LxHttpErrJson = { error: msg };
      this.sendHttpBackToSandbox(reqId, JSON.stringify(netErr));
    }).finally(() => {
      client.destroy();
    });
  }

  private sendHttpBackToSandbox(reqId: number, respJson: string): void {
    if (this.disposed) {
      return;
    }
    const b64 = utf8ToBase64(respJson);
    try {
      this.webController.runJavaScript(
        'window.__lxResolveHttp(' + reqId + ',' + JSON.stringify(b64) + ');'
      ).catch(() => {});
    } catch (_) {
      // Ignore if Web controller has been destroyed.
    }
  }

  private invokeSandbox(platform: string, action: string, infoJson: string): Promise<string> {
    if (!this.sandboxReady || this.currentStatus.state !== 'ready') {
      return Promise.reject(new Error('LX 音源尚未就绪'));
    }
    const callId = this.callSeq++;
    const reqJson = '{"source":' + JSON.stringify(platform) + ',"action":' + JSON.stringify(action) +
      ',"info":' + infoJson + '}';
    const reqB64 = utf8ToBase64(reqJson);
    return new Promise<string>((resolve, reject) => {
      const timer = setTimeout(() => {
        if (this.pendingCalls.has(callId)) {
          this.pendingCalls.delete(callId);
          reject(new Error('LX 音源解析超时'));
        }
      }, CALL_TIMEOUT_MS);
      this.pendingCalls.set(callId, { resolve: resolve, reject: reject, timer: timer });
      try {
        this.webController.runJavaScript(
          'window.__lxInvokeRequest(' + callId + ',' + JSON.stringify(reqB64) + ');'
        ).catch((err: Object) => {
          const pending = this.pendingCalls.get(callId);
          if (pending) {
            clearTimeout(pending.timer);
            this.pendingCalls.delete(callId);
            pending.reject(new Error((err as Error)?.message || '沙箱执行失败'));
          }
        });
      } catch (err) {
        const pending = this.pendingCalls.get(callId);
        if (pending) {
          clearTimeout(pending.timer);
          this.pendingCalls.delete(callId);
          pending.reject(new Error((err as Error)?.message || '沙箱调用异常'));
        }
      }
    });
  }

  private handleCallResolve(callId: number, resultB64: string): void {
    const pending = this.pendingCalls.get(callId);
    if (!pending) {
      return;
    }
    clearTimeout(pending.timer);
    this.pendingCalls.delete(callId);
    try {
      pending.resolve(base64ToUtf8(resultB64));
    } catch (_) {
      pending.reject(new Error('解码音源返回数据失败'));
    }
  }

  private handleCallReject(callId: number, errMsg: string): void {
    const pending = this.pendingCalls.get(callId);
    if (!pending) {
      return;
    }
    clearTimeout(pending.timer);
    this.pendingCalls.delete(callId);
    pending.reject(new Error(errMsg || 'LX 音源解析失败'));
  }

  private findPlatform(platform: string): LxSourcePlatformInfo | undefined {
    return this.currentStatus.platforms.find((p) => p.key === platform);
  }

  private async getMusicUrl(platform: string, song: Song, requestedBitrate: number): Promise<LxStreamResult> {
    const platInfo = this.findPlatform(platform);
    if (!platInfo || !platInfo.actions.includes('musicUrl')) {
      throw new Error('当前 LX 音源不支持「' + sourceLabel(platform) + '」音轨解析');
    }
    const cacheKey = this.currentStatus.scriptId + '|' + platform + '|' + (song.songmid || song.id) + '|' + requestedBitrate;
    const cached = this.streamCache.get(cacheKey);
    if (cached && cached.expiresAt > Date.now()) {
      return cached.result;
    }
    const qualities = buildQualityFallbackList(requestedBitrate, platInfo.qualitys);
    let lastError = '未能获取到音频直链';
    for (const q of qualities) {
      try {
        const musicInfoJson = buildLxMusicInfoJson(platform, song, q);
        const infoJson = '{"type":' + JSON.stringify(q) + ',"musicInfo":' + musicInfoJson + '}';
        const rawJson = await this.invokeSandbox(platform, 'musicUrl', infoJson);
        let urlStr = '';
        try {
          const parsed = JSON.parse(rawJson) as string | UrlObjRaw;
          if (typeof parsed === 'string') {
            urlStr = parsed.trim();
          } else if (parsed && typeof parsed.url === 'string') {
            urlStr = parsed.url.trim();
          }
        } catch (_) {
          urlStr = rawJson.trim();
        }
        if (/^https?:\/\/[^\s]+$/i.test(urlStr)) {
          const result: LxStreamResult = {
            url: urlStr,
            quality: q,
            bitrate: lxQualityToBitrate(q),
            platform: platform,
            sourceName: this.activeRecord ? this.activeRecord.name : 'LX 音源'
          };
          if (this.streamCache.size >= 120) {
            for (const first of this.streamCache.keys()) {
              this.streamCache.delete(first);
              break;
            }
          }
          this.streamCache.set(cacheKey, { result: result, expiresAt: Date.now() + STREAM_CACHE_TTL_MS });
          return result;
        }
        lastError = '音源返回空链接（' + q + '）';
      } catch (err) {
        lastError = (err as Error)?.message || lastError;
      }
    }
    throw new Error(lastError);
  }

  private async getLyric(platform: string, song: Song): Promise<LxLyricResult> {
    const platInfo = this.findPlatform(platform);
    if (!platInfo || !platInfo.actions.includes('lyric')) {
      return { lyric: '', tlyric: '' };
    }
    try {
      const musicInfoJson = buildLxMusicInfoJson(platform, song, '128k');
      const infoJson = '{"musicInfo":' + musicInfoJson + '}';
      const rawJson = await this.invokeSandbox(platform, 'lyric', infoJson);
      const parsed = JSON.parse(rawJson) as LxLyricObjRaw;
      return {
        lyric: typeof parsed?.lyric === 'string' ? parsed.lyric : '',
        tlyric: typeof parsed?.tlyric === 'string' ? parsed.tlyric : ''
      };
    } catch (_) {
      return { lyric: '', tlyric: '' };
    }
  }

  private async getPic(platform: string, song: Song): Promise<string> {
    const platInfo = this.findPlatform(platform);
    if (!platInfo || !platInfo.actions.includes('pic')) {
      return '';
    }
    try {
      const musicInfoJson = buildLxMusicInfoJson(platform, song, '128k');
      const infoJson = '{"musicInfo":' + musicInfoJson + '}';
      const rawJson = await this.invokeSandbox(platform, 'pic', infoJson);
      const parsed = JSON.parse(rawJson) as string | UrlObjRaw;
      const url = typeof parsed === 'string' ? parsed.trim() : (typeof parsed?.url === 'string' ? parsed.url.trim() : '');
      return /^https?:\/\/[^\s]+$/i.test(url) ? url : '';
    } catch (_) {
      return '';
    }
  }

  private async testActiveSource(): Promise<LxProbeResult> {
    const start = Date.now();
    if (this.currentStatus.state !== 'ready' || this.currentStatus.platforms.length === 0) {
      return {
        ok: false,
        latencyMs: 0,
        detail: this.currentStatus.message || '请先启用一个有效的 LX 音源',
        resolvedQuality: ''
      };
    }
    const testTracks: Record<string, Song> = {
      'wy': {
        id: '186016',
        songmid: '186016',
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        source: 'wy',
        coverId: '186016',
        lyricId: '186016'
      },
      'tx': {
        id: '0039MnYb0qxYhV',
        songmid: '0039MnYb0qxYhV',
        strMediaMid: '0039MnYb0qxYhV',
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        source: 'tx',
        coverId: '',
        lyricId: '0039MnYb0qxYhV'
      },
      'kw': {
        id: '228908',
        songmid: '228908',
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        source: 'kw',
        coverId: '228908',
        lyricId: '228908'
      },
      'kg': {
        id: 'CB7EE97F4CC11C4EA7A1FA4B516A5D97',
        hash: 'CB7EE97F4CC11C4EA7A1FA4B516A5D97',
        songmid: 'CB7EE97F4CC11C4EA7A1FA4B516A5D97',
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        source: 'kg',
        coverId: '',
        lyricId: ''
      },
      'mg': {
        id: '60054701934',
        songmid: '60054701934',
        copyrightId: '60054701934',
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        source: 'mg',
        coverId: '',
        lyricId: ''
      }
    };
    const prefOrder = ['wy', 'tx', 'kw', 'kg', 'mg'];
    let pickedPlatform = '';
    for (const key of prefOrder) {
      if (this.findPlatform(key)) {
        pickedPlatform = key;
        break;
      }
    }
    if (!pickedPlatform) {
      pickedPlatform = this.currentStatus.platforms[0].key;
    }
    const testSong = testTracks[pickedPlatform] ?? testTracks['wy'];
    try {
      const stream = await this.getMusicUrl(pickedPlatform, testSong, 320);
      const latency = Math.max(1, Date.now() - start);
      return {
        ok: true,
        latencyMs: latency,
        detail: sourceLabel(pickedPlatform) + ' 解析成功（' + stream.quality + ' · ' + latency + ' ms）',
        resolvedQuality: stream.quality
      };
    } catch (err) {
      const latency = Math.max(1, Date.now() - start);
      return {
        ok: false,
        latencyMs: latency,
        detail: sourceLabel(pickedPlatform) + ' 解析失败：' + ((err as Error)?.message || '未知错误'),
        resolvedQuality: ''
      };
    }
  }

  build() {
    Web({ src: $rawfile('lx_sandbox.html'), controller: this.webController })
      .attributeModifier(this.webModifier)
      .width(1)
      .height(1)
      .opacity(0)
      .hitTestBehavior(HitTestMode.None)
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .fileAccess(true)
      .mixedMode(MixedMode.Compatible)
      .javaScriptProxy({
        object: this.jsProxy,
        name: LX_NATIVE_BRIDGE_NAME,
        methodList: ['onSandboxReady', 'httpRequest', 'onInited', 'onResolve', 'onReject', 'onUpdateAlert'],
        controller: this.webController
      });
  }
}
