import { curves } from '@kit.ArkUI';
import { AVCastPicker, AVCastPickerColorMode, AVCastPickerStyle } from '@kit.AVSessionKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { activeLyric, LyricLine, parseLyrics } from '../music/Lyrics';
import { durationLabel } from '../music/Songs';
import {
  buildWebAppendQueueScript,
  buildWebControlScript,
  buildWebImportSheetScript,
  buildWebPlayCustomQueueScript,
  buildWebPlaySheetTrackScript,
  buildWebSearchScript,
  emptyWebPlaybackState,
  WEB_AUDIO_BRIDGE_SCRIPT,
  WEB_BRIDGE_NAME,
  WebAudioJsProxy,
  WebPlaybackController,
  WebPlaybackState,
  WebQueueItem,
  WebSearchPayload,
  WebSheetDetailPayload,
  WebSheetImportPayload,
  WebSheetSummary
} from '../music/WebAudioBridge';
import { RADIUS_CARD, RADIUS_PILL } from './HdsModifiers';

const BG = '#0E1411';
const PANEL_BG = '#121B17';
const CARD_BG = '#1A2620';
const SURFACE = '#151F1A';
const SURFACE_BTN = '#22312A';
const LINE = '#26362E';
const TEXT = '#F1F7F3';
const MUTED = '#9FB0A6';
const MINT = '#A9EFAD';
const DARK = '#0E1F15';
const HEADER_HEIGHT = 54;

class WebAvSessionModifier implements AttributeModifier<WebAttribute> {
  applyNormalAttribute(instance: WebAttribute): void {
    // Disable ArkWeb's built-in WebAVSession (API 18+) so SoundIsle's own SystemPlayback AVSession
    // exclusively owns HarmonyOS Live View (cover PixelMap, LRC lyrics, and prev/next/seek controls).
    if (deviceInfo.apiAvailable(18)) {
      instance.enableWebAVSession(false);
    }
  }
}

function webSourceBadge(trackId: string): string {
  const idx = trackId.indexOf(':');
  const code = idx > 0 ? trackId.slice(0, idx).toLowerCase() : '';
  switch (code) {
    case 'netease':
      return '网易云';
    case 'tencent':
      return 'QQ 音乐';
    case 'kuwo':
      return '酷我';
    case 'kugou':
      return '酷狗';
    case 'migu':
      return '咪咕';
    case 'joox':
      return 'JOOX';
    case 'bilibili':
      return '哔哩哔哩';
    case 'tidal':
      return 'Tidal';
    case 'qobuz':
      return 'Qobuz';
    case 'apple':
      return 'Apple Music';
    case 'spotify':
      return 'Spotify';
    case 'ytmusic':
      return 'YT Music';
    case 'deezer':
      return 'Deezer';
    default:
      return 'GD 音乐台';
  }
}

@Component
export struct GdWebPlayerView {
  @Prop initialUrl: string = 'https://music.gdstudio.org/';
  @Prop statusBarHeight: number = 42;
  @Prop navIndicatorHeight: number = 20;
  @Prop @Watch('onWebStateUpdated') webState: WebPlaybackState = emptyWebPlaybackState();
  @Prop @Watch('onVisibilityChanged') isVisible: boolean = true;
  @Prop avSessionLinked: boolean = false;
  @Prop pendingHintQuery: string = '';
  @Prop isCurrentWebFav: boolean = false;
  @Prop sleepTimerLabel: string = '';

  @State private progress: number = 0;
  @State private loading: boolean = true;
  @State private currentUrl: string = '';
  @State private loadError: string = '';
  @State private splitMode: boolean = true; // true = 上半屏 ArkWeb + 下半屏原生歌曲信息面板; false = 全屏网页
  @State private infoTab: number = 0; // 0 = 歌曲信息, 1 = 同步歌词
  @State private displayTimeMs: number = 0;
  @State private previewPermille: number = -1;
  @State private parsedLyrics: LyricLine[] = [];
  @State private currentLyricIndex: number = -1;

  private webController: webview.WebviewController = new webview.WebviewController();
  private readonly webAvSessionModifier: WebAvSessionModifier = new WebAvSessionModifier();
  private lyricScroller: Scroller = new Scroller();
  private syncAnchorMs: number = 0;
  private syncAnchorWall: number = 0;
  private parsedLyricRaw: string = '';
  private visualTicker: number = -1;
  private sleepDeferTimer: number = -1;
  private jsProxy: WebAudioJsProxy = new WebAudioJsProxy(
    (state: WebPlaybackState) => {
      this.onPlaybackState(state);
    },
    (sheets: WebSheetSummary[]) => {
      this.onWebSheets(sheets);
    },
    (detail: WebSheetDetailPayload) => {
      this.onWebSheetDetail(detail);
    },
    (result: WebSearchPayload) => {
      this.onWebSearchResult(result);
    }
  );

  onMinimize: () => void = () => {};
  onCloseAndStop: () => void = () => {};
  onOpenExternal: (targetUrl: string) => void = () => {};
  onPlaybackState: (state: WebPlaybackState) => void = () => {};
  onWebSheets: (sheets: WebSheetSummary[]) => void = () => {};
  onWebSheetDetail: (detail: WebSheetDetailPayload) => void = () => {};
  onWebSearchResult: (result: WebSearchPayload) => void = () => {};
  onBridgeReady: () => void = () => {};
  onNativeAudioState: (playing: boolean) => void = () => {};
  onRegisterController: (controller: WebPlaybackController) => void = () => {};
  onCopyHintQuery: (text: string) => void = () => {};
  onClearHintQuery: () => void = () => {};
  onToggleWebFav: () => void = () => {};
  onOpenSleepTimer: () => void = () => {};
  onViewArtist: () => void = () => {};
  onViewAlbum: () => void = () => {};
  onOpenSongMore: () => void = () => {};
  onShareSong: () => void = () => {};
  onSeekTo: (positionMs: number) => void = () => {};

  aboutToAppear(): void {
    this.currentUrl = this.initialUrl;
    this.onWebStateUpdated();
    this.onRegisterController({
      play: () => this.dispatchPlay(),
      pause: () => this.dispatchPause(),
      stop: () => this.dispatchStop(),
      previous: () => this.dispatchSwitchAndPlay('previous'),
      next: () => this.dispatchSwitchAndPlay('next'),
      seek: (positionMs: number) => this.runControl('seek', positionMs),
      playIndex: (index: number) => this.dispatchSwitchAndPlay('playIndex', index),
      setLoopMode: (mode: number) => this.runControl('setLoopMode', mode),
      setBitrate: (bitrate: number) => this.dispatchSetBitrate(bitrate),
      setSleepStopAfterTrack: (enabled: boolean) => this.runControl('setSleepStopAfterTrack', enabled ? 1 : 0),
      sleepStopNow: () => this.dispatchSleepStopNow(),
      listSheets: () => this.runControl('listSheets'),
      loadSheet: (sheetIndex: number, forceReload?: boolean) =>
        this.runControl(forceReload ? 'reloadSheet' : 'loadSheet', sheetIndex),
      importSheet: (payload: WebSheetImportPayload) => this.dispatchImportSheet(payload),
      playSheetTrack: (sheetIndex: number, trackIndex: number) => this.dispatchPlaySheetTrack(sheetIndex, trackIndex),
      playCustomQueue: (tracks: WebQueueItem[], targetIndex: number, queueName: string) =>
        this.dispatchPlayCustomQueue(tracks, targetIndex, queueName),
      appendQueueTracks: (tracks: WebQueueItem[]) => this.dispatchAppendQueueTracks(tracks),
      searchWeb: (reqId: number, keyword: string, source: string, searchType: string) =>
        this.dispatchSearchWeb(reqId, keyword, source, searchType),
      searchWebMore: (reqId: number) => this.runControl('searchWebMore', reqId),
      sleep: () => this.dispatchSleep(),
      wake: () => this.dispatchWake(),
      goBack: () => this.navigateBack(),
      reloadHome: () => this.loadHome()
    });
  }

  aboutToDisappear(): void {
    this.cancelSleepDefer();
    this.stopVisualTicker();
    this.dispatchStop();
  }

  private onWebStateUpdated(): void {
    this.syncAnchorMs = this.webState.currentTimeMs;
    this.syncAnchorWall = Date.now();
    if (this.previewPermille < 0) {
      this.displayTimeMs = this.webState.currentTimeMs;
    }
    if (this.webState.lyric !== this.parsedLyricRaw) {
      this.parsedLyricRaw = this.webState.lyric;
      this.parsedLyrics = this.webState.lyric ? parseLyrics(this.webState.lyric, '') : [];
      this.currentLyricIndex = -1;
    }
    this.refreshActiveLyricIndex(false);
    this.syncVisualTicker();
  }

  private onVisibilityChanged(): void {
    if (this.isVisible) {
      this.dispatchWake();
    }
    this.syncVisualTicker();
  }

  private cancelSleepDefer(): void {
    if (this.sleepDeferTimer >= 0) {
      clearTimeout(this.sleepDeferTimer);
      this.sleepDeferTimer = -1;
    }
  }

  private dispatchSleep(): void {
    if (this.isVisible || this.webState.playing || this.webState.buffering) {
      return;
    }
    this.cancelSleepDefer();
    try {
      this.webController.runJavaScript(buildWebControlScript('setSuspended', 1)).catch(() => {});
    } catch (_) {
      // Ignore if controller is unavailable.
    }
    this.sleepDeferTimer = setTimeout(() => {
      this.sleepDeferTimer = -1;
      if (this.isVisible || this.webState.playing || this.webState.buffering) {
        return;
      }
      try {
        this.webController.onInactive();
      } catch (_) {
        // Ignore if already inactive.
      }
    }, 90);
  }

  private dispatchWake(): void {
    this.cancelSleepDefer();
    try {
      this.webController.onActive();
    } catch (_) {
      // Ignore if already active.
    }
    try {
      this.webController.runJavaScript(buildWebControlScript('setSuspended', 0)).catch(() => {});
    } catch (_) {
      // Ignore if controller is unavailable.
    }
  }

  private syncVisualTicker(): void {
    const shouldRun = this.isVisible && this.splitMode && this.webState.playing && this.webState.durationMs > 0;
    if (shouldRun && this.visualTicker < 0) {
      this.visualTicker = setInterval(() => {
        if (!this.webState.playing || !this.isVisible || !this.splitMode) {
          this.stopVisualTicker();
          return;
        }
        if (this.previewPermille < 0) {
          const delta = Math.max(0, Date.now() - this.syncAnchorWall);
          const nextMs = Math.min(this.webState.durationMs, this.syncAnchorMs + delta);
          this.displayTimeMs = nextMs;
          this.refreshActiveLyricIndex(true);
        }
      }, 500);
    } else if (!shouldRun) {
      this.stopVisualTicker();
    }
  }

  private stopVisualTicker(): void {
    if (this.visualTicker >= 0) {
      clearInterval(this.visualTicker);
      this.visualTicker = -1;
    }
  }

  private refreshActiveLyricIndex(animateScroll: boolean): void {
    if (this.parsedLyrics.length === 0) {
      if (this.currentLyricIndex !== -1) {
        this.currentLyricIndex = -1;
      }
      return;
    }
    const idx = activeLyric(this.parsedLyrics, this.displayTimeMs);
    if (idx !== this.currentLyricIndex) {
      this.currentLyricIndex = idx;
      if (this.splitMode && this.infoTab === 1 && idx >= 0) {
        try {
          this.lyricScroller.scrollToIndex(idx, animateScroll, ScrollAlign.CENTER);
        } catch (_) {
          // Ignore if list is not yet laid out.
        }
      }
    }
  }

  private toggleSplitMode(): void {
    const next = !this.splitMode;
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.86) }, () => {
      this.splitMode = next;
    });
    this.syncVisualTicker();
  }

  private switchInfoTab(tab: number): void {
    if (this.infoTab === tab) {
      return;
    }
    this.infoTab = tab;
    if (tab === 1 && this.currentLyricIndex >= 0) {
      setTimeout(() => {
        try {
          this.lyricScroller.scrollToIndex(this.currentLyricIndex, false, ScrollAlign.CENTER);
        } catch (_) {
          // Ignore layout timing errors.
        }
      }, 60);
    }
  }

  private injectBridge(): void {
    try {
      this.webController.runJavaScript(WEB_AUDIO_BRIDGE_SCRIPT).catch(() => {});
    } catch (_) {
      // Ignore if controller is not yet attached.
    }
  }

  private runControl(command: string, argMs: number = 0): void {
    if (command !== 'setSuspended') {
      this.cancelSleepDefer();
    }
    try {
      this.webController.onActive();
    } catch (_) {
      // Ignore if already active.
    }
    try {
      this.webController.runJavaScript(buildWebControlScript(command, argMs)).catch(() => {});
    } catch (_) {
      // Ignore if controller is unavailable.
    }
  }

  private dispatchPlay(): void {
    this.cancelSleepDefer();
    try {
      this.webController.onActive();
      this.webController.resumeAllMedia();
    } catch (_) {
      // Fallback to JS audio control below.
    }
    this.runControl('play');
  }

  private dispatchSwitchAndPlay(command: string, argNum: number = 0): void {
    this.cancelSleepDefer();
    // CRITICAL: unlock ArkWeb's pauseAllMedia() lock (set by Pause or Sleep Timer) BEFORE switching tracks
    // so playList(idx) / nextMusic() / prevMusic() immediately auto-plays without requiring an extra Play tap!
    try {
      this.webController.onActive();
      this.webController.resumeAllMedia();
    } catch (_) {
      // Fallback to JS audio play below.
    }
    this.runControl(command, argNum);
  }

  private dispatchPlaySheetTrack(sheetIndex: number, trackIndex: number): void {
    this.cancelSleepDefer();
    try {
      this.webController.onActive();
      this.webController.resumeAllMedia();
    } catch (_) {
      // Ignore resume fallback.
    }
    try {
      this.webController.runJavaScript(buildWebPlaySheetTrackScript(sheetIndex, trackIndex)).catch(() => {});
    } catch (_) {
      // Ignore if controller is unavailable.
    }
  }

  private dispatchPlayCustomQueue(tracks: WebQueueItem[], targetIndex: number, queueName: string): void {
    if (!tracks || tracks.length === 0) {
      return;
    }
    this.cancelSleepDefer();
    try {
      this.webController.onActive();
      this.webController.resumeAllMedia();
    } catch (_) {
      // Ignore resume fallback.
    }
    try {
      this.webController.runJavaScript(buildWebPlayCustomQueueScript(tracks, targetIndex, queueName)).catch(() => {});
    } catch (_) {
      // Ignore if controller is unavailable.
    }
  }

  private dispatchAppendQueueTracks(tracks: WebQueueItem[]): void {
    if (!tracks || tracks.length === 0) {
      return;
    }
    this.cancelSleepDefer();
    try {
      this.webController.onActive();
    } catch (_) {
      // Ignore activation fallback.
    }
    try {
      this.webController.runJavaScript(buildWebAppendQueueScript(tracks)).catch(() => {});
    } catch (_) {
      // Ignore if controller is unavailable.
    }
  }

  private dispatchSetBitrate(bitrate: number): void {
    this.cancelSleepDefer();
    try {
      this.webController.onActive();
      if (this.webState.playing) {
        this.webController.resumeAllMedia();
      }
    } catch (_) {
      // Ignore resume fallback.
    }
    this.runControl('setBitrate', bitrate);
  }

  private dispatchImportSheet(payload: WebSheetImportPayload): void {
    this.cancelSleepDefer();
    try {
      this.webController.onActive();
    } catch (_) {
      // Ignore activation fallback.
    }
    try {
      this.webController.runJavaScript(buildWebImportSheetScript(payload)).catch(() => {});
    } catch (_) {
      // Ignore if controller is unavailable.
    }
  }

  private dispatchSearchWeb(reqId: number, keyword: string, source: string, searchType: string): void {
    this.cancelSleepDefer();
    try {
      this.webController.onActive();
    } catch (_) {
      // Ignore if already active.
    }
    try {
      this.webController.runJavaScript(buildWebSearchScript(reqId, keyword, source, searchType)).catch(() => {});
    } catch (_) {
      // Ignore if controller is unavailable.
    }
  }

  private dispatchPause(): void {
    this.runControl('pause');
    try {
      this.webController.pauseAllMedia();
    } catch (_) {
      // Ignore if media is already paused.
    }
  }

  private dispatchStop(): void {
    this.runControl('stop');
    try {
      this.webController.pauseAllMedia();
    } catch (_) {
      // Ignore stop fallback errors.
    }
  }

  private dispatchSleepStopNow(): void {
    this.runControl('sleepStopNow');
    try {
      this.webController.pauseAllMedia();
    } catch (_) {
      // Ignore pause fallback errors.
    }
  }

  private navigateBack(): boolean {
    try {
      if (this.webController.accessBackward()) {
        this.webController.backward();
        return true;
      }
    } catch (_) {
      // Fall through to caller.
    }
    return false;
  }

  private loadHome(): void {
    this.loadError = '';
    this.loading = true;
    this.progress = 10;
    try {
      this.webController.loadUrl(this.initialUrl);
    } catch (_) {
      // Ignore load errors.
    }
  }

  private refreshPage(): void {
    this.loadError = '';
    this.loading = true;
    this.progress = 10;
    try {
      this.webController.refresh();
    } catch (_) {
      // Ignore refresh errors.
    }
  }

  private seekToMs(targetMs: number): void {
    const safeMs = this.webState.durationMs > 0
      ? Math.max(0, Math.min(Math.round(targetMs), this.webState.durationMs))
      : Math.max(0, Math.round(targetMs));
    this.syncAnchorMs = safeMs;
    this.syncAnchorWall = Date.now();
    this.displayTimeMs = safeMs;
    this.refreshActiveLyricIndex(true);
    this.onSeekTo(safeMs);
  }

  private currentPermille(): number {
    if (this.previewPermille >= 0) {
      return this.previewPermille;
    }
    if (this.webState.durationMs <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(1000, Math.round((this.displayTimeMs / this.webState.durationMs) * 1000)));
  }

  private currentShownTimeMs(): number {
    if (this.previewPermille >= 0 && this.webState.durationMs > 0) {
      return Math.round((this.previewPermille / 1000) * this.webState.durationMs);
    }
    return this.displayTimeMs;
  }

  private currentLyricPreview(): string {
    if (this.parsedLyrics.length === 0) {
      return '';
    }
    const idx = this.currentLyricIndex >= 0 ? this.currentLyricIndex : 0;
    return this.parsedLyrics[idx]?.text ?? '';
  }

  private subtitleText(): string {
    const progressTag = this.webState.durationMs > 0
      ? ' · ' + durationLabel(this.displayTimeMs) + '/' + durationLabel(this.webState.durationMs)
      : '';
    if (this.webState.title) {
      const artistPart = this.webState.artist || 'GD 音乐台';
      return artistPart + progressTag;
    }
    if (this.webState.buffering) {
      return '缓冲切歌中 · 实况窗已保持联动';
    }
    if (this.webState.playing) {
      return '正在播放 · 实况窗已联动' + progressTag;
    }
    return '内置网页听歌 · 实况窗与锁屏已就绪';
  }

  @Builder
  private castPickerGlyph() {
    Row() {
      SymbolGlyph($r('sys.symbol.music_note_radiowaves_left_and_right'))
        .fontSize(17)
        .fontColor([this.avSessionLinked ? MINT : TEXT]);
    }
    .width(34)
    .height(34)
    .borderRadius(17)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(SURFACE_BTN);
  }

  @Builder
  private infoActionTile(icon: Resource, label: string, active: boolean, enabled: boolean, onTap: () => void) {
    Column({ space: 6 }) {
      Row() {
        SymbolGlyph(icon)
          .fontSize(18)
          .fontColor([!enabled ? '#566960' : (active ? DARK : MINT)]);
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(!enabled ? '#17201C' : (active ? MINT : '#203028'));

      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(!enabled ? '#62756C' : (active ? MINT : '#DCE6E0'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10, left: 4, right: 4 })
    .borderRadius(RADIUS_CARD)
    .backgroundColor(CARD_BG)
    .opacity(enabled ? 1 : 0.65)
    .onClick(() => {
      if (enabled) {
        onTap();
      }
    });
  }

  @Builder
  private nativeSongInfoPanel() {
    Column() {
      // Panel Header: [歌曲信息 | 同步歌词] + [全屏网页]
      Row({ space: 8 }) {
        Row({ space: 2 }) {
          Text('歌曲信息')
            .fontSize(12)
            .fontWeight(this.infoTab === 0 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.infoTab === 0 ? DARK : MUTED)
            .padding({ left: 11, right: 11, top: 5, bottom: 5 })
            .borderRadius(13)
            .backgroundColor(this.infoTab === 0 ? MINT : 'transparent')
            .onClick(() => this.switchInfoTab(0));

          Text(this.parsedLyrics.length > 0 ? '同步歌词' : '歌词')
            .fontSize(12)
            .fontWeight(this.infoTab === 1 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.infoTab === 1 ? DARK : MUTED)
            .padding({ left: 11, right: 11, top: 5, bottom: 5 })
            .borderRadius(13)
            .backgroundColor(this.infoTab === 1 ? MINT : 'transparent')
            .onClick(() => this.switchInfoTab(1));
        }
        .padding(2)
        .borderRadius(15)
        .backgroundColor(CARD_BG);

        Blank();

        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(12).fontColor([MUTED]);
          Text('全屏网页').fontSize(11).fontColor(MUTED);
        }
        .height(28)
        .padding({ left: 10, right: 10 })
        .borderRadius(14)
        .backgroundColor(CARD_BG)
        .accessibilityText('收起信息面板并全屏显示网页')
        .onClick(() => this.toggleSplitMode());
      }
      .width('100%')
      .height(42)
      .padding({ left: 14, right: 14 })
      .alignItems(VerticalAlign.Center);

      Divider().color('#1E2D26').strokeWidth(0.5);

      if (this.infoTab === 0) {
        Scroll() {
          Column({ space: 12 }) {
            // 1. Track Metadata Card + Interactive Native Seek Slider
            Column({ space: 10 }) {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.Center }) {
                  Column() {
                    SymbolGlyph($r('sys.symbol.music')).fontSize(22).fontColor([MINT]);
                  }
                  .width('100%')
                  .height('100%')
                  .justifyContent(FlexAlign.Center)
                  .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });

                  if (this.webState.cover) {
                    Image(this.webState.cover)
                      .width('100%')
                      .height('100%')
                      .objectFit(ImageFit.Cover);
                  }
                }
                .width(54)
                .height(54)
                .borderRadius(12)
                .clip(true);

                Column({ space: 4 }) {
                  Text(this.webState.title || '请在上方网页点播歌曲')
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(TEXT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });

                  Text(this.webState.title
                    ? ((this.webState.artist || '未知歌手') + (this.webState.album ? ' · ' + this.webState.album : ''))
                    : '开播后自动同步封面、歌词、进度与鸿蒙实况窗')
                    .fontSize(12)
                    .fontColor(MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });

                  Row({ space: 6 }) {
                    Text(webSourceBadge(this.webState.trackId))
                      .fontSize(10)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(MINT)
                      .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                      .borderRadius(8)
                      .backgroundColor('#223A2E');

                    Row({ space: 4 }) {
                      Row()
                        .width(6)
                        .height(6)
                        .borderRadius(3)
                        .backgroundColor(this.avSessionLinked ? MINT : '#6E8278');
                      Text(this.avSessionLinked ? '实况窗已联动' : '等待开播')
                        .fontSize(10)
                        .fontColor(this.avSessionLinked ? MINT : MUTED);
                    }
                    .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                    .borderRadius(8)
                    .backgroundColor('#1A2620');
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start);
              }
              .width('100%')
              .alignItems(VerticalAlign.Center);

              if (this.webState.durationMs > 0) {
                Column({ space: 2 }) {
                  Slider({
                    value: this.currentPermille(),
                    min: 0,
                    max: 1000,
                    step: 1,
                    style: SliderStyle.OutSet
                  })
                    .width('100%')
                    .height(22)
                    .trackThickness(3.5)
                    .blockSize({ width: 10, height: 10 })
                    .blockColor(TEXT)
                    .trackColor('#2E4238')
                    .selectedColor(MINT)
                    .onChange((val: number, mode: SliderChangeMode) => {
                      if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                        const targetMs = Math.round((val / 1000) * this.webState.durationMs);
                        this.previewPermille = -1;
                        this.seekToMs(targetMs);
                      } else {
                        this.previewPermille = val;
                      }
                    });

                  Row() {
                    Text(durationLabel(this.currentShownTimeMs())).fontSize(10).fontColor(MUTED);
                    Blank();
                    Text(durationLabel(this.webState.durationMs)).fontSize(10).fontColor(MUTED);
                  }.width('100%');
                }.width('100%');
              }

              if (this.currentLyricPreview()) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.waveform')).fontSize(12).fontColor([MINT]);
                  Text(this.currentLyricPreview())
                    .fontSize(12)
                    .fontColor(MINT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1);
                  Text('歌词 ›').fontSize(11).fontColor(MUTED);
                }
                .width('100%')
                .padding({ left: 10, right: 10, top: 7, bottom: 7 })
                .borderRadius(10)
                .backgroundColor('#13211A')
                .onClick(() => this.switchInfoTab(1));
              }
            }
            .width('100%')
            .padding(12)
            .borderRadius(RADIUS_CARD)
            .backgroundColor(CARD_BG);

            // 2. Native Quick Actions Grid (2 rows x 3 columns)
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                this.infoActionTile(
                  $r('sys.symbol.person'),
                  '查看艺人',
                  false,
                  this.webState.title.length > 0,
                  () => this.onViewArtist()
                );
                this.infoActionTile(
                  $r('sys.symbol.opticaldisc'),
                  '查看专辑',
                  false,
                  this.webState.title.length > 0,
                  () => this.onViewAlbum()
                );
                this.infoActionTile(
                  this.isCurrentWebFav ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
                  this.isCurrentWebFav ? '已收藏' : '收藏歌曲',
                  this.isCurrentWebFav,
                  this.webState.title.length > 0,
                  () => this.onToggleWebFav()
                );
              }.width('100%');

              Row({ space: 8 }) {
                this.infoActionTile(
                  $r('sys.symbol.music_note_list'),
                  '加入歌单',
                  false,
                  this.webState.title.length > 0,
                  () => this.onOpenSongMore()
                );
                this.infoActionTile(
                  $r('sys.symbol.clock'),
                  this.sleepTimerLabel ? this.sleepTimerLabel : '定时关闭',
                  this.sleepTimerLabel.length > 0,
                  true,
                  () => this.onOpenSleepTimer()
                );
                this.infoActionTile(
                  $r('sys.symbol.share'),
                  '分享歌曲',
                  false,
                  this.webState.title.length > 0,
                  () => this.onShareSong()
                );
              }.width('100%');
            }.width('100%');
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 14 });
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);
      } else {
        // Tab 1: Native Synced Lyrics (tap any line to seek!)
        if (this.parsedLyrics.length > 0) {
          List({ scroller: this.lyricScroller, space: 12 }) {
            ForEach(this.parsedLyrics, (line: LyricLine, idx: number) => {
              ListItem() {
                Column({ space: 2 }) {
                  Text(line.text)
                    .fontSize(idx === this.currentLyricIndex ? 16 : 13)
                    .fontWeight(idx === this.currentLyricIndex ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(idx === this.currentLyricIndex ? MINT : MUTED)
                    .textAlign(TextAlign.Center)
                    .lineHeight(22)
                    .width('100%');
                  if (line.translation) {
                    Text(line.translation)
                      .fontSize(11)
                      .fontColor(idx === this.currentLyricIndex ? '#CCDCF2DF' : '#738A7E')
                      .textAlign(TextAlign.Center)
                      .width('100%');
                  }
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 2, bottom: 2 })
                .onClick(() => this.seekToMs(line.time));
              }
            }, (line: LyricLine, idx: number) => 'wlrc:' + idx + ':' + line.time);
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .contentStartOffset(20)
          .contentEndOffset(24);
        } else {
          Column({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(26).fontColor([MUTED]);
            Text(this.webState.title ? '暂未同步到当前歌曲歌词' : '在上方网页点播歌曲后即可同步歌词')
              .fontSize(12)
              .fontColor(MUTED);
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center);
        }
      }
    }
    .width('100%')
    .layoutWeight(48)
    .backgroundColor(PANEL_BG)
    .border({ width: { top: 1 }, color: LINE });
  }

  build() {
    Column() {
      // 1. Sleek Top Navigation & Playback Status Bar
      Column() {
        Row({ space: 8 }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(15).fontColor([TEXT]);
            Text('收起').fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT);
          }
          .height(34)
          .padding({ left: 10, right: 12 })
          .borderRadius(RADIUS_PILL)
          .backgroundColor(SURFACE_BTN)
          .accessibilityText('收起网页至后台继续播放')
          .onClick(() => this.onMinimize());

          if (this.webState.cover) {
            Image(this.webState.cover)
              .width(34)
              .height(34)
              .borderRadius(8)
              .objectFit(ImageFit.Cover);
          }

          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text(this.webState.title || 'GD 音乐台')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(TEXT)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 130 });
              if (this.webState.playing || this.webState.buffering) {
                Row()
                  .width(7)
                  .height(7)
                  .borderRadius(4)
                  .backgroundColor(MINT);
              }
            }
            Text(this.subtitleText())
              .fontSize(11)
              .fontColor(this.webState.playing ? MINT : MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);

          Row() {
            SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(15).fontColor([TEXT]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(SURFACE_BTN)
          .accessibilityText('刷新页面')
          .onClick(() => this.refreshPage());

          Row() {
            SymbolGlyph($r('sys.symbol.share')).fontSize(15).fontColor([TEXT]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(SURFACE_BTN)
          .accessibilityText('在系统浏览器打开')
          .onClick(() => this.onOpenExternal(this.currentUrl || this.initialUrl));

          Row() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(15).fontColor(['#FFD2A9']);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#382420')
          .accessibilityText('停止网页播放并关闭')
          .onClick(() => this.onCloseAndStop());
        }
        .width('100%')
        .height(HEADER_HEIGHT)
        .padding({ left: 14, right: 14 })
        .alignItems(VerticalAlign.Center);

        if (this.pendingHintQuery) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(13).fontColor([MINT]);
            Text('待搜曲目：' + this.pendingHintQuery)
              .fontSize(12)
              .fontColor(TEXT)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
            Text('复制去搜')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(DARK)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(RADIUS_PILL)
              .backgroundColor(MINT)
              .onClick(() => this.onCopyHintQuery(this.pendingHintQuery));
            Row() {
              SymbolGlyph($r('sys.symbol.xmark')).fontSize(11).fontColor([MUTED]);
            }
            .width(24)
            .height(24)
            .borderRadius(12)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(SURFACE_BTN)
            .accessibilityText('关闭待搜提示')
            .onClick(() => this.onClearHintQuery());
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 6, bottom: 8 })
          .backgroundColor('#13211B')
          .alignItems(VerticalAlign.Center);
        }

        if (this.loading && this.progress < 100) {
          Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(2)
            .color(MINT)
            .backgroundColor('transparent');
        } else {
          Divider().color(LINE).strokeWidth(0.5);
        }
      }
      .width('100%')
      .padding({ top: this.statusBarHeight })
      .backgroundColor(SURFACE);

      // 2. Split Viewport: Upper ArkWeb (52% in split mode, 100% in full mode) + Lower Native Song Info Panel (48%)
      Column() {
        Stack({ alignContent: Alignment.Center }) {
          Web({ src: this.initialUrl, controller: this.webController })
            .attributeModifier(this.webAvSessionModifier)
            .width('100%')
            .height('100%')
            .backgroundColor(BG)
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .databaseAccess(true)
            .fileAccess(false)
            .mixedMode(MixedMode.Compatible)
            .darkMode(WebDarkMode.Auto)
            .mediaPlayGestureAccess(false)
            .mediaOptions({ resumeInterval: 10, audioExclusive: true })
            .javaScriptProxy({
              object: this.jsProxy,
              name: WEB_BRIDGE_NAME,
              methodList: ['reportState', 'reportSheets', 'reportSheetTracks', 'reportSearch'],
              controller: this.webController
            })
            .onProgressChange((event) => {
              if (event) {
                this.progress = event.newProgress;
                this.loading = event.newProgress < 100;
              }
            })
            .onPageBegin((event) => {
              this.loading = true;
              this.loadError = '';
              if (event && event.url) {
                this.currentUrl = event.url;
              }
            })
            .onPageEnd((event) => {
              this.loading = false;
              this.progress = 100;
              if (event && event.url) {
                this.currentUrl = event.url;
              }
              this.injectBridge();
              setTimeout(() => {
                this.onBridgeReady();
              }, 300);
            })
            .onAudioStateChanged((event) => {
              if (event) {
                this.onNativeAudioState(event.playing);
                this.injectBridge();
              }
            })
            .onErrorReceive((event) => {
              if (event && event.request && event.request.isMainFrame()) {
                const desc = event.error ? event.error.getErrorInfo() : '';
                this.loadError = desc ? ('页面加载失败：' + desc) : '页面暂时无法加载，请检查网络连接。';
                this.loading = false;
              }
            })
            .onRenderExited((event) => {
              const code = event ? String(event.renderExitReason) : '';
              this.loadError = '网页渲染进程因系统内存回收已重置' + (code ? '（' + code + '）' : '') + '，正在尝试恢复…';
              this.loading = false;
              this.onNativeAudioState(false);
              setTimeout(() => {
                this.refreshPage();
              }, 600);
            });

          if (this.loadError) {
            Column({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(30).fontColor([MINT]);
              Text(this.loadError)
                .fontSize(13)
                .fontColor(TEXT)
                .textAlign(TextAlign.Center)
                .lineHeight(20);
              Row({ space: 10 }) {
                Button('重新加载', { type: ButtonType.Capsule })
                  .height(36)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(DARK)
                  .backgroundColor(MINT)
                  .onClick(() => this.refreshPage());
                Button('外部浏览器打开', { type: ButtonType.Capsule })
                  .height(36)
                  .fontSize(13)
                  .fontColor(TEXT)
                  .backgroundColor(SURFACE_BTN)
                  .onClick(() => this.onOpenExternal(this.currentUrl || this.initialUrl));
              }
            }
            .width('86%')
            .padding(20)
            .borderRadius(18)
            .backgroundColor('#EB16201B')
            .border({ width: 1, color: LINE });
          }
        }
        .width('100%')
        .layoutWeight(this.splitMode ? 52 : 100);

        if (this.splitMode) {
          this.nativeSongInfoPanel();
        }
      }
      .width('100%')
      .layoutWeight(1);

      // 3. Compact, Overflow-Free Bottom Utility Bar
      //    Left: [鸿蒙流转 AVCastPicker] [定时关闭] [半屏信息/全屏切换]
      //    Right: [上一首] [播放/暂停] [下一首] [收藏]
      Column() {
        Divider().color(LINE).strokeWidth(0.5);
        Row({ space: 8 }) {
          // 1. Official HarmonyOS Audio Streaming / Cast Picker (replaces Back & Home!)
          Row() {
            AVCastPicker({
              normalColor: TEXT,
              activeColor: MINT,
              pickerStyle: AVCastPickerStyle.STYLE_PANEL,
              colorMode: AVCastPickerColorMode.DARK,
              sessionType: 'audio',
              customPicker: (): void => this.castPickerGlyph()
            })
              .width(34)
              .height(34);
          }
          .width(34)
          .height(34)
          .justifyContent(FlexAlign.Center)
          .accessibilityText('鸿蒙音频流转与投播');

          // 2. Sleep Timer Quick Button
          Row() {
            SymbolGlyph($r('sys.symbol.clock'))
              .fontSize(16)
              .fontColor([this.sleepTimerLabel ? MINT : TEXT]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.sleepTimerLabel ? '#20382C' : SURFACE_BTN)
          .accessibilityText('定时关闭')
          .onClick(() => this.onOpenSleepTimer());

          // 3. Split-Screen Song Info / Full-Screen Web Toggle Pill
          Row({ space: 4 }) {
            SymbolGlyph(this.splitMode ? $r('sys.symbol.chevron_down') : $r('sys.symbol.music_note_list'))
              .fontSize(13)
              .fontColor([this.splitMode ? DARK : MINT]);
            Text(this.splitMode ? '信息' : '半屏')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.splitMode ? DARK : TEXT);
          }
          .height(34)
          .padding({ left: 10, right: 11 })
          .borderRadius(RADIUS_PILL)
          .backgroundColor(this.splitMode ? MINT : SURFACE_BTN)
          .accessibilityText(this.splitMode ? '收起下半屏歌曲信息' : '展开半屏歌曲信息面板')
          .onClick(() => this.toggleSplitMode());

          Blank();

          // Right Group: Playback Controls + Favorite
          Row({ space: 6 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.backward_end_fill')).fontSize(14).fontColor([TEXT]);
            }
            .width(32)
            .height(32)
            .borderRadius(16)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(SURFACE_BTN)
            .accessibilityText('上一首')
            .onClick(() => this.dispatchSwitchAndPlay('previous'));

            Row() {
              SymbolGlyph(this.webState.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
                .fontSize(15)
                .fontColor([DARK]);
            }
            .width(36)
            .height(36)
            .borderRadius(18)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(MINT)
            .accessibilityText(this.webState.playing ? '暂停网页播放' : '继续网页播放')
            .onClick(() => {
              if (this.webState.playing) {
                this.dispatchPause();
              } else {
                this.dispatchPlay();
              }
            });

            Row() {
              SymbolGlyph($r('sys.symbol.forward_end_fill')).fontSize(14).fontColor([TEXT]);
            }
            .width(32)
            .height(32)
            .borderRadius(16)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(SURFACE_BTN)
            .accessibilityText('下一首')
            .onClick(() => this.dispatchSwitchAndPlay('next'));

            Row() {
              SymbolGlyph(this.isCurrentWebFav ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
                .fontSize(15)
                .fontColor([this.isCurrentWebFav ? MINT : (this.webState.title ? TEXT : '#597065')]);
            }
            .width(34)
            .height(34)
            .borderRadius(17)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(SURFACE_BTN)
            .enabled(this.webState.title.length > 0)
            .accessibilityText(this.isCurrentWebFav ? '取消收藏当前曲目' : '收藏当前曲目到乐库')
            .onClick(() => this.onToggleWebFav());
          }
          .alignItems(VerticalAlign.Center);
        }
        .width('100%')
        .height(50)
        .padding({ left: 14, right: 14 })
        .alignItems(VerticalAlign.Center);
      }
      .width('100%')
      .padding({ bottom: Math.max(8, this.navIndicatorHeight) })
      .backgroundColor(SURFACE);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(BG);
  }
}
