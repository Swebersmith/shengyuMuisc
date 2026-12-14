import { common, Want } from '@kit.AbilityKit';
import { avSession } from '@kit.AVSessionKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { curves, LengthMetrics, SymbolGlyphModifier } from '@kit.ArkUI';
import {
  DividerMode,
  HdsBarLayoutMode,
  HdsBarStyle,
  hdsMaterial,
  HdsTabs,
  HdsTabsController
} from '@kit.UIDesignKit';
import { apiEndpoint, DEFAULT_ENDPOINT, GdMusic, PAGE_SIZE } from '../music/GdMusic';
import {
  fetchCloudSourceConfig,
  formatCloudSyncTime,
  mergeCloudLxScripts,
  pushCloudSourceConfig
} from '../music/CloudSourceSync';
import { Library } from '../music/Library';
import { LxPlatformApi } from '../music/LxPlatformApi';
import {
  downloadLxScriptFromUrl,
  emptyLxRuntimeStatus,
  LxEngineController,
  LxProbeResult,
  LxRuntimeStatus,
  LxScriptRecord,
  LxSourcePlatformInfo,
  LxSourceStore,
  parseLxScriptMeta,
  pickLocalLxScriptFile
} from '../music/LxSourceEngine';
import { activeLyric, LyricLine, parseLyrics, toLrc } from '../music/Lyrics';
import { NeteaseAccount, NeteaseAuthService, normalizeSongMetaKey } from '../music/NeteaseAuth';
import { NeteasePlaylistService } from '../music/NeteasePlaylist';
import { Player, PlayPhase } from '../music/Player';
import { isQqPlaylistLink, QqMusicService } from '../music/QqMusicService';
import {
  ApiProbeResult,
  buildNeteaseOfficialUrl,
  buildOfficialSongShareUrl,
  buildQqOfficialUrl,
  copyTextToClipboard,
  createSoundIsleShareLink,
  DEFAULT_SHARE_WEB_BASE,
  downloadAudioToDevice,
  officialSharePlatformName,
  openExternalOfficialUrl,
  shareUrlViaSystem,
  testAllApisConnectivity
} from '../music/SystemActions';
import { PlaybackSnapshot, SystemPlayback } from '../music/SystemPlayback';
import {
  emptyWebPlaybackState,
  WebPlaybackController,
  WebPlaybackState,
  WebQueueItem,
  WebSearchPayload,
  WebSheetDetailPayload,
  WebSheetImportPayload,
  WebSheetSummary
} from '../music/WebAudioBridge';
import {
  BITRATES,
  CURATED_CHARTS,
  CuratedPlaylistPreset,
  DEFAULT_QQ_TAG_GROUPS,
  DEFAULT_STYLE_GROUPS,
  durationLabel,
  formatPlayCount,
  HotSearchItem,
  isLxOnlyPlatform,
  LX_PLATFORMS,
  lxQualityDisplayLabel,
  MusicSource,
  NETEASE_STYLE_PRESETS,
  NeteaseAlbumDetail,
  NeteaseArtistDetail,
  NeteaseChartItem,
  NeteasePlaylist,
  NeteasePlaylistSummary,
  NeteaseStyleGroup,
  NeteaseStylePreset,
  QqTagGroup,
  qualityLabel,
  resizeNeteaseCover,
  SearchAlbumItem,
  SearchArtistItem,
  Song,
  songKey,
  sourceLabel,
  SOURCES,
  toLxPlatformId
} from '../music/Songs';
import {
  applyAppThemePreference,
  getAppTheme,
  syncWindowStatusBarColor,
  themeModeLabel,
  ThemePalette,
  ThemePreference
} from '../ui/AppTheme';
import {
  DOCK_BAR_HEIGHT,
  DOCK_GAP,
  DOCK_SIDE_MARGIN,
  MINI_STACKED_HEIGHT,
  OpticalGlassModifier,
  RADIUS_CARD,
  RADIUS_COVER,
  RADIUS_PILL,
  RADIUS_ROW_COVER,
  RADIUS_SHEET
} from '../ui/HdsModifiers';
import { CastCollaborationSheet } from '../ui/CastCollaborationSheet';
import { LxSandboxHost } from '../ui/LxSandboxHost';
import { LxSourceManagerSheet } from '../ui/LxSourceManagerSheet';
import { NeteaseDiscoverView } from '../ui/NeteaseDiscoverView';
import { NeteaseLoginSheet } from '../ui/NeteaseLoginSheet';
import { OfficialEntityView } from '../ui/OfficialEntityView';
import { QualityPickerSheet, SleepTimerSheet } from '../ui/PlayerSubSheets';
import { GdWebPlayerView } from '../ui/GdWebPlayerView';
import { ShareSongSheet } from '../ui/ShareSongSheet';
import { SongDetailSheet } from '../ui/SongDetailSheet';

const BG = '#0E1411';
const SURFACE = '#18221D';
const SURFACE_ALT = '#213028';
const LINE = '#26362E';
const TEXT = '#F1F7F3';
const MUTED = '#9FB0A6';
const MINT = '#A9EFAD';
const DARK = '#0E1F15';
const GD_WEB = 'https://music.gdstudio.org/';
const HEADER_BAR_HEIGHT = 54;

interface ResolvedNativeStream {
  url: string;
  bitrate: number;
  badge: string;
}

// ==================== REACTIVE @COMPONENT BUILDING BLOCKS ====================

@Component
struct TrackCover {
  @Prop dimension: number = 44;
  @Prop radius: number = RADIUS_ROW_COVER;
  @Prop imageUrl: string = '';

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        SymbolGlyph($r('sys.symbol.music')).fontSize(this.dimension * 0.44).fontColor([MINT]);
      }.width('100%').height('100%').justifyContent(FlexAlign.Center)
        .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
      if (this.imageUrl) {
        Image(this.imageUrl).width('100%').height('100%').objectFit(ImageFit.Cover).accessibilityLevel('no');
      }
    }.width(this.dimension).height(this.dimension).borderRadius(this.radius).clip(true);
  }
}

@Component
struct ActionPill {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop label: string = '';
  @Prop selected: boolean = false;
  @Prop pillHeight: number = 34;
  @State private pressing: boolean = false;
  onTap: () => void = () => {};

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  build() {
    Button(this.label, { type: ButtonType.Capsule, stateEffect: false })
      .height(this.pillHeight)
      .padding({ left: 14, right: 14 })
      .fontSize(13)
      .fontWeight(this.selected ? FontWeight.Bold : FontWeight.Medium)
      .backgroundColor(this.selected ? this.t().accent : (this.pressing ? this.t().surfaceAlt : this.t().surface))
      .fontColor(this.selected ? this.t().onAccent : this.t().muted)
      .border(!this.selected && !this.isDark ? { width: 0.7, color: this.t().line } : { width: 0 })
      .scale({ x: this.pressing ? 0.95 : 1, y: this.pressing ? 0.95 : 1 })
      .animation({ duration: 110, curve: Curve.EaseOut })
      .accessibilityText(this.selected ? this.label + '，已选中' : this.label)
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressing = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressing = false;
        }
      })
      .onClick(() => this.onTap());
  }
}

@Component
struct CircleIconButton {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop symbol: Resource = $r('sys.symbol.music');
  @Prop label: string = '';
  @Prop iconColor: string = '';
  @Prop bgColor: string = 'transparent';
  @Prop btnSize: number = 42;
  @Prop glyphSize: number = 20;
  @Prop available: boolean = true;
  @State private pressing: boolean = false;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      SymbolGlyph(this.symbol)
        .fontSize(this.glyphSize)
        .fontColor([this.iconColor || getAppTheme(this.isDark).text]);
    }
    .width(this.btnSize)
    .height(this.btnSize)
    .padding(0)
    .backgroundColor(this.bgColor)
    .opacity(this.available ? (this.pressing ? 0.78 : 1) : 0.34)
    .scale({ x: this.pressing ? 0.88 : 1, y: this.pressing ? 0.88 : 1 })
    .animation({ duration: 110, curve: Curve.EaseOut })
    .enabled(this.available)
    .accessibilityText(this.label)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressing = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressing = false;
      }
    })
    .onClick(() => this.onTap());
  }
}

@Component
struct CategoryChip {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop label: string = '';
  @Prop icon: Resource = $r('sys.symbol.star_fill');
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  build() {
    Row({ space: 6 }) {
      SymbolGlyph(this.icon)
        .fontSize(14)
        .fontColor([this.active ? (this.isDark ? DARK : '#FFFFFF') : this.t().muted]);
      Text(this.label)
        .fontSize(13)
        .fontWeight(this.active ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.active ? (this.isDark ? DARK : '#FFFFFF') : this.t().text);
    }
    .height(36)
    .padding({ left: 15, right: 15 })
    .borderRadius(18)
    .backgroundColor(this.active ? this.t().text : this.t().surface)
    .border(!this.active && !this.isDark ? { width: 0.7, color: this.t().line } : { width: 0 })
    .onClick(() => this.onTap());
  }
}

@Component
struct DockTabItem {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop label: string = '';
  @Prop normalIcon: Resource = $r('sys.symbol.house');
  @Prop selectedIcon: Resource = $r('sys.symbol.house_fill');
  @Prop active: boolean = false;
  @State private pressing: boolean = false;
  onTap: () => void = () => {};

  build() {
    Column({ space: 2 }) {
      SymbolGlyph(this.active ? this.selectedIcon : this.normalIcon)
        .fontSize(22)
        .fontColor([this.active ? getAppTheme(this.isDark).accent : (this.isDark ? '#9DA6A1' : '#5E6E65')]);
      Text(this.label)
        .fontSize(10)
        .fontWeight(this.active ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.active ? getAppTheme(this.isDark).accent : (this.isDark ? '#9DA6A1' : '#5E6E65'));
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .scale({ x: this.pressing ? 0.90 : 1, y: this.pressing ? 0.90 : 1 })
    .opacity(this.pressing ? 0.78 : 1)
    .animation({ duration: 110, curve: Curve.EaseOut })
    .accessibilityText(this.label)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressing = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressing = false;
      }
    })
    .onClick(() => this.onTap());
  }
}

@Component
struct SongRowItem {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop coverUrl: string = '';
  @Prop isCurrent: boolean = false;
  @Prop isFav: boolean = false;
  @Prop rankIndex: number = 0;
  @Prop showMore: boolean = false;
  @State private pressing: boolean = false;
  onPlay: () => void = () => {};
  onToggleFav: () => void = () => {};
  onMore: () => void = () => {};
  onVisible: () => void = () => {};

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  build() {
    Row({ space: 2 }) {
      Row({ space: 10 }) {
        if (this.rankIndex > 0) {
          Text(this.rankIndex < 10 ? '0' + this.rankIndex : String(this.rankIndex))
            .fontSize(13)
            .fontWeight(this.rankIndex <= 3 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.rankIndex === 1
              ? this.t().accent
              : (this.rankIndex <= 3 ? (this.isDark ? '#D6F3DB' : this.t().accent) : this.t().muted))
            .width(22)
            .textAlign(TextAlign.Center);
        }
        TrackCover({
          dimension: 48,
          radius: 12,
          imageUrl: this.coverUrl
        });
        Column({ space: 4 }) {
          Text(this.title)
            .fontSize(15)
            .fontWeight(this.isCurrent ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.isCurrent ? this.t().accent : this.t().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(this.subtitle)
            .fontSize(12)
            .fontColor(this.t().muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }.alignItems(HorizontalAlign.Start).layoutWeight(1);
      }
      .height(64)
      .layoutWeight(1)
      .padding({ left: 4, right: 4 })
      .borderRadius(14)
      .backgroundColor(this.pressing ? (this.isDark ? '#14FFFFFF' : '#0E000000') : Color.Transparent)
      .scale({ x: this.pressing ? 0.985 : 1, y: this.pressing ? 0.985 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .accessibilityText('播放 ' + this.title)
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressing = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressing = false;
        }
      })
      .onClick(() => this.onPlay());

      CircleIconButton({
        symbol: this.isFav ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
        label: this.isFav ? '取消收藏 ' + this.title : '收藏 ' + this.title,
        iconColor: this.isFav ? '#FF526B' : this.t().muted,
        bgColor: 'transparent',
        btnSize: 38,
        glyphSize: 19,
        available: true,
        onTap: () => this.onToggleFav()
      });
      if (this.showMore) {
        CircleIconButton({
          symbol: $r('sys.symbol.dot_grid_1x2_circle'),
          label: '歌曲详情 ' + this.title,
          iconColor: this.t().muted,
          bgColor: 'transparent',
          btnSize: 34,
          glyphSize: 18,
          available: true,
          onTap: () => this.onMore()
        });
      }
    }
    .width('100%')
    .onVisibleAreaChange([0.65], (visible: boolean, ratio: number) => {
      if (visible && ratio >= 0.65) {
        this.onVisible();
      }
    });
  }
}

// ==================== STATIC PRESETS & TYPES ====================

interface Shortcut {
  word: string;
  hint: string;
  icon: Resource;
  tint: string;
  tile: string;
}

interface HeroCard {
  id: string;
  badge: string;
  title: string;
  subtitle: string;
  colors: Array<[ResourceColor, number]>;
  accent: string;
  chartId: string;
  query: string;
}

interface TabMeta {
  tab: Tab;
  label: string;
  normal: Resource;
  selected: Resource;
}

interface HomeCategory {
  id: string;
  label: string;
  icon: Resource;
  chartId: string;
}

const MOODS: Shortcut[] = [
  { word: '华语流行', hint: '熟悉的旋律', icon: $r('sys.symbol.waveform'), tint: '#B8E9C2', tile: '#1F3A2C' },
  { word: '深夜爵士', hint: '慢一点听', icon: $r('sys.symbol.moon'), tint: '#DBCFFF', tile: '#2C2640' }
];

const SUGGESTIONS: Shortcut[] = [
  { word: '周杰伦', hint: '搜索歌手', icon: $r('sys.symbol.music_mic'), tint: '#B7EAC5', tile: '#1F352B' },
  { word: '林俊杰', hint: '搜索歌手', icon: $r('sys.symbol.music_mic'), tint: '#9EE8E5', tile: '#193538' },
  { word: '陈奕迅', hint: '搜索歌手', icon: $r('sys.symbol.music_mic'), tint: '#F2CAA1', tile: '#382D24' },
  { word: '告五人', hint: '搜索乐队', icon: $r('sys.symbol.music_mic'), tint: '#D8C7FF', tile: '#2D2442' },
  { word: '泽野弘之', hint: '搜索原声', icon: $r('sys.symbol.headphones'), tint: '#B7EAC5', tile: '#1E362C' },
  { word: '轻音乐', hint: '搜索曲目', icon: $r('sys.symbol.headphones'), tint: '#D5CCEF', tile: '#2C273D' }
];

const HERO_CARDS: HeroCard[] = [
  {
    id: 'now',
    badge: '现在就听',
    title: '现在就听',
    subtitle: '让音乐陪你慢下来',
    colors: [['#355E4B', 0], ['#1D362B', 0.56], ['#13211B', 1]],
    accent: MINT,
    chartId: '',
    query: '轻音乐'
  },
  {
    id: 'hot',
    badge: '网易云榜单',
    title: '每日热歌',
    subtitle: '全网正在循环的热门好歌',
    colors: [['#1B5653', 0], ['#143B3B', 0.56], ['#102424', 1]],
    accent: '#9EE8E5',
    chartId: '3778678',
    query: ''
  },
  {
    id: 'soar',
    badge: '每日更新',
    title: '飙升新声',
    subtitle: '发现今天最受欢迎的新旋律',
    colors: [['#3B2D5C', 0], ['#251D3D', 0.58], ['#171324', 1]],
    accent: '#D8C7FF',
    chartId: '19723756',
    query: ''
  }
];

const HOME_CATEGORIES: HomeCategory[] = [
  { id: 'featured', label: '精选', icon: $r('sys.symbol.star_fill'), chartId: '3778678' },
  { id: 'qq_hot', label: 'QQ热歌', icon: $r('sys.symbol.flame_fill'), chartId: 'qqtop:26' },
  { id: 'qq_soar', label: 'QQ飙升', icon: $r('sys.symbol.waveform'), chartId: 'qqtop:62' },
  { id: 'soar', label: '飙升榜', icon: $r('sys.symbol.flame_fill'), chartId: '19723756' },
  { id: 'new', label: '新歌榜', icon: $r('sys.symbol.music_fill'), chartId: '3779629' },
  { id: 'original', label: '原创榜', icon: $r('sys.symbol.music_mic'), chartId: '2884035' }
];

enum Tab { Home = 0, Search = 1, Library = 2, Settings = 3 }
enum OverlayMode { None, Queue, Favorites, Discover, DailyRecommend, SimilarSongs, WebPlaylist }
enum ImportMode { Account, Playlist, UserUid }
enum PlayMode { Order = 0, RepeatOne = 1, Shuffle = 2 }
enum AudioOrigin { Native = 0, Web = 1 }
enum SearchResultTab { Composite = 0, Songs = 1, Playlists = 2, Artists = 3, Albums = 4 }

const TAB_ITEMS: TabMeta[] = [
  { tab: Tab.Home, label: '首页', normal: $r('sys.symbol.house'), selected: $r('sys.symbol.house_fill') },
  { tab: Tab.Search, label: '搜索', normal: $r('sys.symbol.magnifyingglass'), selected: $r('sys.symbol.magnifyingglass') },
  { tab: Tab.Library, label: '乐库', normal: $r('sys.symbol.music_note_list'), selected: $r('sys.symbol.music_fill') },
  { tab: Tab.Settings, label: '设置', normal: $r('sys.symbol.gearshape'), selected: $r('sys.symbol.gearshape_fill') }
];

interface AutoContinueBatch {
  label: string;
  songs: Song[];
  isFm: boolean;
}

@Entry
@Component
struct Index {
  @StorageProp('statusBarHeight') private statusBarHeight: number = 36;
  @StorageProp('navIndicatorHeight') private navIndicatorHeight: number = 20;
  @StorageProp('isDarkTheme') @Watch('onDarkThemeChanged') private isDark: boolean = true;
  @StorageProp('systemIsDark') private systemIsDark: boolean = true;
  @State private themeMode: ThemePreference = 'system';

  @State private tab: Tab = Tab.Home;
  @State private overlayMode: OverlayMode = OverlayMode.None;
  @State private shellWidth: number = 360;
  @State private shellHeight: number = 800;
  @State private dockWidth: number = 328;
  @State private dockCollapsed: boolean = false;
  @State private topHeaderBlur: number = 0;
  @State private detailHeaderBlur: number = 0;
  @State private searchScrollProgress: number = 0;

  // Home spotlight state
  @State private activeCategoryId: string = 'featured';
  @State private homeTracks: Song[] = [];
  @State private homeTrackChunks: Song[][] = [];
  @State private homeTracksLoading: boolean = false;
  @State private homeTracksTitle: string = '值得一键收藏的好歌';
  @State private personalizedPlaylists: NeteasePlaylistSummary[] = [];
  @State private qqHotPlaylists: NeteasePlaylistSummary[] = [];
  @State private collapsedTabWidth: number = DOCK_BAR_HEIGHT;

  // NetEase + QQ Music Discover (Platform: 0=网易云 / 1=QQ音乐 × SubTab: 0=榜单 / 1=歌单)
  @State private discoverPlatform: number = 0;
  @State private discoverSubTab: number = 0;
  @State private wySortMode: string = 'hot'; // 'hot' | 'new' | 'hq'
  @State private allCharts: NeteaseChartItem[] = [];
  @State private chartsLoading: boolean = false;
  @State private qqCharts: NeteaseChartItem[] = [];
  @State private qqChartsLoading: boolean = false;
  @State private qqPlaylistsLoading: boolean = false;
  @State private qqTagGroups: QqTagGroup[] = DEFAULT_QQ_TAG_GROUPS;
  @State private qqSelectedTagId: number = 10000000;
  @State private qqSelectedTagName: string = '全部';
  @State private qqSortId: number = 5; // 5 = 最热, 2 = 最新
  @State private qqFilteredPlaylists: NeteasePlaylistSummary[] = [];
  @State private qqFilteredLoading: boolean = false;
  @State private qqFilteredHasMore: boolean = false;
  private qqFilteredOffset: number = 0;
  private qqFilteredReqId: number = 0;
  @State private styleGroups: NeteaseStyleGroup[] = DEFAULT_STYLE_GROUPS;
  @State private discoverStyle: string = '全部';
  @State private squareOrder: string = 'hot';
  @State private squarePlaylists: NeteasePlaylistSummary[] = [];
  @State private squareLoading: boolean = false;
  @State private squareHasMore: boolean = false;
  @State private hqPlaylists: NeteasePlaylistSummary[] = [];
  @State private hqLoading: boolean = false;
  @State private hqHasMore: boolean = false;
  private squareOffset: number = 0;
  private hqLastTime: number = 0;
  private squareReqId: number = 0;
  private hqReqId: number = 0;

  // 1-Shot Cohesive Shared-Element Playlist Detail Sheet state (Cover + Title fly from card <-> detail header!)
  @State private playlistSheetMounted: boolean = false;
  @State private playlistMorphProgress: number = 0;
  @State private playlistAnimating: boolean = false;
  @State private morphingPlaylistId: string = '';
  @State private playlistOriginX: number = 20;
  @State private playlistOriginY: number = 220;
  @State private playlistOriginW: number = 156;
  @State private playlistOriginH: number = 156;
  @State private playlistTitleOriginX: number = 20;
  @State private playlistTitleOriginY: number = 384;
  @State private playlistCloseScrollY: number = 0;
  @State private playlistMorphFromBanner: boolean = false;
  @State private playlistLoading: boolean = false;
  private playlistPendingOpen: boolean = false;
  private playlistAnimToken: number = 0;
  private playlistFetchReq: number = 0;

  // Song Detail Sheet, Quality Picker, Sleep Timer, & Official Artist/Album View state
  @State private detailSong?: Song = undefined;
  @State private detailSheetOpen: boolean = false;
  @State private shareSheetOpen: boolean = false;
  @State private shareSongTarget?: Song = undefined;
  @State private shareSongCover: string = '';
  @State private shareGenerating: boolean = false;
  @State private qualitySheetOpen: boolean = false;
  @State private sleepSheetOpen: boolean = false;
  @State private downloadingSong: boolean = false;
  @State private sleepMinutes: number = 0; // 0 = off, -1 = after current song, >0 = timer minutes
  @State private sleepRemainSec: number = 0;
  @State private lastSleepMinutes: number = 30;
  @State private finishTrackBeforeStop: boolean = false;
  private sleepInterval: number = -1;
  private sleepDeadlineMs: number = 0;

  // NetEase Personalized Features: 每日推荐 / 相似歌曲 / 私人 FM
  @State private dailySongs: Song[] = [];
  @State private dailySubtitle: string = '网易云每日个性化好歌推荐 · 每日 30 首';
  @State private dailyDateKey: string = '';
  @State private dailyLoading: boolean = false;
  @State private dailyError: string = '';
  @State private similarSeedSong?: Song = undefined;
  @State private similarSongs: Song[] = [];
  @State private similarLoading: boolean = false;
  @State private similarError: string = '';
  @State private fmActive: boolean = false;
  @State private fmLoading: boolean = false;
  @State private autoContinueStartIndex: number = -1;
  @State private autoContinueLabel: string = '';
  @State private autoContinueLoading: boolean = false;
  private fmDislikedIds: Set<string> = new Set();
  private fmSeenIds: Set<string> = new Set();
  private fmRefilling: boolean = false;
  private dailyAppendedToQueue: boolean = false;
  private autoContinuePromise?: Promise<number> = undefined;
  private webDailyAppended: boolean = false;
  private webAutoContinueBusy: boolean = false;
  private prefetchedStreamKey: string = '';

  @State private entityOpen: boolean = false;
  @State private entityKind: string = 'artist';
  @State private entityName: string = '';
  @State private entityInitialTab: number = 0; // 0 = 网易云, 1 = QQ音乐
  @State private entityNeteaseLoading: boolean = false;
  @State private entityNeteaseError: string = '';
  @State private entityNeteaseArtist?: NeteaseArtistDetail = undefined;
  @State private entityNeteaseAlbum?: NeteaseAlbumDetail = undefined;
  @State private entityNeteaseUrl: string = '';
  @State private entityQqLoading: boolean = false;
  @State private entityQqError: string = '';
  @State private entityQqArtist?: NeteaseArtistDetail = undefined;
  @State private entityQqAlbum?: NeteaseAlbumDetail = undefined;
  @State private entityQqUrl: string = '';
  private entitySeedSong?: Song = undefined;

  // In-App ArkWeb Music Player + Unified Native Mini/Full Player + Web Library & Web Search state
  @State private webPlayerMounted: boolean = false;
  @State private webPlayerVisible: boolean = false;
  @State private webBridgeReady: boolean = false;
  @State private webEngineSleeping: boolean = false;
  @State private webAutoRelease: boolean = true;
  @State private webPrimaryEngine: boolean = false;
  @State private webFallbackPromptOpen: boolean = false;
  @State private webFallbackSong?: Song = undefined;
  @State private webFallbackReason: string = '';
  private webFallbackQueue: Song[] = [];
  private webFallbackIndex: number = 0;
  private webFallbackQueueLabel: string = '网页端兜底播放';
  private webFallbackOpenPlayer: boolean = false;
  @State private webState: WebPlaybackState = emptyWebPlaybackState();
  @State private webDisplayElapsedMs: number = 0;
  @State private webProgressPermille: number = 0;
  @State private webLyrics: LyricLine[] = [];
  @State private webLyricIndex: number = -1;
  @State private webQueue: WebQueueItem[] = [];
  @State private webQueueIndex: number = -1;
  @State private webQueueName: string = '网页播放队列';
  @State private webHintQuery: string = '';
  @State private activeAudioOrigin: AudioOrigin = AudioOrigin.Native;
  @State private webQuality: number = 320;
  @State private librarySourceMode: number = 0; // 0 = API 歌单, 1 = 网页端歌单
  @State private webSheets: WebSheetSummary[] = [];
  @State private webSheetsLoading: boolean = false;
  @State private activeWebSheet?: WebSheetDetailPayload = undefined;
  @State private accountPlaylists: NeteasePlaylistSummary[] = [];
  @State private accountPlaylistsLoading: boolean = false;
  @State private loadingWebPlaylistId: string = '';
  @State private searchEngineMode: number = 2; // 2 = LX 音源（主）, 0 = 备用 API（单通道）, 1 = 网页兜底
  @State private lxScripts: LxScriptRecord[] = [];
  @State private activeLxSourceId: string = '';
  @State private lxPrimaryEngine: boolean = true;
  @State private lxRuntimeStatus: LxRuntimeStatus = emptyLxRuntimeStatus();
  @State private lxManagerOpen: boolean = false;
  @State private lxBusy: boolean = false;
  @State private lxTesting: boolean = false;
  @State private lxProbeResult: LxProbeResult = { ok: false, latencyMs: 0, detail: '', resolvedQuality: '' };
  @State private cloudConfigUpdatedAt: number = 0;
  @State private cloudAutoSync: boolean = true;
  @State private cloudAdminPassword: string = '';
  @State private cloudSyncBusy: boolean = false;
  @State private cloudSyncStatusText: string = '';
  @State private cloudRemoteCount: number = 0;
  @State private cloudRemoteUpdatedAt: number = 0;
  @State private cloudRemoteUpdatedBy: string = '';
  @State private lxSearchPlatform: string = 'wy';
  @State private lxResolvedBadge: string = '';
  @State private webSearchSource: string = 'netease';
  @State private webSearchType: string = 'track'; // 'track' | 'album' | 'playlist'
  @State private webSearchResults: WebQueueItem[] = [];
  @State private webSearching: boolean = false;
  @State private webSearchHasMore: boolean = false;
  @State private webSearchError: string = '';
  private webSearchReqId: number = 0;
  private pendingWebReadyTasks: Array<() => void> = [];
  private webAnchorMs: number = 0;
  private webAnchorWall: number = 0;
  private webParsedLyricRaw: string = '';
  private webUiTicker: number = -1;
  private webSleepTimer: number = -1;
  private webReleaseTimer: number = -1;
  private webSwitchGraceUntil: number = 0;
  private entityReqId: number = 0;

  // Search state
  @State private keyword: string = '';
  @State private activeQuery: string = '';
  @State private searchHistory: string[] = [];
  @State private source: string = SOURCES[0].id;
  @State private quality: number = 320;
  @State private endpoint: string = DEFAULT_ENDPOINT;
  @State private endpointDraft: string = DEFAULT_ENDPOINT;
  @State private endpointError: string = '';
  @State private apiTesting: boolean = false;
  @State private apiProbeResults: ApiProbeResult[] = [];
  @State private results: Song[] = [];
  @State private page: number = 0;
  @State private hasMore: boolean = false;
  @State private searching: boolean = false;
  @State private searchError: string = '';

  // Search Home Hot Lists (NetEase & QQ Music Official) + 5-Tab Search Results (综合/歌曲/歌单/歌手/专辑)
  @State private wyHotSearch: HotSearchItem[] = [];
  @State private qqHotSearch: HotSearchItem[] = [];
  @State private hotSearchLoading: boolean = false;
  @State private searchResultTab: SearchResultTab = SearchResultTab.Composite;
  @State private searchArtists: SearchArtistItem[] = [];
  @State private searchArtistsPage: number = 0;
  @State private searchArtistsHasMore: boolean = false;
  @State private searchArtistsLoading: boolean = false;
  @State private searchTopArtistLatestAlbums: SearchAlbumItem[] = [];
  @State private searchAlbums: SearchAlbumItem[] = [];
  @State private searchAlbumsPage: number = 0;
  @State private searchAlbumsHasMore: boolean = false;
  @State private searchAlbumsLoading: boolean = false;
  @State private searchPlaylists: NeteasePlaylistSummary[] = [];
  @State private searchPlaylistsPage: number = 0;
  @State private searchPlaylistsHasMore: boolean = false;
  @State private searchPlaylistsLoading: boolean = false;
  @State private searchCompositeLoading: boolean = false;
  private searchCompositeReq: number = 0;

  // Library & NetEase playlists + Real-Time NetEase Cloud Liked Playlist state (NO local favorites storage!)
  @State private saved: Song[] = [];
  @State private neteaseAccount?: NeteaseAccount = undefined;
  @State private loginSheetOpen: boolean = false;
  @State private cloudLikeSyncing: boolean = false;
  @State private cloudLikeTotalCount: number = 0;
  @State private cloudLikePlaylistName: string = '我喜欢的音乐';
  @State private cloudLikePlaylistCover: string = '';
  @State private cloudLikeVersion: number = 0;
  @State private playlists: NeteasePlaylist[] = [];
  @State private activePlaylist?: NeteasePlaylist = undefined;
  @State private importPanelOpen: boolean = false;
  @State private importMode: ImportMode = ImportMode.Account;
  @State private importPlatform: string = 'auto'; // 'auto' | 'netease' | 'qq'
  @State private importInput: string = '';
  @State private importing: boolean = false;
  @State private importError: string = '';
  @State private uidPlaylists: NeteasePlaylistSummary[] = [];
  @State private loadingPlaylistId: string = '';
  @State private thumbnails: Map<string, string> = new Map();

  // Playback & real-time progress state
  @State private current?: Song = undefined;
  @State private queue: Song[] = [];
  @State private queueIndex: number = -1;
  @State private phase: PlayPhase = PlayPhase.Idle;
  @State private playbackError: string = '';
  @State private elapsed: number = 0;
  @State private duration: number = 0;
  @State private progressPermille: number = 0;
  @State private previewPermille: number = -1;
  @State private cover: string = '';
  @State private streamQuality: number = 0;
  @State private lyrics: LyricLine[] = [];
  @State private browsingLyrics: boolean = false;
  @State private noLyrics: string = '正在获取歌词…';
  @State private lyricIndex: number = -1;
  @State private playMode: PlayMode = PlayMode.Order;

  // Unified 1-shot finger-tracking player morph state (0 = mini-player capsule, 1 = full-screen player)
  @State private playerProgress: number = 0;
  // Horizontal Cover (0) <-> Lyrics (1) 1-shot morph progress
  @State private lyricSwipeProgress: number = 0;
  @State private playButtonScale: number = 1;
  @State private dockBounceX: number = 0;
  private dockBounceToken: number = 0;
  private lastLightStatusIcons: number = -1; // -1 = unset, 0 = dark icons, 1 = light icons
  @State private castSheetOpen: boolean = false;
  @State private morphingIsWebSheet: boolean = false;

  // Liquid-glass modifiers optically calibrated to match official HdsTabs IMMERSIVE material in Dark & Light themes
  private readonly dockGlassDark: OpticalGlassModifier = new OpticalGlassModifier(true, '#5C222524', '#2EFFFFFF', 0.98);
  private readonly dockGlassLight: OpticalGlassModifier = new OpticalGlassModifier(true, '#D8FFFFFF', '#180E1F15', 1.04);
  private readonly miniGlassDark: OpticalGlassModifier = new OpticalGlassModifier(true, '#5C222524', '#2EFFFFFF', 0.98);
  private readonly miniGlassLight: OpticalGlassModifier = new OpticalGlassModifier(true, '#E2FFFFFF', '#180E1F15', 1.04);
  private lyricsLoadedForKey: string = '';
  private playerDragStart: number = 0;
  private lyricDragStart: number = 0;
  private verticalDragging: boolean = false;
  private horizontalDragging: boolean = false;

  private api: GdMusic = new GdMusic();
  private lxStore: LxSourceStore = new LxSourceStore();
  private lxPlatformApi: LxPlatformApi = new LxPlatformApi();
  private lxController?: LxEngineController = undefined;
  private lastNativeStreamUrl: string = '';
  private netease: NeteasePlaylistService = new NeteasePlaylistService();
  private qqMusic: QqMusicService = new QqMusicService();
  private neteaseAuth: NeteaseAuthService = new NeteaseAuthService();
  private cloudLikeIdSet: Set<string> = new Set();
  private cloudLikeMetaSet: Set<string> = new Set();
  private lastCloudLikeSyncAt: number = 0;
  private pendingLikeAfterLogin?: Song = undefined;
  private library: Library = new Library();
  private player: Player = new Player();
  private systemPlayback?: SystemPlayback;
  private systemLyrics: string = '';
  private webController?: WebPlaybackController = undefined;
  private lastWebMetaSig: string = '';
  private webUserPausedUntil: number = 0;
  private latestWebState: WebPlaybackState = emptyWebPlaybackState();
  private appForeground: boolean = true;
  private hdsTabsController: HdsTabsController = new HdsTabsController();
  private homeScroller: Scroller = new Scroller();
  private searchScroller: Scroller = new Scroller();
  private libraryScroller: Scroller = new Scroller();
  private settingsScroller: Scroller = new Scroller();
  private detailScroller: Scroller = new Scroller();
  private lyricScroller: Scroller = new Scroller();
  private lyricFollowTimer: number = -1;
  private pendingThumbnails: Set<string> = new Set();
  private thumbnailTimes: number[] = [];
  private searchRequest: number = 0;
  private playRequest: number = 0;
  private homeChartRequest: number = 0;
  private tabScrollOffsets: number[] = [0, 0, 0, 0];
  private scrollDirectionAccum: number = 0;
  private lastScrollDirection: number = 0;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.systemPlayback = new SystemPlayback(context, {
      play: () => this.handleSystemPlay(),
      pause: () => this.handleSystemPause(),
      stop: () => this.handleSystemStop(),
      previous: () => this.handleSystemPrevious(),
      next: () => this.handleSystemNext(),
      seek: (position) => this.handleSystemSeek(position),
      setLoopMode: (mode) => this.handleSystemSetLoopMode(mode),
      setTargetLoopMode: (mode) => this.handleSystemSetTargetLoopMode(mode),
      toggleFavorite: (assetId) => this.handleSystemToggleFavorite(assetId)
    });
    try {
      const data = this.library.load(context);
      this.source = data.source;
      this.quality = data.quality;
      this.saved = [];
      this.neteaseAccount = data.neteaseAccount;
      if (data.neteaseAccount) {
        this.cloudLikePlaylistName = data.neteaseAccount.likePlaylistName || '我喜欢的音乐';
        this.cloudLikePlaylistCover = data.neteaseAccount.likePlaylistCover || '';
      }
      this.playlists = data.playlists;
      this.webSheets = data.webSheetsCache;
      this.webQuality = data.quality;
      this.webAutoRelease = data.webAutoRelease;
      this.webPrimaryEngine = false;
      this.lxScripts = this.lxStore.load(context);
      this.lxPrimaryEngine = true;
      if (data.activeLxSourceId && this.lxScripts.some((item) => item.id === data.activeLxSourceId)) {
        this.activeLxSourceId = data.activeLxSourceId;
      } else {
        this.activeLxSourceId = '';
      }
      this.searchEngineMode = 2;
      this.searchHistory = data.searchHistory;
      this.themeMode = data.themeMode;
      this.cloudConfigUpdatedAt = data.cloudConfigUpdatedAt;
      this.cloudAutoSync = data.cloudAutoSync;
      this.cloudAdminPassword = data.cloudAdminPassword;
      applyAppThemePreference(context, this.themeMode, this.systemIsDark);
      this.syncStatusBarForCurrentScreen(true);
      this.endpoint = data.endpoint;
      this.endpointDraft = data.endpoint;
      this.api = new GdMusic(data.endpoint);
      if (data.lastSong) {
        this.current = data.lastSong;
        const lastKey = songKey(data.lastSong);
        let restoredQueue: Song[] = [];
        if (data.lastQueue.length > 0 && data.lastQueue.some((item) => songKey(item) === lastKey)) {
          restoredQueue = data.lastQueue.slice();
        } else {
          for (const pl of this.playlists) {
            if (pl.songs.some((item) => songKey(item) === lastKey)) {
              restoredQueue = pl.songs.slice();
              break;
            }
          }
        }
        if (restoredQueue.length > 0) {
          this.queue = restoredQueue;
          this.queueIndex = Math.max(0, restoredQueue.findIndex((item) => songKey(item) === lastKey));
        } else {
          this.queue = [data.lastSong];
          this.queueIndex = 0;
        }
        if (data.lastSong.coverUrl) {
          this.cover = resizeNeteaseCover(data.lastSong.coverUrl, 500);
        }
      }
    } catch (_) {
      this.toast('读取本地乐库失败。');
    }
    this.syncDockMetrics(this.shellWidth);
    this.loadHomeCategory('featured', '3778678');
    if (this.cloudAutoSync) {
      this.syncCloudSourcesFromKv(false);
    }
    this.loadHomeDiscoverPreviews();
    if (this.neteaseAccount) {
      this.importMode = ImportMode.Account;
      this.syncNeteaseLikedPlaylist(true);
      this.loadAccountPlaylists(true);
    } else {
      this.importMode = ImportMode.Playlist;
    }
  }

  onPageShow(): void {
    this.appForeground = true;
    if (this.webPlayerMounted) {
      this.webState = this.latestWebState;
      this.syncWebUiTicker();
    }
    this.systemPlayback?.onForeground(this.buildCurrentActiveSnapshot());
    if (this.neteaseAccount && Date.now() - this.lastCloudLikeSyncAt > 15000) {
      this.refreshNeteaseLikeIdsSilently();
    }
  }

  onPageHide(): void {
    this.appForeground = false;
    this.stopWebUiTicker();
    this.systemPlayback?.onBackground(this.buildCurrentActiveSnapshot());
    if (this.isWebEngineIdle()) {
      this.webController?.sleep();
      this.webEngineSleeping = true;
      this.scheduleWebPowerCheck();
    }
  }

  aboutToDisappear(): void {
    this.searchRequest++;
    this.playRequest++;
    this.homeChartRequest++;
    this.playlistAnimToken++;
    this.resetLyricFollow();
    this.stopWebUiTicker();
    this.clearWebPowerTimers();
    this.clearSleepTimer();
    this.lxController?.unload();
    this.lxController = undefined;
    this.webController?.stop();
    this.webController = undefined;
    this.player.clear();
    this.systemPlayback?.close();
  }

  onBackPress(): boolean {
    if (this.webFallbackPromptOpen) {
      this.dismissWebFallbackPrompt();
      return true;
    }
    if (this.shareSheetOpen) {
      if (!this.shareGenerating) {
        this.shareSheetOpen = false;
      }
      return true;
    }
    if (this.lxManagerOpen) {
      this.lxManagerOpen = false;
      return true;
    }
    if (this.castSheetOpen) {
      this.castSheetOpen = false;
      return true;
    }
    if (this.loginSheetOpen) {
      this.loginSheetOpen = false;
      return true;
    }
    if (this.importPanelOpen) {
      this.closeImportSheet();
      return true;
    }
    if (this.qualitySheetOpen) {
      this.qualitySheetOpen = false;
      return true;
    }
    if (this.sleepSheetOpen) {
      this.sleepSheetOpen = false;
      return true;
    }
    if (this.detailSheetOpen) {
      this.closeDetailSheet();
      return true;
    }
    if (this.webPlayerVisible) {
      if (this.webController && this.webController.goBack()) {
        return true;
      }
      this.minimizeInAppGdWeb();
      return true;
    }
    if (this.overlayMode === OverlayMode.Queue) {
      this.closeOverlay();
      return true;
    }
    if (this.playerProgress > 0.1) {
      this.closePlayer();
      return true;
    }
    if (this.entityOpen) {
      this.closeOfficialEntity();
      return true;
    }
    if (this.playlistSheetMounted && this.playlistMorphProgress > 0.1) {
      this.closePlaylistMorph();
      return true;
    }
    if (this.overlayMode !== OverlayMode.None) {
      this.closeOverlay();
      return true;
    }
    if (this.dockCollapsed) {
      this.setDockCollapsed(false);
      return true;
    }
    if (this.tab !== Tab.Home) {
      this.goToTab(Tab.Home);
      return true;
    }
    return false;
  }

  private clamp01(value: number): number {
    return Math.max(0, Math.min(1, value));
  }

  private bottomBase(): number {
    return Math.max(28, this.navIndicatorHeight + 8);
  }

  private topSafeHeight(): number {
    return this.statusBarHeight + HEADER_BAR_HEIGHT;
  }

  private syncDockMetrics(width: number, height: number = 0): void {
    const validWidth = Number.isFinite(width) && width > 180 ? width : 360;
    const nextDock = Math.max(256, Math.min(Math.round(validWidth - DOCK_SIDE_MARGIN * 2), 540));
    if (validWidth !== this.shellWidth || nextDock !== this.dockWidth) {
      this.shellWidth = validWidth;
      this.dockWidth = nextDock;
    }
    if (Number.isFinite(height) && height > 300 && Math.abs(height - this.shellHeight) > 0.5) {
      this.shellHeight = height;
    }
  }

  private setDockCollapsed(collapsed: boolean): void {
    if (this.dockCollapsed === collapsed) {
      return;
    }
    const token = ++this.dockBounceToken;
    try {
      this.hdsTabsController.applyMiniBarStyle(collapsed ? HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE);
    } catch (_) {
      // Fallback safely on older OS versions.
    }
    if (collapsed) {
      // Subtle leftward overshoot & spring recoil applied ONLY to barSideMargin (never moves TabContent pages!)
      setTimeout(() => {
        if (token !== this.dockBounceToken || !this.dockCollapsed) {
          return;
        }
        this.getUIContext().animateTo({ duration: 90, curve: Curve.EaseOut }, () => {
          this.dockBounceX = -5.5;
        });
        setTimeout(() => {
          if (token !== this.dockBounceToken) {
            return;
          }
          this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 260, 13.5) }, () => {
            this.dockBounceX = 0;
          });
        }, 90);
      }, 115);
    } else if (this.dockBounceX !== 0) {
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 240, 18) }, () => {
        this.dockBounceX = 0;
      });
    }
    this.getUIContext().animateTo({
      curve: curves.interpolatingSpring(0, 1, 215, 16.5)
    }, () => {
      this.dockCollapsed = collapsed;
    });
  }

  private handleHdsBarStyleChange(tabStyle: HdsBarStyle, tabWidth: number): void {
    const collapsed = tabStyle === HdsBarStyle.COLLAPSE;
    const safeTabW = Number.isFinite(tabWidth) && tabWidth >= 48 && tabWidth <= 80 ? tabWidth : DOCK_BAR_HEIGHT;
    this.getUIContext().animateTo({
      curve: curves.interpolatingSpring(0, 1, 215, 16.5)
    }, () => {
      this.dockCollapsed = collapsed;
      if (collapsed) {
        this.collapsedTabWidth = safeTabW;
      }
    });
  }

  private handlePageScroll(tabIndex: Tab, deltaY: number, currentY: number): void {
    const safeY = Math.max(0, currentY);
    this.tabScrollOffsets[tabIndex] = safeY;
    if (tabIndex === Tab.Search) {
      const nextSearchProgress = Math.min(1, safeY / 64);
      if (Math.abs(nextSearchProgress - this.searchScrollProgress) > 0.008) {
        this.searchScrollProgress = nextSearchProgress;
      }
    }
    if (tabIndex === this.tab) {
      const nextBlur = Math.min(1, safeY / 40);
      if (Math.abs(nextBlur - this.topHeaderBlur) > 0.012) {
        this.topHeaderBlur = nextBlur;
        if (tabIndex === Tab.Home && !this.isDark) {
          this.syncStatusBarForCurrentScreen();
        }
      }
      if (safeY <= 12) {
        this.scrollDirectionAccum = 0;
        this.lastScrollDirection = 0;
        if (this.dockCollapsed) {
          this.setDockCollapsed(false);
        }
        return;
      }
      if (Math.abs(deltaY) < 0.4) {
        return;
      }
      const dir = deltaY > 0 ? 1 : -1;
      if (dir !== this.lastScrollDirection) {
        this.scrollDirectionAccum = 0;
        this.lastScrollDirection = dir;
      }
      this.scrollDirectionAccum += Math.abs(deltaY);
      if (dir > 0 && safeY > 34 && this.scrollDirectionAccum > 24 && !this.dockCollapsed) {
        this.scrollDirectionAccum = 0;
        this.setDockCollapsed(true);
      } else if (dir < 0 && this.scrollDirectionAccum > 18 && this.dockCollapsed) {
        this.scrollDirectionAccum = 0;
        this.setDockCollapsed(false);
      }
    }
  }

  private currentTabScroller(): Scroller {
    switch (this.tab) {
      case Tab.Home:
        return this.homeScroller;
      case Tab.Search:
        return this.searchScroller;
      case Tab.Library:
        return this.libraryScroller;
      default:
        return this.settingsScroller;
    }
  }

  private goToTab(tab: Tab): void {
    if (this.overlayMode !== OverlayMode.None) {
      this.closeOverlay();
    }
    if (this.tab === tab) {
      this.currentTabScroller().scrollEdge(Edge.Top);
      if (tab === Tab.Search) {
        this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.8) }, () => {
          this.searchScrollProgress = 0;
        });
      }
      this.setDockCollapsed(false);
      return;
    }
    this.tab = tab;
    this.topHeaderBlur = Math.min(1, Math.max(0, this.tabScrollOffsets[tab]) / 40);
    if (tab === Tab.Search) {
      this.searchScrollProgress = Math.min(1, Math.max(0, this.tabScrollOffsets[Tab.Search]) / 64);
      this.loadHotSearchLists(false);
    }
    this.scrollDirectionAccum = 0;
    if (this.dockCollapsed) {
      this.setDockCollapsed(false);
    }
    this.hdsTabsController.changeIndex(tab);
    this.syncStatusBarForCurrentScreen();
    this.scheduleWebPowerCheck();
  }

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  private shouldUseLightStatusIcons(): boolean {
    if (this.playerProgress > 0.45 || this.isDark) {
      return true;
    }
    if (
      this.tab === Tab.Home &&
      this.overlayMode === OverlayMode.None &&
      !this.playlistSheetMounted &&
      !this.entityOpen &&
      this.topHeaderBlur < 0.35
    ) {
      return true;
    }
    return false;
  }

  private syncStatusBarForCurrentScreen(force: boolean = false): void {
    const wantLight = this.shouldUseLightStatusIcons();
    const flag = wantLight ? 1 : 0;
    if (!force && this.lastLightStatusIcons === flag) {
      return;
    }
    this.lastLightStatusIcons = flag;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      syncWindowStatusBarColor(ctx, wantLight);
    } catch (_) {
      // Ignore if host context is not yet ready.
    }
  }

  private onDarkThemeChanged(): void {
    this.syncStatusBarForCurrentScreen(true);
  }

  private applyThemeMode(next: ThemePreference): void {
    if (this.themeMode === next) {
      return;
    }
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseInOut }, () => {
      this.themeMode = next;
      applyAppThemePreference(ctx, next, this.systemIsDark);
      this.syncStatusBarForCurrentScreen(true);
    });
    this.store('外观已切换：' + themeModeLabel(next));
  }

  private openPlayer(initialVelocity: number = 0): void {
    if (!this.hasMiniPlayer()) {
      return;
    }
    if (!this.isWebActiveMode()) {
      this.ensureLyricsLoaded();
    }
    this.lastLightStatusIcons = 1;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      syncWindowStatusBarColor(ctx, true);
    } catch (_) {
      // Ignore status bar update error.
    }
    this.getUIContext().animateTo({
      curve: curves.interpolatingSpring(initialVelocity, 1, 210, 23)
    }, () => {
      this.playerProgress = 1;
    });
  }

  private closePlayer(initialVelocity: number = 0): void {
    this.resetLyricFollow();
    this.getUIContext().animateTo({
      curve: curves.interpolatingSpring(initialVelocity, 1, 238, 25)
    }, () => {
      this.playerProgress = 0;
      this.lyricSwipeProgress = 0;
    });
    this.syncStatusBarForCurrentScreen(true);
  }

  private showLyrics(open: boolean, initialVelocity: number = 0): void {
    this.resetLyricFollow();
    if (open) {
      this.ensureLyricsLoaded();
    }
    this.getUIContext().animateTo({
      curve: curves.interpolatingSpring(initialVelocity, 1, 225, 24)
    }, () => {
      this.lyricSwipeProgress = open ? 1 : 0;
    });
    if (open) {
      setTimeout(() => this.scrollLyrics(), 70);
    }
  }

  private isLyricsVisible(): boolean {
    return this.playerProgress > 0.6 && this.lyricSwipeProgress > 0.5;
  }

  private shortQualityTag(): string {
    const q = this.streamQuality > 0 ? this.streamQuality : this.quality;
    if (q >= 999) {
      return '高解析';
    }
    if (q >= 740) {
      return '无损';
    }
    if (q >= 320) {
      return '常规';
    }
    if (q >= 192) {
      return '较高';
    }
    return '标准';
  }

  private activeConfiguredQuality(): number {
    return this.isWebActiveMode() ? this.webQuality : this.quality;
  }

  private activeEffectiveQuality(): number {
    if (this.isWebActiveMode()) {
      return this.webState.actualBitrate > 0 ? this.webState.actualBitrate : this.webQuality;
    }
    return this.streamQuality > 0 ? this.streamQuality : this.quality;
  }

  private coverBadgePrimary(): string {
    const q = this.activeEffectiveQuality();
    if (q >= 999) {
      return '超高清音频';
    }
    if (q >= 740) {
      return '无损音质';
    }
    return '高清音频';
  }

  private coverBadgeSpec(): string {
    const q = this.activeEffectiveQuality();
    if (q >= 999) {
      return 'Hi-Res 24bit';
    }
    if (q >= 740) {
      return 'FLAC 无损';
    }
    return q + 'kbps';
  }

  private setWebBitrate(bitrate: number): void {
    this.webQuality = bitrate;
    this.store('网页端音质已切换为 ' + qualityLabel(bitrate));
    if (this.webPlayerMounted) {
      this.ensureWebEngineReady(() => {
        this.webController?.setBitrate(bitrate);
      });
    }
  }

  private cycleQuality(): void {
    const idx = BITRATES.indexOf(this.quality);
    const next = BITRATES[(idx + 1) % BITRATES.length];
    this.quality = next;
    this.store('首选音质：' + qualityLabel(next));
  }

  private toAvLoopMode(mode: PlayMode): avSession.LoopMode {
    if (mode === PlayMode.RepeatOne) {
      return avSession.LoopMode.LOOP_MODE_SINGLE;
    }
    if (mode === PlayMode.Shuffle) {
      return avSession.LoopMode.LOOP_MODE_SHUFFLE;
    }
    return avSession.LoopMode.LOOP_MODE_LIST;
  }

  private fromAvLoopMode(mode: avSession.LoopMode): PlayMode {
    if (mode === avSession.LoopMode.LOOP_MODE_SINGLE) {
      return PlayMode.RepeatOne;
    }
    if (mode === avSession.LoopMode.LOOP_MODE_SHUFFLE) {
      return PlayMode.Shuffle;
    }
    return PlayMode.Order;
  }

  private webLoopModeToPlayMode(webMode: number): PlayMode {
    if (webMode === 2) {
      return PlayMode.RepeatOne;
    }
    if (webMode === 1) {
      return PlayMode.Shuffle;
    }
    return PlayMode.Order;
  }

  private playModeToWebLoopMode(mode: PlayMode): number {
    if (mode === PlayMode.RepeatOne) {
      return 2;
    }
    if (mode === PlayMode.Shuffle) {
      return 1;
    }
    return 0;
  }

  private activePlayMode(): PlayMode {
    if (this.isWebActiveMode()) {
      return this.webLoopModeToPlayMode(this.webState.loopMode);
    }
    return this.playMode;
  }

  private applyPlayMode(nextMode: PlayMode, showToast: boolean = true): void {
    this.playMode = nextMode;
    if (this.isWebActiveMode()) {
      const targetWebMode = this.playModeToWebLoopMode(nextMode);
      const prev = this.latestWebState;
      const updated: WebPlaybackState = {
        trackId: prev.trackId,
        title: prev.title,
        artist: prev.artist,
        album: prev.album,
        cover: prev.cover,
        lyric: prev.lyric,
        lyricChanged: false,
        playing: prev.playing,
        buffering: prev.buffering,
        ended: false,
        currentTimeMs: this.liveWebElapsedMs(),
        durationMs: prev.durationMs,
        bufferedTimeMs: prev.bufferedTimeMs,
        hasAudio: prev.hasAudio,
        hasPrev: prev.hasPrev,
        hasNext: prev.hasNext,
        prevId: prev.prevId,
        nextId: prev.nextId,
        pageUrl: prev.pageUrl,
        audioUrl: prev.audioUrl,
        loopMode: targetWebMode,
        bitrate: prev.bitrate,
        actualBitrate: prev.actualBitrate,
        queueChanged: false,
        queue: [],
        queueIndex: prev.queueIndex,
        queueName: prev.queueName
      };
      this.latestWebState = updated;
      if (this.appForeground) {
        this.webState = updated;
      }
      this.webController?.setLoopMode(targetWebMode);
      this.syncWebSystemPlayback(updated, false);
    } else {
      this.updateSystemPlayback(false);
    }
    if (showToast) {
      this.toast(this.playModeText());
    }
  }

  private cyclePlayMode(): void {
    const cur = this.activePlayMode();
    if (cur === PlayMode.Order) {
      this.applyPlayMode(PlayMode.RepeatOne, true);
    } else if (cur === PlayMode.RepeatOne) {
      this.applyPlayMode(PlayMode.Shuffle, true);
    } else {
      this.applyPlayMode(PlayMode.Order, true);
    }
  }

  private playModeSymbol(): Resource {
    const mode = this.activePlayMode();
    if (mode === PlayMode.RepeatOne) {
      return $r('sys.symbol.repeat_1');
    }
    if (mode === PlayMode.Shuffle) {
      return $r('sys.symbol.shuffle');
    }
    return $r('sys.symbol.order_play');
  }

  private playModeText(): string {
    const mode = this.activePlayMode();
    if (mode === PlayMode.RepeatOne) {
      return '单曲循环';
    }
    if (mode === PlayMode.Shuffle) {
      return '随机播放';
    }
    return '顺序播放';
  }

  private isAnyAudioPlayingOrLoading(): boolean {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.webPlayerMounted) {
      return this.latestWebState.playing || this.latestWebState.buffering;
    }
    return this.phase === PlayPhase.Playing || this.phase === PlayPhase.Loading;
  }

  private sleepTimerText(): string {
    if (this.sleepMinutes === -1) {
      return '播完本首关闭';
    }
    if (this.sleepMinutes > 0 && this.sleepRemainSec > 0) {
      const h = Math.floor(this.sleepRemainSec / 3600);
      const m = Math.floor((this.sleepRemainSec % 3600) / 60);
      const s = this.sleepRemainSec % 60;
      if (h > 0) {
        return '剩余 ' + h + ':' + m.toString().padStart(2, '0') + ':' + s.toString().padStart(2, '0');
      }
      return '剩余 ' + m + ':' + s.toString().padStart(2, '0');
    }
    return '未开启';
  }

  private clearSleepTimer(): void {
    if (this.sleepInterval >= 0) {
      clearInterval(this.sleepInterval);
      this.sleepInterval = -1;
    }
    this.sleepDeadlineMs = 0;
    this.sleepMinutes = 0;
    this.sleepRemainSec = 0;
    if (this.webPlayerMounted) {
      this.webController?.setSleepStopAfterTrack(false);
    }
  }

  private executeSleepStopNow(): void {
    this.clearSleepTimer();
    if (this.webPlayerMounted && (
      this.activeAudioOrigin === AudioOrigin.Web ||
      this.latestWebState.playing ||
      this.latestWebState.buffering
    )) {
      this.pauseWebPlaybackNow();
      this.webController?.sleepStopNow();
    }
    if (this.phase === PlayPhase.Playing || this.phase === PlayPhase.Loading) {
      this.pausePlayback();
    }
    this.toast('定时关闭时间到，已暂停播放');
  }

  private setSleepTimer(minutes: number): void {
    this.clearSleepTimer();
    this.sleepMinutes = minutes;
    if (minutes === 0) {
      this.toast('已关闭定时关闭');
      return;
    }
    if (minutes === -1) {
      if (this.webPlayerMounted) {
        this.webController?.setSleepStopAfterTrack(true);
      }
      this.toast('将在当前歌曲播完后自动暂停');
      return;
    }
    this.lastSleepMinutes = minutes;
    this.sleepRemainSec = minutes * 60;
    this.sleepDeadlineMs = Date.now() + minutes * 60 * 1000;
    const h = Math.floor(minutes / 60);
    const m = minutes % 60;
    const desc = (h > 0 ? h + ' 小时 ' : '') + (m > 0 ? m + ' 分钟' : '');
    this.toast('已开启定时关闭：' + desc.trim() + '后停止');
    this.sleepInterval = setInterval(() => {
      const remain = Math.max(0, Math.ceil((this.sleepDeadlineMs - Date.now()) / 1000));
      if (remain <= 0) {
        if (this.finishTrackBeforeStop && this.isAnyAudioPlayingOrLoading()) {
          if (this.sleepInterval >= 0) {
            clearInterval(this.sleepInterval);
            this.sleepInterval = -1;
          }
          this.sleepDeadlineMs = 0;
          this.sleepMinutes = -1;
          this.sleepRemainSec = 0;
          if (this.webPlayerMounted) {
            this.webController?.setSleepStopAfterTrack(true);
          }
          this.toast('定时已到，将在本首播完后自动停止');
        } else {
          this.executeSleepStopNow();
        }
      } else {
        this.sleepRemainSec = remain;
      }
    }, 1000);
  }

  private todayShortDateLabel(): string {
    const now = new Date();
    return (now.getMonth() + 1) + '月' + now.getDate() + '日';
  }

  private async openDailyRecommend(forceRefresh: boolean = false): Promise<void> {
    this.overlayMode = OverlayMode.DailyRecommend;
    if (!forceRefresh && this.dailySongs.length > 0 && this.dailyDateKey) {
      return;
    }
    this.dailyLoading = true;
    this.dailyError = '';
    try {
      const seeds: Song[] = [];
      if (this.current) {
        seeds.push(this.current);
      }
      for (const pl of this.playlists.slice(0, 3)) {
        for (const s of pl.songs.slice(0, 4)) {
          seeds.push(s);
        }
      }
      for (const s of this.homeTracks.slice(0, 6)) {
        seeds.push(s);
      }
      const res = await this.netease.fetchDailyRecommendations(this.saved, seeds, forceRefresh);
      this.dailyDateKey = res.dateKey;
      this.dailySubtitle = res.subtitle;
      this.dailySongs = res.songs;
      if (res.songs.length === 0) {
        this.dailyError = '暂未获取到今日推荐歌曲，请稍后刷新重试。';
      } else if (forceRefresh) {
        this.toast('已为你换一批今日推荐好歌');
      }
    } catch (error) {
      this.dailyError = (error as Error).message || '每日推荐加载失败，请检查网络连接。';
    } finally {
      this.dailyLoading = false;
    }
  }

  private async openSimilarSongs(seed?: Song): Promise<void> {
    if (!seed) {
      return;
    }
    this.closeDetailSheet();
    this.closePlayer();
    this.closePlaylistMorph();
    if (this.webPlayerVisible) {
      this.webPlayerVisible = false;
    }
    this.similarSeedSong = seed;
    this.similarSongs = [];
    this.similarError = '';
    this.similarLoading = true;
    this.overlayMode = OverlayMode.SimilarSongs;
    try {
      const list = await this.netease.fetchSimilarSongs(seed.id, seed.artist, seed.title);
      this.similarSongs = list;
      if (list.length === 0) {
        this.similarError = '暂未匹配到与《' + seed.title + '》相似的曲目。';
      }
    } catch (error) {
      this.similarError = (error as Error).message || '相似歌曲加载失败，请稍后重试。';
    } finally {
      this.similarLoading = false;
    }
  }

  private collectFmSeedIds(): string[] {
    const ids: string[] = [];
    const seen = new Set<string>();
    const addId = (s: Song | undefined): void => {
      if (s && s.source === 'netease' && /^\d{4,16}$/.test(s.id) && !seen.has(s.id) && !this.fmDislikedIds.has(s.id)) {
        seen.add(s.id);
        ids.push(s.id);
      }
    };
    addId(this.current);
    for (const s of this.saved.slice(0, 12)) {
      addId(s);
    }
    for (const s of this.homeTracks.slice(0, 8)) {
      addId(s);
    }
    return ids;
  }

  private async startPrivateFm(): Promise<void> {
    if (this.fmLoading) {
      return;
    }
    if (this.fmActive && this.current && this.activeAudioOrigin === AudioOrigin.Native) {
      if (this.phase !== PlayPhase.Playing && this.phase !== PlayPhase.Loading) {
        this.togglePlayback();
      }
      this.openPlayer();
      return;
    }
    this.fmLoading = true;
    this.toast('正在为你开启私人 FM…');
    try {
      const batch = await this.netease.fetchPrivateFmBatch(
        this.collectFmSeedIds(),
        this.fmDislikedIds,
        this.fmSeenIds
      );
      if (batch.length === 0) {
        this.toast('暂时无法获取私人 FM 曲目，请稍后重试');
        return;
      }
      for (const s of batch) {
        this.fmSeenIds.add(s.id);
      }
      this.fmActive = true;
      this.dailyAppendedToQueue = true;
      this.autoContinueStartIndex = -1;
      this.autoContinueLabel = '无限漫游 FM';
      this.queue = batch;
      this.queueIndex = 0;
      if (this.webPrimaryEngine && !(this.isLxPlaybackReady() && this.lxPrimaryEngine)) {
        this.playSongsViaWebEngine(batch, 0, '私人 FM 无线漫游', true);
      } else {
        this.playSong(batch[0]);
        this.openPlayer();
      }
    } catch (error) {
      this.toast((error as Error).message || '私人 FM 启动失败');
    } finally {
      this.fmLoading = false;
    }
  }

  private async refillPrivateFmIfNeeded(): Promise<void> {
    if (!this.fmActive || this.fmRefilling || this.activeAudioOrigin !== AudioOrigin.Native) {
      return;
    }
    const remaining = this.queue.length - 1 - this.queueIndex;
    if (remaining > 2) {
      return;
    }
    this.fmRefilling = true;
    try {
      if (this.fmSeenIds.size > 160) {
        this.fmSeenIds.clear();
      }
      const more = await this.netease.fetchPrivateFmBatch(
        this.collectFmSeedIds(),
        this.fmDislikedIds,
        this.fmSeenIds
      );
      if (!this.fmActive || more.length === 0) {
        return;
      }
      const existing = new Set<string>(this.queue.map((item) => songKey(item)));
      const appended: Song[] = [];
      for (const s of more) {
        this.fmSeenIds.add(s.id);
        if (!existing.has(songKey(s))) {
          existing.add(songKey(s));
          appended.push(s);
        }
      }
      if (appended.length > 0) {
        this.queue = this.queue.concat(appended);
        this.updateSystemPlayback(true);
      }
    } catch (_) {
      // Ignore background FM refill errors; next step will retry.
    } finally {
      this.fmRefilling = false;
    }
  }

  private async fetchAutoContinueBatch(preferDaily: boolean, existingKeys: Set<string>): Promise<AutoContinueBatch> {
    const filterFresh = (list: Song[]): Song[] => {
      const out: Song[] = [];
      for (const s of list) {
        const key = songKey(s);
        if (!existingKeys.has(key)) {
          existingKeys.add(key);
          out.push(s);
        }
      }
      return out;
    };

    if (preferDaily) {
      try {
        let dailyList = this.dailySongs;
        if (dailyList.length === 0) {
          const seeds: Song[] = [];
          if (this.current) {
            seeds.push(this.current);
          }
          for (const pl of this.playlists.slice(0, 3)) {
            for (const s of pl.songs.slice(0, 4)) {
              seeds.push(s);
            }
          }
          for (const s of this.homeTracks.slice(0, 6)) {
            seeds.push(s);
          }
          const res = await this.netease.fetchDailyRecommendations(this.saved, seeds, false);
          if (res.songs.length > 0) {
            this.dailyDateKey = res.dateKey;
            this.dailySubtitle = res.subtitle;
            this.dailySongs = res.songs;
            dailyList = res.songs;
          }
        }
        const freshDaily = filterFresh(dailyList);
        if (freshDaily.length > 0) {
          return { label: '每日推荐', songs: freshDaily, isFm: false };
        }
      } catch (_) {
        // Fall through to Private FM.
      }
    }

    try {
      if (this.fmSeenIds.size > 160) {
        this.fmSeenIds.clear();
      }
      const fmBatch = await this.netease.fetchPrivateFmBatch(
        this.collectFmSeedIds(),
        this.fmDislikedIds,
        this.fmSeenIds
      );
      for (const s of fmBatch) {
        this.fmSeenIds.add(s.id);
      }
      const freshFm = filterFresh(fmBatch);
      if (freshFm.length > 0) {
        return { label: '无限漫游 FM', songs: freshFm, isFm: true };
      }
    } catch (_) {
      // Fall through to local fallback pool.
    }

    const fallbackPool: Song[] = [];
    for (const s of this.homeTracks) {
      fallbackPool.push(s);
    }
    for (const s of this.saved) {
      fallbackPool.push(s);
    }
    const freshFallback = filterFresh(fallbackPool);
    return { label: '推荐续播', songs: freshFallback, isFm: false };
  }

  private appendAutoRecommendationsToQueue(notifyToast: boolean = false): Promise<number> {
    if (this.activeAudioOrigin !== AudioOrigin.Native) {
      return Promise.resolve(0);
    }
    if (this.autoContinuePromise) {
      return this.autoContinuePromise;
    }
    this.autoContinueLoading = true;
    const task = (async (): Promise<number> => {
      try {
        const existingKeys = new Set<string>(this.queue.map((item) => songKey(item)));
        const batch = await this.fetchAutoContinueBatch(!this.dailyAppendedToQueue, existingKeys);
        if (batch.songs.length === 0) {
          return 0;
        }
        const oldLen = this.queue.length;
        if (this.autoContinueStartIndex < 0) {
          this.autoContinueStartIndex = oldLen;
        }
        this.queue = this.queue.concat(batch.songs);
        this.dailyAppendedToQueue = true;
        this.autoContinueLabel = batch.label;
        if (batch.isFm) {
          this.fmActive = true;
        }
        this.store();
        this.updateSystemPlayback(true);
        if (notifyToast) {
          this.toast('歌单已播完，已为你续播「' + batch.label + '」（+' + batch.songs.length + ' 首）');
        }
        return batch.songs.length;
      } finally {
        this.autoContinueLoading = false;
        this.autoContinuePromise = undefined;
      }
    })();
    this.autoContinuePromise = task;
    return task;
  }

  private maybePrefillNativeAutoContinue(): void {
    if (this.activeAudioOrigin !== AudioOrigin.Native || this.playMode === PlayMode.RepeatOne) {
      return;
    }
    if (this.fmActive) {
      this.refillPrivateFmIfNeeded();
      return;
    }
    const remaining = this.queue.length - 1 - this.queueIndex;
    if (this.queue.length > 0 && remaining <= 1 && !this.autoContinueLoading) {
      this.appendAutoRecommendationsToQueue(false);
    }
  }

  private async continueAfterQueueEnd(seamlessSwitch: boolean = true): Promise<void> {
    const startReq = this.playRequest;
    if (this.current) {
      this.systemPlayback?.prepare(this.playbackSnapshot(this.current, PlayPhase.Loading));
    }
    const added = await this.appendAutoRecommendationsToQueue(true);
    if (startReq !== this.playRequest || this.activeAudioOrigin !== AudioOrigin.Native) {
      return;
    }
    if (added > 0 && this.queueIndex + 1 < this.queue.length) {
      this.queueIndex = this.queueIndex + 1;
      this.playSong(this.queue[this.queueIndex], seamlessSwitch);
      return;
    }
    if (this.queue.length > 0) {
      this.queueIndex = 0;
      this.playSong(this.queue[0], seamlessSwitch);
    }
  }

  private async maybeAutoContinueWebQueue(forceAppend: boolean = false): Promise<void> {
    if (this.webAutoContinueBusy || !this.webPlayerMounted || this.activeAudioOrigin !== AudioOrigin.Web) {
      return;
    }
    if (!forceAppend && (this.latestWebState.loopMode !== 0 || this.webQueue.length === 0)) {
      return;
    }
    const remaining = this.webQueue.length - 1 - this.webQueueIndex;
    if (!forceAppend && remaining > 1) {
      return;
    }
    this.webAutoContinueBusy = true;
    try {
      const existingKeys = new Set<string>();
      for (const item of this.webQueue) {
        existingKeys.add(songKey(this.webQueueItemToSong(item)));
      }
      const batch = await this.fetchAutoContinueBatch(!this.webDailyAppended, existingKeys);
      if (batch.songs.length === 0 || !this.webPlayerMounted) {
        if (forceAppend) {
          this.toast('暂无更多新推荐曲目');
        }
        return;
      }
      this.webDailyAppended = true;
      const webItems: WebQueueItem[] = [];
      for (let i = 0; i < batch.songs.length; i++) {
        const s = batch.songs[i];
        webItems.push({
          index: this.webQueue.length + i,
          trackId: s.source + ':' + s.id,
          title: s.title,
          artist: s.artist,
          album: s.album,
          cover: s.coverUrl ? resizeNeteaseCover(s.coverUrl, 400) : '',
          durationMs: 0,
          source: s.source
        });
      }
      this.webController?.appendQueueTracks(webItems);
      if (forceAppend) {
        this.toast('已追加「' + batch.label + '」（+' + webItems.length + ' 首）');
      }
    } finally {
      this.webAutoContinueBusy = false;
    }
  }

  private dislikeCurrentFmSong(): void {
    const cur = this.current;
    if (!cur) {
      return;
    }
    this.fmDislikedIds.add(cur.id);
    this.toast('已跳过，后续减少类似推荐');
    if (this.queueIndex >= 0 && this.queueIndex < this.queue.length) {
      const nextQueue = this.queue.slice();
      nextQueue.splice(this.queueIndex, 1);
      this.queue = nextQueue;
      if (this.queue.length > 0) {
        const nextIdx = Math.min(this.queueIndex, this.queue.length - 1);
        this.queueIndex = nextIdx;
        this.playSong(this.queue[nextIdx]);
        this.refillPrivateFmIfNeeded();
      } else {
        this.fmActive = false;
        this.startPrivateFm();
      }
    } else {
      this.step(1);
    }
  }

  private openOfficialEntity(kind: 'artist' | 'album', song?: Song): void {
    if (!song) {
      return;
    }
    const rawName = kind === 'artist'
      ? (song.artist.split('/')[0].trim() || song.artist)
      : (song.album || song.title);
    if (!rawName) {
      return;
    }
    const req = ++this.entityReqId;
    this.closeDetailSheet();
    this.entitySeedSong = song;
    this.entityKind = kind;
    this.entityName = rawName;
    const isQqOrigin = song.source === 'tx' || song.source === 'tencent';
    this.entityInitialTab = isQqOrigin ? 1 : 0;

    // Reset both NetEase & QQ Music official detail states
    this.entityNeteaseArtist = undefined;
    this.entityNeteaseAlbum = undefined;
    this.entityNeteaseError = '';
    this.entityNeteaseLoading = true;
    const wyPresetId = (song.source === 'wy' || song.source === 'netease')
      ? (kind === 'artist' ? (song.artistId || '') : (song.albumId || ''))
      : '';
    this.entityNeteaseUrl = buildNeteaseOfficialUrl(kind, wyPresetId, rawName);

    this.entityQqArtist = undefined;
    this.entityQqAlbum = undefined;
    this.entityQqError = '';
    this.entityQqLoading = true;
    const qqPresetMid = isQqOrigin
      ? (kind === 'artist' ? (song.artistId || '') : (song.albumMid || ''))
      : '';
    this.entityQqUrl = buildQqOfficialUrl(kind, qqPresetMid, rawName);

    this.entityOpen = true;
    this.syncStatusBarForCurrentScreen();

    // Load BOTH NetEase Official API and QQ Music Official API in parallel so switching tabs is instant!
    this.fetchEntityNetease(req, kind, rawName, song);
    this.fetchEntityQq(req, kind, rawName, song);
  }

  private async fetchEntityNetease(req: number, kind: 'artist' | 'album', rawName: string, song: Song): Promise<void> {
    this.entityNeteaseLoading = true;
    this.entityNeteaseError = '';
    try {
      let targetId = '';
      if (song.source === 'wy' || song.source === 'netease') {
        const resolved = await this.netease.resolveSongEntityIds(song);
        if (req !== this.entityReqId) {
          return;
        }
        targetId = kind === 'artist' ? resolved.artistId : resolved.albumId;
      }
      if (!targetId) {
        targetId = kind === 'artist'
          ? await this.netease.searchArtistId(rawName)
          : await this.netease.searchAlbumId(rawName, song.artist);
      }
      if (req !== this.entityReqId) {
        return;
      }
      if (targetId) {
        this.entityNeteaseUrl = buildNeteaseOfficialUrl(kind, targetId, rawName);
        if (kind === 'artist') {
          this.entityNeteaseArtist = await this.netease.fetchArtistDetail(targetId);
        } else {
          this.entityNeteaseAlbum = await this.netease.fetchAlbumDetail(targetId);
        }
      } else {
        this.entityNeteaseError = '未在网易云官方曲库匹配到相关' + (kind === 'artist' ? '艺人' : '专辑') + '，可切换至「QQ音乐」查看。';
      }
    } catch (error) {
      if (req === this.entityReqId) {
        this.entityNeteaseError = (error as Error).message || '网易云官方数据加载失败，请重试或切换至 QQ音乐。';
      }
    } finally {
      if (req === this.entityReqId) {
        this.entityNeteaseLoading = false;
      }
    }
  }

  private async fetchEntityQq(req: number, kind: 'artist' | 'album', rawName: string, song: Song): Promise<void> {
    this.entityQqLoading = true;
    this.entityQqError = '';
    try {
      let targetMid = '';
      if (song.source === 'tx' || song.source === 'tencent') {
        targetMid = kind === 'artist' ? (song.artistId || '') : (song.albumMid || '');
      }
      if (!targetMid) {
        targetMid = kind === 'artist'
          ? await this.qqMusic.searchArtistMid(rawName, song.title)
          : await this.qqMusic.searchAlbumMid(rawName, song.artist.split('/')[0].trim(), song.title);
      }
      if (req !== this.entityReqId) {
        return;
      }
      if (targetMid) {
        this.entityQqUrl = buildQqOfficialUrl(kind, targetMid, rawName);
        if (kind === 'artist') {
          this.entityQqArtist = await this.qqMusic.fetchArtistDetail(targetMid);
        } else {
          this.entityQqAlbum = await this.qqMusic.fetchAlbumDetail(targetMid);
        }
      } else {
        this.entityQqError = '未在 QQ 音乐官方曲库匹配到相关' + (kind === 'artist' ? '艺人' : '专辑') + '，可切换至「网易云」查看。';
      }
    } catch (error) {
      if (req === this.entityReqId) {
        this.entityQqError = (error as Error).message || 'QQ 音乐官方数据加载失败，请重试或切换至网易云。';
      }
    } finally {
      if (req === this.entityReqId) {
        this.entityQqLoading = false;
      }
    }
  }

  private retryOfficialEntityPlatform(tab: number): void {
    const song = this.entitySeedSong;
    if (!song || !this.entityName) {
      return;
    }
    const kind: 'artist' | 'album' = this.entityKind === 'album' ? 'album' : 'artist';
    if (tab === 1) {
      this.fetchEntityQq(this.entityReqId, kind, this.entityName, song);
    } else {
      this.fetchEntityNetease(this.entityReqId, kind, this.entityName, song);
    }
  }

  private openOfficialEntityFromArtist(artist: SearchArtistItem): void {
    const seed: Song = {
      id: artist.id,
      title: artist.name,
      artist: artist.name,
      album: '',
      source: artist.platform === 'tx' ? 'tx' : 'netease',
      coverId: '',
      lyricId: '',
      coverUrl: artist.avatarUrl,
      artistId: artist.id
    };
    this.openOfficialEntity('artist', seed);
  }

  private openOfficialEntityFromAlbum(album: SearchAlbumItem): void {
    const isQq = album.platform === 'tx';
    const seed: Song = {
      id: album.id,
      title: album.name,
      artist: album.artist,
      album: album.name,
      source: isQq ? 'tx' : 'netease',
      coverId: isQq ? album.id : '',
      lyricId: '',
      coverUrl: album.coverUrl,
      artistId: album.artistId,
      albumId: isQq ? '' : album.id,
      albumMid: isQq ? album.id : ''
    };
    this.openOfficialEntity('album', seed);
  }

  private closeOfficialEntity(): void {
    this.entityReqId++;
    this.entityOpen = false;
    this.syncStatusBarForCurrentScreen();
  }

  private async openOfficialExternalLink(targetUrl: string): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const ok = await openExternalOfficialUrl(context, targetUrl);
    if (!ok) {
      this.toast('未能拉起外部浏览器，可直接在当前页浏览官方内容。');
    }
  }

  private favoriteSongKeys(): string[] {
    const _v = this.cloudLikeVersion;
    const keys: string[] = [];
    const seen = new Set<string>();
    for (const item of this.saved) {
      const k = songKey(item);
      if (!seen.has(k)) {
        seen.add(k);
        keys.push(k);
      }
    }
    this.cloudLikeIdSet.forEach((id) => {
      const k = 'netease:' + id;
      if (!seen.has(k)) {
        seen.add(k);
        keys.push(k);
      }
    });
    if (_v < 0) {
      return [];
    }
    return keys;
  }

  private openDetailSheet(song?: Song): void {
    const target = song ?? this.current;
    if (!target) {
      return;
    }
    this.detailSong = target;
    this.detailSheetOpen = true;
  }

  private closeDetailSheet(): void {
    this.detailSheetOpen = false;
  }

  private shareSong(song?: Song): void {
    const target = song ?? this.activeDisplaySong();
    if (!target) {
      return;
    }
    this.closeDetailSheet();
    const coverArt = this.current && songKey(this.current) === songKey(target)
      ? this.activeCoverArt()
      : this.resolvedThumb(target);
    this.shareSongTarget = target;
    this.shareSongCover = coverArt;
    this.shareGenerating = false;
    this.shareSheetOpen = true;
  }

  private async executeOfficialShare(copyOnly: boolean): Promise<void> {
    const target = this.shareSongTarget;
    if (!target) {
      return;
    }
    const url = buildOfficialSongShareUrl(target);
    const platName = officialSharePlatformName(target.source);
    const title = target.title + ' - ' + target.artist;
    const desc = (target.album ? '专辑：' + target.album + ' · ' : '') + platName + '官方分享';
    this.shareSheetOpen = false;
    if (copyOnly) {
      const ok = await copyTextToClipboard(url);
      this.toast(ok ? ('已复制' + platName + '官方链接') : '复制失败');
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const shared = await shareUrlViaSystem(context, title, desc, url, this.shareSongCover);
    if (!shared) {
      this.toast('已复制' + platName + '官方分享链接到剪贴板');
    }
  }

  private async executeSoundIsleWebShare(copyOnly: boolean): Promise<void> {
    const target = this.shareSongTarget;
    if (!target || this.shareGenerating) {
      return;
    }
    this.shareGenerating = true;
    try {
      const coverArt = this.shareSongCover || target.coverUrl || '';
      const isCurrentNative = this.current !== undefined &&
        songKey(this.current) === songKey(target) &&
        !this.isWebActiveMode();

      // 1. Collect audio stream URL (reuse current stream or resolve via LX/Backup API)
      let audioUrl = '';
      if (isCurrentNative && this.lastNativeStreamUrl) {
        audioUrl = this.lastNativeStreamUrl;
      } else if (this.isWebActiveMode() && this.latestWebState.audioUrl &&
        this.latestWebState.title === target.title) {
        audioUrl = this.latestWebState.audioUrl;
      } else if (target.source !== 'gdweb') {
        try {
          const resolved = await this.resolveNativeStream(target, 320);
          audioUrl = resolved.url;
        } catch (_) {
          // Audio URL optional: Worker page still displays artwork, synced lyrics & official link!
        }
      }

      // 2. Collect synced LRC lyrics (reuse current lyrics or fetch official lyrics)
      let lrcText = '';
      if (isCurrentNative && this.systemLyrics) {
        lrcText = this.systemLyrics;
      } else {
        const lxPlat = toLxPlatformId(target.source);
        try {
          if (lxPlat === 'wy' || target.source === 'netease') {
            const wyLines = await this.netease.fetchLyrics(target.songmid || target.id);
            lrcText = toLrc(wyLines);
          } else if (lxPlat) {
            const platLines = await this.lxPlatformApi.fetchLyrics(lxPlat, target);
            lrcText = toLrc(platLines);
          }
        } catch (_) {
          // Worker also fetches official lyrics on-the-fly if omitted.
        }
      }

      const qualText = isCurrentNative && this.streamQuality > 0
        ? qualityLabel(this.streamQuality)
        : qualityLabel(this.quality);
      const shareUrl = await createSoundIsleShareLink(
        target,
        coverArt,
        audioUrl,
        lrcText,
        qualText,
        DEFAULT_SHARE_WEB_BASE
      );

      this.shareSheetOpen = false;
      if (copyOnly) {
        const ok = await copyTextToClipboard(shareUrl);
        this.toast(ok ? '已复制声屿Music 分享网页链接' : '复制失败');
        return;
      }
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const title = target.title + ' - ' + target.artist;
      const desc = (target.album ? '专辑：' + target.album + ' · ' : '') + '来自声屿Music 分享页（含封面与实时歌词）';
      const shared = await shareUrlViaSystem(context, title, desc, shareUrl, coverArt);
      if (!shared) {
        this.toast('已复制声屿Music 分享链接到剪贴板');
      }
    } catch (_) {
      this.toast('生成分享页失败，请检查网络连接');
    } finally {
      this.shareGenerating = false;
    }
  }

  private async downloadSong(song?: Song): Promise<void> {
    const target = song ?? this.activeDisplaySong();
    if (!target || this.downloadingSong) {
      return;
    }
    this.downloadingSong = true;
    this.toast('正在获取高品音源并下载…');
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const activeWebAudio = this.latestWebState.audioUrl;
      const isActiveWebTrack = this.isWebActiveMode() && activeWebAudio.length > 0 &&
        (target.source === 'gdweb' ||
          this.latestWebState.trackId === (target.source + ':' + target.id) ||
          (this.latestWebState.title === target.title && this.latestWebState.artist === target.artist));
      let audioUrl = '';
      let bitrate = this.quality;
      if (isActiveWebTrack) {
        audioUrl = activeWebAudio;
        bitrate = this.latestWebState.actualBitrate > 0 ? this.latestWebState.actualBitrate : this.webQuality;
      } else if (this.activeAudioOrigin === AudioOrigin.Native && this.current &&
        songKey(this.current) === songKey(target) && this.lastNativeStreamUrl.length > 0) {
        audioUrl = this.lastNativeStreamUrl;
        bitrate = this.streamQuality > 0 ? this.streamQuality : this.quality;
      } else {
        const stream = await this.resolveNativeStream(target, this.quality);
        audioUrl = stream.url;
        bitrate = stream.bitrate;
      }
      const savedName = await downloadAudioToDevice(context, target, audioUrl, bitrate);
      this.toast('已保存音频：' + savedName);
    } catch (error) {
      const msg = (error as Error).message || '';
      if (msg === 'CANCELLED') {
        this.toast('已取消保存');
      } else {
        this.toast(msg || '下载失败，请稍后重试');
      }
    } finally {
      this.downloadingSong = false;
    }
  }

  private createLocalPlaylistWithSong(name: string, song: Song): void {
    const clean = name.trim();
    if (!clean) {
      return;
    }
    const localPl: NeteasePlaylist = {
      id: 'local_' + Date.now(),
      name: clean,
      coverUrl: song.coverUrl ? resizeNeteaseCover(song.coverUrl, 400) : this.activeCoverArt(),
      creator: '我的自建歌单',
      description: '在声屿Music创建的本地歌单',
      trackCount: 1,
      playCount: 0,
      updatedAt: Date.now(),
      songs: [song],
      isLocal: true
    };
    this.playlists = [localPl, ...this.playlists];
    this.store('已新建歌单「' + clean + '」并加入歌曲');
  }

  private addSongToPlaylist(playlistId: string, song: Song): void {
    const found = this.playlists.find((pl) => pl.id === playlistId);
    if (!found) {
      return;
    }
    const key = songKey(song);
    if (found.songs.some((item) => songKey(item) === key)) {
      this.toast('该歌曲已在「' + found.name + '」中');
      return;
    }
    const updated: NeteasePlaylist = {
      id: found.id,
      name: found.name,
      coverUrl: found.coverUrl || (song.coverUrl ? resizeNeteaseCover(song.coverUrl, 400) : ''),
      creator: found.creator,
      description: found.description,
      trackCount: found.songs.length + 1,
      playCount: found.playCount,
      updatedAt: Date.now(),
      songs: [song, ...found.songs],
      isLocal: found.isLocal
    };
    this.playlists = this.playlists.map((item) => item.id === playlistId ? updated : item);
    if (this.activePlaylist && this.activePlaylist.id === playlistId) {
      this.activePlaylist = updated;
    }
    this.store('已加入歌单「' + found.name + '」');
  }

  private copySongDetailText(song: Song): void {
    const text = song.title + ' - ' + song.artist + (song.album ? ' · ' + song.album : '') +
      '（' + sourceLabel(song.source) + ' ID:' + song.id + '）';
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.toast('已复制歌曲详细信息');
      }).catch(() => this.toast(text));
    } catch (_) {
      this.toast(text);
    }
  }

  // ==================== 1-SHOT COHESIVE SHARED-ELEMENT PLAYLIST MORPH ====================
  private captureOriginFromClick(event?: ClickEvent, fromHeroBanner: boolean = false): void {
    this.playlistMorphFromBanner = fromHeroBanner;
    const fallbackW = Math.min(164, this.shellWidth * 0.43);
    let ox = (this.shellWidth - fallbackW) / 2;
    let oy = this.shellHeight * 0.34;
    let ow = fallbackW;
    let oh = fallbackW;
    let tx = ox;
    let ty = oy + oh + 8;
    if (event && event.target && event.target.area) {
      const area = event.target.area;
      const w = parseFloat(area.width.toString());
      const h = parseFloat(area.height.toString());
      const gx = area.globalPosition.x !== undefined ? parseFloat(area.globalPosition.x.toString()) : NaN;
      const gy = area.globalPosition.y !== undefined ? parseFloat(area.globalPosition.y.toString()) : NaN;
      if (Number.isFinite(w) && w > 24 && Number.isFinite(h) && h > 24 && Number.isFinite(gx) && Number.isFinite(gy)) {
        if (fromHeroBanner) {
          // Home top hero banner card: anchor inside the card cleanly below status bar so cover never flies over clock
          ow = 124;
          oh = 124;
          ox = Math.max(16, Math.min(gx + (w - ow) / 2, this.shellWidth - ow - 16));
          oy = Math.max(this.statusBarHeight + 48, gy + this.statusBarHeight + 36);
          tx = Math.max(16, Math.min(gx + 16, this.shellWidth - 180));
          ty = Math.min(gy + h - 54, this.shellHeight - 60);
        } else if (w > h * 1.35) {
          // Horizontal official chart card (cover on left, title at top-left)
          ow = 82;
          oh = 82;
          ox = Math.max(0, Math.min(gx + 14, this.shellWidth - ow));
          oy = Math.max(this.statusBarHeight + 8, Math.min(gy + 42, this.shellHeight - oh));
          tx = Math.max(0, Math.min(gx + 14, this.shellWidth - 180));
          ty = Math.max(this.statusBarHeight + 8, Math.min(gy + 14, this.shellHeight - 40));
        } else if (h > w * 1.06) {
          // Portrait poster card (1:1 square cover on top + title & subtitle directly below)
          ow = Math.min(w, this.shellWidth);
          oh = ow;
          ox = Math.max(0, Math.min(gx, this.shellWidth - ow));
          oy = Math.max(this.statusBarHeight + 8, Math.min(gy, this.shellHeight - oh));
          tx = ox;
          ty = Math.min(oy + oh + 7, this.shellHeight - 52);
        } else {
          // Compact square card (e.g., Featured Chart recommendation)
          ow = Math.min(w, this.shellWidth);
          oh = Math.min(h, this.shellHeight * 0.5);
          ox = Math.max(0, Math.min(gx, this.shellWidth - ow));
          oy = Math.max(this.statusBarHeight + 8, Math.min(gy, this.shellHeight - oh));
          tx = ox + 6;
          ty = oy + oh * 0.35;
        }
      }
    }
    this.playlistOriginX = ox;
    this.playlistOriginY = oy;
    this.playlistOriginW = ow;
    this.playlistOriginH = oh;
    this.playlistTitleOriginX = tx;
    this.playlistTitleOriginY = ty;
  }

  private openPlaylistWithMorph(playlist: NeteasePlaylist, event?: ClickEvent, fromHeroBanner: boolean = false): void {
    const token = ++this.playlistAnimToken;
    const wasMounted = this.playlistSheetMounted;
    this.captureOriginFromClick(event, fromHeroBanner);
    this.morphingIsWebSheet = false;
    this.activePlaylist = playlist;
    this.morphingPlaylistId = playlist.id;
    this.playlistLoading = false;
    this.detailHeaderBlur = 0;
    this.playlistCloseScrollY = 0;
    this.playlistAnimating = true;
    if (!wasMounted) {
      this.playlistMorphProgress = 0;
      this.playlistPendingOpen = true;
      this.playlistSheetMounted = true;
    } else {
      this.playlistPendingOpen = false;
      this.runOpenPlaylistAnim(token);
    }
  }

  private openWebSheetWithMorph(sheet: WebSheetSummary, event?: ClickEvent): void {
    const token = ++this.playlistAnimToken;
    const wasMounted = this.playlistSheetMounted;
    this.captureOriginFromClick(event, false);
    this.morphingIsWebSheet = true;
    this.activeWebSheet = {
      sheetIndex: sheet.sheetIndex,
      id: sheet.id,
      name: sheet.name,
      cover: sheet.cover,
      creator: sheet.creator || 'GD 网页端',
      loading: true,
      error: '',
      tracks: []
    };
    this.activePlaylist = {
      id: 'web:' + sheet.sheetIndex,
      name: sheet.name,
      coverUrl: sheet.cover,
      creator: sheet.creator || 'GD 网页端',
      description: '',
      trackCount: sheet.trackCount,
      playCount: 0,
      updatedAt: Date.now(),
      songs: []
    };
    this.morphingPlaylistId = 'web:' + sheet.sheetIndex;
    this.playlistLoading = true;
    this.detailHeaderBlur = 0;
    this.playlistCloseScrollY = 0;
    this.playlistAnimating = true;
    if (!wasMounted) {
      this.playlistMorphProgress = 0;
      this.playlistPendingOpen = true;
      this.playlistSheetMounted = true;
    } else {
      this.playlistPendingOpen = false;
      this.runOpenPlaylistAnim(token);
    }
    this.ensureWebEngineReady(() => {
      this.webController?.loadSheet(sheet.sheetIndex, false);
    });
  }

  private runOpenPlaylistAnim(token: number): void {
    this.syncStatusBarForCurrentScreen();
    // Crisp nonlinear ease-out cubic bezier: silky deceleration & exact terminal frame with ZERO asymptotic tail pause!
    this.getUIContext().animateTo({
      duration: 310,
      curve: curves.cubicBezierCurve(0.18, 0.96, 0.28, 1.0),
      onFinish: () => {
        if (token === this.playlistAnimToken) {
          this.playlistAnimating = false;
        }
      }
    }, () => {
      this.playlistMorphProgress = 1;
    });
  }

  private isQqPlaylistId(id: string): boolean {
    return id.startsWith('qq:') || id.startsWith('qqtop:');
  }

  private playlistPlatformBadge(pl: NeteasePlaylist): string {
    if (pl.isLocal || pl.platform === 'local') {
      return '本地';
    }
    if (pl.platform === 'qq' || this.isQqPlaylistId(pl.id)) {
      return 'QQ音乐';
    }
    return '网易云';
  }

  private async fetchUnifiedPlaylistById(
    id: string,
    titleHint: string = '',
    coverHint: string = '',
    forceRefresh: boolean = false
  ): Promise<NeteasePlaylist> {
    if (id.startsWith('qqtop:')) {
      const topId = Number(id.slice(6));
      return await this.qqMusic.fetchToplistDetail(topId, titleHint, coverHint, forceRefresh);
    }
    if (id.startsWith('qq:')) {
      return await this.qqMusic.fetchPlaylist(id, forceRefresh);
    }
    return await this.netease.fetchPlaylist(id, this.neteaseAccount?.cookie ?? '', forceRefresh);
  }

  private async openPlaylistByIdWithMorph(
    id: string,
    title: string,
    coverUrl: string,
    event?: ClickEvent,
    fromHeroBanner: boolean = false
  ): Promise<void> {
    const savedPl = this.playlists.find((item) => item.id === id);
    if (savedPl) {
      this.openPlaylistWithMorph(savedPl, event, fromHeroBanner);
      return;
    }
    const memCached = this.isQqPlaylistId(id)
      ? this.qqMusic.getCachedPlaylist(id)
      : this.netease.getCachedPlaylist(id);
    if (memCached) {
      this.openPlaylistWithMorph(memCached, event, fromHeroBanner);
      return;
    }
    const isQq = this.isQqPlaylistId(id);
    // Open immediately with 1-shot nonlinear morph using placeholder metadata while tracks load smoothly!
    const placeholder: NeteasePlaylist = {
      id: id,
      name: title || (isQq ? 'QQ 音乐歌单' : '网易云歌单'),
      coverUrl: coverUrl,
      creator: isQq ? '正在加载 QQ 音乐曲目…' : '正在加载网易云曲目…',
      description: '',
      trackCount: 0,
      playCount: 0,
      updatedAt: Date.now(),
      songs: [],
      platform: isQq ? 'qq' : 'netease'
    };
    this.openPlaylistWithMorph(placeholder, event, fromHeroBanner);
    const req = ++this.playlistFetchReq;
    this.playlistLoading = true;
    this.loadingPlaylistId = id;
    try {
      const fetched = await this.fetchUnifiedPlaylistById(id, title, coverUrl, false);
      if (req === this.playlistFetchReq && this.activePlaylist && this.activePlaylist.id === id) {
        this.activePlaylist = fetched;
      }
    } catch (error) {
      if (req === this.playlistFetchReq) {
        this.toast((error as Error).message || (isQq ? '加载 QQ 音乐歌单失败' : '加载网易云歌单失败'));
      }
    } finally {
      if (req === this.playlistFetchReq) {
        this.playlistLoading = false;
      }
      if (this.loadingPlaylistId === id) {
        this.loadingPlaylistId = '';
      }
    }
  }

  private closePlaylistMorph(): void {
    if (!this.playlistSheetMounted) {
      return;
    }
    const token = ++this.playlistAnimToken;
    this.playlistPendingOpen = false;
    try {
      this.playlistCloseScrollY = Math.max(0, Math.min(180, this.detailScroller.currentOffset().yOffset));
    } catch (_) {
      this.playlistCloseScrollY = 0;
    }
    this.playlistAnimating = true;
    // Fast nonlinear ease-out cubic bezier: lands directly at p=0 at 235ms with ZERO end-of-close pause/顿一下!
    this.getUIContext().animateTo({
      duration: 235,
      curve: curves.cubicBezierCurve(0.24, 0.92, 0.32, 1.0),
      onFinish: () => {
        if (token === this.playlistAnimToken) {
          this.playlistAnimating = false;
          if (this.playlistMorphProgress < 0.05) {
            this.playlistSheetMounted = false;
            this.morphingIsWebSheet = false;
            this.morphingPlaylistId = '';
            this.playlistCloseScrollY = 0;
            this.playlistMorphFromBanner = false;
            this.syncStatusBarForCurrentScreen();
          }
        }
      }
    }, () => {
      this.playlistMorphProgress = 0;
    });
  }

  private openDiscover(platform: number = 0, subTab: number = 0, styleTag: string = ''): void {
    this.discoverPlatform = platform === 1 ? 1 : 0;
    this.discoverSubTab = subTab === 1 ? 1 : 0;
    if (styleTag && this.discoverPlatform === 0) {
      this.discoverStyle = styleTag;
    }
    this.openOverlay(OverlayMode.Discover);
    this.ensureStyleCatalogueLoaded();
    this.ensureQqTagGroupsLoaded();
    this.loadActiveDiscoverView();
  }

  private loadActiveDiscoverView(): void {
    if (this.discoverPlatform === 0) {
      if (this.discoverSubTab === 0) {
        this.loadAllCharts(false);
      } else if (this.wySortMode === 'hq') {
        this.loadHqPlaylists(this.discoverStyle, false);
      } else {
        this.loadSquarePlaylists(this.discoverStyle, this.wySortMode === 'new' ? 'new' : 'hot', false);
      }
    } else {
      if (this.discoverSubTab === 0) {
        this.loadQqDiscoverData(false);
      } else {
        this.loadQqFilteredPlaylists(this.qqSelectedTagId, this.qqSelectedTagName, this.qqSortId, false);
      }
    }
  }

  private async ensureQqTagGroupsLoaded(): Promise<void> {
    try {
      const groups = await this.qqMusic.fetchPlaylistTagGroups();
      if (groups.length > 0) {
        this.qqTagGroups = groups;
      }
    } catch (_) {
      // Keep default QQ tag groups.
    }
  }

  private async loadQqFilteredPlaylists(
    tagId: number,
    tagName: string,
    sortId: number,
    append: boolean
  ): Promise<void> {
    if (append && (this.qqFilteredLoading || !this.qqFilteredHasMore)) {
      return;
    }
    const req = ++this.qqFilteredReqId;
    const nextOffset = append ? this.qqFilteredOffset : 0;
    if (!append) {
      this.qqSelectedTagId = tagId;
      this.qqSelectedTagName = tagName;
      this.qqSortId = sortId;
      this.qqFilteredOffset = 0;
      const cached = this.qqMusic.getCachedCategoryPlaylists(tagId, sortId);
      if (cached && cached.playlists.length > 0) {
        this.qqFilteredPlaylists = cached.playlists;
        this.qqFilteredOffset = cached.playlists.length;
        this.qqFilteredHasMore = cached.hasMore;
        this.qqFilteredLoading = false;
        return;
      }
    }
    this.qqFilteredLoading = true;
    try {
      const res = await this.qqMusic.fetchPlaylistsByCategory(tagId, sortId, nextOffset, 24);
      if (req !== this.qqFilteredReqId) {
        return;
      }
      if (!append) {
        this.qqFilteredPlaylists = res.playlists;
      } else {
        const existingIds = new Set<string>(this.qqFilteredPlaylists.map((p) => p.id));
        const fresh = res.playlists.filter((p) => !existingIds.has(p.id));
        this.qqFilteredPlaylists = [...this.qqFilteredPlaylists, ...fresh];
      }
      this.qqFilteredOffset = nextOffset + res.playlists.length;
      this.qqFilteredHasMore = res.hasMore;
    } catch (error) {
      if (req === this.qqFilteredReqId) {
        this.toast((error as Error).message || '加载 QQ 音乐歌单失败');
      }
    } finally {
      if (req === this.qqFilteredReqId) {
        this.qqFilteredLoading = false;
      }
    }
  }

  private async loadQqDiscoverData(force: boolean = false): Promise<void> {
    if (force || this.qqCharts.length === 0) {
      this.qqChartsLoading = true;
      this.qqMusic.fetchAllToplists(force).then((charts) => {
        if (charts.length > 0) {
          this.qqCharts = charts;
        }
      }).catch((error: Error) => {
        this.toast(error?.message || '加载 QQ 音乐榜单失败');
      }).finally(() => {
        this.qqChartsLoading = false;
      });
    }
    if (force || this.qqHotPlaylists.length < 14) {
      this.qqPlaylistsLoading = true;
      this.qqMusic.fetchHotPlaylists(18, force).then((list) => {
        if (list.length > 0) {
          this.qqHotPlaylists = list;
        }
      }).catch(() => {
        // Keep graceful fallback.
      }).finally(() => {
        this.qqPlaylistsLoading = false;
      });
    }
  }

  private async loadHotSearchLists(force: boolean = false): Promise<void> {
    if (!force && this.wyHotSearch.length > 0 && this.qqHotSearch.length > 0) {
      return;
    }
    this.hotSearchLoading = true;
    try {
      const wyTask = this.netease.fetchHotSearch(force).catch((): HotSearchItem[] => []);
      const qqTask = this.qqMusic.fetchHotSearch(force).catch((): HotSearchItem[] => []);
      const wyList = await wyTask;
      const qqList = await qqTask;
      if (wyList.length > 0) {
        this.wyHotSearch = wyList;
      }
      if (qqList.length > 0) {
        this.qqHotSearch = qqList;
      }
    } finally {
      this.hotSearchLoading = false;
    }
  }

  private async loadHomeDiscoverPreviews(): Promise<void> {
    this.netease.fetchPersonalizedPlaylists(10).then((list) => {
      if (list.length > 0) {
        this.personalizedPlaylists = list;
      }
    }).catch(() => {
      // Graceful offline fallback.
    });
    this.qqMusic.fetchHotPlaylists(12, false).then((list) => {
      if (list.length > 0) {
        this.qqHotPlaylists = list;
      }
    }).catch(() => {
      // Graceful offline fallback.
    });
    this.loadHotSearchLists(false);
  }

  private async ensureStyleCatalogueLoaded(): Promise<void> {
    try {
      const groups = await this.netease.fetchStyleCatalogue();
      if (groups.length > 0) {
        this.styleGroups = groups;
      }
    } catch (_) {
      // Keep default groups.
    }
  }

  private async loadAllCharts(force: boolean = false): Promise<void> {
    if (!force && this.allCharts.length > 0) {
      return;
    }
    this.chartsLoading = true;
    try {
      this.allCharts = await this.netease.fetchAllCharts(force);
    } catch (error) {
      this.toast((error as Error).message || '加载网易云榜单失败');
    } finally {
      this.chartsLoading = false;
    }
  }

  private async loadSquarePlaylists(cat: string, order: string, append: boolean): Promise<void> {
    if (append && (this.squareLoading || !this.squareHasMore)) {
      return;
    }
    const req = ++this.squareReqId;
    const nextOffset = append ? this.squareOffset : 0;
    if (!append) {
      this.discoverStyle = cat;
      this.squareOrder = order;
      this.squareOffset = 0;
      const cached = this.netease.getCachedSquare(cat, order);
      if (cached && cached.playlists.length > 0) {
        this.squarePlaylists = cached.playlists;
        this.squareOffset = cached.playlists.length;
        this.squareHasMore = cached.hasMore;
        this.squareLoading = false;
        return;
      }
    }
    this.squareLoading = true;
    try {
      const res = await this.netease.fetchPlaylistsByCategory(cat, order, nextOffset, 24);
      if (req !== this.squareReqId) {
        return;
      }
      if (!append) {
        this.squarePlaylists = res.playlists;
      } else {
        const existingIds = new Set(this.squarePlaylists.map((p) => p.id));
        const fresh = res.playlists.filter((p) => !existingIds.has(p.id));
        this.squarePlaylists = [...this.squarePlaylists, ...fresh];
      }
      this.squareOffset = nextOffset + res.playlists.length;
      this.squareHasMore = res.hasMore;
    } catch (error) {
      if (req === this.squareReqId) {
        this.toast((error as Error).message || '加载网易云歌单失败');
      }
    } finally {
      if (req === this.squareReqId) {
        this.squareLoading = false;
      }
    }
  }

  private async loadHqPlaylists(cat: string, append: boolean): Promise<void> {
    if (append && (this.hqLoading || !this.hqHasMore)) {
      return;
    }
    const req = ++this.hqReqId;
    const before = append ? this.hqLastTime : 0;
    if (!append) {
      this.discoverStyle = cat;
      this.hqLastTime = 0;
      const cached = this.netease.getCachedHighQuality(cat);
      if (cached && cached.playlists.length > 0) {
        this.hqPlaylists = cached.playlists;
        this.hqLastTime = cached.lastTime;
        this.hqHasMore = cached.hasMore;
        this.hqLoading = false;
        return;
      }
    }
    this.hqLoading = true;
    try {
      const res = await this.netease.fetchHighQualityPlaylists(cat, 24, before);
      if (req !== this.hqReqId) {
        return;
      }
      if (!append) {
        this.hqPlaylists = res.playlists;
      } else {
        const existingIds = new Set(this.hqPlaylists.map((p) => p.id));
        const fresh = res.playlists.filter((p) => !existingIds.has(p.id));
        this.hqPlaylists = [...this.hqPlaylists, ...fresh];
      }
      this.hqLastTime = res.lastTime;
      this.hqHasMore = res.hasMore;
    } catch (error) {
      if (req === this.hqReqId) {
        this.toast((error as Error).message || '加载精品歌单失败');
      }
    } finally {
      if (req === this.hqReqId) {
        this.hqLoading = false;
      }
    }
  }

  private openOverlay(mode: OverlayMode): void {
    this.detailHeaderBlur = 0;
    this.overlayMode = mode;
    this.syncStatusBarForCurrentScreen();
    if (mode === OverlayMode.Favorites && this.neteaseAccount) {
      this.syncNeteaseLikedPlaylist(true);
    }
  }

  private closeOverlay(): void {
    this.overlayMode = OverlayMode.None;
    this.syncStatusBarForCurrentScreen();
    this.scheduleWebPowerCheck();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private store(message: string = ''): void {
    this.library.save(this.source, this.quality, this.endpoint, this.playlists, this.current,
      this.searchHistory, this.neteaseAccount, this.queue, this.webQuality, this.webAutoRelease,
      this.webPrimaryEngine, this.activeLxSourceId, this.lxPrimaryEngine, this.themeMode,
      this.cloudConfigUpdatedAt, this.cloudAutoSync, this.cloudAdminPassword).then(() => {
      if (message) {
        this.toast(message);
      }
    }).catch(() => this.toast('保存失败，请重试。'));
  }

  // ==================== LX MUSIC CUSTOM SOURCE ENGINE ====================

  private activeLxRecord(): LxScriptRecord | undefined {
    if (!this.activeLxSourceId) {
      return undefined;
    }
    return this.lxScripts.find((item) => item.id === this.activeLxSourceId);
  }

  private isLxPlaybackReady(): boolean {
    return Boolean(this.activeLxSourceId && this.lxRuntimeStatus.state === 'ready' && this.lxController);
  }

  private lxSupportsPlatform(platform: string): boolean {
    if (this.lxRuntimeStatus.state !== 'ready') {
      return false;
    }
    return this.lxRuntimeStatus.platforms.some((p) => p.key === platform && p.actions.includes('musicUrl'));
  }

  private shouldRouteToWebEngine(song: Song, _keepFmMode: boolean = false): boolean {
    // Playback order is strictly: (1) LX Music Primary -> (2) Backup API Test -> (3) GD Web Fallback (with confirmation popup).
    return song.source === 'gdweb';
  }

  private promptWebFallback(
    song: Song,
    queue: Song[],
    index: number,
    queueLabel: string,
    openFullPlayer: boolean,
    reason: string
  ): void {
    this.webFallbackSong = song;
    this.webFallbackQueue = queue.length > 0 ? queue.slice() : [song];
    this.webFallbackIndex = Math.max(0, Math.min(index, this.webFallbackQueue.length - 1));
    this.webFallbackQueueLabel = queueLabel || 'GD 音乐台网页端兜底';
    this.webFallbackOpenPlayer = openFullPlayer;
    this.webFallbackReason = reason || 'LX 音源与备用 API 均未返回可用播放地址。';
    this.webFallbackPromptOpen = true;
  }

  private dismissWebFallbackPrompt(): void {
    this.webFallbackPromptOpen = false;
  }

  private confirmWebFallbackPlayback(): void {
    const queue = this.webFallbackQueue.slice();
    const idx = this.webFallbackIndex;
    const label = this.webFallbackQueueLabel;
    const shouldOpen = this.webFallbackOpenPlayer;
    this.webFallbackPromptOpen = false;
    if (queue.length > 0) {
      this.playSongsViaWebEngine(queue, idx, label, shouldOpen);
    }
  }

  private applyUnifiedQuality(bitrate: number): void {
    this.quality = bitrate;
    this.webQuality = bitrate;
    this.store('全局首选音质已切换为 ' + qualityLabel(bitrate));
    if (this.webPlayerMounted) {
      this.webController?.setBitrate(bitrate);
    }
    if (this.activeAudioOrigin === AudioOrigin.Native && this.current && this.phase === PlayPhase.Playing) {
      this.playSong(this.current);
    }
  }

  private handleLxControllerReady(controller: LxEngineController): void {
    this.lxController = controller;
    this.bootActiveLxScript();
  }

  private bootActiveLxScript(): void {
    const rec = this.activeLxRecord();
    if (!rec || !this.lxController) {
      return;
    }
    this.lxProbeResult = { ok: false, latencyMs: 0, detail: '', resolvedQuality: '' };
    this.lxController.loadScript(rec).then((status) => {
      if (status.state === 'ready' && status.platforms.length > 0 &&
        !status.platforms.some((p) => p.key === this.lxSearchPlatform)) {
        this.lxSearchPlatform = status.platforms[0].key;
      }
    }).catch(() => {});
  }

  private selectPlaybackEngineMode(mode: 'lx' | 'web' | 'api'): void {
    if (mode === 'lx') {
      if (!this.activeLxSourceId) {
        this.lxManagerOpen = true;
        this.toast('请先导入并启用一个 LX Music 自定义音源');
        return;
      }
      this.lxPrimaryEngine = true;
      this.searchEngineMode = 2;
      this.store('已切换主引擎：LX Music 自定义音源（原生播放）');
    } else if (mode === 'web') {
      this.lxPrimaryEngine = false;
      this.webPrimaryEngine = true;
      this.searchEngineMode = 1;
      this.store('已切换主引擎：无感网页多音源');
    } else {
      this.lxPrimaryEngine = false;
      this.webPrimaryEngine = false;
      this.searchEngineMode = 0;
      this.store('已切换主引擎：GD API 直连');
    }
  }

  private activateLxScript(id: string): void {
    const target = this.lxScripts.find((item) => item.id === id);
    if (!target) {
      return;
    }
    const alreadyMounted = this.activeLxSourceId.length > 0;
    this.activeLxSourceId = target.id;
    this.lxPrimaryEngine = true;
    this.searchEngineMode = 2;
    this.store('已启用 LX 音源：' + target.name);
    if (alreadyMounted && this.lxController) {
      this.bootActiveLxScript();
    }
  }

  private deactivateLxScript(): void {
    this.activeLxSourceId = '';
    this.lxController?.unload();
    this.lxController = undefined;
    this.lxRuntimeStatus = emptyLxRuntimeStatus();
    this.lxProbeResult = { ok: false, latencyMs: 0, detail: '', resolvedQuality: '' };
    this.lxResolvedBadge = '';
    this.store('已停用 LX Music 自定义音源');
  }

  private reloadActiveLxScript(): void {
    if (!this.activeLxRecord()) {
      return;
    }
    this.bootActiveLxScript();
    this.toast('正在重新初始化 LX 音源…');
  }

  private upsertLxScriptAndActivate(record: LxScriptRecord): void {
    const existingIdx = this.lxScripts.findIndex((item) =>
      (record.sourceUrl && item.sourceUrl === record.sourceUrl) || item.name === record.name
    );
    const nextList = this.lxScripts.slice();
    if (existingIdx >= 0) {
      const preservedId = nextList[existingIdx].id;
      const updated: LxScriptRecord = {
        id: preservedId,
        name: record.name,
        description: record.description,
        version: record.version,
        author: record.author,
        homepage: record.homepage,
        sourceUrl: record.sourceUrl,
        importedAt: Date.now(),
        rawScript: record.rawScript
      };
      nextList.splice(existingIdx, 1);
      nextList.unshift(updated);
      this.lxScripts = nextList;
      this.lxStore.save(this.lxScripts).catch(() => {});
      this.activateLxScript(preservedId);
      return;
    }
    this.lxScripts = [record, ...nextList];
    this.lxStore.save(this.lxScripts).catch(() => {});
    this.activateLxScript(record.id);
  }

  // ==================== CLOUD KV BIDIRECTIONAL SOURCE SYNC ====================

  private async syncCloudSourcesFromKv(manual: boolean): Promise<void> {
    if (this.cloudSyncBusy) {
      return;
    }
    this.cloudSyncBusy = true;
    if (manual) {
      this.cloudSyncStatusText = '正在从 symusic.531741.xyz 拉取云端 KV 配置…';
    }
    try {
      const snap = await fetchCloudSourceConfig(DEFAULT_SHARE_WEB_BASE);
      if (!snap.ok) {
        this.cloudSyncStatusText = snap.error || '读取云端 KV 配置失败';
        if (manual) {
          this.toast(this.cloudSyncStatusText);
        }
        return;
      }
      this.cloudRemoteCount = snap.sources.length;
      this.cloudRemoteUpdatedAt = snap.updatedAt;
      this.cloudRemoteUpdatedBy = snap.updatedBy;
      const hasNewer = snap.updatedAt > this.cloudConfigUpdatedAt;
      const shouldApplySources = manual || (snap.sources.length > 0 && (this.lxScripts.length === 0 || hasNewer));
      let appliedSomething = false;

      if (shouldApplySources && snap.sources.length > 0) {
        const merged = mergeCloudLxScripts(this.lxScripts, snap.sources);
        this.lxScripts = merged;
        await this.lxStore.save(this.lxScripts).catch(() => {});
        const targetId = snap.activeSourceId && merged.some((s) => s.id === snap.activeSourceId)
          ? snap.activeSourceId
          : (snap.sources[0]?.id || '');
        if (targetId && (manual || !this.activeLxSourceId || hasNewer)) {
          const alreadyMounted = this.activeLxSourceId.length > 0;
          this.activeLxSourceId = targetId;
          this.lxPrimaryEngine = true;
          this.searchEngineMode = 2;
          if (alreadyMounted && this.lxController) {
            this.bootActiveLxScript();
          }
        }
        appliedSomething = true;
      }

      if (snap.backupApiUrl && (manual || hasNewer)) {
        const normalizedEp = apiEndpoint(snap.backupApiUrl);
        if (normalizedEp && normalizedEp !== this.endpoint) {
          this.endpoint = normalizedEp;
          this.endpointDraft = normalizedEp;
          this.api = new GdMusic(normalizedEp);
          appliedSomething = true;
        }
      }

      if (snap.updatedAt > 0 && (manual || appliedSomething || hasNewer)) {
        this.cloudConfigUpdatedAt = snap.updatedAt;
        this.store();
      }

      const originTag = snap.updatedBy === 'harmonyos' ? '鸿蒙端' : (snap.updatedBy === 'web' ? '网页版' : '云端');
      const timeLabel = formatCloudSyncTime(snap.updatedAt);
      if (snap.sources.length > 0) {
        this.cloudSyncStatusText = '云端已存 ' + snap.sources.length + ' 个 LX 音源' +
          (timeLabel ? (' · 更新于 ' + timeLabel + '（' + originTag + '）') : '');
      } else {
        this.cloudSyncStatusText = snap.adminReady
          ? '云端 KV 已连接，暂无默认 LX 音源，站长可输入管理密码一键推送。'
          : '云端 KV 已连接，尚未配置管理密码（SYNC_ADMIN_PASSWORD）。';
      }
      if (manual) {
        this.toast(appliedSomething
          ? ('已从云端 KV 同步 ' + snap.sources.length + ' 个音源与备用 API')
          : (snap.sources.length === 0 ? '云端 KV 暂无已同步音源' : '本地已是最新云端配置'));
      }
    } finally {
      this.cloudSyncBusy = false;
    }
  }

  private async pushCloudSourcesToKv(): Promise<void> {
    if (this.cloudSyncBusy) {
      return;
    }
    const pwd = this.cloudAdminPassword.trim();
    if (!pwd) {
      this.toast('请先输入站长管理密码');
      return;
    }
    this.cloudSyncBusy = true;
    this.cloudSyncStatusText = '正在验证管理密码并推送到云端 KV…';
    try {
      const res = await pushCloudSourceConfig(
        pwd,
        this.lxScripts,
        this.activeLxSourceId,
        this.endpoint,
        DEFAULT_SHARE_WEB_BASE
      );
      if (!res.ok) {
        this.cloudSyncStatusText = res.error || '推送失败';
        this.toast(this.cloudSyncStatusText);
        return;
      }
      this.cloudConfigUpdatedAt = res.updatedAt;
      this.cloudRemoteCount = res.count;
      this.cloudRemoteUpdatedAt = res.updatedAt;
      this.cloudRemoteUpdatedBy = 'harmonyos';
      this.cloudSyncStatusText = '已推送 ' + res.count + ' 个 LX 音源与备用 API 到 KV · ' +
        formatCloudSyncTime(res.updatedAt);
      this.store('已同步到云端 KV，网页版与所有设备可自动拉取');
    } finally {
      this.cloudSyncBusy = false;
    }
  }

  private async importLxFromLocalFile(): Promise<void> {
    if (this.lxBusy) {
      return;
    }
    this.lxBusy = true;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const record = await pickLocalLxScriptFile(ctx);
      if (!record) {
        return;
      }
      this.upsertLxScriptAndActivate(record);
    } catch (error) {
      this.toast((error as Error).message || '读取本地 .js 脚本失败');
    } finally {
      this.lxBusy = false;
    }
  }

  private async importLxFromUrl(targetUrl: string): Promise<void> {
    if (this.lxBusy) {
      return;
    }
    this.lxBusy = true;
    try {
      const record = await downloadLxScriptFromUrl(targetUrl);
      this.upsertLxScriptAndActivate(record);
    } catch (error) {
      this.toast((error as Error).message || '在线导入 LX 音源失败');
    } finally {
      this.lxBusy = false;
    }
  }

  private importLxFromCode(code: string, fallbackName: string): void {
    try {
      const record = parseLxScriptMeta(code, fallbackName);
      this.upsertLxScriptAndActivate(record);
    } catch (error) {
      this.toast((error as Error).message || '脚本格式无效，请检查代码');
    }
  }

  private async refreshLxScriptFromUrl(record: LxScriptRecord): Promise<void> {
    if (!record.sourceUrl || this.lxBusy) {
      return;
    }
    this.lxBusy = true;
    this.toast('正在从远程链接更新「' + record.name + '」…');
    try {
      const fresh = await downloadLxScriptFromUrl(record.sourceUrl);
      this.upsertLxScriptAndActivate(fresh);
    } catch (error) {
      this.toast((error as Error).message || '更新脚本失败');
    } finally {
      this.lxBusy = false;
    }
  }

  private deleteLxScript(id: string): void {
    const removingActive = this.activeLxSourceId === id;
    this.lxScripts = this.lxScripts.filter((item) => item.id !== id);
    this.lxStore.save(this.lxScripts).catch(() => {});
    if (removingActive) {
      this.deactivateLxScript();
    } else {
      this.toast('已删除该 LX 音源');
    }
  }

  private async runLxActiveProbe(): Promise<void> {
    if (this.lxTesting || !this.lxController) {
      return;
    }
    this.lxTesting = true;
    this.lxProbeResult = { ok: false, latencyMs: 0, detail: '正在实测解析音频直链…', resolvedQuality: '' };
    try {
      this.lxProbeResult = await this.lxController.testActiveSource();
    } catch (error) {
      this.lxProbeResult = {
        ok: false,
        latencyMs: 0,
        detail: (error as Error).message || '测速失败',
        resolvedQuality: ''
      };
    } finally {
      this.lxTesting = false;
    }
  }

  private changeLxSearchPlatform(platform: string): void {
    if (this.lxSearchPlatform === platform) {
      return;
    }
    this.lxSearchPlatform = platform;
    if (this.activeQuery) {
      this.runCompositeSearch(this.activeQuery);
    }
  }

  private mapSongToGdApiSource(source: string): string {
    switch (source) {
      case 'wy':
      case 'netease':
        return 'netease';
      case 'tx':
      case 'tencent':
        return 'tencent';
      case 'kw':
      case 'kuwo':
        return 'kuwo';
      case 'kg':
      case 'kugou':
        return 'kugou';
      case 'mg':
      case 'migu':
        return 'migu';
      default:
        return source || 'netease';
    }
  }

  private async resolveNativeStream(song: Song, bitrate: number): Promise<ResolvedNativeStream> {
    const lxPlat = toLxPlatformId(song.source);
    let lxErrorReason = '';

    // Tier 1 (Primary): LX Music Custom Source (direct platform + cross-platform smart match)
    if (this.isLxPlaybackReady() && this.lxController) {
      if (lxPlat && this.lxSupportsPlatform(lxPlat)) {
        try {
          const direct = await this.lxController.getMusicUrl(lxPlat, song, bitrate);
          return {
            url: direct.url,
            bitrate: direct.bitrate,
            badge: 'LX · ' + sourceLabel(lxPlat) + ' ' + lxQualityDisplayLabel(direct.quality)
          };
        } catch (err) {
          lxErrorReason = (err as Error)?.message || 'LX 主平台解析失败';
        }
      }

      const altOrder = ['tx', 'kw', 'kg', 'wy', 'mg'];
      let attempts = 0;
      for (const altPlat of altOrder) {
        if (altPlat === lxPlat || !this.lxSupportsPlatform(altPlat)) {
          continue;
        }
        attempts++;
        if (attempts > 2) {
          break;
        }
        try {
          const matched = await this.lxPlatformApi.matchSongOnPlatform(song, altPlat);
          if (matched) {
            const altRes = await this.lxController.getMusicUrl(altPlat, matched, bitrate);
            return {
              url: altRes.url,
              bitrate: altRes.bitrate,
              badge: 'LX 换源 · ' + sourceLabel(altPlat) + ' ' + lxQualityDisplayLabel(altRes.quality)
            };
          }
        } catch (_) {
          // Continue trying next supported LX platform.
        }
      }
    } else if (this.activeLxSourceId && this.lxRuntimeStatus.state === 'error') {
      lxErrorReason = this.lxRuntimeStatus.message || 'LX 音源初始化失败';
    }

    // Tier 2 (Secondary): Always test the single Backup API channel before offering GD Web fallback!
    const gdSource = this.mapSongToGdApiSource(song.source);
    const gdSong: Song = {
      id: song.songmid || song.id,
      title: song.title,
      artist: song.artist,
      album: song.album,
      source: gdSource,
      coverId: song.coverId,
      lyricId: song.lyricId,
      coverUrl: song.coverUrl
    };
    try {
      const gdStream = await this.api.stream(gdSong, bitrate);
      return {
        url: gdStream.url,
        bitrate: gdStream.bitrate,
        badge: '备用 API'
      };
    } catch (apiErr) {
      const apiReason = (apiErr as Error)?.message || '备用 API 无可用地址';
      if (this.isLxPlaybackReady()) {
        throw new Error('LX 音源（' + (lxErrorReason || '未匹配到音轨') + '）与备用 API（' + apiReason + '）均未能加载此曲。');
      }
      throw new Error('未启用 LX 音源，且备用 API 测试失败（' + apiReason + '）。');
    }
  }

  private saveEndpoint(value: string): void {
    const endpoint = apiEndpoint(value);
    if (!endpoint) {
      this.endpointError = '请输入以 http:// 或 https:// 开头的完整接口地址，参数由应用填写。';
      return;
    }
    this.getUIContext().getFocusController().clearFocus();
    this.endpointError = '';
    this.endpointDraft = endpoint;
    const changed = this.endpoint !== endpoint;
    if (changed) {
      this.endpoint = endpoint;
      this.api = new GdMusic(endpoint);
      this.thumbnails = new Map();
      this.pendingThumbnails.clear();
    }
    this.store(endpoint === DEFAULT_ENDPOINT ? '已使用 GD 音乐台默认地址' : '已保存自定义接口');
    if (changed && this.activeQuery) {
      this.search(this.activeQuery, false);
    }
  }

  private async runApiConnectivityTest(): Promise<void> {
    if (this.apiTesting) {
      return;
    }
    const draftUrl = apiEndpoint(this.endpointDraft);
    const targetEndpoint = draftUrl || this.endpoint;
    this.apiTesting = true;
    try {
      const results = await testAllApisConnectivity(targetEndpoint);
      this.apiProbeResults = results;
      const okCount = results.filter((item) => item.state === 'ok').length;
      this.toast('连通性检测完成：' + okCount + ' / ' + results.length + ' 项正常');
    } catch (_) {
      this.toast('连通性检测失败，请检查网络连接');
    } finally {
      this.apiTesting = false;
    }
  }

  private homeUniqueSavedPlaylists(): NeteasePlaylist[] {
    const recIds = new Set<string>(this.personalizedPlaylists.map((item) => item.id));
    return this.playlists.filter((item) => !recIds.has(item.id));
  }

  private scrollLibraryToTop(): void {
    const goTop = (): void => {
      try {
        this.libraryScroller.scrollTo({
          xOffset: 0,
          yOffset: 0,
          animation: { duration: 280, curve: Curve.EaseOut }
        });
      } catch (_) {
        this.libraryScroller.scrollEdge(Edge.Top);
      }
    };
    goTop();
    setTimeout(() => goTop(), 50);
    this.tabScrollOffsets[Tab.Library] = 0;
    this.topHeaderBlur = 0;
    if (this.dockCollapsed) {
      this.setDockCollapsed(false);
    }
  }

  private openInAppGdWeb(hintQuery: string = ''): void {
    const cleanHint = hintQuery.trim();
    if (cleanHint) {
      this.webHintQuery = cleanHint;
    }
    this.stopWebUiTicker();
    this.webPlayerMounted = true;
    this.wakeWebEngineIfMounted();
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.86) }, () => {
      this.webPlayerVisible = true;
    });
  }

  private copyHintQueryToClipboard(text: string): void {
    const value = text.trim();
    if (!value) {
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.toast('已复制“' + value + '”，可直接粘贴到网页搜索框');
      }).catch(() => this.toast('复制失败，请稍后重试'));
    } catch (_) {
      this.toast('复制失败，请稍后重试');
    }
  }

  private currentWebSongModel(): Song | undefined {
    const st = this.latestWebState;
    if (!st.title) {
      return undefined;
    }
    const rawId = st.trackId || '';
    const colonIdx = rawId.indexOf(':');
    const parsedSource = colonIdx > 0 ? rawId.slice(0, colonIdx) : '';
    const parsedId = colonIdx > 0 ? rawId.slice(colonIdx + 1) : rawId;
    const validSource = (parsedSource === 'netease' || parsedSource === 'tencent' || parsedSource === 'tx' || parsedSource === 'bilibili')
      ? (parsedSource === 'tencent' ? 'tx' : parsedSource)
      : 'gdweb';
    return {
      id: parsedId || (st.title + ':' + st.artist).slice(0, 80),
      title: st.title,
      artist: st.artist || '未知歌手',
      album: st.album,
      source: validSource,
      coverId: '',
      lyricId: parsedId || '',
      coverUrl: st.cover
    };
  }

  private isCurrentWebSongFavorite(): boolean {
    const song = this.currentWebSongModel();
    return song ? this.isFavorite(song) : false;
  }

  private toggleCurrentWebSongFavorite(): void {
    const song = this.currentWebSongModel();
    if (!song) {
      return;
    }
    this.favorite(song);
  }

  private isWebActiveMode(): boolean {
    return this.activeAudioOrigin === AudioOrigin.Web &&
      (this.webState.hasAudio || this.webState.playing || this.webState.buffering || this.webState.title.length > 0);
  }

  private hasMiniPlayer(): boolean {
    return this.current !== undefined || this.isWebActiveMode();
  }

  private shouldShowUnifiedPlayerLayer(): boolean {
    return this.hasMiniPlayer() && (!this.webPlayerVisible || this.playerProgress > 0.02);
  }

  private liveWebElapsedMs(): number {
    const st = this.latestWebState;
    if (!st.playing || st.buffering) {
      return st.currentTimeMs;
    }
    const delta = this.webAnchorWall > 0 ? Math.max(0, Date.now() - this.webAnchorWall) : 0;
    const raw = this.webAnchorMs + delta;
    return st.durationMs > 0 ? Math.min(st.durationMs, raw) : raw;
  }

  private syncWebUiTicker(): void {
    const shouldRun = this.appForeground && this.isWebActiveMode() && this.latestWebState.playing &&
      this.latestWebState.durationMs > 0 && !this.webPlayerVisible;
    if (shouldRun && this.webUiTicker < 0) {
      this.webUiTicker = setInterval(() => {
        if (!this.appForeground || !this.isWebActiveMode() || !this.latestWebState.playing) {
          this.stopWebUiTicker();
          return;
        }
        const liveMs = this.liveWebElapsedMs();
        this.webDisplayElapsedMs = liveMs;
        const dur = this.latestWebState.durationMs;
        this.webProgressPermille = dur > 0 ? Math.min(1000, Math.max(0, Math.round((liveMs * 1000) / dur))) : 0;
        this.systemPlayback?.syncElapsed(liveMs, dur);
        this.refreshWebLyricIndex(true);
      }, 300);
    } else if (!shouldRun) {
      this.stopWebUiTicker();
    }
  }

  private stopWebUiTicker(): void {
    if (this.webUiTicker >= 0) {
      clearInterval(this.webUiTicker);
      this.webUiTicker = -1;
    }
  }

  private refreshWebLyricIndex(animateScroll: boolean): void {
    if (this.webLyrics.length === 0) {
      if (this.webLyricIndex !== -1) {
        this.webLyricIndex = -1;
      }
      return;
    }
    const idx = activeLyric(this.webLyrics, this.webDisplayElapsedMs);
    if (idx !== this.webLyricIndex) {
      if (this.isLyricsVisible() && animateScroll) {
        this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.86) }, () => {
          this.webLyricIndex = idx;
        });
      } else {
        this.webLyricIndex = idx;
      }
      this.scrollLyrics();
    }
  }

  private webQueueItemToSong(item: WebQueueItem): Song {
    const rawId = item.trackId || '';
    const colonIdx = rawId.indexOf(':');
    const parsedSource = colonIdx > 0 ? rawId.slice(0, colonIdx) : '';
    const parsedId = colonIdx > 0 ? rawId.slice(colonIdx + 1) : rawId;
    const validSource = (parsedSource === 'netease' || parsedSource === 'tencent' || parsedSource === 'tx' || parsedSource === 'bilibili')
      ? (parsedSource === 'tencent' ? 'tx' : parsedSource)
      : 'gdweb';
    return {
      id: parsedId || (item.title + ':' + item.artist).slice(0, 80),
      title: item.title,
      artist: item.artist || '未知歌手',
      album: item.album,
      source: validSource,
      coverId: '',
      lyricId: parsedId || '',
      coverUrl: item.cover
    };
  }

  private activeDisplaySong(): Song | undefined {
    if (this.isWebActiveMode()) {
      const webSong = this.currentWebSongModel();
      if (webSong) {
        return webSong;
      }
      return {
        id: 'gdweb:active',
        title: this.webState.title || 'GD 音乐台网页版',
        artist: this.webState.artist || '网页听歌中',
        album: this.webState.album || '网页听歌',
        source: 'gdweb',
        coverId: '',
        lyricId: '',
        coverUrl: this.webState.cover
      };
    }
    return this.current;
  }

  private activeDisplaySongKey(): string {
    const song = this.activeDisplaySong();
    return song ? songKey(song) : '';
  }

  private activeDisplayPhase(): PlayPhase {
    if (this.isWebActiveMode()) {
      if (this.webState.playing) {
        return PlayPhase.Playing;
      }
      if (this.webState.buffering) {
        return PlayPhase.Loading;
      }
      return PlayPhase.Paused;
    }
    return this.phase;
  }

  private activeDisplayDuration(): number {
    return this.isWebActiveMode() ? this.webState.durationMs : this.duration;
  }

  private activeDisplayPermille(): number {
    return this.isWebActiveMode() ? this.webProgressPermille : this.progressPermille;
  }

  private activeDisplayElapsedMs(): number {
    const dur = this.activeDisplayDuration();
    if (this.previewPermille >= 0 && dur > 0) {
      return Math.round((this.previewPermille / 1000) * dur);
    }
    return this.isWebActiveMode() ? this.webDisplayElapsedMs : this.elapsed;
  }

  private activeDisplayLyrics(): LyricLine[] {
    return this.isWebActiveMode() ? this.webLyrics : this.lyrics;
  }

  private activeDisplayLyricIndex(): number {
    return this.isWebActiveMode() ? this.webLyricIndex : this.lyricIndex;
  }

  private activeHasPrev(): boolean {
    if (this.isWebActiveMode()) {
      return this.webState.hasPrev || this.webQueue.length > 1;
    }
    return this.queue.length > 0;
  }

  private activeHasNext(): boolean {
    if (this.isWebActiveMode()) {
      return this.webState.hasNext || this.webQueue.length > 0;
    }
    return this.queue.length > 0;
  }

  private activeHasQueue(): boolean {
    if (this.isWebActiveMode()) {
      return this.webQueue.length > 0 || this.webPlayerMounted;
    }
    return this.queue.length > 0;
  }

  private activeTogglePlayback(): void {
    if (this.isWebActiveMode()) {
      this.bouncePlayButton();
      if (this.webState.playing || this.webState.buffering) {
        this.pauseWebPlaybackNow();
      } else {
        this.resumeWebPlayback();
      }
      return;
    }
    this.togglePlayback();
  }

  private activeStep(offset: number): void {
    if (this.isWebActiveMode()) {
      if (offset < 0) {
        this.handleSystemPrevious();
      } else {
        this.handleSystemNext();
      }
      return;
    }
    this.step(offset);
  }

  private activeSeek(targetMs: number): void {
    if (this.isWebActiveMode()) {
      const dur = this.webState.durationMs;
      const clamped = dur > 0 ? Math.max(0, Math.min(Math.round(targetMs), dur)) : Math.max(0, Math.round(targetMs));
      this.webAnchorMs = clamped;
      this.webAnchorWall = Date.now();
      this.webDisplayElapsedMs = clamped;
      this.webProgressPermille = dur > 0 ? Math.min(1000, Math.max(0, Math.round((clamped * 1000) / dur))) : 0;
      this.refreshWebLyricIndex(true);
      this.handleSystemSeek(clamped);
      return;
    }
    this.seek(targetMs);
  }

  private activeToggleFavorite(): void {
    if (this.isWebActiveMode()) {
      this.toggleCurrentWebSongFavorite();
      return;
    }
    if (this.current) {
      this.favorite(this.current);
    }
  }

  private playWebQueueIndex(index: number): void {
    this.webUserPausedUntil = 0;
    this.webSwitchGraceUntil = Date.now() + 4500;
    this.systemPlayback?.prepare(this.webPlaybackSnapshot(this.latestWebState, PlayPhase.Loading));
    this.ensureWebEngineReady(() => {
      this.webController?.playIndex(index);
    });
    if (this.overlayMode === OverlayMode.Queue) {
      this.closeOverlay();
    }
  }

  private returnToWebPlayer(): void {
    if (this.overlayMode === OverlayMode.Queue) {
      this.closeOverlay();
    }
    if (this.playerProgress > 0.02) {
      this.playerProgress = 0;
      this.lyricSwipeProgress = 0;
    }
    this.openInAppGdWeb();
  }

  private buildCurrentActiveSnapshot(): PlaybackSnapshot | undefined {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.webPlayerMounted) {
      const st = this.latestWebState;
      const liveSt: WebPlaybackState = {
        trackId: st.trackId,
        title: st.title,
        artist: st.artist,
        album: st.album,
        cover: st.cover,
        lyric: st.lyric,
        lyricChanged: false,
        playing: st.playing,
        buffering: st.buffering,
        ended: false,
        currentTimeMs: this.liveWebElapsedMs(),
        durationMs: st.durationMs,
        bufferedTimeMs: st.bufferedTimeMs,
        hasAudio: st.hasAudio,
        hasPrev: st.hasPrev,
        hasNext: st.hasNext,
        prevId: st.prevId,
        nextId: st.nextId,
        pageUrl: st.pageUrl,
        audioUrl: st.audioUrl,
        loopMode: st.loopMode,
        bitrate: st.bitrate,
        actualBitrate: st.actualBitrate,
        queueChanged: false,
        queue: [],
        queueIndex: st.queueIndex,
        queueName: st.queueName
      };
      return this.webPlaybackSnapshot(liveSt);
    }
    if (this.current) {
      return this.playbackSnapshot(this.current);
    }
    return undefined;
  }

  private minimizeInAppGdWeb(): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.86) }, () => {
      this.webPlayerVisible = false;
    });
    this.syncWebUiTicker();
    this.scheduleWebPowerCheck();
    if (this.webState.playing) {
      this.toast('网页音乐已接入底部播放条继续播放');
    }
  }

  private clearWebPowerTimers(): void {
    if (this.webSleepTimer >= 0) {
      clearTimeout(this.webSleepTimer);
      this.webSleepTimer = -1;
    }
    if (this.webReleaseTimer >= 0) {
      clearTimeout(this.webReleaseTimer);
      this.webReleaseTimer = -1;
    }
  }

  private isWebEngineIdle(): boolean {
    if (!this.webPlayerMounted) {
      return false;
    }
    if (this.webPlayerVisible || this.overlayMode === OverlayMode.WebPlaylist ||
      (this.playlistSheetMounted && this.morphingIsWebSheet)) {
      return false;
    }
    if (this.tab === Tab.Search && this.searchEngineMode === 1 && this.appForeground) {
      return false;
    }
    if (this.webSearching || this.webSheetsLoading || this.loadingWebPlaylistId.length > 0) {
      return false;
    }
    if (this.latestWebState.playing || this.latestWebState.buffering || Date.now() < this.webSwitchGraceUntil) {
      return false;
    }
    return true;
  }

  private wakeWebEngineIfMounted(): void {
    this.clearWebPowerTimers();
    if (this.webPlayerMounted && this.webEngineSleeping) {
      this.webEngineSleeping = false;
      this.webController?.wake();
    }
  }

  private scheduleWebPowerCheck(): void {
    this.clearWebPowerTimers();
    if (!this.isWebEngineIdle()) {
      if (this.webPlayerMounted && this.webEngineSleeping && (this.webPlayerVisible || this.latestWebState.playing)) {
        this.webEngineSleeping = false;
        this.webController?.wake();
      }
      return;
    }
    // Tier 1: Put ArkWeb renderer to low-power sleep & stop 2s JS poller after 1.5s of idle.
    this.webSleepTimer = setTimeout(() => {
      this.webSleepTimer = -1;
      if (this.isWebEngineIdle() && !this.webEngineSleeping) {
        this.webEngineSleeping = true;
        this.webController?.sleep();
      }
    }, 1500);

    // Tier 2: Automatically unmount ArkWeb to reclaim 80-150 MB RAM after sustained idle.
    // Faster (60s) once user switched back to API playback; gentler (3min) while paused on a Web song.
    if (this.webAutoRelease) {
      const releaseDelayMs = this.activeAudioOrigin === AudioOrigin.Native ? 60000 : 180000;
      this.webReleaseTimer = setTimeout(() => {
        this.webReleaseTimer = -1;
        if (this.webAutoRelease && this.isWebEngineIdle()) {
          this.releaseWebEngineKeepCache(false);
        }
      }, releaseDelayMs);
    }
  }

  private releaseWebEngineKeepCache(showToast: boolean = false): void {
    this.clearWebPowerTimers();
    this.stopWebUiTicker();
    if (!this.webPlayerMounted) {
      if (showToast) {
        this.toast('网页引擎当前未启动，无额外内存占用');
      }
      return;
    }
    this.webController?.stop();
    this.webController = undefined;
    this.webPlayerVisible = false;
    this.webPlayerMounted = false;
    this.webBridgeReady = false;
    this.webEngineSleeping = false;
    this.pendingWebReadyTasks = [];
    const prev = this.latestWebState;
    if (prev.playing || prev.buffering) {
      const frozen: WebPlaybackState = {
        trackId: prev.trackId,
        title: prev.title,
        artist: prev.artist,
        album: prev.album,
        cover: prev.cover,
        lyric: prev.lyric,
        lyricChanged: false,
        playing: false,
        buffering: false,
        ended: false,
        currentTimeMs: this.liveWebElapsedMs(),
        durationMs: prev.durationMs,
        bufferedTimeMs: prev.bufferedTimeMs,
        hasAudio: prev.hasAudio || prev.title.length > 0,
        hasPrev: prev.hasPrev,
        hasNext: prev.hasNext,
        prevId: prev.prevId,
        nextId: prev.nextId,
        pageUrl: prev.pageUrl,
        audioUrl: prev.audioUrl,
        loopMode: prev.loopMode,
        bitrate: prev.bitrate,
        actualBitrate: prev.actualBitrate,
        queueChanged: false,
        queue: prev.queue,
        queueIndex: prev.queueIndex,
        queueName: prev.queueName
      };
      this.latestWebState = frozen;
      this.webState = frozen;
      if (this.activeAudioOrigin === AudioOrigin.Web) {
        this.syncWebSystemPlayback(frozen, false);
      }
    }
    if (showToast) {
      this.toast('已释放网页内核内存（歌单缓存已保留，点播时自动恢复）');
    }
  }

  private resumeWebPlayback(): void {
    this.webUserPausedUntil = 0;
    const coldRestart = !this.webPlayerMounted;
    if (coldRestart) {
      this.toast('正在按需唤醒网页引擎…');
    }
    this.systemPlayback?.prepare(this.webPlaybackSnapshot(this.latestWebState, PlayPhase.Loading));
    this.ensureWebEngineReady(() => {
      if (coldRestart && this.webQueueIndex >= 0) {
        this.webController?.playIndex(this.webQueueIndex);
      } else {
        this.webController?.play();
      }
    });
  }

  private ensureWebEngineReady(action: () => void): void {
    this.wakeWebEngineIfMounted();
    if (this.webPlayerMounted && this.webBridgeReady && this.webController) {
      action();
      return;
    }
    this.pendingWebReadyTasks.push(action);
    if (!this.webPlayerMounted) {
      // Mount ArkWeb silently in background (webPlayerVisible remains false!) so native UI stays uninterrupted.
      this.webPlayerMounted = true;
    }
  }

  private handleWebBridgeReady(): void {
    this.webBridgeReady = true;
    this.webEngineSleeping = false;
    if (this.webQuality !== 320) {
      this.webController?.setBitrate(this.webQuality);
    }
    this.webController?.listSheets();
    if (this.pendingWebReadyTasks.length > 0) {
      const tasks = this.pendingWebReadyTasks.slice();
      this.pendingWebReadyTasks = [];
      for (const task of tasks) {
        try {
          task();
        } catch (_) {
          // Ignore individual queued task failures.
        }
      }
    }
    this.scheduleWebPowerCheck();
  }

  private switchLibrarySourceMode(mode: number): void {
    if (this.librarySourceMode === mode) {
      if (mode === 1 && (this.webSheets.length === 0 || this.webPlayerMounted)) {
        this.refreshWebSheets(false);
      }
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.84) }, () => {
      this.librarySourceMode = mode;
    });
    if (mode === 1 && (this.webSheets.length === 0 || this.webPlayerMounted)) {
      this.refreshWebSheets(false);
    }
  }

  private refreshWebSheets(showToast: boolean = false): void {
    this.webSheetsLoading = this.webSheets.length === 0;
    this.ensureWebEngineReady(() => {
      this.webController?.listSheets();
      setTimeout(() => {
        this.webSheetsLoading = false;
        if (showToast && this.webSheets.length > 0) {
          this.toast('已同步 ' + this.webSheets.length + ' 个网页端歌单');
        }
        this.scheduleWebPowerCheck();
      }, 650);
    });
  }

  private handleWebSheets(sheets: WebSheetSummary[]): void {
    this.webSheets = sheets;
    this.webSheetsLoading = false;
    this.library.saveWebSheets(sheets).catch(() => {});
    this.scheduleWebPowerCheck();
  }

  private handleWebSheetDetail(detail: WebSheetDetailPayload): void {
    if (this.activeWebSheet && this.activeWebSheet.sheetIndex === detail.sheetIndex) {
      this.activeWebSheet = detail;
      if (this.morphingIsWebSheet && this.activePlaylist && this.activePlaylist.id === 'web:' + detail.sheetIndex) {
        this.playlistLoading = detail.loading;
        this.activePlaylist = {
          id: 'web:' + detail.sheetIndex,
          name: detail.name || this.activePlaylist.name,
          coverUrl: detail.cover || this.activePlaylist.coverUrl,
          creator: detail.creator || 'GD 网页端',
          description: detail.error || '',
          trackCount: detail.tracks.length,
          playCount: 0,
          updatedAt: Date.now(),
          songs: detail.tracks.map((item) => this.webQueueItemToSong(item))
        };
      }
    }
  }

  private openWebSheetDetail(sheet: WebSheetSummary, event?: ClickEvent): void {
    this.openWebSheetWithMorph(sheet, event);
  }

  private async reloadActiveWebSheet(): Promise<void> {
    const cur = this.activeWebSheet;
    if (!cur) {
      return;
    }
    this.activeWebSheet = {
      sheetIndex: cur.sheetIndex,
      id: cur.id,
      name: cur.name,
      cover: cur.cover,
      creator: cur.creator,
      loading: true,
      error: '',
      tracks: cur.tracks
    };
    // If this sheet has a NetEase playlist ID and the user is logged in, fetch fresh tracks with cookie
    // (supports both public & private playlists!) and sync straight into GD Web.
    if (cur.id && /^\d{4,16}$/.test(cur.id) && this.neteaseAccount) {
      try {
        const fresh = await this.netease.fetchPlaylist(cur.id, this.neteaseAccount.cookie, true);
        const payload = this.buildWebSheetImportPayload(fresh);
        this.ensureWebEngineReady(() => {
          this.webController?.importSheet(payload);
        });
        this.toast('已更新网页端歌单「' + fresh.name + '」（' + fresh.songs.length + ' 首）');
        return;
      } catch (_) {
        // Fall through to GD Web native ajaxPlayList force reload.
      }
    }
    this.ensureWebEngineReady(() => {
      this.webController?.loadSheet(cur.sheetIndex, true);
      this.toast('正在更新网页端歌单…');
    });
  }

  private buildWebSheetImportPayload(playlist: NeteasePlaylist): WebSheetImportPayload {
    const items: WebQueueItem[] = [];
    for (let i = 0; i < playlist.songs.length; i++) {
      const s = playlist.songs[i];
      items.push({
        index: i,
        trackId: s.source + ':' + s.id,
        title: s.title,
        artist: s.artist,
        album: s.album,
        cover: s.coverUrl ? resizeNeteaseCover(s.coverUrl, 300) : '',
        durationMs: 0,
        source: s.source
      });
    }
    return {
      id: playlist.id,
      name: playlist.name,
      cover: playlist.coverUrl ? resizeNeteaseCover(playlist.coverUrl, 300) : '',
      creator: playlist.creator || (this.neteaseAccount?.nickname ?? '网易云音乐'),
      uid: this.neteaseAccount?.uid || 'soundisle',
      uname: this.neteaseAccount?.nickname || '声屿导入',
      tracks: items
    };
  }

  private async refreshAllWebSheets(): Promise<void> {
    this.refreshWebSheets(false);
    const curSheets = this.webSheets.slice();
    let updatedCount = 0;
    this.toast('正在更新网页端歌单…');
    for (const s of curSheets) {
      if (!s.id || !/^\d{4,16}$/.test(s.id)) {
        continue;
      }
      if (this.neteaseAccount && s.loaded) {
        try {
          const fresh = await this.netease.fetchPlaylist(s.id, this.neteaseAccount.cookie, true);
          const payload = this.buildWebSheetImportPayload(fresh);
          this.ensureWebEngineReady(() => {
            this.webController?.importSheet(payload);
          });
          updatedCount++;
          continue;
        } catch (_) {
          // Fall back to GD Web reload below.
        }
      }
      if (s.loaded) {
        this.ensureWebEngineReady(() => {
          this.webController?.loadSheet(s.sheetIndex, true);
        });
        updatedCount++;
      }
    }
    this.toast(updatedCount > 0 ? ('已更新 ' + updatedCount + ' 个网页端歌单') : '已刷新网页端歌单列表');
  }

  private async loadAccountPlaylists(silent: boolean = false): Promise<void> {
    const account = this.neteaseAccount;
    if (!account || this.accountPlaylistsLoading) {
      return;
    }
    this.accountPlaylistsLoading = true;
    try {
      const list = await this.neteaseAuth.fetchAccountPlaylists(account);
      this.accountPlaylists = list;
      if (!silent) {
        this.toast('已获取账号下 ' + list.length + ' 个网易云歌单');
      }
    } catch (error) {
      if (!silent) {
        this.toast((error as Error).message || '读取网易云账号歌单失败，请稍后重试');
      }
    } finally {
      this.accountPlaylistsLoading = false;
    }
  }

  private async importPlaylistToWeb(rawInput: string, openAfter: boolean = false): Promise<void> {
    const key = rawInput.trim();
    if (!key || this.loadingWebPlaylistId === key) {
      return;
    }
    this.loadingWebPlaylistId = key;
    try {
      const cookie = this.neteaseAccount?.cookie ?? '';
      const playlist = await this.netease.fetchPlaylist(key, cookie, true);
      const payload = this.buildWebSheetImportPayload(playlist);
      this.ensureWebEngineReady(() => {
        this.webController?.importSheet(payload);
        if (openAfter) {
          setTimeout(() => {
            const matched = this.webSheets.find((s) => s.id === playlist.id);
            if (matched) {
              this.openWebSheetDetail(matched);
            }
          }, 320);
        }
      });
      this.toast('已导入网页端歌单「' + playlist.name + '」（' + playlist.songs.length + ' 首）');
    } catch (error) {
      this.toast((error as Error).message || '导入至网页端歌单失败。');
    } finally {
      if (this.loadingWebPlaylistId === key) {
        this.loadingWebPlaylistId = '';
      }
    }
  }

  private playSongsViaWebEngine(
    songs: Song[],
    targetIndex: number,
    queueName: string = '无感播放队列',
    openFullPlayer: boolean = false
  ): void {
    if (songs.length === 0) {
      return;
    }
    const safeIdx = Math.max(0, Math.min(targetIndex, songs.length - 1));
    const clicked = songs[safeIdx];
    const items: WebQueueItem[] = [];
    for (let i = 0; i < songs.length; i++) {
      const s = songs[i];
      const rawCover = s.coverUrl || this.thumbnails.get(songKey(s)) || '';
      items.push({
        index: i,
        trackId: (s.source && s.source !== 'gdweb' ? s.source : 'netease') + ':' + s.id,
        title: s.title,
        artist: s.artist || '未知歌手',
        album: s.album || '',
        cover: rawCover ? resizeNeteaseCover(rawCover, 500) : '',
        durationMs: 0,
        source: s.source && s.source !== 'gdweb' ? s.source : 'netease',
        picId: s.coverId || '',
        lyricId: s.lyricId || ''
      });
    }
    this.webUserPausedUntil = 0;
    this.webDailyAppended = false;
    this.webSwitchGraceUntil = Date.now() + 6000;
    this.activeAudioOrigin = AudioOrigin.Web;
    this.pauseNativeForWeb();
    this.current = clicked;
    this.queue = songs.slice();
    this.queueIndex = safeIdx;
    const clickedCover = clicked.coverUrl || this.thumbnails.get(songKey(clicked)) || '';
    this.cover = clickedCover ? resizeNeteaseCover(clickedCover, 600) : '';
    this.webQueue = items;
    this.webQueueIndex = safeIdx;
    this.webQueueName = queueName || '无感播放队列';

    const optimistic: WebPlaybackState = {
      trackId: items[safeIdx].trackId,
      title: clicked.title,
      artist: clicked.artist || '未知歌手',
      album: clicked.album || '',
      cover: items[safeIdx].cover,
      lyric: '',
      lyricChanged: true,
      playing: false,
      buffering: true,
      ended: false,
      currentTimeMs: 0,
      durationMs: 0,
      bufferedTimeMs: 0,
      hasAudio: true,
      hasPrev: items.length > 1,
      hasNext: true,
      prevId: items.length > 1 ? items[(safeIdx - 1 + items.length) % items.length].trackId : '',
      nextId: items.length > 1 ? items[(safeIdx + 1) % items.length].trackId : 'auto:recommend',
      pageUrl: this.latestWebState.pageUrl,
      audioUrl: '',
      loopMode: this.latestWebState.loopMode,
      bitrate: this.webQuality,
      actualBitrate: 0,
      queueChanged: false,
      queue: items,
      queueIndex: safeIdx,
      queueName: this.webQueueName
    };
    this.latestWebState = optimistic;
    this.webState = optimistic;
    this.webLyrics = [];
    this.webLyricIndex = -1;
    this.webParsedLyricRaw = '';
    this.webDisplayElapsedMs = 0;
    this.webProgressPermille = 0;
    this.webAnchorMs = 0;
    this.webAnchorWall = Date.now();
    this.store();
    this.systemPlayback?.prepare(this.webPlaybackSnapshot(optimistic, PlayPhase.Loading));

    this.ensureWebEngineReady(() => {
      this.webController?.playCustomQueue(items, safeIdx, this.webQueueName);
    });
    if (openFullPlayer) {
      this.openPlayer();
    }
  }

  private toggleWebPrimaryEngine(showToast: boolean = true): void {
    this.webPrimaryEngine = !this.webPrimaryEngine;
    if (this.webPrimaryEngine) {
      this.searchEngineMode = 1;
    }
    this.store(showToast
      ? (this.webPrimaryEngine
        ? '已开启无感网页听歌：全站歌曲自动走后台多音源引擎，无需打开网页'
        : '已切换为 API 直连模式（零 WebView 占用，失败时仍自动无感兜底）')
      : '');
    this.scheduleWebPowerCheck();
  }

  private openNativeMultiSourceSearch(query: string): void {
    const clean = query.trim();
    this.closeDetailSheet();
    if (this.playerProgress > 0.02) {
      this.playerProgress = 0;
      this.lyricSwipeProgress = 0;
    }
    if (clean) {
      this.startSearch(clean);
    } else {
      this.goToTab(Tab.Search);
    }
  }

  private playWebSheetTrack(sheetIndex: number, trackIndex: number, openFullPlayer: boolean = false): void {
    this.webUserPausedUntil = 0;
    this.webDailyAppended = false;
    this.webSwitchGraceUntil = Date.now() + 4500;
    this.activeAudioOrigin = AudioOrigin.Web;
    this.fmActive = false;
    this.pauseNativeForWeb();
    // Optimistically mirror the entire selected Web playlist / search result list into webQueue immediately.
    if (sheetIndex === 0 && this.webSearchResults.length > 0) {
      this.webQueue = this.webSearchResults.slice();
      this.webQueueIndex = Math.max(0, Math.min(trackIndex, this.webSearchResults.length - 1));
      this.webQueueName = '网页搜索结果';
    } else if (this.activeWebSheet && this.activeWebSheet.sheetIndex === sheetIndex && this.activeWebSheet.tracks.length > 0) {
      this.webQueue = this.activeWebSheet.tracks.slice();
      this.webQueueIndex = Math.max(0, Math.min(trackIndex, this.activeWebSheet.tracks.length - 1));
      this.webQueueName = this.activeWebSheet.name;
    }
    this.ensureWebEngineReady(() => {
      this.systemPlayback?.prepare(this.webPlaybackSnapshot(this.latestWebState, PlayPhase.Loading));
      this.webController?.playSheetTrack(sheetIndex, trackIndex);
    });
    if (openFullPlayer && this.hasMiniPlayer()) {
      this.openPlayer();
    }
  }

  private webSheetPairs(): WebSheetSummary[][] {
    const pairs: WebSheetSummary[][] = [];
    for (let i = 0; i < this.webSheets.length; i += 2) {
      if (i + 1 < this.webSheets.length) {
        pairs.push([this.webSheets[i], this.webSheets[i + 1]]);
      } else {
        pairs.push([this.webSheets[i]]);
      }
    }
    return pairs;
  }

  private switchSearchEngineMode(mode: number): void {
    if (this.searchEngineMode === mode) {
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.84) }, () => {
      this.searchEngineMode = mode;
    });
    if (mode === 1) {
      // Pre-warm background ArkWeb engine silently when switching to Web Search!
      this.ensureWebEngineReady(() => {});
      if (this.activeQuery) {
        this.executeWebSearch(this.activeQuery, false);
      }
    } else if (this.activeQuery) {
      this.search(this.activeQuery, false);
    }
  }

  private changeWebSearchSource(src: string): void {
    if (this.webSearchSource === src) {
      return;
    }
    this.webSearchSource = src;
    if (src !== 'netease' && this.webSearchType === 'playlist') {
      this.webSearchType = 'track';
    }
    if (this.activeQuery && this.searchEngineMode === 1) {
      this.executeWebSearch(this.activeQuery, false);
    }
  }

  private changeWebSearchType(nextType: string): void {
    if (this.webSearchType === nextType) {
      return;
    }
    this.webSearchType = nextType;
    if (this.activeQuery && this.searchEngineMode === 1) {
      this.executeWebSearch(this.activeQuery, false);
    }
  }

  private executeWebSearch(query: string, loadMore: boolean): void {
    const clean = query.trim();
    if (!clean) {
      return;
    }
    const reqId = ++this.webSearchReqId;
    this.activeQuery = clean;
    this.webSearching = true;
    this.webSearchError = '';
    if (!loadMore) {
      this.webSearchResults = [];
      this.webSearchHasMore = false;
    }
    this.ensureWebEngineReady(() => {
      if (reqId !== this.webSearchReqId) {
        return;
      }
      if (loadMore) {
        this.webController?.searchWebMore(reqId);
      } else {
        this.webController?.searchWeb(reqId, clean, this.webSearchSource, this.webSearchType);
      }
    });
  }

  private handleWebSearchResult(payload: WebSearchPayload): void {
    if (payload.reqId !== this.webSearchReqId) {
      return;
    }
    this.webSearching = payload.loading;
    this.webSearchResults = payload.items;
    this.webSearchHasMore = payload.hasMore;
    this.webSearchError = payload.error;
  }

  private closeInAppGdWeb(): void {
    this.clearWebPowerTimers();
    this.stopWebUiTicker();
    this.webController?.stop();
    this.webController = undefined;
    this.webPlayerVisible = false;
    this.webPlayerMounted = false;
    this.webBridgeReady = false;
    this.webEngineSleeping = false;
    this.pendingWebReadyTasks = [];
    const wasWebActive = this.activeAudioOrigin === AudioOrigin.Web;
    this.latestWebState = emptyWebPlaybackState();
    this.webState = this.latestWebState;
    this.webQueue = [];
    this.webQueueIndex = -1;
    this.activeWebSheet = undefined;
    this.webSearchResults = [];
    this.webSearching = false;
    this.webSearchHasMore = false;
    this.webLyrics = [];
    this.webLyricIndex = -1;
    this.webParsedLyricRaw = '';
    this.webDisplayElapsedMs = 0;
    this.webProgressPermille = 0;
    this.lastWebMetaSig = '';
    if (wasWebActive) {
      this.activeAudioOrigin = AudioOrigin.Native;
      if (this.playerProgress > 0.02 && !this.current) {
        this.playerProgress = 0;
        this.lyricSwipeProgress = 0;
      }
      this.systemPlayback?.update(this.webPlaybackSnapshot(this.latestWebState, PlayPhase.Idle), false);
    }
    this.toast('已停止网页播放并释放内存');
  }

  private async openGdWeb(targetUrl: string = GD_WEB): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const want: Want = {
      uri: targetUrl || GD_WEB,
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable']
    };
    try {
      await context.startAbility(want);
    } catch (_) {
      this.toast('请在浏览器中打开 music.gdstudio.org');
    }
  }

  private pauseWebForNative(): void {
    if (this.webPlayerMounted && (this.latestWebState.playing || this.latestWebState.buffering)) {
      this.webController?.pause();
    }
  }

  private pauseNativeForWeb(): void {
    if (this.phase === PlayPhase.Playing) {
      this.player.pause().catch(() => {});
    } else if (this.phase === PlayPhase.Loading) {
      this.playRequest++;
      this.player.clear();
      this.phase = PlayPhase.Paused;
    }
  }

  private webPlaybackSnapshot(state: WebPlaybackState, overridePhase?: PlayPhase): PlaybackSnapshot {
    const trackTitle = state.title || 'GD 音乐台网页版';
    const trackArtist = state.artist || 'GD 音乐台';
    const assetKey = state.trackId || (trackTitle + ':' + trackArtist).slice(0, 80);
    const song: Song = {
      id: assetKey,
      title: trackTitle,
      artist: trackArtist,
      album: state.album || '网页听歌',
      source: 'gdweb',
      coverId: '',
      lyricId: '',
      coverUrl: state.cover
    };
    const resolvedPhase = overridePhase !== undefined
      ? overridePhase
      : (state.playing
        ? PlayPhase.Playing
        : (state.buffering ? PlayPhase.Loading : (state.hasAudio ? PlayPhase.Paused : PlayPhase.Idle)));
    const webMode = this.webLoopModeToPlayMode(state.loopMode);
    const formattedLyric = this.webLyrics.length > 0 ? toLrc(this.webLyrics) : state.lyric;
    return {
      song: song,
      phase: resolvedPhase,
      elapsed: state.currentTimeMs,
      duration: state.durationMs,
      bufferedTime: state.bufferedTimeMs,
      cover: state.cover,
      lyric: formattedLyric,
      previousId: state.hasPrev ? (state.prevId || 'gdweb:prev') : '',
      nextId: state.hasNext ? (state.nextId || 'gdweb:next') : '',
      loopMode: this.toAvLoopMode(webMode),
      isFavorite: this.isCurrentWebSongFavorite()
    };
  }

  private syncWebSystemPlayback(state: WebPlaybackState, forcePrepare: boolean = false): void {
    const metaSig = state.trackId + '|' + state.title + '|' + state.artist + '|' + state.album + '|' + state.cover +
      '|' + state.lyric.length + '|' + state.durationMs + '|' + state.prevId + '|' + state.nextId + '|' +
      (state.hasPrev ? '1' : '0') + '|' + (state.hasNext ? '1' : '0');
    const metaChanged = metaSig !== this.lastWebMetaSig;
    this.lastWebMetaSig = metaSig;
    const snapshot = this.webPlaybackSnapshot(state);
    if (forcePrepare && (state.playing || state.buffering)) {
      this.systemPlayback?.prepare(snapshot);
    } else {
      this.systemPlayback?.update(snapshot, metaChanged);
    }
  }

  private handleWebPlaybackState(incoming: WebPlaybackState): void {
    const prev = this.latestWebState;
    if (incoming.ended && this.sleepMinutes === -1) {
      this.clearSleepTimer();
      this.webController?.sleepStopNow();
      this.toast('本首已播完，定时关闭生效');
    } else if (incoming.ended) {
      this.webSwitchGraceUntil = Date.now() + 4500;
    } else if (incoming.buffering) {
      this.webSwitchGraceUntil = Math.max(this.webSwitchGraceUntil, Date.now() + 8000);
    }

    const mergedLyric = incoming.lyricChanged ? incoming.lyric : prev.lyric;
    const merged: WebPlaybackState = {
      trackId: incoming.trackId,
      title: incoming.title,
      artist: incoming.artist,
      album: incoming.album,
      cover: incoming.cover,
      lyric: mergedLyric,
      lyricChanged: incoming.lyricChanged,
      playing: incoming.playing,
      buffering: incoming.buffering,
      ended: incoming.ended,
      currentTimeMs: incoming.currentTimeMs,
      durationMs: incoming.durationMs,
      bufferedTimeMs: incoming.bufferedTimeMs,
      hasAudio: incoming.hasAudio,
      hasPrev: incoming.hasPrev,
      hasNext: incoming.hasNext,
      prevId: incoming.prevId,
      nextId: incoming.nextId,
      pageUrl: incoming.pageUrl,
      audioUrl: incoming.audioUrl || prev.audioUrl,
      loopMode: incoming.loopMode,
      bitrate: incoming.bitrate,
      actualBitrate: incoming.actualBitrate > 0 ? incoming.actualBitrate : prev.actualBitrate,
      queueChanged: incoming.queueChanged,
      queue: incoming.queueChanged ? incoming.queue : prev.queue,
      queueIndex: incoming.queueIndex >= 0 ? incoming.queueIndex : prev.queueIndex,
      queueName: incoming.queueName || prev.queueName
    };
    if (incoming.bitrate > 0 && incoming.bitrate !== this.webQuality) {
      this.webQuality = incoming.bitrate;
    }
    const wasActive = prev.playing || prev.buffering;
    this.latestWebState = merged;
    this.webAnchorMs = merged.currentTimeMs;
    this.webAnchorWall = Date.now();
    this.webDisplayElapsedMs = merged.currentTimeMs;
    this.webProgressPermille = merged.durationMs > 0
      ? Math.min(1000, Math.max(0, Math.round((merged.currentTimeMs * 1000) / merged.durationMs)))
      : 0;

    if (merged.queueChanged) {
      this.webQueue = merged.queue;
    }
    if (merged.queueIndex >= 0) {
      this.webQueueIndex = merged.queueIndex;
    }
    if (merged.queueName) {
      this.webQueueName = merged.queueName;
    }
    if (mergedLyric !== this.webParsedLyricRaw) {
      this.webParsedLyricRaw = mergedLyric;
      this.webLyrics = mergedLyric ? parseLyrics(mergedLyric, '') : [];
      this.webLyricIndex = -1;
    }
    this.refreshWebLyricIndex(false);

    if (this.appForeground) {
      this.webState = merged;
    }
    if (merged.playing || merged.buffering) {
      this.wakeWebEngineIfMounted();
      const takingOver = this.activeAudioOrigin !== AudioOrigin.Web || !wasActive;
      this.activeAudioOrigin = AudioOrigin.Web;
      this.fmActive = false;
      this.pauseNativeForWeb();
      this.syncWebSystemPlayback(merged, takingOver);
      this.maybeAutoContinueWebQueue();
    } else if (this.activeAudioOrigin === AudioOrigin.Web) {
      this.syncWebSystemPlayback(merged, false);
      this.scheduleWebPowerCheck();
    } else {
      this.scheduleWebPowerCheck();
    }
    this.syncWebUiTicker();
  }

  private handleWebNativeAudioState(playing: boolean): void {
    const prev = this.latestWebState;
    const liveMs = this.liveWebElapsedMs();
    const userPausedNow = !playing && Date.now() < this.webUserPausedUntil;
    // Preserve BUFFERING across automatic end-of-track transitions so HarmonyOS Live View does not briefly dismiss!
    const nearTrackEnd = !playing && !userPausedNow && prev.playing && prev.durationMs > 0 && liveMs >= prev.durationMs - 3000;
    const insideSwitchWindow = !playing && !userPausedNow && (Date.now() < this.webSwitchGraceUntil || nearTrackEnd);
    if (nearTrackEnd && this.sleepMinutes !== -1) {
      this.webSwitchGraceUntil = Date.now() + 4500;
    }
    const nextBuffering = playing || userPausedNow ? false : (insideSwitchWindow ? true : prev.buffering);
    const nextState: WebPlaybackState = {
      trackId: prev.trackId,
      title: prev.title,
      artist: prev.artist,
      album: prev.album,
      cover: prev.cover,
      lyric: prev.lyric,
      lyricChanged: false,
      playing: playing,
      buffering: nextBuffering,
      ended: false,
      currentTimeMs: liveMs,
      durationMs: prev.durationMs,
      bufferedTimeMs: prev.bufferedTimeMs,
      hasAudio: prev.hasAudio || playing,
      hasPrev: prev.hasPrev,
      hasNext: prev.hasNext,
      prevId: prev.prevId,
      nextId: prev.nextId,
      pageUrl: prev.pageUrl,
      audioUrl: prev.audioUrl,
      loopMode: prev.loopMode,
      bitrate: prev.bitrate,
      actualBitrate: prev.actualBitrate,
      queueChanged: false,
      queue: prev.queue,
      queueIndex: prev.queueIndex,
      queueName: prev.queueName
    };
    const wasPlaying = prev.playing;
    this.latestWebState = nextState;
    this.webAnchorMs = liveMs;
    this.webAnchorWall = Date.now();
    if (this.appForeground) {
      this.webState = nextState;
    }
    if (playing) {
      this.wakeWebEngineIfMounted();
      this.activeAudioOrigin = AudioOrigin.Web;
      this.fmActive = false;
      this.pauseNativeForWeb();
      this.syncWebSystemPlayback(nextState, !wasPlaying);
    } else if (this.activeAudioOrigin === AudioOrigin.Web) {
      this.syncWebSystemPlayback(nextState, false);
      this.scheduleWebPowerCheck();
    } else {
      this.scheduleWebPowerCheck();
    }
    this.syncWebUiTicker();
  }

  private pauseWebPlaybackNow(): void {
    this.webSwitchGraceUntil = 0;
    this.webUserPausedUntil = Date.now() + 1800;
    const prev = this.latestWebState;
    const liveMs = this.liveWebElapsedMs();
    const pausedState: WebPlaybackState = {
      trackId: prev.trackId,
      title: prev.title,
      artist: prev.artist,
      album: prev.album,
      cover: prev.cover,
      lyric: prev.lyric,
      lyricChanged: false,
      playing: false,
      buffering: false,
      ended: false,
      currentTimeMs: liveMs,
      durationMs: prev.durationMs,
      bufferedTimeMs: prev.bufferedTimeMs,
      hasAudio: prev.hasAudio || prev.title.length > 0,
      hasPrev: prev.hasPrev,
      hasNext: prev.hasNext,
      prevId: prev.prevId,
      nextId: prev.nextId,
      pageUrl: prev.pageUrl,
      audioUrl: prev.audioUrl,
      loopMode: prev.loopMode,
      bitrate: prev.bitrate,
      actualBitrate: prev.actualBitrate,
      queueChanged: false,
      queue: prev.queue,
      queueIndex: prev.queueIndex,
      queueName: prev.queueName
    };
    this.latestWebState = pausedState;
    this.webAnchorMs = liveMs;
    this.webAnchorWall = Date.now();
    this.webDisplayElapsedMs = liveMs;
    if (this.appForeground) {
      this.webState = pausedState;
    }
    this.syncWebUiTicker();
    this.syncWebSystemPlayback(pausedState, false);
    this.webController?.pause();
    this.scheduleWebPowerCheck();
  }

  private handleSystemPlay(): void {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.isWebActiveMode()) {
      this.resumeWebPlayback();
      return;
    }
    this.resumePlayback();
  }

  private handleSystemPause(): void {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.isWebActiveMode()) {
      this.pauseWebPlaybackNow();
      return;
    }
    this.pausePlayback();
  }

  private handleSystemStop(): void {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.isWebActiveMode()) {
      this.webSwitchGraceUntil = 0;
      this.webUserPausedUntil = Date.now() + 1800;
      this.webController?.stop();
      this.scheduleWebPowerCheck();
      return;
    }
    this.stopPlayback();
  }

  private handleSystemPrevious(): void {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.isWebActiveMode()) {
      this.webUserPausedUntil = 0;
      this.webSwitchGraceUntil = Date.now() + 4500;
      this.systemPlayback?.prepare(this.webPlaybackSnapshot(this.latestWebState, PlayPhase.Loading));
      const prevIdx = this.webQueue.length > 0
        ? (this.webQueueIndex - 1 + this.webQueue.length) % this.webQueue.length
        : 0;
      const coldRestart = !this.webPlayerMounted;
      this.ensureWebEngineReady(() => {
        if (coldRestart && this.webQueue.length > 0) {
          this.webController?.playIndex(prevIdx);
        } else {
          this.webController?.previous();
        }
      });
      return;
    }
    this.step(-1);
  }

  private handleSystemNext(): void {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.isWebActiveMode()) {
      this.webUserPausedUntil = 0;
      this.webSwitchGraceUntil = Date.now() + 4500;
      this.systemPlayback?.prepare(this.webPlaybackSnapshot(this.latestWebState, PlayPhase.Loading));
      const nextIdx = this.webQueue.length > 0
        ? (this.webQueueIndex + 1) % this.webQueue.length
        : 0;
      const coldRestart = !this.webPlayerMounted;
      this.ensureWebEngineReady(() => {
        if (coldRestart && this.webQueue.length > 0) {
          this.webController?.playIndex(nextIdx);
        } else {
          this.webController?.next();
        }
      });
      return;
    }
    this.step(1);
  }

  private handleSystemSeek(position: number): void {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.webPlayerMounted) {
      const prev = this.latestWebState;
      const clampedMs = prev.durationMs > 0
        ? Math.max(0, Math.min(Math.round(position), prev.durationMs))
        : Math.max(0, Math.round(position));
      const updated: WebPlaybackState = {
        trackId: prev.trackId,
        title: prev.title,
        artist: prev.artist,
        album: prev.album,
        cover: prev.cover,
        lyric: prev.lyric,
        lyricChanged: false,
        playing: prev.playing,
        buffering: prev.buffering,
        ended: false,
        currentTimeMs: clampedMs,
        durationMs: prev.durationMs,
        bufferedTimeMs: prev.bufferedTimeMs,
        hasAudio: prev.hasAudio,
        hasPrev: prev.hasPrev,
        hasNext: prev.hasNext,
        prevId: prev.prevId,
        nextId: prev.nextId,
        pageUrl: prev.pageUrl,
        audioUrl: prev.audioUrl,
        loopMode: prev.loopMode,
        bitrate: prev.bitrate,
        actualBitrate: prev.actualBitrate,
        queueChanged: false,
        queue: prev.queue,
        queueIndex: prev.queueIndex,
        queueName: prev.queueName
      };
      this.latestWebState = updated;
      this.webAnchorMs = clampedMs;
      this.webAnchorWall = Date.now();
      this.webDisplayElapsedMs = clampedMs;
      this.webProgressPermille = prev.durationMs > 0
        ? Math.min(1000, Math.max(0, Math.round((clampedMs * 1000) / prev.durationMs)))
        : 0;
      if (this.appForeground) {
        this.webState = updated;
      }
      this.systemPlayback?.update(this.webPlaybackSnapshot(updated), false);
      this.webController?.seek(clampedMs);
      return;
    }
    this.seek(position);
  }

  private handleSystemSetLoopMode(mode: avSession.LoopMode): void {
    const currentAvMode = this.toAvLoopMode(this.activePlayMode());
    if (mode === currentAvMode) {
      // Standard HarmonyOS Live View sends current loopMode when user clicks bottom-left button -> cycle!
      this.cyclePlayMode();
    } else {
      // Controller explicitly requested a specific loopMode -> adopt it!
      this.applyPlayMode(this.fromAvLoopMode(mode), false);
    }
  }

  private handleSystemSetTargetLoopMode(mode: avSession.LoopMode): void {
    this.applyPlayMode(this.fromAvLoopMode(mode), false);
  }

  private handleSystemToggleFavorite(_assetId: string): void {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.webPlayerMounted) {
      this.toggleCurrentWebSongFavorite();
      return;
    }
    if (this.current) {
      this.favorite(this.current);
    }
  }

  private rebuildCloudLikeLookups(ids: string[], songs: Song[]): void {
    const nextIds = new Set<string>(ids);
    const nextMetas = new Set<string>();
    for (const s of songs) {
      if (s.source === 'netease' && s.id) {
        nextIds.add(s.id);
      }
      const mk = normalizeSongMetaKey(s.title, s.artist);
      if (mk) {
        nextMetas.add(mk);
      }
    }
    this.cloudLikeIdSet = nextIds;
    this.cloudLikeMetaSet = nextMetas;
    this.cloudLikeVersion++;
  }

  private syncActiveSystemFavoriteState(): void {
    if (this.activeAudioOrigin === AudioOrigin.Web && this.webPlayerMounted) {
      const snap = this.buildCurrentActiveSnapshot();
      if (snap) {
        this.systemPlayback?.update(snap, false);
      }
    } else if (this.current) {
      this.updateSystemPlayback(false);
    }
  }

  private async handleNeteaseLoginSuccess(account: NeteaseAccount): Promise<void> {
    this.loginSheetOpen = false;
    this.neteaseAccount = account;
    this.importMode = ImportMode.Account;
    this.cloudLikePlaylistName = account.likePlaylistName || '我喜欢的音乐';
    this.cloudLikePlaylistCover = account.likePlaylistCover || '';
    this.store();
    this.toast('已登录网易云账号：' + account.nickname);
    this.loadAccountPlaylists(true);
    await this.syncNeteaseLikedPlaylist(true);
    const pending = this.pendingLikeAfterLogin;
    this.pendingLikeAfterLogin = undefined;
    if (pending && !this.isFavorite(pending)) {
      this.favorite(pending);
    }
  }

  private logoutNeteaseAccount(): void {
    this.neteaseAccount = undefined;
    this.accountPlaylists = [];
    this.saved = [];
    this.cloudLikeIdSet = new Set();
    this.cloudLikeMetaSet = new Set();
    this.cloudLikeTotalCount = 0;
    this.cloudLikePlaylistName = '我喜欢的音乐';
    this.cloudLikePlaylistCover = '';
    this.lastCloudLikeSyncAt = 0;
    this.cloudLikeVersion++;
    this.store('已退出网易云账号');
    this.syncActiveSystemFavoriteState();
  }

  private async syncNeteaseLikedPlaylist(silent: boolean = false): Promise<void> {
    const account = this.neteaseAccount;
    if (!account || this.cloudLikeSyncing) {
      return;
    }
    this.cloudLikeSyncing = true;
    try {
      const res = await this.neteaseAuth.syncCloudLikedPlaylist(account, this.netease);
      if (res.authExpired) {
        this.logoutNeteaseAccount();
        this.toast('网易云登录已失效，请重新登录以同步「我喜欢的音乐」');
        return;
      }
      this.lastCloudLikeSyncAt = Date.now();
      this.saved = res.songs;
      this.cloudLikePlaylistName = res.playlistName;
      this.cloudLikePlaylistCover = res.playlistCover;
      this.cloudLikeTotalCount = res.totalCount;
      this.rebuildCloudLikeLookups(res.likeIds, res.songs);
      this.syncActiveSystemFavoriteState();
      if (!silent) {
        this.toast('已同步网易云「' + res.playlistName + '」（' + res.totalCount + ' 首）');
      }
    } catch (error) {
      if (!silent) {
        this.toast((error as Error).message || '同步网易云喜欢歌单失败，请稍后重试');
      }
    } finally {
      this.cloudLikeSyncing = false;
    }
  }

  private async refreshNeteaseLikeIdsSilently(): Promise<void> {
    const account = this.neteaseAccount;
    if (!account) {
      return;
    }
    try {
      const res = await this.neteaseAuth.fetchLikeIds(account);
      if (res.authExpired) {
        return;
      }
      this.lastCloudLikeSyncAt = Date.now();
      const prevSize = this.cloudLikeIdSet.size;
      this.rebuildCloudLikeLookups(res.ids, this.saved);
      if (res.ids.length > 0) {
        this.cloudLikeTotalCount = Math.max(res.ids.length, this.saved.length);
      }
      this.syncActiveSystemFavoriteState();
      // If the user liked/unliked songs in the official NetEase app, refresh the playlist tracks too!
      if (res.ids.length !== prevSize && !this.cloudLikeSyncing) {
        this.syncNeteaseLikedPlaylist(true);
      }
    } catch (_) {
      // Ignore silent background check errors.
    }
  }

  private favorite(song: Song): void {
    const account = this.neteaseAccount;
    if (!account) {
      this.pendingLikeAfterLogin = song;
      this.loginSheetOpen = true;
      this.toast('请先登录网易云账号，红心将直接同步至网易云「我喜欢的音乐」');
      return;
    }
    const currentlyLiked = this.isFavorite(song);
    const targetLike = !currentlyLiked;
    const key = songKey(song);
    const metaKey = normalizeSongMetaKey(song.title, song.artist);
    const prevSaved = this.saved.slice();
    const prevIds = new Set<string>(this.cloudLikeIdSet);
    const prevMetas = new Set<string>(this.cloudLikeMetaSet);
    const prevTotal = this.cloudLikeTotalCount;

    // Optimistic UI update so heart state & Live View flip instantly with zero lag.
    if (targetLike) {
      if (song.source === 'netease' && song.id) {
        this.cloudLikeIdSet.add(song.id);
      }
      if (metaKey) {
        this.cloudLikeMetaSet.add(metaKey);
      }
      if (!this.saved.some((item) => songKey(item) === key)) {
        this.saved = [song, ...this.saved];
      }
      this.cloudLikeTotalCount = Math.max(this.saved.length, prevTotal + 1);
    } else {
      if (song.source === 'netease' && song.id) {
        this.cloudLikeIdSet.delete(song.id);
      }
      if (metaKey) {
        this.cloudLikeMetaSet.delete(metaKey);
      }
      this.saved = this.saved.filter((item) => {
        if (songKey(item) === key) {
          return false;
        }
        if (metaKey && normalizeSongMetaKey(item.title, item.artist) === metaKey) {
          return false;
        }
        return true;
      });
      this.cloudLikeTotalCount = Math.max(0, prevTotal - 1);
    }
    this.cloudLikeVersion++;
    this.syncActiveSystemFavoriteState();

    this.neteaseAuth.setCloudSongLike(account, song, targetLike, this.netease).then((res) => {
      if (res.ok) {
        if (res.neteaseId) {
          if (targetLike) {
            this.cloudLikeIdSet.add(res.neteaseId);
          } else {
            this.cloudLikeIdSet.delete(res.neteaseId);
          }
          this.cloudLikeVersion++;
        }
        this.toast(res.message);
        this.syncActiveSystemFavoriteState();
        // Refresh full cloud playlist quietly so exact track order & cover match NetEase 100%.
        setTimeout(() => {
          this.syncNeteaseLikedPlaylist(true);
        }, 1100);
      } else {
        // Revert optimistic update on failure.
        this.saved = prevSaved;
        this.cloudLikeIdSet = prevIds;
        this.cloudLikeMetaSet = prevMetas;
        this.cloudLikeTotalCount = prevTotal;
        this.cloudLikeVersion++;
        this.syncActiveSystemFavoriteState();
        this.toast(res.message);
        if (res.authExpired) {
          this.logoutNeteaseAccount();
          this.pendingLikeAfterLogin = song;
          this.loginSheetOpen = true;
        }
      }
    }).catch((err: Error) => {
      this.saved = prevSaved;
      this.cloudLikeIdSet = prevIds;
      this.cloudLikeMetaSet = prevMetas;
      this.cloudLikeTotalCount = prevTotal;
      this.cloudLikeVersion++;
      this.syncActiveSystemFavoriteState();
      this.toast(err.message || '同步至网易云喜欢歌单失败，请检查网络。');
    });
  }

  private isFavorite(song: Song): boolean {
    if (this.cloudLikeVersion < 0) {
      return false;
    }
    if (song.source === 'netease' && song.id && this.cloudLikeIdSet.has(song.id)) {
      return true;
    }
    const key = songKey(song);
    if (this.saved.some((item) => songKey(item) === key)) {
      return true;
    }
    const metaKey = normalizeSongMetaKey(song.title, song.artist);
    if (metaKey && this.cloudLikeMetaSet.has(metaKey)) {
      return true;
    }
    return false;
  }

  private isCurrentSong(song: Song): boolean {
    return this.current !== undefined && songKey(this.current) === songKey(song);
  }

  private changeSource(source: string): void {
    if (this.source === source) {
      return;
    }
    this.source = source;
    this.store();
    if (this.activeQuery) {
      this.search(this.activeQuery, false);
    }
  }

  private recordSearchHistory(query: string): void {
    const clean = query.trim();
    if (!clean) {
      return;
    }
    const next = [clean, ...this.searchHistory.filter((item) => item !== clean)].slice(0, 16);
    this.searchHistory = next;
    this.store();
  }

  private removeSearchHistoryItem(target: string): void {
    this.searchHistory = this.searchHistory.filter((item) => item !== target);
    this.store();
  }

  private clearSearchHistory(): void {
    if (this.searchHistory.length === 0) {
      return;
    }
    this.searchHistory = [];
    this.store('已清空搜索记录');
  }

  private startSearch(value: string, preferredPlatform: string = ''): void {
    const query = value.trim();
    if (!query) {
      this.toast('请输入歌曲、歌手或专辑名。');
      return;
    }
    if (preferredPlatform) {
      this.lxSearchPlatform = preferredPlatform;
    }
    this.recordSearchHistory(query);
    this.goToTab(Tab.Search);
    this.keyword = query;
    this.searchResultTab = SearchResultTab.Composite;
    this.tabScrollOffsets[Tab.Search] = 0;
    this.searchScrollProgress = 0;
    this.topHeaderBlur = 0;
    this.getUIContext().getFocusController().clearFocus();
    this.runCompositeSearch(query);
  }

  private switchSearchResultTab(nextTab: SearchResultTab): void {
    if (this.searchResultTab === nextTab) {
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.84) }, () => {
      this.searchResultTab = nextTab;
    });
    try {
      this.searchScroller.scrollEdge(Edge.Top);
    } catch (_) {
      // Ignore if list not attached.
    }
  }

  private async runCompositeSearch(query: string): Promise<void> {
    const req = ++this.searchCompositeReq;
    const isQq = this.lxSearchPlatform === 'tx';
    this.activeQuery = query;
    this.searchCompositeLoading = true;
    this.searchArtists = [];
    this.searchArtistsPage = 0;
    this.searchArtistsHasMore = false;
    this.searchTopArtistLatestAlbums = [];
    this.searchAlbums = [];
    this.searchAlbumsPage = 0;
    this.searchAlbumsHasMore = false;
    this.searchPlaylists = [];
    this.searchPlaylistsPage = 0;
    this.searchPlaylistsHasMore = false;

    // 1. Kick off primary official Songs search (works across all 5 platforms)
    const songsTask = this.search(query, false);

    // 2. Parallel official Artists + Albums + Playlists search (QQ Music when platform='tx', NetEase otherwise)
    const artistsTask = (isQq
      ? this.qqMusic.searchArtists(query, 1, 15)
      : this.netease.searchArtists(query, 1, 15)).catch((): SearchArtistItem[] => []);
    const albumsTask = (isQq
      ? this.qqMusic.searchAlbums(query, 1, 15)
      : this.netease.searchAlbums(query, 1, 15)).catch((): SearchAlbumItem[] => []);
    const playlistsTask = (isQq
      ? this.qqMusic.searchPlaylists(query, 1, 15)
      : this.netease.searchPlaylists(query, 1, 15)).catch((): NeteasePlaylistSummary[] => []);

    await songsTask;
    const artists = await artistsTask;
    const albums = await albumsTask;
    const playlists = await playlistsTask;
    if (req !== this.searchCompositeReq) {
      return;
    }

    let resolvedArtists: SearchArtistItem[] = artists;
    // If searching a song name (e.g. "自由的你") yields no direct artist match, infer lead artist from top song!
    if (resolvedArtists.length === 0 && this.results.length > 0) {
      const leadName = this.results[0].artist.split('/')[0].trim();
      if (leadName && leadName !== '未知歌手') {
        try {
          const inferred = isQq
            ? await this.qqMusic.searchArtists(leadName, 1, 5)
            : await this.netease.searchArtists(leadName, 1, 5);
          if (req !== this.searchCompositeReq) {
            return;
          }
          if (inferred.length > 0) {
            resolvedArtists = inferred;
          }
        } catch (_) {
          // Ignore inferred artist failure.
        }
      }
    }

    this.searchArtists = resolvedArtists;
    this.searchArtistsPage = 1;
    this.searchArtistsHasMore = artists.length >= 15;
    this.searchAlbums = albums;
    this.searchAlbumsPage = 1;
    this.searchAlbumsHasMore = albums.length >= 15;
    this.searchPlaylists = playlists;
    this.searchPlaylistsPage = 1;
    this.searchPlaylistsHasMore = playlists.length >= 15;
    this.searchCompositeLoading = false;

    // 3. Fetch top artist's 3 latest albums for Composite view ("歌手下面是他的三张最新专辑")
    if (resolvedArtists.length > 0) {
      const topArtist = resolvedArtists[0];
      try {
        const latest3 = topArtist.platform === 'tx'
          ? await this.qqMusic.fetchArtistLatestAlbums(topArtist.id, 3)
          : await this.netease.fetchArtistLatestAlbums(topArtist.id, 3);
        if (req === this.searchCompositeReq) {
          this.searchTopArtistLatestAlbums = latest3.slice(0, 3);
        }
      } catch (_) {
        // Graceful fallback: show top 3 searched albums if artist albums endpoint fails.
        if (req === this.searchCompositeReq && this.searchAlbums.length > 0) {
          this.searchTopArtistLatestAlbums = this.searchAlbums.slice(0, 3);
        }
      }
    }
  }

  private async loadMoreSearchArtists(): Promise<void> {
    if (!this.activeQuery || this.searchArtistsLoading || !this.searchArtistsHasMore) {
      return;
    }
    const req = this.searchCompositeReq;
    const nextPage = this.searchArtistsPage + 1;
    const isQq = this.lxSearchPlatform === 'tx';
    this.searchArtistsLoading = true;
    try {
      const more = isQq
        ? await this.qqMusic.searchArtists(this.activeQuery, nextPage, 15)
        : await this.netease.searchArtists(this.activeQuery, nextPage, 15);
      if (req !== this.searchCompositeReq) {
        return;
      }
      const seen = new Set<string>(this.searchArtists.map((a) => a.id));
      const fresh = more.filter((a) => !seen.has(a.id));
      this.searchArtists = [...this.searchArtists, ...fresh];
      this.searchArtistsPage = nextPage;
      this.searchArtistsHasMore = more.length >= 15 && fresh.length > 0;
    } catch (_) {
      this.searchArtistsHasMore = false;
    } finally {
      if (req === this.searchCompositeReq) {
        this.searchArtistsLoading = false;
      }
    }
  }

  private async loadMoreSearchAlbums(): Promise<void> {
    if (!this.activeQuery || this.searchAlbumsLoading || !this.searchAlbumsHasMore) {
      return;
    }
    const req = this.searchCompositeReq;
    const nextPage = this.searchAlbumsPage + 1;
    const isQq = this.lxSearchPlatform === 'tx';
    this.searchAlbumsLoading = true;
    try {
      const more = isQq
        ? await this.qqMusic.searchAlbums(this.activeQuery, nextPage, 15)
        : await this.netease.searchAlbums(this.activeQuery, nextPage, 15);
      if (req !== this.searchCompositeReq) {
        return;
      }
      const seen = new Set<string>(this.searchAlbums.map((a) => a.id));
      const fresh = more.filter((a) => !seen.has(a.id));
      this.searchAlbums = [...this.searchAlbums, ...fresh];
      this.searchAlbumsPage = nextPage;
      this.searchAlbumsHasMore = more.length >= 15 && fresh.length > 0;
    } catch (_) {
      this.searchAlbumsHasMore = false;
    } finally {
      if (req === this.searchCompositeReq) {
        this.searchAlbumsLoading = false;
      }
    }
  }

  private async loadMoreSearchPlaylists(): Promise<void> {
    if (!this.activeQuery || this.searchPlaylistsLoading || !this.searchPlaylistsHasMore) {
      return;
    }
    const req = this.searchCompositeReq;
    const nextPage = this.searchPlaylistsPage + 1;
    const isQq = this.lxSearchPlatform === 'tx';
    this.searchPlaylistsLoading = true;
    try {
      const more = isQq
        ? await this.qqMusic.searchPlaylists(this.activeQuery, nextPage, 15)
        : await this.netease.searchPlaylists(this.activeQuery, nextPage, 15);
      if (req !== this.searchCompositeReq) {
        return;
      }
      const seen = new Set<string>(this.searchPlaylists.map((p) => p.id));
      const fresh = more.filter((p) => !seen.has(p.id));
      this.searchPlaylists = [...this.searchPlaylists, ...fresh];
      this.searchPlaylistsPage = nextPage;
      this.searchPlaylistsHasMore = more.length >= 15 && fresh.length > 0;
    } catch (_) {
      this.searchPlaylistsHasMore = false;
    } finally {
      if (req === this.searchCompositeReq) {
        this.searchPlaylistsLoading = false;
      }
    }
  }

  private hotSearchPlaylistsPairs(): NeteasePlaylistSummary[][] {
    const merged: NeteasePlaylistSummary[] = [];
    const maxLen = Math.max(this.personalizedPlaylists.length, this.qqHotPlaylists.length);
    for (let i = 0; i < maxLen && merged.length < 10; i++) {
      if (i < this.personalizedPlaylists.length && merged.length < 10) {
        merged.push(this.personalizedPlaylists[i]);
      }
      if (i < this.qqHotPlaylists.length && merged.length < 10) {
        merged.push(this.qqHotPlaylists[i]);
      }
    }
    const pairs: NeteasePlaylistSummary[][] = [];
    for (let i = 0; i < merged.length; i += 2) {
      if (i + 1 < merged.length) {
        pairs.push([merged[i], merged[i + 1]]);
      } else {
        pairs.push([merged[i]]);
      }
    }
    return pairs;
  }

  private clearSearch(): void {
    this.searchRequest++;
    this.searchCompositeReq++;
    this.webSearchReqId++;
    this.keyword = '';
    this.activeQuery = '';
    this.searchResultTab = SearchResultTab.Composite;
    this.results = [];
    this.searchArtists = [];
    this.searchTopArtistLatestAlbums = [];
    this.searchAlbums = [];
    this.searchPlaylists = [];
    this.searchError = '';
    this.searching = false;
    this.searchCompositeLoading = false;
    this.hasMore = false;
    this.webSearchResults = [];
    this.webSearchError = '';
    this.webSearching = false;
    this.webSearchHasMore = false;
    this.tabScrollOffsets[Tab.Search] = 0;
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.8) }, () => {
      this.searchScrollProgress = 0;
      this.topHeaderBlur = 0;
    });
  }

  private async search(query: string, append: boolean): Promise<void> {
    if (append && (this.searching || !this.hasMore)) {
      return;
    }
    const request = ++this.searchRequest;
    const nextPage = append ? this.page + 1 : 1;
    if (!append) {
      this.activeQuery = query;
      this.results = [];
      this.page = 0;
      this.hasMore = false;
    }
    this.searching = true;
    this.searchError = '';
    try {
      // v1.4.0: ALL search metadata strictly uses Official Platform APIs (NetEase / QQ Music / etc.) — ZERO backend API calls!
      let songs: Song[];
      if (this.lxSearchPlatform === 'wy') {
        try {
          songs = await this.netease.searchSongs(query, nextPage, PAGE_SIZE);
          if (songs.length === 0) {
            songs = await this.lxPlatformApi.search('wy', query, nextPage, PAGE_SIZE);
          }
        } catch (_) {
          songs = await this.lxPlatformApi.search('wy', query, nextPage, PAGE_SIZE);
        }
      } else {
        songs = await this.lxPlatformApi.search(this.lxSearchPlatform, query, nextPage, PAGE_SIZE);
      }
      if (request !== this.searchRequest) {
        return;
      }
      const keys = new Set(this.results.map((song) => songKey(song)));
      const unique = songs.filter((song) => {
        const key = songKey(song);
        if (keys.has(key)) {
          return false;
        }
        keys.add(key);
        return true;
      });
      this.results = [...this.results, ...unique];
      this.page = nextPage;
      this.hasMore = songs.length === PAGE_SIZE && unique.length > 0;
    } catch (error) {
      if (request === this.searchRequest) {
        this.searchError = (error as Error).message || '搜索失败，请重试。';
      }
    } finally {
      if (request === this.searchRequest) {
        this.searching = false;
      }
    }
  }

  private setHomeTracks(songs: Song[]): void {
    this.homeTracks = songs;
    const pages: Song[][] = [];
    for (let i = 0; i < songs.length; i += 3) {
      pages.push(songs.slice(i, i + 3));
    }
    this.homeTrackChunks = pages;
  }

  private async loadHomeCategory(categoryId: string, chartId: string): Promise<void> {
    this.activeCategoryId = categoryId;
    const cat = HOME_CATEGORIES.find((item) => item.id === categoryId);
    if (chartId.startsWith('qqtop:')) {
      this.homeTracksTitle = 'QQ音乐 · ' + (cat ? cat.label : '官方榜');
    } else {
      this.homeTracksTitle = cat && cat.id !== 'featured' ? '网易云 · ' + cat.label : '值得一键收藏的好歌';
    }
    const cached = this.playlists.find((item) => item.id === chartId) ??
      (this.isQqPlaylistId(chartId) ? this.qqMusic.getCachedPlaylist(chartId) : this.netease.getCachedPlaylist(chartId));
    if (cached && cached.songs.length > 0) {
      this.setHomeTracks(cached.songs);
      return;
    }
    const req = ++this.homeChartRequest;
    this.homeTracksLoading = true;
    try {
      const playlist = await this.fetchUnifiedPlaylistById(chartId, cat ? cat.label : '', '', false);
      if (req === this.homeChartRequest) {
        this.setHomeTracks(playlist.songs);
      }
    } catch (_) {
      // Keep graceful fallback when offline or restricted.
    } finally {
      if (req === this.homeChartRequest) {
        this.homeTracksLoading = false;
      }
    }
  }

  private openCuratedPlaylist(preset: CuratedPlaylistPreset, event?: ClickEvent, fromHeroBanner: boolean = false): void {
    this.openPlaylistByIdWithMorph(preset.id, preset.name, '', event, fromHeroBanner);
  }

  private upsertPlaylist(playlist: NeteasePlaylist, showMessage: boolean = true): void {
    const exists = this.playlists.some((item) => item.id === playlist.id);
    const filtered = this.playlists.filter((item) => item.id !== playlist.id);
    this.playlists = [playlist, ...filtered];
    if (this.activePlaylist && this.activePlaylist.id === playlist.id) {
      this.activePlaylist = playlist;
    }
    this.store(showMessage ? (exists ? '已更新歌单「' + playlist.name + '」' : '已接入歌单「' + playlist.name + '」') : '');
  }

  private removePlaylist(playlistId: string): void {
    this.playlists = this.playlists.filter((item) => item.id !== playlistId);
    if (this.activePlaylist && this.activePlaylist.id === playlistId) {
      this.closePlaylistMorph();
    }
    this.store('已移除该歌单');
  }

  private openImportSheet(): void {
    this.importError = '';
    this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.78) }, () => {
      this.importPanelOpen = true;
    });
    if (this.neteaseAccount && this.accountPlaylists.length === 0) {
      this.loadAccountPlaylists(true);
    }
  }

  private closeImportSheet(): void {
    this.getUIContext().getFocusController().clearFocus();
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
      this.importPanelOpen = false;
    });
  }

  private async pastePlaylistLink(): Promise<void> {
    try {
      const data = await pasteboard.getSystemPasteboard().getData();
      const text = data.getPrimaryText();
      if (text && text.trim().length > 0) {
        this.importInput = text.trim();
        this.importError = '';
        this.toast('已粘贴剪贴板内容');
      } else {
        this.toast('剪贴板里没有可用文本');
      }
    } catch (_) {
      this.toast('读取剪贴板失败，请长按输入框手动粘贴。');
    }
  }

  private async submitImport(): Promise<void> {
    const raw = this.importInput.trim();
    if (!raw) {
      this.importError = this.importMode === ImportMode.Playlist
        ? '请粘贴网易云或 QQ 音乐歌单分享链接 / 歌单 ID。'
        : '请输入网易云用户 UID 或个人主页链接。';
      return;
    }
    this.getUIContext().getFocusController().clearFocus();
    this.importing = true;
    this.importError = '';
    try {
      if (this.importMode === ImportMode.Playlist) {
        const useQq = this.importPlatform === 'qq' ||
          (this.importPlatform === 'auto' && isQqPlaylistLink(raw));
        const playlist = useQq
          ? await this.qqMusic.fetchPlaylist(raw, true)
          : await this.netease.fetchPlaylist(raw, this.neteaseAccount?.cookie ?? '', true);
        this.upsertPlaylist(playlist, true);
        this.importInput = '';
        this.importPanelOpen = false;
        this.openPlaylistWithMorph(playlist);
      } else {
        const list = await this.netease.fetchUserPlaylists(raw);
        this.uidPlaylists = list;
        this.toast('已获取 ' + list.length + ' 个网易云公开歌单');
      }
    } catch (error) {
      this.importError = (error as Error).message || '导入歌单失败，请检查链接、平台或网络连接。';
    } finally {
      this.importing = false;
    }
  }

  private async importById(playlistId: string, openAfter: boolean = false): Promise<void> {
    if (this.loadingPlaylistId === playlistId) {
      return;
    }
    this.loadingPlaylistId = playlistId;
    try {
      const existing = this.playlists.find((item) => item.id === playlistId);
      const playlist = await this.fetchUnifiedPlaylistById(
        playlistId,
        existing ? existing.name : '',
        existing ? existing.coverUrl : '',
        true
      );
      this.upsertPlaylist(playlist, true);
      if (openAfter) {
        this.openPlaylistWithMorph(playlist);
      }
    } catch (error) {
      this.toast((error as Error).message || '同步歌单失败。');
    } finally {
      if (this.loadingPlaylistId === playlistId) {
        this.loadingPlaylistId = '';
      }
    }
  }

  private async refreshAllPlaylists(): Promise<void> {
    const remoteList = this.playlists.filter((item) => !item.isLocal);
    if (remoteList.length === 0) {
      this.toast('乐库里还没有可在线刷新的歌单');
      return;
    }
    this.toast('正在通过官方接口刷新歌单…');
    let updated = 0;
    for (const item of remoteList) {
      try {
        const fresh = await this.fetchUnifiedPlaylistById(item.id, item.name, item.coverUrl, true);
        this.upsertPlaylist(fresh, false);
        updated++;
      } catch (_) {
        // Continue refreshing remaining playlists.
      }
    }
    this.toast(updated > 0 ? '已刷新 ' + updated + ' 个歌单' : '刷新失败，请检查网络连接');
  }

  private syncProgressPermille(): void {
    const next = this.duration > 0
      ? Math.min(1000, Math.max(0, Math.round((this.elapsed * 1000) / this.duration)))
      : 0;
    if (next !== this.progressPermille) {
      this.progressPermille = next;
    }
  }

  private displayElapsedMs(): number {
    if (this.previewPermille >= 0 && this.duration > 0) {
      return Math.round((this.previewPermille / 1000) * this.duration);
    }
    return this.elapsed;
  }

  private selectSong(
    song: Song,
    songs: Song[],
    openFullPlayer: boolean = false,
    keepFmMode: boolean = false,
    keepAutoContinue: boolean = false
  ): void {
    if (!keepFmMode) {
      this.fmActive = false;
    }
    if (!keepAutoContinue) {
      this.dailyAppendedToQueue = false;
      this.autoContinueStartIndex = -1;
      this.autoContinueLabel = '';
    }
    const nextQueue = songs.length > 0 ? songs.slice() : [song];
    let idx = nextQueue.findIndex((item) => songKey(item) === songKey(song));
    if (idx < 0) {
      nextQueue.unshift(song);
      idx = 0;
    }
    this.queue = nextQueue;
    this.queueIndex = idx;
    if (this.shouldRouteToWebEngine(song, keepFmMode)) {
      if (this.isWebActiveMode() && this.latestWebState.title === song.title &&
        this.latestWebState.artist === song.artist && (this.latestWebState.playing || this.latestWebState.buffering)) {
        if (openFullPlayer) {
          this.openPlayer();
        }
        return;
      }
      if (this.overlayMode === OverlayMode.Queue) {
        this.closeOverlay();
      }
      const qLabel = this.activePlaylist && this.playlistSheetMounted
        ? this.activePlaylist.name
        : (this.overlayMode === OverlayMode.DailyRecommend ? '每日推荐'
          : (this.overlayMode === OverlayMode.Favorites ? this.cloudLikePlaylistName
            : (this.overlayMode === OverlayMode.SimilarSongs ? '相似歌曲推荐' : 'GD 音乐台网页端')));
      if (!this.webPlayerMounted) {
        this.promptWebFallback(song, nextQueue, idx, qLabel, openFullPlayer,
          '该曲目来自网页端队列，需要启用 GD 音乐台网页端内核进行加载。');
      } else {
        this.playSongsViaWebEngine(nextQueue, idx, qLabel, openFullPlayer);
      }
      return;
    }
    if (this.activeAudioOrigin === AudioOrigin.Native && this.current && songKey(this.current) === songKey(song) &&
      this.phase !== PlayPhase.Error && this.phase !== PlayPhase.Idle) {
      if (this.phase === PlayPhase.Paused || this.phase === PlayPhase.Ended) {
        this.togglePlayback();
      }
      this.store();
      this.updateSystemPlayback(true);
      this.maybePrefillNativeAutoContinue();
      this.openPlayer();
      return;
    }
    if (this.overlayMode === OverlayMode.Queue) {
      this.closeOverlay();
    }
    this.playSong(song);
    if (openFullPlayer) {
      this.openPlayer();
    }
  }

  private nextCandidateSong(): Song | undefined {
    if (this.queue.length <= 1 || this.playMode === PlayMode.RepeatOne || this.playMode === PlayMode.Shuffle) {
      return undefined;
    }
    const nextIdx = (this.queueIndex + 1) % this.queue.length;
    return this.queue[nextIdx];
  }

  private maybePrefetchNextStream(): void {
    if (this.activeAudioOrigin !== AudioOrigin.Native || this.duration < 20000) {
      return;
    }
    if (this.elapsed < this.duration - 14000) {
      return;
    }
    const next = this.nextCandidateSong();
    if (!next || next.source === 'gdweb') {
      return;
    }
    const key = songKey(next) + ':' + this.quality + ':' + (this.isLxPlaybackReady() ? this.activeLxSourceId : 'gd');
    if (this.prefetchedStreamKey === key) {
      return;
    }
    if (this.isLxPlaybackReady() && this.lxPrimaryEngine && this.lxController) {
      const nextPlat = toLxPlatformId(next.source);
      if (nextPlat && this.lxSupportsPlatform(nextPlat)) {
        this.prefetchedStreamKey = key;
        this.lxController.getMusicUrl(nextPlat, next, this.quality).catch(() => {
          if (this.prefetchedStreamKey === key) {
            this.prefetchedStreamKey = '';
          }
        });
      }
      return;
    }
    if (isLxOnlyPlatform(next.source) || this.api.recentRequestCount() >= 34) {
      return;
    }
    this.prefetchedStreamKey = key;
    this.api.stream(next, this.quality).catch(() => {
      if (this.prefetchedStreamKey === key) {
        this.prefetchedStreamKey = '';
      }
    });
  }

  private async playSong(song: Song, seamlessSwitch: boolean = false): Promise<void> {
    if (song.source === 'gdweb') {
      const list = this.queue.length > 0 ? this.queue : [song];
      const idx = Math.max(0, list.findIndex((item) => songKey(item) === songKey(song)));
      this.playSongsViaWebEngine(list, idx, '无感播放队列', false);
      return;
    }
    this.activeAudioOrigin = AudioOrigin.Native;
    this.stopWebUiTicker();
    this.pauseWebForNative();
    this.scheduleWebPowerCheck();
    const request = ++this.playRequest;
    const api = this.api;
    // Avoid tearing down AVPlayer before stream URL resolves on seamless track switches so Live View never flickers!
    if (!seamlessSwitch) {
      this.player.pause().catch(() => {});
    }
    this.current = song;
    this.phase = PlayPhase.Loading;
    this.playbackError = '';
    this.elapsed = 0;
    this.duration = 0;
    this.progressPermille = 0;
    this.previewPermille = -1;
    this.streamQuality = 0;
    this.lxResolvedBadge = '';
    this.lastNativeStreamUrl = '';
    this.cover = song.coverUrl ? resizeNeteaseCover(song.coverUrl, 600) : '';
    this.lyrics = [];
    this.systemLyrics = '';
    this.lyricsLoadedForKey = '';
    this.noLyrics = '点击歌词加载同步歌词';
    this.lyricIndex = -1;
    this.resetLyricFollow();
    this.store();
    // Use prepare() so AVSession & continuous task stay continuously active with BUFFERING state during track fetch.
    this.systemPlayback?.prepare(this.playbackSnapshot(song));
    this.maybePrefillNativeAutoContinue();
    if (this.neteaseAccount && Date.now() - this.lastCloudLikeSyncAt > 25000) {
      this.refreshNeteaseLikeIdsSilently();
    }
    try {
      const stream = await this.resolveNativeStream(song, this.quality);
      if (request !== this.playRequest) {
        return;
      }
      this.streamQuality = stream.bitrate;
      this.lxResolvedBadge = stream.badge;
      this.lastNativeStreamUrl = stream.url;
      this.loadArtwork(api, song, request);
      if (this.playerProgress > 0.15) {
        this.ensureLyricsLoaded();
      }
      await this.player.load(stream.url, (phase) => {
        if (request === this.playRequest) {
          if (phase === PlayPhase.Ended) {
            if (this.sleepMinutes === -1) {
              this.phase = PlayPhase.Ended;
              this.clearSleepTimer();
              this.toast('本首已播完，定时关闭生效');
              this.updateSystemPlayback();
              return;
            }
            if (this.playMode === PlayMode.RepeatOne) {
              // Skip emitting PLAYBACK_STATE_COMPLETED to Live View — transition directly into BUFFERING!
              this.playSong(song, true);
              return;
            }
            if ((this.playMode === PlayMode.Order && this.queueIndex >= this.queue.length - 1) ||
              this.queue.length <= 1) {
              this.continueAfterQueueEnd(true);
              return;
            }
            this.step(1, true);
            return;
          }
          this.phase = phase;
          if (phase === PlayPhase.Error) {
            this.playbackError = '音频流无法播放，可尝试网页端兜底或切换歌曲。';
            const fallbackList = this.queue.length > 0 ? this.queue : [song];
            const fallbackIdx = Math.max(0, fallbackList.findIndex((item) => songKey(item) === songKey(song)));
            this.promptWebFallback(song, fallbackList, fallbackIdx, 'GD 音乐台网页端兜底', false,
              '当前音源返回的音频流无法正常播放（链接失效或受地区限制）。');
          }
          this.updateSystemPlayback();
        }
      }, (time) => {
        if (request === this.playRequest) {
          this.updatePosition(time);
        }
      }, (length) => {
        if (request === this.playRequest) {
          this.duration = Math.max(0, length);
          this.syncProgressPermille();
          this.systemPlayback?.syncElapsed(this.elapsed, this.duration);
          this.updateSystemPlayback(true);
        }
      }, async () => {
        if (request === this.playRequest && this.activeAudioOrigin === AudioOrigin.Native) {
          // Always pass Loading so prepare() acquires AudioSession, AVSession, and AUDIO_PLAYBACK
          // continuous task even when resuming from PlayPhase.Paused in the background!
          await this.systemPlayback?.prepare(this.playbackSnapshot(song, PlayPhase.Loading));
        }
      }, (position) => {
        if (request === this.playRequest) {
          this.updatePosition(position);
          this.updateSystemPlayback();
        }
      });
    } catch (error) {
      if (request === this.playRequest) {
        this.player.clear();
        const errMsg = (error as Error).message || 'LX 音源与备用 API 均未返回可用播放地址。';
        this.phase = PlayPhase.Error;
        this.playbackError = errMsg;
        this.updateSystemPlayback();
        // Tier 3 (Final Fallback): Always ask user via confirmation dialog before invoking GD Web!
        const fallbackList = this.queue.length > 0 ? this.queue : [song];
        const fallbackIdx = Math.max(0, fallbackList.findIndex((item) => songKey(item) === songKey(song)));
        this.promptWebFallback(song, fallbackList, fallbackIdx, 'GD 音乐台网页端兜底', false, errMsg);
      }
    }
  }

  private loadArtwork(_api: GdMusic, song: Song, request: number): void {
    if (song.coverUrl) {
      const hd = resizeNeteaseCover(song.coverUrl, 600);
      if (hd && hd !== this.cover) {
        this.cover = hd;
        this.updateSystemPlayback(true);
      }
      return;
    }
    const lxPlat = toLxPlatformId(song.source);
    // v1.4.0: Official platform APIs ONLY for covers — ZERO backend API calls!
    const resolveCover = async (): Promise<string> => {
      if (lxPlat) {
        const platPic = await this.lxPlatformApi.fetchCover(lxPlat, song);
        if (platPic) {
          return platPic;
        }
      }
      if (lxPlat && this.isLxPlaybackReady() && this.lxController) {
        const scriptPic = await this.lxController.getPic(lxPlat, song);
        if (scriptPic) {
          return scriptPic;
        }
      }
      return '';
    };
    resolveCover().then((url) => {
      if (request === this.playRequest && url) {
        if (this.playerProgress > 0.15) {
          this.getUIContext().animateTo({ duration: 320, curve: Curve.EaseOut }, () => this.cover = url);
        } else {
          this.cover = url;
        }
        this.updateSystemPlayback(true);
      }
    }).catch(() => {});
  }

  private ensureLyricsLoaded(): void {
    const song = this.current;
    if (!song) {
      return;
    }
    const key = songKey(song);
    if (this.lyricsLoadedForKey === key) {
      return;
    }
    this.lyricsLoadedForKey = key;
    const request = this.playRequest;
    this.noLyrics = '正在获取歌词…';
    const lxPlat = toLxPlatformId(song.source);
    // v1.4.0: Official platform APIs FIRST & ONLY (NetEase + QQ Music + official platform SDK) — ZERO backend API calls!
    const loadAllLyrics = async (): Promise<LyricLine[]> => {
      if (lxPlat === 'wy' || song.source === 'netease') {
        try {
          const wyLines = await this.netease.fetchLyrics(song.songmid || song.id);
          if (wyLines.length > 0) {
            return wyLines;
          }
        } catch (_) {
          // Fall through to official LxPlatformApi.
        }
      }
      if (lxPlat) {
        const platLines = await this.lxPlatformApi.fetchLyrics(lxPlat, song);
        if (platLines.length > 0) {
          return platLines;
        }
      }
      if (lxPlat && this.isLxPlaybackReady() && this.lxController) {
        const fromScript = await this.lxController.getLyric(lxPlat, song);
        if (fromScript.lyric) {
          const parsed = parseLyrics(fromScript.lyric, fromScript.tlyric);
          if (parsed.length > 0) {
            return parsed;
          }
        }
      }
      return [];
    };
    loadAllLyrics().then((lines) => {
      if (request === this.playRequest) {
        this.lyrics = lines;
        this.systemLyrics = toLrc(lines);
        this.noLyrics = '暂无同步歌词';
        this.updatePosition(this.elapsed);
        this.updateSystemPlayback(true);
      }
    }).catch(() => {
      if (request === this.playRequest) {
        this.lyricsLoadedForKey = '';
        this.noLyrics = '歌词获取失败';
      }
    });
  }

  private updatePosition(time: number): void {
    this.elapsed = Math.max(0, time);
    this.syncProgressPermille();
    // Always sync live elapsed time into SystemPlayback memory so onBackground() never rewrites stale 00:00!
    if (this.activeAudioOrigin === AudioOrigin.Native) {
      this.systemPlayback?.syncElapsed(this.elapsed, this.duration);
      this.maybePrefetchNextStream();
    }
    const index = activeLyric(this.lyrics, this.elapsed);
    if (index !== this.lyricIndex) {
      if (this.isLyricsVisible()) {
        this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.86) }, () => this.lyricIndex = index);
      } else {
        this.lyricIndex = index;
      }
      this.scrollLyrics();
    }
  }

  private scrollLyrics(): void {
    const targetIdx = this.activeDisplayLyricIndex();
    if (this.isLyricsVisible() && targetIdx >= 0 && !this.browsingLyrics) {
      this.lyricScroller.scrollToIndex(targetIdx, true, ScrollAlign.CENTER);
    }
  }

  private resetLyricFollow(): void {
    if (this.lyricFollowTimer >= 0) {
      clearTimeout(this.lyricFollowTimer);
      this.lyricFollowTimer = -1;
    }
    this.browsingLyrics = false;
  }

  private browseLyrics(): void {
    if (this.lyricFollowTimer >= 0) {
      clearTimeout(this.lyricFollowTimer);
    }
    this.browsingLyrics = true;
    this.lyricFollowTimer = setTimeout(() => {
      this.resetLyricFollow();
      this.scrollLyrics();
    }, 3200);
  }

  private step(offset: number, seamlessSwitch: boolean = false): void {
    if (this.queue.length === 0) {
      return;
    }
    let nextIndex = this.queueIndex + offset;
    if (this.playMode === PlayMode.Shuffle && this.queue.length > 1 && !this.fmActive) {
      let pick = Math.floor(Math.random() * this.queue.length);
      if (pick === this.queueIndex) {
        pick = (pick + 1) % this.queue.length;
      }
      nextIndex = pick;
    } else if (offset > 0 && nextIndex >= this.queue.length) {
      // Queue exhausted -> seamlessly append 每日推荐 / 无限漫游 FM instead of dead-ending!
      this.continueAfterQueueEnd(seamlessSwitch);
      return;
    } else if (nextIndex < 0) {
      nextIndex = this.queue.length - 1;
    }
    this.queueIndex = nextIndex;
    if (offset > 0 && this.autoContinueStartIndex > 0 && nextIndex === this.autoContinueStartIndex) {
      this.toast('歌单已播完，正在续播「' + (this.autoContinueLabel || '每日推荐') + '」');
    }
    this.playSong(this.queue[nextIndex], seamlessSwitch);
    this.maybePrefillNativeAutoContinue();
    if (this.neteaseAccount && Date.now() - this.lastCloudLikeSyncAt > 25000) {
      this.refreshNeteaseLikeIdsSilently();
    }
  }

  private bouncePlayButton(): void {
    this.getUIContext().animateTo({ duration: 85, curve: Curve.EaseOut }, () => {
      this.playButtonScale = 0.88;
    });
    setTimeout(() => {
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 280, 18) }, () => {
        this.playButtonScale = 1;
      });
    }, 80);
  }

  private togglePlayback(): void {
    const song = this.current;
    if (!song || this.phase === PlayPhase.Loading) {
      return;
    }
    this.bouncePlayButton();
    if (this.phase === PlayPhase.Playing) {
      this.pausePlayback();
      return;
    }
    this.activeAudioOrigin = AudioOrigin.Native;
    this.pauseWebForNative();
    if (this.phase === PlayPhase.Error || this.phase === PlayPhase.Idle || !this.player.canResume()) {
      if (this.shouldRouteToWebEngine(song, false)) {
        const list = this.queue.length > 0 ? this.queue : [song];
        const idx = Math.max(0, list.findIndex((item) => songKey(item) === songKey(song)));
        this.playSongsViaWebEngine(list, idx, '上次播放队列', false);
      } else {
        this.playSong(song);
      }
      return;
    }
    const request = this.playRequest;
    this.player.resume().catch(() => {
      if (request === this.playRequest) {
        this.toast('继续播放失败。');
      }
    });
  }

  private resumePlayback(): void {
    const song = this.current;
    if (!song) {
      return;
    }
    if (this.phase === PlayPhase.Loading) {
      return;
    }
    this.activeAudioOrigin = AudioOrigin.Native;
    this.pauseWebForNative();
    if (this.phase === PlayPhase.Playing && this.player.isPlaying()) {
      this.updateSystemPlayback();
      return;
    }
    if (this.phase === PlayPhase.Error || this.phase === PlayPhase.Idle || !this.player.canResume()) {
      if (this.shouldRouteToWebEngine(song, false)) {
        const list = this.queue.length > 0 ? this.queue : [song];
        const idx = Math.max(0, list.findIndex((item) => songKey(item) === songKey(song)));
        this.playSongsViaWebEngine(list, idx, '上次播放队列', false);
      } else {
        this.playSong(song);
      }
    } else if (this.phase === PlayPhase.Paused || this.phase === PlayPhase.Ended || this.phase === PlayPhase.Playing) {
      this.player.resume().catch(() => this.toast('继续播放失败。'));
    }
  }

  private pausePlayback(): void {
    if (this.phase === PlayPhase.Loading) {
      this.playRequest++;
      this.player.clear();
      this.phase = PlayPhase.Paused;
      this.updateSystemPlayback();
      return;
    }
    if (this.player.isPlaying()) {
      this.player.pause().then((didPause) => {
        if (!didPause && this.current) {
          this.phase = PlayPhase.Paused;
          this.updateSystemPlayback();
        }
      }).catch(() => {
        if (this.current) {
          this.phase = PlayPhase.Paused;
          this.updateSystemPlayback();
        }
        this.toast('暂停播放失败。');
      });
      return;
    }
    if (this.current && this.phase !== PlayPhase.Idle && this.phase !== PlayPhase.Error) {
      this.phase = PlayPhase.Paused;
    }
    this.updateSystemPlayback();
  }

  private stopPlayback(): void {
    this.playRequest++;
    this.player.clear();
    this.phase = PlayPhase.Idle;
    this.updatePosition(0);
    this.updateSystemPlayback();
  }

  private playbackSnapshot(song: Song, overridePhase?: PlayPhase): PlaybackSnapshot {
    const previous = this.queue[this.queueIndex - 1];
    const next = this.queue[this.queueIndex + 1];
    return {
      song: song,
      phase: overridePhase !== undefined ? overridePhase : this.phase,
      elapsed: this.elapsed,
      duration: this.duration,
      cover: this.cover,
      lyric: this.systemLyrics,
      previousId: previous ? songKey(previous) : '',
      nextId: next ? songKey(next) : 'auto:recommend',
      loopMode: this.toAvLoopMode(this.playMode),
      isFavorite: this.isFavorite(song)
    };
  }

  private updateSystemPlayback(metadataChanged: boolean = false): void {
    if (this.activeAudioOrigin === AudioOrigin.Native && this.current) {
      this.systemPlayback?.update(this.playbackSnapshot(this.current), metadataChanged);
    }
  }

  private seek(value: number): void {
    try {
      this.resetLyricFollow();
      const clamped = Math.max(0, Math.min(value, this.duration));
      this.elapsed = clamped;
      this.syncProgressPermille();
      this.systemPlayback?.syncElapsed(this.elapsed, this.duration);
      this.player.seek(clamped);
    } catch (_) {
      this.toast('当前音频无法跳转。');
    }
  }

  private resolvedThumb(song: Song): string {
    if (this.current && songKey(this.current) === songKey(song) && this.cover) {
      return this.cover;
    }
    if (song.coverUrl) {
      return resizeNeteaseCover(song.coverUrl, 200);
    }
    return this.thumbnails.get(song.source + ':' + song.coverId) ?? '';
  }

  private fetchThumbnail(_song: Song): void {
    // Do not burst-call GD Studio types=pic for scrolling list thumbnails (50 req / 5 min limit).
    // NetEase searches & playlists already supply direct coverUrl via music.163.com.
  }

  private activeTabTitle(): string {
    const found = TAB_ITEMS.find((item) => item.tab === this.tab);
    return found ? found.label : '首页';
  }

  private dockReserveBottom(): number {
    return this.bottomBase() + (this.hasMiniPlayer() ? DOCK_BAR_HEIGHT * 2 + 44 : DOCK_BAR_HEIGHT + 34);
  }

  private playlistPairs(): NeteasePlaylist[][] {
    const pairs: NeteasePlaylist[][] = [];
    for (let i = 0; i < this.playlists.length; i += 2) {
      if (i + 1 < this.playlists.length) {
        pairs.push([this.playlists[i], this.playlists[i + 1]]);
      } else {
        pairs.push([this.playlists[i]]);
      }
    }
    return pairs;
  }

  @Builder
  sourceSwitch() {
    Row({ space: 8 }) {
      ForEach(SOURCES, (src: MusicSource) => {
        ActionPill({
          label: src.label,
          selected: src.id === this.source,
          onTap: () => this.changeSource(src.id)
        });
      }, (src: MusicSource) => src.id);
    }.width('100%');
  }

  // ==================== BORDERLESS HUAWEI-MUSIC TOP HEADER (NO RECTANGULAR BLUR BOX!) ====================
  @Builder
  fusedTopHeader() {
    Stack({ alignContent: Alignment.Top }) {
      // Soft feather-out top gradient (extends below header and fades smoothly to 0 alpha -> ZERO hard line!)
      Column()
        .width('100%')
        .height(this.topSafeHeight() + 38)
        .linearGradient({
          angle: 180,
          colors: [[this.t().headerGrad0, 0], [this.t().headerGrad1, 0.40], [this.t().headerGrad2, 0.72], [this.t().headerGrad3, 1]]
        })
        .opacity(this.tab === Tab.Home
          ? (this.isDark ? Math.max(0.55, this.topHeaderBlur) : this.topHeaderBlur)
          : Math.max(0.70, this.topHeaderBlur))
        .hitTestBehavior(HitTestMode.None);

      Row() {
        Text(this.activeTabTitle())
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.tab === Tab.Home && !this.isDark && this.topHeaderBlur < 0.35 ? '#FFFFFF' : this.t().text)
          .letterSpacing(0.5)
          .textShadow(this.isDark || (this.tab === Tab.Home && this.topHeaderBlur < 0.35)
            ? { radius: 14, color: '#66000000', offsetY: 2 }
            : { radius: 0, color: '#00000000', offsetY: 0 });
        Blank();
        if (this.tab === Tab.Home) {
          Row() {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(19)
              .fontColor([!this.isDark && this.topHeaderBlur < 0.35 ? '#FFFFFF' : this.t().text]);
          }
          .width(38).height(38).borderRadius(19).justifyContent(FlexAlign.Center)
          .backgroundColor(!this.isDark && this.topHeaderBlur < 0.35 ? '#4D1E2522' : this.t().headerBtnBg)
          .border(!this.isDark && this.topHeaderBlur >= 0.35 ? { width: 0.6, color: this.t().line } : { width: 0 })
          .accessibilityText('前往搜索')
          .onClick(() => this.goToTab(Tab.Search));
        } else if (this.tab === Tab.Library) {
          Row() {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(18)
              .fontColor([this.t().onAccent]);
          }
          .width(38).height(38).borderRadius(19).justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().accent)
          .accessibilityText('接入网易云歌单')
          .onClick(() => this.openImportSheet());
        }
      }
      .width('100%')
      .height(HEADER_BAR_HEIGHT)
      .margin({ top: this.statusBarHeight })
      .padding({ left: 20, right: 20 })
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .height(this.topSafeHeight() + 38)
    .hitTestBehavior(HitTestMode.Transparent);
  }

  // ==================== PAGE 0: 首页 ====================
  @Builder
  homeHeroCard(card: HeroCard, index: number) {
    Stack({ alignContent: Alignment.BottomStart }) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({ angle: 145, colors: card.colors });

      if (index === 0) {
        Image(this.cover ? this.cover : $r('app.media.discover_hero'))
          .width('100%').height('100%').objectFit(ImageFit.Cover)
          .opacity(0.62).blur(this.cover ? 18 : 0).accessibilityLevel('no');
      } else if (this.homeTracks.length > index && this.homeTracks[index].coverUrl) {
        Image(resizeNeteaseCover(this.homeTracks[index].coverUrl, 400))
          .width('100%').height('100%').objectFit(ImageFit.Cover)
          .opacity(0.38).blur(14).accessibilityLevel('no');
      }

      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [['#540A100D', 0], ['#180E1411', 0.42], ['#CC0E1512', 1]]
        });

      if (index === 0) {
        Column() {
          TrackCover({
            dimension: 112,
            radius: RADIUS_COVER,
            imageUrl: this.cover ? this.cover : (this.homeTracks.length > 0 ? this.resolvedThumb(this.homeTracks[0]) : '')
          });
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Start)
        .alignItems(HorizontalAlign.Center)
        .padding({ top: this.statusBarHeight + 16 });
      }

      Row() {
        Column({ space: 4 }) {
          Text(card.title)
            .fontSize(22).fontWeight(FontWeight.Bold).fontColor(TEXT)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(index === 0 && this.activeDisplaySong()
            ? this.activeDisplaySong()!.title + ' - ' + this.activeDisplaySong()!.artist
            : card.subtitle)
            .fontSize(12).fontColor('#D4E2D9')
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
        }.alignItems(HorizontalAlign.Start).layoutWeight(1);

        Row() {
          SymbolGlyph(
            index === 0 && this.hasMiniPlayer() && this.activeDisplayPhase() === PlayPhase.Playing
              ? $r('sys.symbol.pause_fill')
              : $r('sys.symbol.play_fill')
          ).fontSize(18).fontColor([DARK]);
        }
        .width(40).height(40).borderRadius(20).justifyContent(FlexAlign.Center)
        .backgroundColor(card.accent)
        .shadow({ radius: 14, color: '#45000000', offsetY: 4 });
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 16 })
      .alignItems(VerticalAlign.Bottom);
    }
    .width(index === 0 ? 256 : 214)
    .height(this.statusBarHeight + 218)
    .borderRadius({ topLeft: 0, topRight: 0, bottomLeft: RADIUS_CARD, bottomRight: RADIUS_CARD })
    .clip(true)
    .onClick((event: ClickEvent) => {
      if (index === 0) {
        if (this.hasMiniPlayer()) {
          if (this.activeDisplayPhase() === PlayPhase.Playing) {
            this.openPlayer();
          } else {
            this.activeTogglePlayback();
          }
        } else if (this.homeTracks.length > 0) {
          this.selectSong(this.homeTracks[0], this.homeTracks, true);
        } else {
          this.startSearch(card.query);
        }
      } else if (card.chartId) {
        const preset = CURATED_CHARTS.find((item) => item.id === card.chartId);
        if (preset) {
          this.openCuratedPlaylist(preset, event, true);
        }
      } else {
        this.startSearch(card.query);
      }
    });
  }

  @Builder
  neteaseStyleCard(style: NeteaseStylePreset) {
    Stack({ alignContent: Alignment.Start }) {
      Row() {
        Blank();
        Column() {
          SymbolGlyph(style.icon).fontSize(38).fontColor([style.tint]);
        }
        .width(64)
        .height(64)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#1EFFFFFF')
        .borderRadius(32)
        .rotate({ angle: -16 })
        .margin({ right: -8, top: 22 });
      }.width('100%').height('100%');
      Column({ space: 4 }) {
        Text(style.name).fontWeight(FontWeight.Bold).fontSize(15).fontColor(TEXT);
        Text(style.hint).fontSize(11).fontColor(style.tint).maxLines(1);
      }.alignItems(HorizontalAlign.Start).margin({ left: 13, right: 36 });
    }
    .width(142)
    .height(72)
    .backgroundColor(style.tile)
    .borderRadius(RADIUS_CARD)
    .clip(true)
    .accessibilityText('探索网易云' + style.name + '风格歌单')
    .onClick(() => this.openDiscover(0, 1, style.name));
  }

  @Builder
  homePage() {
    Scroll(this.homeScroller) {
      Column() {
        List({ space: 12 }) {
          ForEach(HERO_CARDS, (card: HeroCard, index: number) => {
            ListItem() {
              this.homeHeroCard(card, index);
            }
          }, (card: HeroCard) => card.id);
        }
        .listDirection(Axis.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(this.statusBarHeight + 218)
        .contentStartOffset(0)
        .contentEndOffset(16);

        // Category filter chips + Discover shortcuts (全部榜单 / 歌单广场)
        List({ space: 9 }) {
          ForEach(HOME_CATEGORIES, (cat: HomeCategory) => {
            ListItem() {
              CategoryChip({
                label: cat.label,
                icon: cat.icon,
                active: this.activeCategoryId === cat.id,
                onTap: () => this.loadHomeCategory(cat.id, cat.chartId)
              });
            }
          }, (cat: HomeCategory) => cat.id);
          ListItem() {
            CategoryChip({
              label: 'QQ 音乐',
              icon: $r('sys.symbol.music_fill'),
              active: false,
              onTap: () => this.openDiscover(1, 0)
            });
          }
          ListItem() {
            CategoryChip({
              label: '全部榜单',
              icon: $r('sys.symbol.flame_fill'),
              active: false,
              onTap: () => this.openDiscover(0, 0)
            });
          }
          ListItem() {
            CategoryChip({
              label: '歌单广场',
              icon: $r('sys.symbol.square_grid_2x2'),
              active: false,
              onTap: () => this.openDiscover(0, 1, '全部')
            });
          }
          ListItem() {
            CategoryChip({
              label: this.isLxPlaybackReady()
                ? ('LX · ' + (this.activeLxRecord()?.name ?? '自定义音源'))
                : '导入 LX 音源',
              icon: $r('sys.symbol.music_note_list'),
              active: this.isLxPlaybackReady(),
              onTap: () => {
                this.lxManagerOpen = true;
              }
            });
          }
        }
        .listDirection(Axis.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(38)
        .contentStartOffset(20)
        .contentEndOffset(20)
        .margin({ top: 18 });

        // NetEase Personalized Strip: 每日推荐 + 私人 FM (borderless unified RADIUS_CARD = 18)
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Start }) {
            Row() {
              Blank();
              Column() {
                SymbolGlyph($r('sys.symbol.calendar_badge_play')).fontSize(38).fontColor(['#A9EFAD']);
              }
              .width(66)
              .height(66)
              .justifyContent(FlexAlign.Center)
              .backgroundColor('#1EFFFFFF')
              .borderRadius(33)
              .rotate({ angle: -12 })
              .margin({ right: -8, top: 20 });
            }.width('100%').height('100%');
            Column({ space: 4 }) {
              Row({ space: 6 }) {
                Text('每日推荐').fontSize(16).fontWeight(FontWeight.Bold).fontColor(TEXT);
                Text(this.todayShortDateLabel())
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(DARK)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(8)
                  .backgroundColor(MINT);
              }.alignItems(VerticalAlign.Center);
              Text('基于红心定制 · 30 首好歌')
                .fontSize(11)
                .fontColor('#C6DFCE')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }.alignItems(HorizontalAlign.Start).margin({ left: 13, right: 34 });
          }
          .layoutWeight(1)
          .height(74)
          .borderRadius(RADIUS_CARD)
          .clip(true)
          .linearGradient({ angle: 135, colors: [['#234A38', 0], ['#162E24', 1]] })
          .accessibilityText('打开网易云每日推荐')
          .onClick(() => this.openDailyRecommend(false));

          Stack({ alignContent: Alignment.Start }) {
            Row() {
              Blank();
              Column() {
                SymbolGlyph($r('sys.symbol.radiostation')).fontSize(36).fontColor(['#D8C7FF']);
              }
              .width(66)
              .height(66)
              .justifyContent(FlexAlign.Center)
              .backgroundColor('#1EFFFFFF')
              .borderRadius(33)
              .rotate({ angle: -12 })
              .margin({ right: -8, top: 20 });
            }.width('100%').height('100%');
            Column({ space: 4 }) {
              Row({ space: 6 }) {
                Text('私人 FM').fontSize(16).fontWeight(FontWeight.Bold).fontColor(TEXT);
                if (this.fmLoading) {
                  LoadingProgress().width(13).height(13).color('#D8C7FF');
                } else if (this.fmActive && this.activeAudioOrigin === AudioOrigin.Native) {
                  Text('漫游中')
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#1C142B')
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(8)
                    .backgroundColor('#D8C7FF');
                }
              }.alignItems(VerticalAlign.Center);
              Text(this.fmActive && this.current && this.activeAudioOrigin === AudioOrigin.Native
                ? this.current.title
                : '相似品味 · 无限漫游')
                .fontSize(11)
                .fontColor('#D6CCF0')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }.alignItems(HorizontalAlign.Start).margin({ left: 13, right: 34 });
          }
          .layoutWeight(1)
          .height(74)
          .borderRadius(RADIUS_CARD)
          .clip(true)
          .linearGradient({ angle: 135, colors: [['#372959', 0], ['#1E1833', 1]] })
          .accessibilityText('开启网易云私人 FM 电台')
          .onClick(() => this.startPrivateFm());
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
        .margin({ top: 14 });

        // Horizontal Swipeable Recommended Songs Carousel (3 songs per page, swipe left/right for more!)
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Text(this.homeTracksTitle).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            if (this.homeTracks.length > 0) {
              Row() {
                SymbolGlyph($r('sys.symbol.play_fill')).fontSize(12).fontColor([this.t().onAccent]);
              }
              .width(24).height(24).borderRadius(12).justifyContent(FlexAlign.Center)
              .backgroundColor(this.t().accent)
              .accessibilityText('播放全部推荐好歌')
              .onClick(() => this.selectSong(this.homeTracks[0], this.homeTracks));
            }
            Blank();
            if (this.homeTracksLoading) {
              LoadingProgress().width(18).height(18).color(this.t().accent);
            } else {
              Text((this.homeTracks.length > 0 ? '共 ' + this.homeTracks.length + ' 首 · ' : '') + '左滑更多 ›')
                .fontSize(12)
                .fontColor(this.t().muted)
                .onClick(() => this.openDiscover(0, 0));
            }
          }.width('100%').padding({ left: 20, right: 20 });

          if (this.homeTrackChunks.length > 0) {
            List({ space: 12 }) {
              ForEach(this.homeTrackChunks, (chunk: Song[], pageIdx: number) => {
                ListItem() {
                  Column({ space: 2 }) {
                    ForEach(chunk, (song: Song) => {
                      SongRowItem({
                        title: song.title,
                        subtitle: song.artist + (song.album ? ' · ' + song.album : ''),
                        coverUrl: this.resolvedThumb(song),
                        isCurrent: this.isCurrentSong(song),
                        isFav: this.isFavorite(song),
                        showMore: true,
                        onPlay: () => this.selectSong(song, this.homeTracks),
                        onToggleFav: () => this.favorite(song),
                        onMore: () => this.openDetailSheet(song),
                        onVisible: () => this.fetchThumbnail(song)
                      });
                    }, (song: Song) => 'home_s:' + songKey(song));
                  }.width('100%');
                }
                .width(Math.max(268, this.shellWidth - 52));
              }, (chunk: Song[], pageIdx: number) => 'home_pg:' + pageIdx + ':' + chunk.map((s) => s.id).join('_'));
            }
            .listDirection(Axis.Horizontal)
            .scrollSnapAlign(ScrollSnapAlign.START)
            .scrollBar(BarState.Off)
            .cachedCount(3)
            .width('100%')
            .height(202)
            .contentStartOffset(20)
            .contentEndOffset(20);
          } else if (!this.homeTracksLoading) {
            Column() {
              this.suggestions();
            }.width('100%').padding({ left: 20, right: 20 });
          }
        }
        .width('100%')
        .padding({ top: 20 });

        // NetEase playlists carousel (saved + live personalized + official charts + Discover entry)
        Column({ space: 12 }) {
          Row() {
            Text('网易云歌单推荐').fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Blank();
            Text('全部榜单与歌单 ›')
              .fontSize(13).fontColor(this.t().accent)
              .onClick(() => this.openDiscover(0, 1, '全部'));
          }.width('100%').padding({ left: 20, right: 20 });

          List({ space: 12 }) {
            ForEach(this.personalizedPlaylists, (pl: NeteasePlaylistSummary) => {
              ListItem() {
                Column({ space: 7 }) {
                  Stack({ alignContent: Alignment.BottomEnd }) {
                    TrackCover({ dimension: 124, radius: RADIUS_COVER, imageUrl: resizeNeteaseCover(pl.coverUrl, 300) });
                    Row() {
                      SymbolGlyph($r('sys.symbol.play_fill')).fontSize(13).fontColor([DARK]);
                    }
                    .width(28).height(28).borderRadius(14).justifyContent(FlexAlign.Center)
                    .backgroundColor('#E6A9EFAD').margin({ right: 8, bottom: 8 });
                  }
                  Text(pl.name).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().text)
                    .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width(124);
                }.alignItems(HorizontalAlign.Start)
                  .opacity(this.morphingCardOpacity(pl.id))
                  .onClick((event: ClickEvent) => this.openPlaylistByIdWithMorph(pl.id, pl.name, pl.coverUrl, event));
              }
            }, (pl: NeteasePlaylistSummary) => 'home_rec:' + pl.id);

            ForEach(this.homeUniqueSavedPlaylists(), (pl: NeteasePlaylist) => {
              ListItem() {
                Column({ space: 7 }) {
                  Stack({ alignContent: Alignment.BottomEnd }) {
                    TrackCover({ dimension: 124, radius: RADIUS_COVER, imageUrl: resizeNeteaseCover(pl.coverUrl, 300) });
                    Row() {
                      SymbolGlyph($r('sys.symbol.play_fill')).fontSize(13).fontColor([DARK]);
                    }
                    .width(28).height(28).borderRadius(14).justifyContent(FlexAlign.Center)
                    .backgroundColor('#E6A9EFAD').margin({ right: 8, bottom: 8 });
                  }
                  Text(pl.name).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().text)
                    .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width(124);
                }.alignItems(HorizontalAlign.Start)
                  .opacity(this.morphingCardOpacity(pl.id))
                  .onClick((event: ClickEvent) => this.openPlaylistWithMorph(pl, event));
              }
            }, (pl: NeteasePlaylist) => 'home_pl:' + pl.id);
          }
          .listDirection(Axis.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .height(172)
          .contentStartOffset(20)
          .contentEndOffset(20);
        }
        .width('100%')
        .margin({ top: 20 });

        // QQ Music Official Curated Playlists carousel (100% direct official QQ API!)
        if (this.qqHotPlaylists.length > 0) {
          Column({ space: 12 }) {
            Row() {
              Text('QQ 音乐歌单推荐').fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.t().text);
              Blank();
              Text('QQ 全部榜单 ›')
                .fontSize(13).fontColor(this.t().accent)
                .onClick(() => this.openDiscover(1, 0));
            }.width('100%').padding({ left: 20, right: 20 });

            List({ space: 12 }) {
              ForEach(this.qqHotPlaylists, (pl: NeteasePlaylistSummary) => {
                ListItem() {
                  Column({ space: 7 }) {
                    Stack({ alignContent: Alignment.BottomEnd }) {
                      TrackCover({ dimension: 124, radius: RADIUS_COVER, imageUrl: pl.coverUrl });
                      Row() {
                        SymbolGlyph($r('sys.symbol.play_fill')).fontSize(13).fontColor([DARK]);
                      }
                      .width(28).height(28).borderRadius(14).justifyContent(FlexAlign.Center)
                      .backgroundColor('#E6A9EFAD').margin({ right: 8, bottom: 8 });
                    }
                    Text(pl.name).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().text)
                      .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width(124);
                  }.alignItems(HorizontalAlign.Start)
                    .opacity(this.morphingCardOpacity(pl.id))
                    .onClick((event: ClickEvent) => this.openPlaylistByIdWithMorph(pl.id, pl.name, pl.coverUrl, event));
                }
              }, (pl: NeteasePlaylistSummary) => 'home_qq:' + pl.id);
            }
            .listDirection(Axis.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
            .height(172)
            .contentStartOffset(20)
            .contentEndOffset(20);
          }
          .width('100%')
          .margin({ top: 18 });
        }

        // NetEase Official Style Exploration
        Column({ space: 12 }) {
          Row() {
            Text('按风格探索').fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Blank();
            Text('全部风格 ›')
              .fontSize(13)
              .fontColor(this.t().accent)
              .onClick(() => this.openDiscover(0, 1, '全部'));
          }.width('100%').padding({ left: 20, right: 20 });

          List({ space: 10 }) {
            ForEach(NETEASE_STYLE_PRESETS, (style: NeteaseStylePreset) => {
              ListItem() {
                this.neteaseStyleCard(style);
              }
            }, (style: NeteaseStylePreset) => 'home_style:' + style.name);
          }
          .listDirection(Axis.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .height(74)
          .contentStartOffset(20)
          .contentEndOffset(20);
        }
        .width('100%')
        .padding({ top: 20, bottom: this.dockReserveBottom() });
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .linearGradientBlur(this.topHeaderBlur > 0.04 ? 44 : 18, {
      direction: GradientDirection.Bottom,
      fractionStops: [[1, 0], [0.94, 0.055], [0.58, 0.105], [0.20, 0.15], [0, 0.195], [0, 1]]
    })
    .onDidScroll((_: number, yOffset: number) => {
      this.handlePageScroll(Tab.Home, yOffset, this.homeScroller.currentOffset().yOffset);
    });
  }

  @Builder
  moodCard(item: Shortcut) {
    Stack({ alignContent: Alignment.Start }) {
      Row() {
        Blank();
        Column() {
          SymbolGlyph(item.icon).fontSize(44).fontColor([item.tint]);
        }
        .width(72).height(72).justifyContent(FlexAlign.Center).backgroundColor('#20FFFFFF')
        .borderRadius(36).rotate({ angle: -17 }).margin({ right: -6, top: 24 });
      }.width('100%').height('100%');
      Column({ space: 5 }) {
        Text(item.word).fontWeight(FontWeight.Bold).fontSize(15).fontColor(TEXT);
        Text(item.hint).fontSize(11).fontColor(item.tint);
      }.alignItems(HorizontalAlign.Start).margin({ left: 13 });
    }
    .layoutWeight(1).height(76).backgroundColor(item.tile).borderRadius(RADIUS_CARD).clip(true)
    .accessibilityText('搜索' + item.word).onClick(() => this.startSearch(item.word));
  }

  @Builder
  suggestions() {
    Column() {
      ForEach(SUGGESTIONS, (item: Shortcut) => {
        Row({ space: 12 }) {
          Row() {
            SymbolGlyph(item.icon).fontSize(18).fontColor([item.tint]);
          }
          .width(36).height(36).justifyContent(FlexAlign.Center).backgroundColor(item.tile).borderRadius(11);
          Column({ space: 2 }) {
            Text(item.word).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.t().text);
            Text(item.hint).fontSize(11).fontColor(this.t().muted);
          }.alignItems(HorizontalAlign.Start).layoutWeight(1);
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([this.t().muted]);
        }
        .height(52).width('100%').padding({ right: 4 }).accessibilityText('搜索' + item.word)
        .onClick(() => this.startSearch(item.word));
      }, (item: Shortcut) => item.word);
    }.width('100%');
  }

  // ==================== PAGE 1: 搜索 (上滑搜索框顺势向右上方停靠 + 下方内容高斯模糊) ====================
  @Builder
  floatingSearchInput() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(17).fontColor([this.t().muted]);
      TextInput({ placeholder: '歌曲、歌手或专辑名', text: this.keyword })
        .layoutWeight(1)
        .height(44 - 4 * this.searchScrollProgress)
        .padding({ left: 3, right: 3 })
        .backgroundColor('transparent')
        .fontSize(14)
        .fontColor(this.t().text)
        .placeholderColor(this.t().muted)
        .caretColor(this.t().accent)
        .enterKeyType(EnterKeyType.Search)
        .maxLength(100)
        .onChange((value) => this.keyword = value)
        .onSubmit(() => this.startSearch(this.keyword));
      if (this.keyword.length > 0) {
        CircleIconButton({
          symbol: $r('sys.symbol.xmark'),
          label: '清空搜索',
          iconColor: this.t().muted,
          bgColor: 'transparent',
          btnSize: 30,
          glyphSize: 13,
          onTap: () => this.clearSearch()
        });
      }
      if (this.searchScrollProgress < 0.55) {
        ActionPill({
          label: '搜索',
          selected: true,
          pillHeight: 32,
          onTap: () => this.startSearch(this.keyword)
        });
      } else {
        CircleIconButton({
          symbol: $r('sys.symbol.arrow_right'),
          label: '搜索',
          iconColor: this.t().onAccent,
          bgColor: this.t().accent,
          btnSize: 30,
          glyphSize: 14,
          onTap: () => this.startSearch(this.keyword)
        });
      }
    }
    .width(Math.max(168, (this.shellWidth - 40) - 74 * this.searchScrollProgress))
    .height(46 - 6 * this.searchScrollProgress)
    .padding({ left: 13, right: 6 })
    .borderRadius(23 - 3 * this.searchScrollProgress)
    .backgroundEffect({
      radius: 28,
      saturation: 1.18,
      brightness: this.isDark ? 0.96 : 1.04,
      color: this.t().searchBarTint
    })
    .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line })
    .shadow({ radius: 16, color: this.t().shadowColor, offsetY: 4 })
    .position({
      x: 20 + 74 * this.searchScrollProgress,
      y: (this.topSafeHeight() + 4) - (HEADER_BAR_HEIGHT - 1) * this.searchScrollProgress
    });
  }

  @Builder
  searchHistorySection() {
    if (this.searchHistory.length > 0) {
      Column({ space: 10 }) {
        Row() {
          Text('搜索历史').fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.t().text);
          Blank();
          Row() {
            SymbolGlyph($r('sys.symbol.trash')).fontSize(16).fontColor([this.t().muted]);
          }
          .width(32)
          .height(32)
          .borderRadius(16)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().surface)
          .border(this.isDark ? { width: 0 } : { width: 0.6, color: this.t().line })
          .accessibilityText('清空搜索历史')
          .onClick(() => this.clearSearchHistory());
        }.width('100%');

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.searchHistory, (item: string) => {
            Row({ space: 6 }) {
              Text(item)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().text)
                .constraintSize({ maxWidth: 168 })
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              Row() {
                SymbolGlyph($r('sys.symbol.xmark')).fontSize(9).fontColor([this.t().muted]);
              }
              .width(16)
              .height(16)
              .borderRadius(8)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(this.t().closeBtnBg)
              .onClick(() => this.removeSearchHistoryItem(item));
            }
            .height(32)
            .padding({ left: 12, right: 8 })
            .borderRadius(RADIUS_PILL)
            .backgroundColor(this.t().surface)
            .border(this.isDark ? { width: 0 } : { width: 0.6, color: this.t().line })
            .margin({ right: 8, bottom: 8 })
            .onClick(() => this.startSearch(item));
          }, (item: string) => 'hist:' + item);
        }.width('100%');
      }.width('100%');
    }
  }

  @Builder
  hotSearchRankCard(title: string, accent: string, items: HotSearchItem[], platformId: string) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.t().text);
        Row() {
          SymbolGlyph($r('sys.symbol.flame_fill')).fontSize(12).fontColor([this.t().onAccent]);
        }
        .width(22)
        .height(22)
        .borderRadius(11)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(accent);
        Blank();
        Text(platformId === 'tx' ? 'QQ官方' : '网易云官方')
          .fontSize(10)
          .fontColor(this.t().muted);
      }.width('100%').alignItems(VerticalAlign.Center);

      if (items.length === 0) {
        Column({ space: 8 }) {
          if (this.hotSearchLoading) {
            LoadingProgress().width(24).height(24).color(accent);
          }
          Text(this.hotSearchLoading ? '正在获取实时热搜…' : '暂未获取到热搜榜')
            .fontSize(12)
            .fontColor(this.t().muted);
        }.width('100%').height(220).justifyContent(FlexAlign.Center);
      } else {
        Column({ space: 2 }) {
          ForEach(items.slice(0, 10), (entry: HotSearchItem, idx: number) => {
            Row({ space: 10 }) {
              Text(String(idx + 1))
                .width(18)
                .fontSize(14)
                .fontWeight(idx < 3 ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(idx === 0 ? '#E84961' : (idx < 3 ? accent : this.t().muted))
                .textAlign(TextAlign.Center);
              Text(entry.word)
                .fontSize(14)
                .fontWeight(idx < 3 ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.t().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
              if (entry.badge) {
                Text(entry.badge)
                  .fontSize(9)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(entry.badge === '新' ? this.t().onAccent : '#FFFFFF')
                  .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor(entry.badge === '新' ? accent : '#D94B63');
              }
            }
            .width('100%')
            .height(34)
            .alignItems(VerticalAlign.Center)
            .onClick(() => this.startSearch(entry.query, platformId));
          }, (entry: HotSearchItem, idx: number) => platformId + '_hot:' + idx + ':' + entry.word);
        }.width('100%');
      }
    }
    .width(Math.max(256, Math.round(this.shellWidth * 0.74)))
    .padding({ left: 16, right: 16, top: 15, bottom: 14 })
    .borderRadius(RADIUS_CARD)
    .backgroundColor(this.t().surface)
    .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line })
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  searchResultTabBar() {
    List({ space: 8 }) {
      ListItem() {
        this.searchCategoryChip('综合', SearchResultTab.Composite);
      }
      ListItem() {
        this.searchCategoryChip('歌曲', SearchResultTab.Songs);
      }
      ListItem() {
        this.searchCategoryChip('歌单', SearchResultTab.Playlists);
      }
      ListItem() {
        this.searchCategoryChip('歌手', SearchResultTab.Artists);
      }
      ListItem() {
        this.searchCategoryChip('专辑', SearchResultTab.Albums);
      }
    }
    .listDirection(Axis.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(34);
  }

  @Builder
  searchCategoryChip(label: string, tab: SearchResultTab) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontWeight(this.searchResultTab === tab ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.searchResultTab === tab ? this.t().onAccent : this.t().text);
    }
    .height(32)
    .padding({ left: 16, right: 16 })
    .borderRadius(16)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.searchResultTab === tab ? this.t().accent : this.t().surface)
    .border(this.searchResultTab !== tab && !this.isDark ? { width: 0.6, color: this.t().line } : { width: 0 })
    .onClick(() => this.switchSearchResultTab(tab));
  }

  @Builder
  searchArtistRow(artist: SearchArtistItem, highlightHero: boolean = false) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(highlightHero ? 54 : 48)
          .height(highlightHero ? 54 : 48)
          .borderRadius(highlightHero ? 27 : 24)
          .linearGradient({ angle: 135, colors: [['#2D5944', 0], ['#16281F', 1]] });
        SymbolGlyph($r('sys.symbol.person')).fontSize(22).fontColor([MINT]);
        if (artist.avatarUrl) {
          Image(artist.avatarUrl)
            .width(highlightHero ? 54 : 48)
            .height(highlightHero ? 54 : 48)
            .borderRadius(highlightHero ? 27 : 24)
            .objectFit(ImageFit.Cover)
            .accessibilityLevel('no');
        }
      }
      .width(highlightHero ? 54 : 48)
      .height(highlightHero ? 54 : 48)
      .borderRadius(highlightHero ? 27 : 24)
      .clip(true);

      Column({ space: 4 }) {
        Text(highlightHero ? ('歌手：' + artist.name) : artist.name)
          .fontSize(highlightHero ? 16 : 15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (artist.musicSize > 0 || artist.albumSize > 0) {
          Text(
            (artist.musicSize > 0 ? ('歌曲: ' + artist.musicSize) : '') +
              (artist.musicSize > 0 && artist.albumSize > 0 ? '  |  ' : '') +
              (artist.albumSize > 0 ? ('专辑: ' + artist.albumSize) : '')
          )
            .fontSize(12)
            .fontColor(this.t().muted)
            .maxLines(1);
        } else {
          Text(artist.platform === 'tx' ? 'QQ 音乐官方歌手' : '网易云官方歌手')
            .fontSize(12)
            .fontColor(this.t().muted);
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      Row({ space: 3 }) {
        Text('主页').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.t().accent);
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(11).fontColor([this.t().accent]);
      }
      .height(30)
      .padding({ left: 12, right: 10 })
      .borderRadius(15)
      .backgroundColor(this.t().accentSoftBg);
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.openOfficialEntityFromArtist(artist));
  }

  @Builder
  searchAlbumRow(album: SearchAlbumItem) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(50)
          .height(50)
          .borderRadius(RADIUS_ROW_COVER)
          .linearGradient({ angle: 135, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
        SymbolGlyph($r('sys.symbol.opticaldisc')).fontSize(20).fontColor([MINT]);
        if (album.coverUrl) {
          Image(album.coverUrl)
            .width(50)
            .height(50)
            .borderRadius(RADIUS_ROW_COVER)
            .objectFit(ImageFit.Cover)
            .accessibilityLevel('no');
        }
      }
      .width(50)
      .height(50)
      .borderRadius(RADIUS_ROW_COVER)
      .clip(true);

      Column({ space: 4 }) {
        Text(album.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Text((album.artist || '未知歌手') + (album.publishDate ? ('  |  ' + album.publishDate) : ''))
          .fontSize(12)
          .fontColor(this.t().muted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([this.t().muted]);
    }
    .width('100%')
    .padding({ top: 7, bottom: 7 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.openOfficialEntityFromAlbum(album));
  }

  @Builder
  searchPlaylistRow(pl: NeteasePlaylistSummary) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(50)
          .height(50)
          .borderRadius(RADIUS_ROW_COVER)
          .linearGradient({ angle: 135, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
        SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(20).fontColor([MINT]);
        if (pl.coverUrl) {
          Image(resizeNeteaseCover(pl.coverUrl, 200))
            .width(50)
            .height(50)
            .borderRadius(RADIUS_ROW_COVER)
            .objectFit(ImageFit.Cover)
            .accessibilityLevel('no');
        }
      }
      .width(50)
      .height(50)
      .borderRadius(RADIUS_ROW_COVER)
      .clip(true);

      Column({ space: 4 }) {
        Text(pl.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Text(
          (pl.playCount > 0 ? ('▶ ' + formatPlayCount(pl.playCount) + '  |  ') : '') +
            (pl.trackCount > 0 ? (pl.trackCount + ' 首  |  ') : '') +
            (pl.creator || '官方歌单')
        )
          .fontSize(12)
          .fontColor(this.t().muted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([this.t().muted]);
    }
    .width('100%')
    .padding({ top: 7, bottom: 7 })
    .alignItems(VerticalAlign.Center)
    .opacity(this.morphingCardOpacity(pl.id))
    .onClick((event: ClickEvent) => this.openPlaylistByIdWithMorph(pl.id, pl.name, pl.coverUrl, event));
  }

  @Builder
  searchEngineToolbar() {
    Column({ space: 9 }) {
      // Official Direct Search Platform Pills: 网易云 / QQ音乐 / 酷狗 / 酷我 / 咪咕
      List({ space: 8 }) {
        ForEach(LX_PLATFORMS, (src: MusicSource) => {
          ListItem() {
            ActionPill({
              label: (this.lxSupportsPlatform(src.id) ? '● ' : '') + src.label,
              selected: src.id === this.lxSearchPlatform,
              pillHeight: 32,
              onTap: () => this.changeLxSearchPlatform(src.id)
            });
          }
        }, (src: MusicSource) => 'offplat:' + src.id);
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .height(34);

      if (this.activeQuery) {
        // 5-Tab Result Category Bar: 综合 | 歌曲 | 歌单 | 歌手 | 专辑
        this.searchResultTabBar();
      }
    }.width('100%');
  }

  @Builder
  searchPage() {
    Stack({ alignContent: Alignment.Top }) {
      if (!this.activeQuery) {
        // ==================== SEARCH HOME (Reference Screenshot 4: 搜索历史 + 网易云/QQ 双热搜榜卡片 + 热搜歌单) ====================
        Scroll(this.searchScroller) {
          Column({ space: 18 }) {
            Blank().height(this.topSafeHeight() + 62);
            Column({ space: 14 }) {
              this.searchEngineToolbar();
              this.searchHistorySection();
            }.width('100%').padding({ left: 20, right: 20 });

            // Dual Side-by-Side Official Hot Search Cards (网易云热搜榜 & QQ音乐热搜榜)
            List({ space: 12 }) {
              ListItem() {
                this.hotSearchRankCard('网易云热搜榜', this.t().accent, this.wyHotSearch, 'wy');
              }
              ListItem() {
                this.hotSearchRankCard('QQ音乐热搜榜', this.t().qqAccent, this.qqHotSearch, 'tx');
              }
            }
            .listDirection(Axis.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
            .height(412)
            .contentStartOffset(20)
            .contentEndOffset(20);

            // Hot Search Playlists (热搜歌单 — 网易云 & QQ 音乐热门歌单)
            if (this.hotSearchPlaylistsPairs().length > 0) {
              Column({ space: 12 }) {
                Row() {
                  Text('热搜歌单').fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.t().text);
                  Blank();
                  Text('全部歌单 ›')
                    .fontSize(13)
                    .fontColor(this.t().accent)
                    .onClick(() => this.openDiscover(0, 1, '全部'));
                }.width('100%');

                Column({ space: 14 }) {
                  ForEach(this.hotSearchPlaylistsPairs(), (pair: NeteasePlaylistSummary[]) => {
                    Row({ space: 13 }) {
                      ForEach(pair, (pl: NeteasePlaylistSummary) => {
                        Column({ space: 6 }) {
                          Stack({ alignContent: Alignment.TopStart }) {
                            Column()
                              .width('100%')
                              .height('100%')
                              .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
                            if (pl.coverUrl) {
                              Image(resizeNeteaseCover(pl.coverUrl, 360))
                                .width('100%')
                                .height('100%')
                                .objectFit(ImageFit.Cover)
                                .accessibilityLevel('no');
                            }
                            Row() {
                              Text(pl.id.startsWith('qq:') ? 'QQ音乐' : '网易云')
                                .fontSize(9)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(pl.id.startsWith('qq:') ? DARK : '#EAF4EE')
                                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                                .borderRadius(7)
                                .backgroundColor(pl.id.startsWith('qq:') ? '#E69EE8E5' : '#8C0D1411');
                              Blank();
                              if (pl.playCount > 0) {
                                Row({ space: 3 }) {
                                  SymbolGlyph($r('sys.symbol.play_fill')).fontSize(9).fontColor(['#FFFFFF']);
                                  Text(formatPlayCount(pl.playCount)).fontSize(10).fontWeight(FontWeight.Medium).fontColor('#FFFFFF');
                                }
                                .padding({ left: 6, right: 7, top: 2, bottom: 2 })
                                .borderRadius(9)
                                .backgroundColor('#880D1411');
                              }
                            }
                            .width('100%')
                            .padding({ left: 8, right: 8, top: 8 });
                          }
                          .width('100%')
                          .aspectRatio(1)
                          .borderRadius(RADIUS_COVER)
                          .clip(true);

                          Text(pl.name)
                            .fontSize(13)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(this.t().text)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .width('100%');
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                        .opacity(this.morphingCardOpacity(pl.id))
                        .onClick((event: ClickEvent) => this.openPlaylistByIdWithMorph(pl.id, pl.name, pl.coverUrl, event));
                      }, (pl: NeteasePlaylistSummary) => 'hot_pl:' + pl.id);

                      if (pair.length < 2) {
                        Blank().layoutWeight(1);
                      }
                    }.width('100%').alignItems(VerticalAlign.Top);
                  }, (pair: NeteasePlaylistSummary[], idx: number) => 'hot_pl_row:' + idx + ':' + pair.map((p) => p.id).join('_'));
                }.width('100%');
              }.width('100%').padding({ left: 20, right: 20 });
            }
          }
          .width('100%')
          .padding({ bottom: this.dockReserveBottom() + 40 })
          .alignItems(HorizontalAlign.Start);
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.95, 0.06], [0.60, 0.115], [0.22, 0.165], [0, 0.215], [0, 1]]
        })
        .onDidScroll((_: number, yOffset: number) => {
          this.handlePageScroll(Tab.Search, yOffset, this.searchScroller.currentOffset().yOffset);
        });
      } else if ((this.searching || this.searchCompositeLoading) && this.results.length === 0 &&
        this.searchArtists.length === 0 && this.searchAlbums.length === 0 && this.searchPlaylists.length === 0) {
        Column({ space: 14 }) {
          Blank().height(this.topSafeHeight() + 62);
          this.searchEngineToolbar();
          this.emptyState($r('sys.symbol.magnifyingglass'), '正在搜索',
            '正在通过 ' + sourceLabel(this.lxSearchPlatform) + ' 官方接口检索歌曲、歌手、专辑与歌单…');
        }.width('100%').height('100%').padding({ left: 20, right: 20 });
      } else if (this.searchResultTab === SearchResultTab.Composite) {
        // ==================== TAB 0: 综合搜索结果 (歌手 -> 三张最新专辑 -> 歌曲 -> 歌手 -> 专辑 -> 歌单) ====================
        List({ scroller: this.searchScroller }) {
          ListItem() {
            Column({ space: 10 }) {
              Blank().height(this.topSafeHeight() + 62);
              this.searchEngineToolbar();
            }.width('100%').padding({ bottom: 4 });
          }

          // 1. Lead Artist Card + Their 3 Latest Albums (3-column square grid — Reference Screenshot 1!)
          if (this.searchArtists.length > 0) {
            ListItem() {
              Column({ space: 12 }) {
                this.searchArtistRow(this.searchArtists[0], true);

                if (this.searchTopArtistLatestAlbums.length > 0) {
                  Row({ space: 10 }) {
                    ForEach(this.searchTopArtistLatestAlbums.slice(0, 3), (alb: SearchAlbumItem) => {
                      Column({ space: 6 }) {
                        Stack({ alignContent: Alignment.TopEnd }) {
                          Column()
                            .width('100%')
                            .height('100%')
                            .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
                          if (alb.coverUrl) {
                            Image(alb.coverUrl)
                              .width('100%')
                              .height('100%')
                              .objectFit(ImageFit.Cover)
                              .accessibilityLevel('no');
                          }
                          Text('专辑')
                            .fontSize(9)
                            .fontWeight(FontWeight.Bold)
                            .fontColor('#FFFFFF')
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(6)
                            .backgroundColor('#8C0D1411')
                            .margin({ top: 6, right: 6 });
                        }
                        .width('100%')
                        .aspectRatio(1)
                        .borderRadius(RADIUS_COVER)
                        .clip(true);

                        Text(alb.name)
                          .fontSize(12)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.t().text)
                          .maxLines(2)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .width('100%');
                        if (alb.publishDate) {
                          Text(alb.publishDate)
                            .fontSize(10)
                            .fontColor(this.t().muted)
                            .maxLines(1);
                        }
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start)
                      .onClick(() => this.openOfficialEntityFromAlbum(alb));
                    }, (alb: SearchAlbumItem) => 'top_alb:' + alb.platform + ':' + alb.id);

                    if (this.searchTopArtistLatestAlbums.length < 3) {
                      Blank().layoutWeight(3 - this.searchTopArtistLatestAlbums.length);
                    }
                  }.width('100%').alignItems(VerticalAlign.Top);
                }
              }
              .width('100%')
              .padding({ top: 4, bottom: 14 });
            }
          }

          // 2. Songs Section (歌曲 + Play All Circle Button + Top 6 Tracks + 查看更多)
          if (this.results.length > 0) {
            ListItem() {
              Row({ space: 9 }) {
                Text('歌曲').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text);
                Row() {
                  SymbolGlyph($r('sys.symbol.play_fill')).fontSize(12).fontColor([this.t().onAccent]);
                }
                .width(24)
                .height(24)
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.t().accent)
                .accessibilityText('播放全部搜索歌曲')
                .onClick(() => this.selectSong(this.results[0], this.results));
                Blank();
              }
              .width('100%')
              .padding({ top: 6, bottom: 4 });
            }

            ForEach(this.results.slice(0, 6), (song: Song) => {
              ListItem() {
                SongRowItem({
                  title: song.title,
                  subtitle: song.artist + (song.album ? ' · ' + song.album : ''),
                  coverUrl: this.resolvedThumb(song),
                  isCurrent: this.isCurrentSong(song),
                  isFav: this.isFavorite(song),
                  showMore: true,
                  onPlay: () => this.selectSong(song, this.results),
                  onToggleFav: () => this.favorite(song),
                  onMore: () => this.openDetailSheet(song),
                  onVisible: () => this.fetchThumbnail(song)
                });
              }
            }, (song: Song) => 'comp_s:' + songKey(song));

            if (this.results.length > 6 || this.hasMore) {
              ListItem() {
                Row({ space: 4 }) {
                  Text('查看更多歌曲').fontSize(13).fontColor(this.t().muted);
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([this.t().muted]);
                }
                .width('100%')
                .height(38)
                .justifyContent(FlexAlign.Center)
                .onClick(() => this.switchSearchResultTab(SearchResultTab.Songs));
              }
            }
          }

          // 3. Artists Section
          if (this.searchArtists.length > 0) {
            ListItem() {
              Column({ space: 6 }) {
                Divider().color(this.t().divider).margin({ top: 6, bottom: 6 });
                Text('歌手').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text).width('100%');
              }.width('100%');
            }
            ForEach(this.searchArtists.slice(0, 3), (artist: SearchArtistItem) => {
              ListItem() {
                this.searchArtistRow(artist, false);
              }
            }, (artist: SearchArtistItem) => 'comp_art:' + artist.platform + ':' + artist.id);
            if (this.searchArtists.length > 3 || this.searchArtistsHasMore) {
              ListItem() {
                Row({ space: 4 }) {
                  Text('查看更多').fontSize(13).fontColor(this.t().muted);
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([this.t().muted]);
                }
                .width('100%')
                .height(36)
                .justifyContent(FlexAlign.Center)
                .onClick(() => this.switchSearchResultTab(SearchResultTab.Artists));
              }
            }
          }

          // 4. Albums Section
          if (this.searchAlbums.length > 0) {
            ListItem() {
              Column({ space: 6 }) {
                Divider().color(this.t().divider).margin({ top: 6, bottom: 6 });
                Text('专辑').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text).width('100%');
              }.width('100%');
            }
            ForEach(this.searchAlbums.slice(0, 3), (album: SearchAlbumItem) => {
              ListItem() {
                this.searchAlbumRow(album);
              }
            }, (album: SearchAlbumItem) => 'comp_alb:' + album.platform + ':' + album.id);
            if (this.searchAlbums.length > 3 || this.searchAlbumsHasMore) {
              ListItem() {
                Row({ space: 4 }) {
                  Text('查看更多').fontSize(13).fontColor(this.t().muted);
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([this.t().muted]);
                }
                .width('100%')
                .height(36)
                .justifyContent(FlexAlign.Center)
                .onClick(() => this.switchSearchResultTab(SearchResultTab.Albums));
              }
            }
          }

          // 5. Playlists Section
          if (this.searchPlaylists.length > 0) {
            ListItem() {
              Column({ space: 6 }) {
                Divider().color(this.t().divider).margin({ top: 6, bottom: 6 });
                Text('歌单').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text).width('100%');
              }.width('100%');
            }
            ForEach(this.searchPlaylists.slice(0, 5), (pl: NeteasePlaylistSummary) => {
              ListItem() {
                this.searchPlaylistRow(pl);
              }
            }, (pl: NeteasePlaylistSummary) => 'comp_pl:' + pl.id);
            if (this.searchPlaylists.length > 5 || this.searchPlaylistsHasMore) {
              ListItem() {
                Row({ space: 4 }) {
                  Text('查看更多').fontSize(13).fontColor(this.t().muted);
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([this.t().muted]);
                }
                .width('100%')
                .height(36)
                .justifyContent(FlexAlign.Center)
                .onClick(() => this.switchSearchResultTab(SearchResultTab.Playlists));
              }
            }
          }

          // Fallback Empty Message inside Composite tab if all 4 buckets empty
          if (this.results.length === 0 && this.searchArtists.length === 0 &&
            this.searchAlbums.length === 0 && this.searchPlaylists.length === 0) {
            ListItem() {
              Column({ space: 12 }) {
                this.emptyMessage($r('sys.symbol.magnifyingglass'), '未找到相关内容', '试试切换上方平台（如 QQ音乐 / 网易云）或更换关键词。');
                ActionPill({
                  label: this.lxSearchPlatform === 'tx' ? '切到网易云搜' : '切到 QQ 音乐搜',
                  selected: true,
                  onTap: () => this.changeLxSearchPlatform(this.lxSearchPlatform === 'tx' ? 'wy' : 'tx')
                });
              }.width('100%').padding({ top: 50, bottom: 30 }).alignItems(HorizontalAlign.Center);
            }
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 20, right: 20 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.dockReserveBottom())
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.95, 0.06], [0.60, 0.115], [0.22, 0.165], [0, 0.215], [0, 1]]
        })
        .onDidScroll((scrollOffset: number) => {
          this.handlePageScroll(Tab.Search, scrollOffset, this.searchScroller.currentOffset().yOffset);
        });
      } else if (this.searchResultTab === SearchResultTab.Songs) {
        // ==================== TAB 1: 歌曲 ====================
        List({ scroller: this.searchScroller }) {
          ListItem() {
            Column({ space: 10 }) {
              Blank().height(this.topSafeHeight() + 62);
              this.searchEngineToolbar();
              Text('“' + this.activeQuery + '” · ' + sourceLabel(this.lxSearchPlatform) + ' 歌曲 (' + this.results.length + ' 首)')
                .fontSize(12).fontColor(this.t().muted).width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
            }.width('100%').padding({ bottom: 4 });
          }
          if (this.results.length === 0) {
            ListItem() {
              Column({ space: 12 }) {
                this.emptyMessage($r('sys.symbol.magnifyingglass'), '未找到相关歌曲', this.searchError || '试试切换上方平台或更换关键词。');
                ActionPill({ label: '重试', selected: true, onTap: () => this.runCompositeSearch(this.activeQuery) });
              }.width('100%').padding({ top: 50 }).alignItems(HorizontalAlign.Center);
            }
          } else {
            ForEach(this.results, (song: Song) => {
              ListItem() {
                SongRowItem({
                  title: song.title,
                  subtitle: song.artist + (song.album ? ' · ' + song.album : ''),
                  coverUrl: this.resolvedThumb(song),
                  isCurrent: this.isCurrentSong(song),
                  isFav: this.isFavorite(song),
                  showMore: true,
                  onPlay: () => this.selectSong(song, this.results),
                  onToggleFav: () => this.favorite(song),
                  onMore: () => this.openDetailSheet(song),
                  onVisible: () => this.fetchThumbnail(song)
                });
              }
            }, (song: Song) => songKey(song));
            if (this.hasMore) {
              ListItem() {
                Column({ space: 8 }) {
                  if (this.searching) {
                    LoadingProgress().width(27).height(27).color(this.t().accent);
                  } else {
                    ActionPill({ label: '加载更多歌曲', selected: false, onTap: () => this.search(this.activeQuery, true) });
                  }
                }.width('100%').padding({ top: 10, bottom: 12 }).alignItems(HorizontalAlign.Center);
              }
            }
          }
        }
        .width('100%').height('100%').padding({ left: 20, right: 20 }).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.dockReserveBottom())
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.95, 0.06], [0.60, 0.115], [0.22, 0.165], [0, 0.215], [0, 1]]
        })
        .onDidScroll((scrollOffset: number) => {
          this.handlePageScroll(Tab.Search, scrollOffset, this.searchScroller.currentOffset().yOffset);
        });
      } else if (this.searchResultTab === SearchResultTab.Playlists) {
        // ==================== TAB 2: 歌单 ====================
        List({ scroller: this.searchScroller }) {
          ListItem() {
            Column({ space: 10 }) {
              Blank().height(this.topSafeHeight() + 62);
              this.searchEngineToolbar();
            }.width('100%').padding({ bottom: 4 });
          }
          if (this.searchPlaylists.length === 0) {
            ListItem() {
              Column({ space: 10 }) {
                this.emptyMessage($r('sys.symbol.music_note_list'), '未找到相关歌单', '试试切换网易云 / QQ音乐或更换关键词。');
              }.width('100%').padding({ top: 50 }).alignItems(HorizontalAlign.Center);
            }
          } else {
            ForEach(this.searchPlaylists, (pl: NeteasePlaylistSummary) => {
              ListItem() {
                this.searchPlaylistRow(pl);
              }
            }, (pl: NeteasePlaylistSummary) => 'tab_pl:' + pl.id);
            if (this.searchPlaylistsHasMore) {
              ListItem() {
                Row() {
                  if (this.searchPlaylistsLoading) {
                    LoadingProgress().width(26).height(26).color(this.t().accent);
                  } else {
                    ActionPill({ label: '加载更多歌单', selected: false, onTap: () => this.loadMoreSearchPlaylists() });
                  }
                }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 10, bottom: 12 });
              }
            }
          }
        }
        .width('100%').height('100%').padding({ left: 20, right: 20 }).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.dockReserveBottom())
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.95, 0.06], [0.60, 0.115], [0.22, 0.165], [0, 0.215], [0, 1]]
        })
        .onDidScroll((scrollOffset: number) => {
          this.handlePageScroll(Tab.Search, scrollOffset, this.searchScroller.currentOffset().yOffset);
        });
      } else if (this.searchResultTab === SearchResultTab.Artists) {
        // ==================== TAB 3: 歌手 ====================
        List({ scroller: this.searchScroller }) {
          ListItem() {
            Column({ space: 10 }) {
              Blank().height(this.topSafeHeight() + 62);
              this.searchEngineToolbar();
            }.width('100%').padding({ bottom: 4 });
          }
          if (this.searchArtists.length === 0) {
            ListItem() {
              Column({ space: 10 }) {
                this.emptyMessage($r('sys.symbol.person'), '未找到相关歌手', '试试切换网易云 / QQ音乐或更换关键词。');
              }.width('100%').padding({ top: 50 }).alignItems(HorizontalAlign.Center);
            }
          } else {
            ForEach(this.searchArtists, (artist: SearchArtistItem) => {
              ListItem() {
                this.searchArtistRow(artist, false);
              }
            }, (artist: SearchArtistItem) => 'tab_art:' + artist.platform + ':' + artist.id);
            if (this.searchArtistsHasMore) {
              ListItem() {
                Row() {
                  if (this.searchArtistsLoading) {
                    LoadingProgress().width(26).height(26).color(this.t().accent);
                  } else {
                    ActionPill({ label: '加载更多歌手', selected: false, onTap: () => this.loadMoreSearchArtists() });
                  }
                }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 10, bottom: 12 });
              }
            }
          }
        }
        .width('100%').height('100%').padding({ left: 20, right: 20 }).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.dockReserveBottom())
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.95, 0.06], [0.60, 0.115], [0.22, 0.165], [0, 0.215], [0, 1]]
        })
        .onDidScroll((scrollOffset: number) => {
          this.handlePageScroll(Tab.Search, scrollOffset, this.searchScroller.currentOffset().yOffset);
        });
      } else {
        // ==================== TAB 4: 专辑 ====================
        List({ scroller: this.searchScroller }) {
          ListItem() {
            Column({ space: 10 }) {
              Blank().height(this.topSafeHeight() + 62);
              this.searchEngineToolbar();
            }.width('100%').padding({ bottom: 4 });
          }
          if (this.searchAlbums.length === 0) {
            ListItem() {
              Column({ space: 10 }) {
                this.emptyMessage($r('sys.symbol.opticaldisc'), '未找到相关专辑', '试试切换网易云 / QQ音乐或更换关键词。');
              }.width('100%').padding({ top: 50 }).alignItems(HorizontalAlign.Center);
            }
          } else {
            ForEach(this.searchAlbums, (album: SearchAlbumItem) => {
              ListItem() {
                this.searchAlbumRow(album);
              }
            }, (album: SearchAlbumItem) => 'tab_alb:' + album.platform + ':' + album.id);
            if (this.searchAlbumsHasMore) {
              ListItem() {
                Row() {
                  if (this.searchAlbumsLoading) {
                    LoadingProgress().width(26).height(26).color(this.t().accent);
                  } else {
                    ActionPill({ label: '加载更多专辑', selected: false, onTap: () => this.loadMoreSearchAlbums() });
                  }
                }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 10, bottom: 12 });
              }
            }
          }
        }
        .width('100%').height('100%').padding({ left: 20, right: 20 }).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.dockReserveBottom())
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.95, 0.06], [0.60, 0.115], [0.22, 0.165], [0, 0.215], [0, 1]]
        })
        .onDidScroll((scrollOffset: number) => {
          this.handlePageScroll(Tab.Search, scrollOffset, this.searchScroller.currentOffset().yOffset);
        });
      }
    }
    .width('100%')
    .height('100%');
  }

  // ==================== PAGE 2: 乐库 (统一歌单体系 · 网易云 + QQ 音乐 + 本地) ====================
  @Builder
  importSummaryRow(summary: NeteasePlaylistSummary, _keyPrefix: string) {
    Row({ space: 10 }) {
      TrackCover({ dimension: 42, radius: 10, imageUrl: summary.coverUrl });
      Column({ space: 3 }) {
        Text(summary.name).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.t().text)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
        Text(summary.trackCount + ' 首 · ' + summary.creator + (summary.subscribed ? ' · 收藏' : ''))
          .fontSize(11).fontColor(this.t().muted)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
      }.alignItems(HorizontalAlign.Start).layoutWeight(1);

      if (this.loadingPlaylistId === summary.id) {
        LoadingProgress().width(20).height(20).color(this.t().accent);
      } else {
        Button(this.playlists.some((p) => p.id === summary.id) ? '更新' : '导入', { type: ButtonType.Capsule, stateEffect: false })
          .height(30)
          .padding({ left: 14, right: 14 })
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.playlists.some((p) => p.id === summary.id) ? this.t().text : this.t().onAccent)
          .backgroundColor(this.playlists.some((p) => p.id === summary.id) ? this.t().surfaceAlt : this.t().accent)
          .onClick(() => this.importById(summary.id, false));
      }
    }.width('100%').padding({ top: 7, bottom: 7 }).alignItems(VerticalAlign.Center);
  }

  @Builder
  neteaseImportSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrim)
        .onClick(() => this.closeImportSheet());

      Column() {
        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text('导入歌单')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().text)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(this.neteaseAccount
              ? ('已登录网易云：' + this.neteaseAccount.nickname + ' · 同时支持 QQ 音乐歌单链接')
              : '支持网易云与 QQ 音乐歌单链接 / ID 及网易云账号歌单')
              .fontSize(12)
              .fontColor(this.t().muted)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);

          Row() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([this.t().text]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().closeBtnBg)
          .accessibilityText('关闭导入歌单面板')
          .onClick(() => this.closeImportSheet());
        }
        .width('100%')
        .padding({ left: 22, right: 20, top: 20, bottom: 12 });

        Row() {
          Row({ space: 4 }) {
            Button('我的账号', { type: ButtonType.Capsule, stateEffect: false })
              .layoutWeight(1).height(32).fontSize(12)
              .fontWeight(this.importMode === ImportMode.Account ? FontWeight.Bold : FontWeight.Medium)
              .backgroundColor(this.importMode === ImportMode.Account ? this.t().accent : 'transparent')
              .fontColor(this.importMode === ImportMode.Account ? this.t().onAccent : this.t().muted)
              .onClick(() => {
                this.importMode = ImportMode.Account;
                this.importError = '';
                if (this.neteaseAccount && this.accountPlaylists.length === 0) {
                  this.loadAccountPlaylists(true);
                }
              });
            Button('歌单链接 / ID', { type: ButtonType.Capsule, stateEffect: false })
              .layoutWeight(1).height(32).fontSize(12)
              .fontWeight(this.importMode === ImportMode.Playlist ? FontWeight.Bold : FontWeight.Medium)
              .backgroundColor(this.importMode === ImportMode.Playlist ? this.t().accent : 'transparent')
              .fontColor(this.importMode === ImportMode.Playlist ? this.t().onAccent : this.t().muted)
              .onClick(() => {
                this.importMode = ImportMode.Playlist;
                this.importError = '';
              });
            Button('网易云 UID', { type: ButtonType.Capsule, stateEffect: false })
              .layoutWeight(1).height(32).fontSize(12)
              .fontWeight(this.importMode === ImportMode.UserUid ? FontWeight.Bold : FontWeight.Medium)
              .backgroundColor(this.importMode === ImportMode.UserUid ? this.t().accent : 'transparent')
              .fontColor(this.importMode === ImportMode.UserUid ? this.t().onAccent : this.t().muted)
              .onClick(() => {
                this.importMode = ImportMode.UserUid;
                this.importError = '';
              });
          }
          .width('100%')
          .padding(3)
          .borderRadius(18)
          .backgroundColor(this.t().surfaceInset);
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 8 });

        Stack({ alignContent: Alignment.Top }) {
          Scroll() {
            Column({ space: 12 }) {
              if (this.importMode === ImportMode.Account) {
                if (!this.neteaseAccount) {
                  Column({ space: 12 }) {
                    Text('登录网易云账号后，可直接浏览并一键将你的全部歌单（含隐私与收藏歌单）导入到「我的歌单」。')
                      .fontSize(13).fontColor(this.t().muted).lineHeight(20).width('100%');
                    ActionPill({
                      label: '立即登录网易云',
                      selected: true,
                      onTap: () => {
                        this.loginSheetOpen = true;
                      }
                    });
                  }.width('100%').alignItems(HorizontalAlign.Start).padding({ top: 6, bottom: 8 });
                } else {
                  Row({ space: 8 }) {
                    Text(this.neteaseAccount.nickname + ' 的网易云歌单（' + this.accountPlaylists.length + '）')
                      .fontSize(12).fontColor(this.t().muted).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
                    Text(this.accountPlaylistsLoading ? '加载中…' : '刷新列表')
                      .fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.t().accent)
                      .onClick(() => this.loadAccountPlaylists(false));
                  }.width('100%').alignItems(VerticalAlign.Center);

                  if (this.accountPlaylistsLoading && this.accountPlaylists.length === 0) {
                    Row({ space: 10 }) {
                      LoadingProgress().width(22).height(22).color(this.t().accent);
                      Text('正在读取登录账号下的全部歌单…').fontSize(13).fontColor(this.t().muted);
                    }.width('100%').padding({ top: 18, bottom: 18 });
                  } else if (this.accountPlaylists.length > 0) {
                    Column() {
                      ForEach(this.accountPlaylists, (summary: NeteasePlaylistSummary, index: number) => {
                        Column() {
                          this.importSummaryRow(summary, 'acc_pl');
                          if (index < this.accountPlaylists.length - 1) {
                            Divider().color(this.t().divider).strokeWidth(0.5).margin({ left: 52 });
                          }
                        }.width('100%');
                      }, (summary: NeteasePlaylistSummary) => 'acc_pl:' + summary.id + ':' +
                        (this.loadingPlaylistId === summary.id ? '1' : '0') + ':' +
                        (this.playlists.some((p) => p.id === summary.id) ? 'a' : '0'));
                    }.width('100%');
                  } else {
                    Text('未读取到歌单，点击右上角「刷新列表」重试。')
                      .fontSize(13).fontColor(this.t().muted).width('100%').padding({ top: 14, bottom: 14 });
                  }
                }
              } else {
                if (this.importMode === ImportMode.Playlist) {
                  Row({ space: 8 }) {
                    Text('平台识别').fontSize(12).fontColor(this.t().muted);
                    ActionPill({
                      label: '自动识别',
                      selected: this.importPlatform === 'auto',
                      pillHeight: 28,
                      onTap: () => {
                        this.importPlatform = 'auto';
                      }
                    });
                    ActionPill({
                      label: '网易云',
                      selected: this.importPlatform === 'netease',
                      pillHeight: 28,
                      onTap: () => {
                        this.importPlatform = 'netease';
                      }
                    });
                    ActionPill({
                      label: 'QQ音乐',
                      selected: this.importPlatform === 'qq',
                      pillHeight: 28,
                      onTap: () => {
                        this.importPlatform = 'qq';
                      }
                    });
                  }.width('100%').alignItems(VerticalAlign.Center);
                }

                TextInput({
                  placeholder: this.importMode === ImportMode.Playlist
                    ? '粘贴网易云 / QQ 音乐歌单链接、短链或歌单 ID'
                    : '输入网易云用户 UID 或个人主页链接',
                  text: this.importInput
                })
                  .width('100%').height(46).padding({ left: 13, right: 13 }).backgroundColor(this.t().inputBg).borderRadius(13)
                  .fontSize(13).fontColor(this.t().text).placeholderColor(this.t().muted).caretColor(this.t().accent)
                  .enterKeyType(EnterKeyType.Done)
                  .onChange((value) => {
                    this.importInput = value;
                    this.importError = '';
                  })
                  .onSubmit(() => this.submitImport());

                Row({ space: 8 }) {
                  PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
                    .height(34)
                    .fontSize(12)
                    .iconSize(14)
                    .fontColor('#FFFFFF')
                    .iconColor('#FFFFFF')
                    .backgroundColor('#2B6CF6')
                    .padding({ left: 11, right: 11, top: 7, bottom: 7 })
                    .onClick((_: ClickEvent, result: PasteButtonOnClickResult) => {
                      if (result === PasteButtonOnClickResult.SUCCESS) {
                        this.pastePlaylistLink();
                      } else {
                        this.toast('请长按输入框直接粘贴链接。');
                      }
                    });
                  Blank();
                  if (this.importing) {
                    LoadingProgress().width(24).height(24).color(this.t().accent);
                  } else {
                    Button(this.importMode === ImportMode.Playlist ? '导入到我的歌单' : '查询歌单', { type: ButtonType.Capsule })
                      .height(34).padding({ left: 16, right: 16 }).fontSize(12).fontWeight(FontWeight.Bold)
                      .backgroundColor(this.t().accent).fontColor(this.t().onAccent)
                      .onClick(() => this.submitImport());
                  }
                }.width('100%');

                if (this.importError) {
                  Text(this.importError).fontSize(12).fontColor(this.t().warnText).lineHeight(18).width('100%');
                }

                if (this.importMode === ImportMode.UserUid && this.uidPlaylists.length > 0) {
                  Column({ space: 6 }) {
                    Text('选择要导入的歌单（' + this.uidPlaylists.length + '）')
                      .fontSize(12).fontColor(this.t().muted).width('100%');
                    ForEach(this.uidPlaylists, (summary: NeteasePlaylistSummary, index: number) => {
                      Column() {
                        this.importSummaryRow(summary, 'uid_pl');
                        if (index < this.uidPlaylists.length - 1) {
                          Divider().color(this.t().divider).strokeWidth(0.5).margin({ left: 52 });
                        }
                      }.width('100%');
                    }, (summary: NeteasePlaylistSummary) => 'uid_pl:' + summary.id + ':' +
                      (this.loadingPlaylistId === summary.id ? '1' : '0') + ':' +
                      (this.playlists.some((p) => p.id === summary.id) ? 'a' : '0'));
                  }.width('100%').padding({ top: 4 });
                }
              }
            }
            .width('100%')
            .padding({ left: 20, right: 20, top: 8, bottom: Math.max(26, this.navIndicatorHeight + 14) });
          }
          .width('100%')
          .constraintSize({ maxHeight: '66%' })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring);

          Column()
            .width('100%')
            .height(14)
            .linearGradient({
              angle: 180,
              colors: [[this.t().sheetTopFade0, 0], [this.t().sheetTopFade1, 1]]
            })
            .hitTestBehavior(HitTestMode.None);
        }
        .width('100%');
      }
      .width('100%')
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor(this.t().sheetBg)
      .clip(true)
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.translate({ y: 380 }).combine(TransitionEffect.OPACITY)
            .animation({ curve: curves.springMotion(0.32, 0.88) }),
          TransitionEffect.translate({ y: 260 }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 125, curve: Curve.EaseIn })
        )
      );
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.EaseOut }),
        TransitionEffect.OPACITY.animation({ duration: 115, curve: Curve.EaseIn })
      )
    );
  }

  @Builder
  webSheetPosterCard(sheet: WebSheetSummary) {
    Column({ space: 7 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Stack({ alignContent: Alignment.Center }) {
          Column() {
            SymbolGlyph($r('sys.symbol.website')).fontSize(38).fontColor([MINT]);
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
            .linearGradient({ angle: 145, colors: [['#234840', 0], ['#132422', 1]] });
          if (sheet.cover) {
            Image(sheet.cover)
              .width('100%').height('100%').objectFit(ImageFit.Cover).accessibilityLevel('no');
          }
        }.width('100%').height('100%');

        Text('网页')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(DARK)
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .borderRadius(9)
          .backgroundColor('#E6A9EFAD')
          .margin({ top: 8, right: 8 });
      }.width('100%').aspectRatio(1).borderRadius(RADIUS_COVER).clip(true);

      Text(sheet.name).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.t().text)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%');
      Text(sheet.loaded ? (sheet.trackCount + ' 首 · ' + sheet.creator) : ('点击加载 · ' + sheet.creator))
        .fontSize(11).fontColor(this.t().muted)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%');
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .opacity(this.morphingCardOpacity('web:' + sheet.sheetIndex))
    .onClick((event: ClickEvent) => this.openWebSheetWithMorph(sheet, event));
  }

  @Builder
  playlistPosterCard(pl: NeteasePlaylist) {
    Column({ space: 7 }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Stack({ alignContent: Alignment.Center }) {
          Column() {
            SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(42).fontColor([MINT]);
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
            .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
          if (pl.coverUrl) {
            Image(resizeNeteaseCover(pl.coverUrl, 400))
              .width('100%').height('100%').objectFit(ImageFit.Cover).accessibilityLevel('no');
          }
        }.width('100%').height('100%');

        Row() {
          Text(this.playlistPlatformBadge(pl))
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.playlistPlatformBadge(pl) === 'QQ音乐' ? DARK : '#EAF4EE')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(7)
            .backgroundColor(this.playlistPlatformBadge(pl) === 'QQ音乐' ? '#E6A9EFAD' : '#8C0D1411');
          Blank();
          if (pl.playCount > 0) {
            Row({ space: 3 }) {
              SymbolGlyph($r('sys.symbol.play_fill')).fontSize(9).fontColor(['#FFFFFF']);
              Text(formatPlayCount(pl.playCount)).fontSize(10).fontWeight(FontWeight.Medium).fontColor('#FFFFFF');
            }
            .padding({ left: 6, right: 7, top: 2, bottom: 2 }).borderRadius(9)
            .backgroundColor('#880D1411');
          }
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 8 });
      }.width('100%').aspectRatio(1).borderRadius(RADIUS_COVER).clip(true);

      Text(pl.name).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.t().text)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%');
      Text(pl.songs.length + ' 首 · ' + pl.creator).fontSize(11).fontColor(this.t().muted)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%');
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .opacity(this.morphingCardOpacity(pl.id))
    .onClick((event: ClickEvent) => this.openPlaylistWithMorph(pl, event));
  }

  @Builder
  libraryPage() {
    Scroll(this.libraryScroller) {
      Column({ space: 16 }) {
        Blank().height(this.topSafeHeight() + 2);

        // My Favorites Hero Card
        Row({ space: 14 }) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width(58).height(58).borderRadius(RADIUS_COVER)
              .linearGradient({ angle: 135, colors: [['#2F6E4E', 0], ['#1B3C2D', 1]] });
            if (this.neteaseAccount && this.cloudLikePlaylistCover) {
              Image(resizeNeteaseCover(this.cloudLikePlaylistCover, 200))
                .width(58).height(58).borderRadius(RADIUS_COVER).objectFit(ImageFit.Cover).opacity(0.65);
            }
            SymbolGlyph($r('sys.symbol.heart_fill')).fontSize(26).fontColor([this.neteaseAccount ? '#FF647A' : MINT]);
          }.width(58).height(58).borderRadius(RADIUS_COVER).clip(true);
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text(this.neteaseAccount ? this.cloudLikePlaylistName : '我喜欢的音乐')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              if (this.neteaseAccount) {
                Text('网易云同步')
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().onAccent)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor(this.t().accent);
              }
            }.alignItems(VerticalAlign.Center);
            Text(this.neteaseAccount
              ? (this.cloudLikeSyncing
                ? '正在同步网易云喜欢歌单…'
                : ((this.cloudLikeTotalCount || this.saved.length) + ' 首云端红心 · ' + this.neteaseAccount.nickname))
              : '登录网易云账号，红心与喜欢歌单实时同步')
              .fontSize(12)
              .fontColor(this.t().muted)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }.alignItems(HorizontalAlign.Start).layoutWeight(1);
          if (this.neteaseAccount && this.saved.length > 0) {
            CircleIconButton({
              symbol: $r('sys.symbol.play_fill'),
              label: '播放全部喜欢',
              iconColor: this.t().onAccent,
              bgColor: this.t().accent,
              btnSize: 36,
              glyphSize: 15,
              onTap: () => this.selectSong(this.saved[0], this.saved)
            });
          } else {
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.t().accent]);
          }
        }
        .width('100%').padding(14).backgroundColor(this.t().surface).borderRadius(RADIUS_CARD)
        .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line })
        .onClick(() => {
          if (!this.neteaseAccount) {
            this.loginSheetOpen = true;
          } else {
            this.openOverlay(OverlayMode.Favorites);
          }
        });

        // NetEase & QQ Music Official Charts & Playlist Square Entry Banner
        Row({ space: 14 }) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width(54).height(54).borderRadius(RADIUS_COVER)
              .linearGradient({ angle: 135, colors: [['#31625A', 0], ['#1B3442', 1]] });
            SymbolGlyph($r('sys.symbol.flame_fill')).fontSize(24).fontColor(['#9EE8E5']);
          }
          Column({ space: 4 }) {
            Text('网易云 & QQ 音乐榜单广场').fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Text('网易云 65 个官方榜 · QQ 音乐 30 官方榜 · 精选歌单').fontSize(12).fontColor(this.t().muted);
          }.alignItems(HorizontalAlign.Start).layoutWeight(1);
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.t().accent]);
        }
        .width('100%').padding(14).backgroundColor(this.t().surface).borderRadius(RADIUS_CARD)
        .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line })
        .onClick(() => this.openDiscover(0, 0));

        // Unified Playlists section
        Row({ space: 12 }) {
          Text('我的歌单').fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.t().text);
          if (this.playlists.length > 0) {
            Text('· ' + this.playlists.length).fontSize(15).fontColor(this.t().muted);
          }
          Blank();
          if (this.playlists.some((item) => !item.isLocal)) {
            Text('刷新全部')
              .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().qqAccent)
              .onClick(() => this.refreshAllPlaylists());
          }
          Text('+ 导入歌单')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().accent)
            .onClick(() => this.openImportSheet());
        }.width('100%').alignItems(VerticalAlign.Center);

        if (this.playlists.length > 0) {
          Column({ space: 16 }) {
            ForEach(this.playlistPairs(), (pair: NeteasePlaylist[]) => {
              Row({ space: 14 }) {
                this.playlistPosterCard(pair[0]);
                if (pair.length > 1) {
                  this.playlistPosterCard(pair[1]);
                } else {
                  Blank().layoutWeight(1);
                }
              }.width('100%').alignItems(VerticalAlign.Top);
            }, (pair: NeteasePlaylist[]) => 'pair:' + pair.map((p) => p.id + '_' + p.updatedAt).join('|'));
          }.width('100%');
        } else {
          Column({ space: 10 }) {
            this.emptyMessage($r('sys.symbol.music_note_list'), '还没有歌单',
              '支持导入网易云或 QQ 音乐歌单链接、歌单 ID，或从网易云账号一键同步。');
          }
          .width('100%').padding({ top: 18, bottom: 12 });
        }
      }
      .width('100%').padding({ left: 20, right: 20, bottom: this.dockReserveBottom() }).alignItems(HorizontalAlign.Start);
    }
    .width('100%').height('100%').align(Alignment.TopStart).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
    .linearGradientBlur(44, {
      direction: GradientDirection.Bottom,
      fractionStops: [[1, 0], [0.94, 0.055], [0.58, 0.105], [0.20, 0.15], [0, 0.195], [0, 1]]
    })
    .onDidScroll((_: number, yOffset: number) => {
      this.handlePageScroll(Tab.Library, yOffset, this.libraryScroller.currentOffset().yOffset);
    });
  }

  // ==================== PAGE 3: 设置 (外观主题 · LX 音源为主 · 单 API 通道 · 网页端弹窗兜底) ====================
  @Builder
  themeOptionPill(mode: ThemePreference, label: string, icon: Resource) {
    Row({ space: 5 }) {
      SymbolGlyph(icon)
        .fontSize(14)
        .fontColor([this.themeMode === mode ? this.t().onAccent : this.t().muted]);
      Text(label)
        .fontSize(13)
        .fontWeight(this.themeMode === mode ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.themeMode === mode ? this.t().onAccent : this.t().textSecondary);
    }
    .layoutWeight(1)
    .height(38)
    .justifyContent(FlexAlign.Center)
    .borderRadius(19)
    .backgroundColor(this.themeMode === mode ? this.t().accent : 'transparent')
    .onClick(() => this.applyThemeMode(mode));
  }

  @Builder
  settingsPage() {
    Scroll(this.settingsScroller) {
      Column({ space: 14 }) {
        Blank().height(this.topSafeHeight() + 2);

        // Card 0: Appearance Theme Switcher (跟随系统 / 浅色 / 深色)
        Column({ space: 12 }) {
          Row({ space: 10 }) {
            Row() {
              SymbolGlyph(this.isDark ? $r('sys.symbol.moon') : $r('sys.symbol.sun_max'))
                .fontSize(18)
                .fontColor([this.t().accent]);
            }
            .width(36)
            .height(36)
            .borderRadius(12)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.t().accentSoftBg);

            Column({ space: 2 }) {
              Text('外观主题')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().text);
              Text(this.themeMode === 'system'
                ? ('当前跟随系统 · ' + (this.isDark ? '深色模式' : '浅色模式'))
                : ('已固定为' + (this.isDark ? '深色模式' : '浅色模式')))
                .fontSize(12)
                .fontColor(this.t().muted);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);

            Text(this.isDark ? '夜间' : '白天')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().accent)
              .padding({ left: 9, right: 9, top: 3, bottom: 3 })
              .borderRadius(10)
              .backgroundColor(this.t().accentSoftBg);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          Row({ space: 4 }) {
            this.themeOptionPill('system', '跟随系统', $r('sys.symbol.gearshape'));
            this.themeOptionPill('light', '浅色', $r('sys.symbol.sun_max'));
            this.themeOptionPill('dark', '深色', $r('sys.symbol.moon'));
          }
          .width('100%')
          .padding(4)
          .borderRadius(23)
          .backgroundColor(this.t().surfaceInset);
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.t().surface)
        .borderRadius(RADIUS_CARD)
        .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line });

        // Card 1: LX Music Primary Source Hub (Hero Card)
        Column({ space: 13 }) {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width(42)
                .height(42)
                .borderRadius(14)
                .linearGradient({ angle: 135, colors: [['#2C5E44', 0], ['#193528', 1]] });
              SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(20).fontColor([MINT]);
            }

            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text('LX Music 主音源')
                  .fontSize(17)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().text);
                Text(this.isLxPlaybackReady()
                  ? '运行中'
                  : (this.lxRuntimeStatus.state === 'loading'
                    ? '初始化中'
                    : (this.lxRuntimeStatus.state === 'error' ? '异常' : '未启用')))
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.isLxPlaybackReady()
                    ? this.t().onAccent
                    : (this.lxRuntimeStatus.state === 'error' ? this.t().errorText : this.t().muted))
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                  .borderRadius(8)
                  .backgroundColor(this.isLxPlaybackReady() ? this.t().accent : this.t().surfaceAlt);
              }
              .alignItems(VerticalAlign.Center);

              Text(this.activeLxRecord()
                ? (this.activeLxRecord()!.name + ' v' + this.activeLxRecord()!.version + ' · ' + this.lxRuntimeStatus.message)
                : ('已导入 ' + this.lxScripts.length + ' 个脚本 · 导入任意洛雪 .js 音源即为主播放源'))
                .fontSize(12)
                .fontColor(this.lxRuntimeStatus.state === 'error' ? this.t().errorText : this.t().muted)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          if (this.lxRuntimeStatus.platforms.length > 0) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.lxRuntimeStatus.platforms, (plat: LxSourcePlatformInfo) => {
                Text(sourceLabel(plat.key))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().accent)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(8)
                  .backgroundColor(this.t().accentSoftBg)
                  .margin({ right: 6, bottom: 4 });
              }, (plat: LxSourcePlatformInfo) => 'setlx:' + plat.key);
            }
            .width('100%');
          }

          // Clear 3-Tier Playback Priority Flow Strip
          Row({ space: 6 }) {
            Text('① LX 主音源')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.isLxPlaybackReady() ? this.t().accent : this.t().text)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(8)
              .backgroundColor(this.isLxPlaybackReady() ? this.t().accentSoftBg : this.t().surfaceAlt);
            Text('›').fontSize(12).fontColor(this.t().muted);
            Text('② 备用 API')
              .fontSize(11)
              .fontColor(this.t().textSecondary)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(8)
              .backgroundColor(this.t().surfaceAlt);
            Text('›').fontSize(12).fontColor(this.t().muted);
            Text('③ 网页弹窗兜底')
              .fontSize(11)
              .fontColor(this.t().qqAccent)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(8)
              .backgroundColor(this.t().surfaceAlt);
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .borderRadius(12)
          .backgroundColor(this.t().surfaceInset)
          .alignItems(VerticalAlign.Center);

          Row({ space: 8 }) {
            Button(this.lxScripts.length > 0 ? '管理 / 切换 LX 音源' : '导入 LX Music 音源 (.js / 链接)', {
              type: ButtonType.Capsule,
              stateEffect: false
            })
              .layoutWeight(1)
              .height(38)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().onAccent)
              .backgroundColor(this.t().accent)
              .onClick(() => {
                this.lxManagerOpen = true;
              });

            if (this.activeLxSourceId) {
              Button(this.lxTesting ? '测速中…' : '解析测速', { type: ButtonType.Capsule, stateEffect: false })
                .height(38)
                .padding({ left: 16, right: 16 })
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().text)
                .backgroundColor(this.t().surfaceAlt)
                .enabled(!this.lxTesting && this.isLxPlaybackReady())
                .onClick(() => this.runLxActiveProbe());
            }
          }
          .width('100%');

          if (this.lxProbeResult.detail) {
            Text((this.lxProbeResult.ok ? '✓ ' : '✗ ') + this.lxProbeResult.detail)
              .fontSize(12)
              .fontColor(this.lxProbeResult.ok ? this.t().accent : this.t().errorText)
              .width('100%');
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.t().surface)
        .borderRadius(RADIUS_CARD)
        .border({ width: 1, color: this.isLxPlaybackReady() ? this.t().accent : this.t().line });

        // Card 1.5: Cloudflare KV Bidirectional Source Sync (Admin Push + Everyone Auto-Pull)
        Column({ space: 11 }) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(17).fontColor([this.t().accent]);
            Text('云端 KV 音源与 API 同步')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().text)
              .layoutWeight(1);
            ActionPill({
              label: this.cloudAutoSync ? '启动自动拉取：开' : '启动自动拉取：关',
              selected: this.cloudAutoSync,
              onTap: () => {
                this.cloudAutoSync = !this.cloudAutoSync;
                this.store(this.cloudAutoSync ? '已开启启动时自动拉取云端 KV 配置' : '已关闭启动自动拉取');
              }
            });
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          Text(this.cloudSyncStatusText ||
            (this.cloudConfigUpdatedAt > 0
              ? ('最近同步：' + formatCloudSyncTime(this.cloudConfigUpdatedAt) + ' · 与网页版 symusic.531741.xyz 共用 KV')
              : '连接 symusic.531741.xyz 的 Cloudflare KV，一处更新即可在鸿蒙端、网页版播放器与分享页同步生效。'))
            .fontSize(12)
            .lineHeight(18)
            .fontColor(this.t().muted)
            .width('100%');

          Row({ space: 8 }) {
            Button(this.cloudSyncBusy ? '同步中…' : '从云端 KV 拉取最新配置', {
              type: ButtonType.Capsule,
              stateEffect: false
            })
              .layoutWeight(1)
              .height(38)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().onAccent)
              .backgroundColor(this.t().accent)
              .enabled(!this.cloudSyncBusy)
              .onClick(() => {
                this.syncCloudSourcesFromKv(true);
              });
          }
          .width('100%');

          Divider().color(this.t().line);

          Text('站长推送（需 Cloudflare Secret 管理密码）')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().textSecondary)
            .width('100%');

          Row({ space: 8 }) {
            TextInput({ text: this.cloudAdminPassword, placeholder: '输入站长管理密码' })
              .layoutWeight(1)
              .height(40)
              .type(InputType.Password)
              .fontSize(13)
              .fontColor(this.t().text)
              .placeholderColor(this.t().muted)
              .caretColor(this.t().accent)
              .backgroundColor(this.t().inputBg)
              .borderRadius(12)
              .onChange((val: string) => {
                this.cloudAdminPassword = val;
              });

            Button(this.cloudSyncBusy ? '推送中…' : '推送到 KV', {
              type: ButtonType.Capsule,
              stateEffect: false
            })
              .height(40)
              .padding({ left: 16, right: 16 })
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().text)
              .backgroundColor(this.t().surfaceAlt)
              .enabled(!this.cloudSyncBusy && this.cloudAdminPassword.trim().length > 0)
              .onClick(() => {
                this.pushCloudSourcesToKv();
              });
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          Text('推送后将同步当前已导入的 ' + this.lxScripts.length + ' 个 LX 音源、当前启用项及备用 API 地址，所有打开网页版和 App 的用户均可默认只读获取。')
            .fontSize(11)
            .lineHeight(16)
            .fontColor(this.t().muted)
            .width('100%');
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.t().surface)
        .borderRadius(RADIUS_CARD)
        .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line });

        // Card 2: Unified Preferred Quality & Web Fallback Power Control
        Column({ space: 12 }) {
          Row() {
            Text('全局首选音质').fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Blank();
            Text(qualityLabel(this.quality))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().accent);
          }.width('100%').alignItems(VerticalAlign.Center);

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(BITRATES, (value: number) => {
              Row() {
                ActionPill({
                  label: qualityLabel(value),
                  selected: value === this.quality,
                  onTap: () => this.applyUnifiedQuality(value)
                });
              }.margin({ right: 8, bottom: 8 });
            }, (value: number) => 'uni_br:' + value.toString());
          }.width('100%');

          Text('统一作用于 LX 主音源、备用 API 与网页端兜底（16bit = FLAC，24bit = Hi-Res，不支持时自动向下兼容）。')
            .fontSize(12).fontColor(this.t().muted).lineHeight(18).width('100%');

          Divider().color(this.t().line);

          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.website')).fontSize(15).fontColor([this.t().qqAccent]);
            Text('GD 音乐台网页端兜底').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.t().text).layoutWeight(1);
            Text(!this.webPlayerMounted
              ? '未启动 · 0 内存'
              : (this.webEngineSleeping ? '休眠中' : '运行中'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(!this.webPlayerMounted ? this.t().accent : (this.webEngineSleeping ? this.t().qqAccent : this.t().warnText))
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(9)
              .backgroundColor(this.t().surfaceInset);
          }.width('100%').alignItems(VerticalAlign.Center);

          Text('仅在 LX 音源与备用 API 均失败时弹出确认框，经你同意后才加载网页端。')
            .fontSize(12).fontColor(this.t().muted).lineHeight(17).width('100%');

          Row({ space: 8 }) {
            ActionPill({
              label: this.webAutoRelease ? '闲置自动释放：开' : '闲置自动释放：关',
              selected: this.webAutoRelease,
              onTap: () => {
                this.webAutoRelease = !this.webAutoRelease;
                this.store(this.webAutoRelease
                  ? '已开启网页内核闲置自动释放'
                  : '已关闭自动释放');
                this.scheduleWebPowerCheck();
              }
            });
            if (this.webPlayerMounted) {
              ActionPill({
                label: '立即释放内存',
                selected: false,
                onTap: () => this.releaseWebEngineKeepCache(true)
              });
            }
            Blank();
            Text('打开网页 ›')
              .fontSize(12)
              .fontColor(this.t().muted)
              .onClick(() => this.openInAppGdWeb());
          }.width('100%').alignItems(VerticalAlign.Center);
        }
        .width('100%').padding(16).backgroundColor(this.t().surface).borderRadius(RADIUS_CARD)
        .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line });

        // Card 3: Single Backup API Channel
        Column({ space: 11 }) {
          Row() {
            Text('备用 API 通道').fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Blank();
            Text('近 5 分钟 ' + this.api.recentRequestCount() + ' / 50')
              .fontSize(11)
              .fontColor(this.t().muted);
          }.width('100%').alignItems(VerticalAlign.Center);

          TextInput({ text: this.endpointDraft, placeholder: DEFAULT_ENDPOINT })
            .width('100%').height(44).type(InputType.URL).fontSize(13)
            .backgroundColor(this.t().inputBg).borderRadius(12).fontColor(this.t().text).placeholderColor(this.t().muted).caretColor(this.t().accent)
            .cancelButton({ style: CancelButtonStyle.INPUT })
            .enterKeyType(EnterKeyType.Done).onChange((value) => {
              this.endpointDraft = value;
              this.endpointError = '';
            })
            .onSubmit(() => this.saveEndpoint(this.endpointDraft));

          Text(this.endpointError || '仅保留 1 个 GD 兼容备用音频接口；搜索、歌单、封面与歌词全部直连官方接口，仅获取音频流时按需调用。')
            .fontSize(12).fontColor(this.endpointError ? this.t().warnText : this.t().muted).lineHeight(18).width('100%');

          Row({ space: 8 }) {
            ActionPill({ label: '保存地址', selected: true, onTap: () => this.saveEndpoint(this.endpointDraft) });
            ActionPill({ label: '恢复默认', selected: false, onTap: () => this.saveEndpoint(DEFAULT_ENDPOINT) });
            ActionPill({
              label: this.apiTesting ? '检测中…' : '测试连通性',
              selected: false,
              onTap: () => this.runApiConnectivityTest()
            });
          }.width('100%');

          if (this.apiTesting || this.apiProbeResults.length > 0) {
            Column({ space: 8 }) {
              if (this.apiTesting) {
                Row({ space: 8 }) {
                  LoadingProgress().width(18).height(18).color(this.t().accent);
                  Text('正在测试备用音频 API、网易云与 QQ 音乐官方直连…').fontSize(12).fontColor(this.t().muted);
                }.width('100%').padding({ top: 2, bottom: 2 });
              } else {
                ForEach(this.apiProbeResults, (res: ApiProbeResult) => {
                  Row({ space: 8 }) {
                    Column()
                      .width(8)
                      .height(8)
                      .borderRadius(4)
                      .backgroundColor(res.state === 'ok' ? this.t().accent : (res.state === 'warn' ? this.t().warnText : this.t().errorText));
                    Text(res.name)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.t().text)
                      .layoutWeight(1);
                    Text(res.detail)
                      .fontSize(12)
                      .fontColor(res.state === 'ok' ? this.t().accent : (res.state === 'warn' ? this.t().warnText : this.t().errorText));
                  }.width('100%');
                }, (res: ApiProbeResult) => 'probe:' + res.name + ':' + res.latencyMs + ':' + res.state);
              }
            }
            .width('100%')
            .padding(12)
            .borderRadius(14)
            .backgroundColor(this.t().surfaceInset);
          }
        }
        .width('100%').padding(16).backgroundColor(this.t().surface).borderRadius(RADIUS_CARD)
        .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line });

        // Card 4: NetEase Account & Cloud Liked Playlist Sync
        Column({ space: 12 }) {
          if (this.neteaseAccount) {
            Row({ space: 12 }) {
              if (this.neteaseAccount.avatarUrl) {
                Image(this.neteaseAccount.avatarUrl)
                  .width(42)
                  .height(42)
                  .borderRadius(21)
                  .objectFit(ImageFit.Cover);
              } else {
                Row() {
                  SymbolGlyph($r('sys.symbol.heart_fill')).fontSize(18).fontColor(['#FF526B']);
                }
                .width(42)
                .height(42)
                .borderRadius(21)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.t().surfaceAlt);
              }
              Column({ space: 3 }) {
                Row({ space: 6 }) {
                  Text(this.neteaseAccount.nickname)
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Text('已绑定')
                    .fontSize(10)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().onAccent)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(6)
                    .backgroundColor(this.t().accent);
                }.alignItems(VerticalAlign.Center);
                Text('网易云红心同步：' + (this.cloudLikeTotalCount || this.saved.length) + ' 首 · 已接入 ' + this.playlists.length + ' 个歌单')
                  .fontSize(12)
                  .fontColor(this.t().muted)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }.alignItems(HorizontalAlign.Start).layoutWeight(1);
            }.width('100%').alignItems(VerticalAlign.Center);

            Row({ space: 8 }) {
              ActionPill({
                label: this.cloudLikeSyncing ? '同步中…' : '同步喜欢歌单',
                selected: true,
                onTap: () => this.syncNeteaseLikedPlaylist(false)
              });
              ActionPill({ label: '刷新歌单', selected: false, onTap: () => this.refreshAllPlaylists() });
              ActionPill({ label: '退出登录', selected: false, onTap: () => this.logoutNeteaseAccount() });
            }.width('100%');
          } else {
            Row({ space: 10 }) {
              Column({ space: 3 }) {
                Text('网易云账号与红心同步').fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.t().text);
                Text('登录后红心实时同步至网易云「我喜欢的音乐」，支持一键导入账号歌单')
                  .fontSize(12)
                  .fontColor(this.t().muted)
                  .lineHeight(18);
              }.alignItems(HorizontalAlign.Start).layoutWeight(1);
            }.width('100%');
            Row({ space: 8 }) {
              ActionPill({
                label: '登录网易云',
                selected: true,
                onTap: () => {
                  this.loginSheetOpen = true;
                }
              });
              ActionPill({ label: '刷新歌单', selected: false, onTap: () => this.refreshAllPlaylists() });
            }.width('100%');
          }
        }
        .width('100%').padding(16).backgroundColor(this.t().surface).borderRadius(RADIUS_CARD)
        .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line });

        // Card 5: Compact About Footer
        Column({ space: 5 }) {
          Row() {
            Text('声屿Music').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Blank();
            Text('v1.4.0').fontSize(12).fontColor(this.t().accent);
          }.width('100%');
          Text('基于 HarmonyOS 沉浸光感设计打造。搜索、歌单、榜单、歌词与封面全面直连网易云与 QQ 音乐官方接口；仅在播放与下载音频时按序调用 LX 主音源、单通道备用 API 与网页端确认兜底，仅供个人学习交流。')
            .fontSize(12).fontColor(this.t().muted).lineHeight(18).width('100%');
        }
        .width('100%').padding(14).backgroundColor(this.t().surface).borderRadius(RADIUS_CARD)
        .border(this.isDark ? { width: 0 } : { width: 0.7, color: this.t().line })
        .margin({ bottom: this.dockReserveBottom() });
      }
      .width('100%').padding({ left: 20, right: 20 }).alignItems(HorizontalAlign.Start);
    }
    .width('100%').height('100%').align(Alignment.TopStart).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
    .linearGradientBlur(44, {
      direction: GradientDirection.Bottom,
      fractionStops: [[1, 0], [0.94, 0.055], [0.58, 0.105], [0.20, 0.15], [0, 0.195], [0, 1]]
    })
    .onDidScroll((_: number, yOffset: number) => {
      this.handlePageScroll(Tab.Settings, yOffset, this.settingsScroller.currentOffset().yOffset);
    });
  }

  @Builder
  webFallbackConfirmModal() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrim)
        .onClick(() => this.dismissWebFallbackPrompt());

      Column({ space: 14 }) {
        Row({ space: 10 }) {
          Row() {
            SymbolGlyph($r('sys.symbol.website')).fontSize(19).fontColor([this.t().qqAccent]);
          }
          .width(38)
          .height(38)
          .borderRadius(13)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().surfaceAlt);

          Column({ space: 2 }) {
            Text('使用网页端兜底加载？')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().text);
            Text('LX 音源与备用 API 均未能直接播放')
              .fontSize(11)
              .fontColor(this.t().muted);
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        if (this.webFallbackSong) {
          Row({ space: 10 }) {
            TrackCover({
              dimension: 44,
              radius: 10,
              imageUrl: this.resolvedThumb(this.webFallbackSong)
            });
            Column({ space: 3 }) {
              Text(this.webFallbackSong.title)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              Text(this.webFallbackSong.artist + (this.webFallbackSong.album ? ' · ' + this.webFallbackSong.album : ''))
                .fontSize(12)
                .fontColor(this.t().muted)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
          }
          .width('100%')
          .padding(10)
          .borderRadius(12)
          .backgroundColor(this.t().surfaceInset)
          .alignItems(VerticalAlign.Center);
        }

        Text(this.webFallbackReason + '\n是否启用 GD 音乐台网页端尝试加载这首音乐？（退出播放后闲置会自动释放内存）')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.t().textSecondary)
          .width('100%');

        Row({ space: 10 }) {
          Button('暂不使用', { type: ButtonType.Capsule, stateEffect: false })
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().text)
            .backgroundColor(this.t().surfaceAlt)
            .onClick(() => this.dismissWebFallbackPrompt());

          Button('使用网页端加载', { type: ButtonType.Capsule, stateEffect: false })
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().onAccent)
            .backgroundColor(this.t().accent)
            .onClick(() => this.confirmWebFallbackPlayback());
        }
        .width('100%');

        Row() {
          Text(this.activeLxSourceId ? '切换 / 测速 LX 音源 ›' : '还没有 LX 音源？去导入 .js ›')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().accent)
            .onClick(() => {
              this.dismissWebFallbackPrompt();
              this.lxManagerOpen = true;
            });
        }
        .width('100%')
        .justifyContent(FlexAlign.Center);
      }
      .width('86%')
      .constraintSize({ maxWidth: 360 })
      .padding(18)
      .borderRadius(RADIUS_CARD)
      .backgroundColor(this.t().sheetBg)
      .border({ width: 1, color: this.t().borderSubtle })
      .shadow({ radius: 26, color: this.t().shadowColor, offsetY: 10 })
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.scale({ x: 0.92, y: 0.92 }).combine(TransitionEffect.OPACITY)
            .animation({ curve: curves.springMotion(0.32, 0.86) }),
          TransitionEffect.scale({ x: 0.96, y: 0.96 }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 115, curve: Curve.EaseIn })
        )
      );
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.animation({ duration: 130, curve: Curve.EaseOut }),
        TransitionEffect.OPACITY.animation({ duration: 110, curve: Curve.EaseIn })
      )
    );
  }

  // ==================== SHARED EMPTY STATES ====================
  @Builder
  emptyMessage(icon: Resource, title: string, detail: string) {
    Column({ space: 9 }) {
      Row() {
        SymbolGlyph(icon).fontSize(26).fontColor([this.t().accent]);
      }.width(56).height(56).justifyContent(FlexAlign.Center).backgroundColor(this.t().accentSoftBg).borderRadius(19);
      Text(title).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.t().text);
      if (detail) {
        Text(detail).fontSize(13).fontColor(this.t().muted).textAlign(TextAlign.Center).lineHeight(20);
      }
    }.width('100%').padding({ left: 10, right: 10 });
  }

  @Builder
  emptyState(icon: Resource, title: string, detail: string) {
    Column() {
      this.emptyMessage(icon, title, detail);
    }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center);
  }

  // ==================== OFFICIAL HARMONYOS HdsTabs (原生 Q 弹悬浮底栏) ====================
  private hdsTabStyle(normalSym: Resource, selectedSym: Resource, label: string): BottomTabBarStyle {
    const unselected = this.isDark ? '#9DA6A1' : '#5E6E65';
    const selected = this.t().accent;
    const sym: TabBarSymbol = {
      normal: new SymbolGlyphModifier(normalSym).fontColor([unselected]),
      selected: new SymbolGlyphModifier(selectedSym).fontColor([selected])
    };
    return BottomTabBarStyle.of(sym, label)
      .labelStyle({
        selectedColor: selected,
        unselectedColor: unselected,
        font: { size: 10, weight: FontWeight.Medium }
      });
  }

  @Builder
  hdsMiniBarTransparentAnchor() {
    // Invisible slot solely to activate HdsTabs's official leftward contraction to left circle on scroll
    Row()
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None);
  }

  // ==================== MAIN SHELL (OFFICIAL HdsTabs ELEVATED + LEFTWARD COLLAPSE + ZERO OVERLAP) ====================
  @Builder
  mainShell() {
    Stack({ alignContent: Alignment.Bottom }) {
      HdsTabs({ barPosition: BarPosition.End, index: this.tab, controller: this.hdsTabsController }) {
        TabContent() {
          this.homePage();
        }.tabBar(this.hdsTabStyle($r('sys.symbol.house'), $r('sys.symbol.house_fill'), '首页'))

        TabContent() {
          this.searchPage();
        }.tabBar(this.hdsTabStyle($r('sys.symbol.magnifyingglass'), $r('sys.symbol.magnifyingglass'), '搜索'))

        TabContent() {
          this.libraryPage();
        }.tabBar(this.hdsTabStyle($r('sys.symbol.music_note_list'), $r('sys.symbol.music_fill'), '乐库'))

        TabContent() {
          this.settingsPage();
        }.tabBar(this.hdsTabStyle($r('sys.symbol.gearshape'), $r('sys.symbol.gearshape_fill'), '设置'))
      }
      .width('100%')
      .height('100%')
      .vertical(false)
      .barPosition(BarPosition.End)
      .barHeight(DOCK_BAR_HEIGHT)
      .barOverlap(true)
      .scrollable(false)
      .animationDuration(260)
      .divider({ mode: DividerMode.NONE })
      .barFloatingStyle({
        barWidth: {
          smallWidth: this.dockWidth,
          mediumWidth: this.dockWidth,
          largeWidth: this.dockWidth
        },
        barSideMargin: Math.max(8, DOCK_SIDE_MARGIN + this.dockBounceX),
        barBottomMargin: this.bottomBase(),
        barOpacity: this.clamp01(1 - this.playerProgress / 0.34),
        lightColor: Color.Transparent,
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        },
        miniBar: {
          miniBarBuilder: () => { this.hdsMiniBarTransparentAnchor(); },
          barLayoutMode: HdsBarLayoutMode.VERTICAL,
          enableMiniBarBackground: false,
          enableMiniBarClip: false,
          onBarStyleChange: (_miniStyle: HdsBarStyle, tabStyle: HdsBarStyle, _miniW: number, tabW: number) => {
            this.handleHdsBarStyleChange(tabStyle, tabW);
          }
        }
      })
      .onChange((index: number) => {
        this.tab = index as Tab;
        this.topHeaderBlur = Math.min(1, Math.max(0, this.tabScrollOffsets[index]) / 40);
        if (index === Tab.Search) {
          this.searchScrollProgress = Math.min(1, Math.max(0, this.tabScrollOffsets[Tab.Search]) / 64);
        }
        this.syncStatusBarForCurrentScreen();
      })
      .onTabBarClick((index: number) => {
        if (this.tab === index) {
          this.currentTabScroller().scrollEdge(Edge.Top);
          if (index === Tab.Search) {
            this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.8) }, () => {
              this.searchScrollProgress = 0;
            });
          }
          this.setDockCollapsed(false);
        }
      });

      // Unified Top-Left Page Title with Borderless Soft Gradient Header
      Column() {
        this.fusedTopHeader();
        Blank();
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Transparent);

      // Search Page Floating Input (glides smoothly up-right beside "搜索" when scrolling up)
      if (this.tab === Tab.Search) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.floatingSearchInput();
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent);
      }
    }
    .width('100%')
    .height('100%');
  }

  // ==================== 1-SHOT COHESIVE SHARED-ELEMENT PLAYLIST MORPH (COVER + TITLE FLY FROM CARD <-> DETAIL) ====================
  private morphingCardOpacity(id: string): number {
    if (!this.playlistSheetMounted || this.morphingPlaylistId !== id) {
      return 1;
    }
    return this.clamp01(1 - this.playlistMorphProgress / 0.16);
  }

  private playlistHeroCoverScale(): number {
    const startScale = Math.max(0.45, this.playlistOriginW / 124);
    return startScale + (1 - startScale) * this.playlistMorphProgress;
  }

  private playlistHeroCoverRadius(): number {
    // Compensate corner radius by inverse scale so visual corner curvature stays EXACTLY RADIUS_COVER (16vp) throughout!
    return RADIUS_COVER / Math.max(0.45, this.playlistHeroCoverScale());
  }

  private playlistHeroCoverX(): number {
    return this.playlistOriginX + (20 - this.playlistOriginX) * this.playlistMorphProgress;
  }

  private playlistHeroCoverY(): number {
    const targetY = this.topSafeHeight() + 12 - this.playlistCloseScrollY;
    return this.playlistOriginY + (targetY - this.playlistOriginY) * this.playlistMorphProgress;
  }

  private playlistHeroTitleScale(): number {
    return 0.78 + 0.22 * this.playlistMorphProgress;
  }

  private playlistHeroTitleWidth(): number {
    const targetW = Math.max(150, this.shellWidth - 180);
    const startW = Math.max(116, Math.min(targetW, this.playlistOriginW / 0.78));
    return startW + (targetW - startW) * this.playlistMorphProgress;
  }

  private playlistHeroTitleX(): number {
    return this.playlistTitleOriginX + (160 - this.playlistTitleOriginX) * this.playlistMorphProgress;
  }

  private playlistHeroTitleY(): number {
    const targetY = this.topSafeHeight() + 12 - this.playlistCloseScrollY;
    return this.playlistTitleOriginY + (targetY - this.playlistTitleOriginY) * this.playlistMorphProgress;
  }

  private playlistSurfaceScale(): number {
    const startScale = Math.max(0.32, Math.min(0.95, this.playlistOriginW / Math.max(200, this.shellWidth)));
    return startScale + (1 - startScale) * this.playlistMorphProgress;
  }

  private playlistSurfaceX(): number {
    return this.playlistOriginX * (1 - this.playlistMorphProgress);
  }

  private playlistSurfaceY(): number {
    return this.playlistOriginY * (1 - this.playlistMorphProgress);
  }

  private playlistSurfaceRadius(): number {
    return (RADIUS_CARD / this.playlistSurfaceScale()) * (1 - this.playlistMorphProgress);
  }

  private isPlaylistSaved(id: string): boolean {
    return this.playlists.some((item) => item.id === id);
  }

  @Builder
  morphingPlaylistSheet() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 1. Subtle dim backdrop behind the cohesive shared-element flight (vanishes early on close -> zero lingering veil)
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#98060A08')
        .opacity(this.clamp01((this.playlistMorphProgress - 0.14) / 0.78))
        .onClick(() => this.closePlaylistMorph());

      // 2. Full-Screen Detail Surface (Background + Top Bar + Action Bar + Track List)
      Stack({ alignContent: Alignment.Top }) {
        // TOP-aligned ambient Gaussian cover blur seamlessly dissolved into BG
        Stack({ alignContent: Alignment.Top }) {
          Column().width('100%').height('100%').backgroundColor(this.t().bg);
          if (this.activePlaylist && this.activePlaylist.coverUrl) {
            Column() {
              Image(resizeNeteaseCover(this.activePlaylist.coverUrl, 400))
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Cover)
                .scale({ x: 1.24, y: 1.24 })
                .blur(56)
                .opacity(this.isDark ? 0.60 : 0.34)
                .accessibilityLevel('no');
            }
            .width('100%')
            .height('54%')
            .clip(true);
          }
          Column()
            .width('100%')
            .height('100%')
            .linearGradient(this.isDark
              ? {
                angle: 180,
                colors: [['#380E1411', 0], ['#7A0E1411', 0.20], ['#D80E1411', 0.38], [this.t().bg, 0.50], [this.t().bg, 1]]
              }
              : {
                angle: 180,
                colors: [['#66F4F7F5', 0], ['#A8F4F7F5', 0.20], ['#E6F4F7F5', 0.38], [this.t().bg, 0.50], [this.t().bg, 1]]
              });
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None);

        // Editorial Playlist Detail Scrollable List
        if (this.activePlaylist) {
          List({ scroller: this.detailScroller }) {
            ListItem() {
              Column({ space: 16 }) {
                Row({ space: 16 }) {
                  Stack({ alignContent: Alignment.BottomEnd }) {
                    TrackCover({
                      dimension: 124,
                      radius: RADIUS_COVER,
                      imageUrl: resizeNeteaseCover(this.activePlaylist!.coverUrl, 400)
                    });
                    if (this.activePlaylist!.playCount > 0) {
                      Row({ space: 3 }) {
                        SymbolGlyph($r('sys.symbol.play_fill')).fontSize(9).fontColor(['#FFFFFF']);
                        Text(formatPlayCount(this.activePlaylist!.playCount))
                          .fontSize(10).fontWeight(FontWeight.Medium).fontColor('#FFFFFF');
                      }
                      .padding({ left: 7, right: 8, top: 3, bottom: 3 })
                      .borderRadius(10)
                      .backgroundColor('#990D1411')
                      .margin({ right: 6, bottom: 6 });
                    }
                  }
                  .width(124)
                  .height(124)
                  .borderRadius(RADIUS_COVER)
                  .shadow({ radius: 22, color: this.t().shadowColor, offsetY: 8 });

                  Column({ space: 7 }) {
                    Text(this.activePlaylist!.name)
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().text)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                    Row({ space: 6 }) {
                      Text(this.morphingIsWebSheet ? '网页端' : (this.activePlaylist!.isLocal ? '自建歌单' : (this.activePlaylist!.id.startsWith('qq:') ? 'QQ音乐' : '网易云')))
                        .fontSize(10)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(this.t().onAccent)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(6)
                        .backgroundColor(this.t().accent);
                      Text(this.activePlaylist!.creator)
                        .fontSize(12)
                        .fontColor(this.t().textSecondary)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1);
                    }.width('100%');
                    Text(this.playlistLoading
                      ? (this.morphingIsWebSheet ? '网页端歌单加载中…' : '歌单加载中…')
                      : (this.activePlaylist!.songs.length + ' 首可播' +
                        (this.activePlaylist!.trackCount > this.activePlaylist!.songs.length
                          ? ' / 共 ' + this.activePlaylist!.trackCount + ' 首' : '')))
                      .fontSize(12)
                      .fontColor(this.t().muted);
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1);
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
                .opacity(!this.playlistAnimating && this.playlistMorphProgress > 0.99 ? 1 : 0);

                if (this.activePlaylist!.description) {
                  Text(this.activePlaylist!.description)
                    .fontSize(12)
                    .fontColor(this.t().textSecondary)
                    .lineHeight(18)
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                    .opacity(this.clamp01((this.playlistMorphProgress - 0.35) / 0.55));
                }

                // Editorial Action Bar
                Row({ space: 10 }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.play_fill')).fontSize(14).fontColor([this.t().onAccent]);
                    Text('播放全部').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.t().onAccent);
                  }
                  .height(38)
                  .padding({ left: 17, right: 19 })
                  .borderRadius(19)
                  .backgroundColor(this.t().accent)
                  .opacity((this.morphingIsWebSheet
                    ? (this.activeWebSheet && this.activeWebSheet.tracks.length > 0)
                    : this.activePlaylist!.songs.length > 0) ? 1 : 0.45)
                  .onClick(() => {
                    if (this.morphingIsWebSheet) {
                      if (this.activeWebSheet && this.activeWebSheet.tracks.length > 0) {
                        this.playWebSheetTrack(this.activeWebSheet.sheetIndex, 0, true);
                      }
                    } else if (this.activePlaylist && this.activePlaylist.songs.length > 0) {
                      this.selectSong(this.activePlaylist.songs[0], this.activePlaylist.songs, true);
                    }
                  });

                  if (this.morphingIsWebSheet) {
                    Row({ space: 5 }) {
                      if (this.activeWebSheet && this.activeWebSheet.loading) {
                        LoadingProgress().width(15).height(15).color(this.t().accent);
                      } else {
                        SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(14).fontColor([this.t().text]);
                      }
                      Text(this.activeWebSheet && this.activeWebSheet.loading ? '更新中…' : '更新歌单')
                        .fontSize(13).fontColor(this.t().text);
                    }
                    .height(38)
                    .padding({ left: 14, right: 15 })
                    .borderRadius(19)
                    .backgroundColor(this.t().surfaceAlt)
                    .onClick(() => this.reloadActiveWebSheet());
                  } else if (!this.isPlaylistSaved(this.activePlaylist!.id)) {
                    Row({ space: 5 }) {
                      SymbolGlyph($r('sys.symbol.plus')).fontSize(14).fontColor([this.t().text]);
                      Text('收入乐库').fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().text);
                    }
                    .height(38)
                    .padding({ left: 14, right: 16 })
                    .borderRadius(19)
                    .backgroundColor(this.t().surfaceAlt)
                    .onClick(() => {
                      if (this.activePlaylist && this.activePlaylist.songs.length > 0) {
                        this.upsertPlaylist(this.activePlaylist, true);
                      } else {
                        this.toast('歌单曲目加载完成后即可收入乐库');
                      }
                    });
                  } else if (!this.activePlaylist!.isLocal) {
                    Row({ space: 5 }) {
                      if (this.loadingPlaylistId === this.activePlaylist!.id) {
                        LoadingProgress().width(15).height(15).color(this.t().accent);
                      } else {
                        SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(14).fontColor([this.t().text]);
                      }
                      Text('同步').fontSize(13).fontColor(this.t().text);
                    }
                    .height(38)
                    .padding({ left: 14, right: 15 })
                    .borderRadius(19)
                    .backgroundColor(this.t().surfaceAlt)
                    .onClick(() => {
                      if (this.activePlaylist) {
                        this.importById(this.activePlaylist.id, false);
                      }
                    });
                  }

                  Blank();

                  if (!this.morphingIsWebSheet && this.isPlaylistSaved(this.activePlaylist!.id)) {
                    CircleIconButton({
                      symbol: $r('sys.symbol.trash'),
                      label: '移除歌单',
                      iconColor: this.isDark ? '#F2B8A2' : '#C93746',
                      bgColor: this.isDark ? '#2E3A2622' : '#FCEAE8',
                      btnSize: 38,
                      glyphSize: 17,
                      onTap: () => {
                        if (this.activePlaylist) {
                          this.removePlaylist(this.activePlaylist.id);
                        }
                      }
                    });
                  }
                }
                .width('100%')
                .padding({ bottom: 4 })
                .opacity(this.clamp01((this.playlistMorphProgress - 0.30) / 0.55));

                Divider().color(this.t().divider);
              }
              .width('100%')
              .padding({ top: this.topSafeHeight() + 12 });
            }

            if (this.morphingIsWebSheet) {
              if (!this.activeWebSheet || (this.activeWebSheet.loading && this.activeWebSheet.tracks.length === 0)) {
                ListItem() {
                  Column({ space: 12 }) {
                    LoadingProgress().width(34).height(34).color(this.t().accent);
                    Text('正在加载网页端歌单曲目…').fontSize(13).fontColor(this.t().muted);
                  }.width('100%').padding({ top: 64, bottom: 64 }).justifyContent(FlexAlign.Center);
                }
              } else if (this.activeWebSheet.tracks.length === 0) {
                ListItem() {
                  Column({ space: 12 }) {
                    Text(this.activeWebSheet.error || '该网页端歌单暂无可播曲目')
                      .fontSize(13).fontColor(this.t().muted);
                    ActionPill({
                      label: '重新加载',
                      selected: true,
                      onTap: () => this.reloadActiveWebSheet()
                    });
                  }.width('100%').padding({ top: 56, bottom: 56 }).alignItems(HorizontalAlign.Center);
                }
              } else {
                ForEach(this.activeWebSheet.tracks, (item: WebQueueItem) => {
                  ListItem() {
                    SongRowItem({
                      title: item.title + (item.hasHires ? ' [Hi-Res]' : ''),
                      subtitle: item.artist + (item.album ? ' · ' + item.album : ''),
                      coverUrl: item.cover,
                      isCurrent: this.isWebActiveMode() && this.webState.trackId === item.trackId,
                      isFav: this.isFavorite(this.webQueueItemToSong(item)),
                      rankIndex: item.index + 1,
                      showMore: true,
                      onPlay: () => {
                        if (this.activeWebSheet) {
                          this.playWebSheetTrack(this.activeWebSheet.sheetIndex, item.index, false);
                        }
                      },
                      onToggleFav: () => this.favorite(this.webQueueItemToSong(item)),
                      onMore: () => this.openDetailSheet(this.webQueueItemToSong(item))
                    });
                  }
                }, (item: WebQueueItem) => 'mwpl:' + item.index + ':' + item.trackId);
              }
            } else if (this.playlistLoading && this.activePlaylist!.songs.length === 0) {
              ListItem() {
                Column({ space: 12 }) {
                  LoadingProgress().width(34).height(34).color(this.t().accent);
                  Text('歌单加载中…').fontSize(13).fontColor(this.t().muted);
                }.width('100%').padding({ top: 64, bottom: 64 }).justifyContent(FlexAlign.Center);
              }
            } else {
              ForEach(this.activePlaylist!.songs, (song: Song, idx: number) => {
                ListItem() {
                  SongRowItem({
                    title: song.title,
                    subtitle: song.artist + (song.album ? ' · ' + song.album : ''),
                    coverUrl: this.resolvedThumb(song),
                    isCurrent: this.isCurrentSong(song),
                    isFav: this.isFavorite(song),
                    rankIndex: idx + 1,
                    showMore: true,
                    onPlay: () => {
                      if (this.activePlaylist) {
                        this.selectSong(song, this.activePlaylist.songs);
                      }
                    },
                    onToggleFav: () => this.favorite(song),
                    onMore: () => this.openDetailSheet(song),
                    onVisible: () => this.fetchThumbnail(song)
                  });
                }
              }, (song: Song, idx: number) => 'pl_song:' + songKey(song) + ':' + idx);
            }
          }
          .width('100%')
          .height('100%')
          .padding({ left: 20, right: 20 })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .contentEndOffset(this.bottomBase() + DOCK_BAR_HEIGHT + 36)
          .linearGradientBlur(this.playlistAnimating ? 0 : 44, {
            direction: GradientDirection.Bottom,
            fractionStops: [[1, 0], [0.94, 0.055], [0.58, 0.105], [0.20, 0.15], [0, 0.195], [0, 1]]
          })
          .onDidScroll(() => {
            this.detailHeaderBlur = Math.min(1, Math.max(0, this.detailScroller.currentOffset().yOffset) / 60);
          });
        }

        // Borderless Top Navigation Header
        Stack({ alignContent: Alignment.Top }) {
          Column()
            .width('100%').height(this.topSafeHeight() + 30)
            .linearGradient({
              angle: 180,
              colors: [[this.t().headerGrad0, 0], [this.t().headerGrad1, 0.42], [this.t().headerGrad2, 0.74], [this.t().headerGrad3, 1]]
            })
            .opacity(Math.max(0.55, this.detailHeaderBlur))
            .hitTestBehavior(HitTestMode.None);
          Row({ space: 10 }) {
            CircleIconButton({
              symbol: $r('sys.symbol.chevron_left'),
              label: '返回',
              iconColor: this.t().text,
              bgColor: this.t().headerBtnBg,
              btnSize: 40,
              glyphSize: 19,
              onTap: () => this.closePlaylistMorph()
            });
            Text(this.detailHeaderBlur > 0.45 && this.activePlaylist ? this.activePlaylist.name : '歌单详情')
              .layoutWeight(1).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.t().text)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
            Blank().width(40);
          }
          .width('100%').height(HEADER_BAR_HEIGHT).margin({ top: this.statusBarHeight }).padding({ left: 16, right: 16 });
        }
        .width('100%')
        .height(this.topSafeHeight() + 30)
        .opacity(this.clamp01((this.playlistMorphProgress - 0.35) / 0.45))
        .hitTestBehavior(HitTestMode.Transparent);
      }
      .width(this.shellWidth)
      .height(this.shellHeight)
      .borderRadius(this.playlistSurfaceRadius())
      .clip(true)
      .backgroundColor(this.t().bg)
      .opacity(this.clamp01(this.playlistMorphProgress / 0.40))
      .scale({
        x: this.playlistSurfaceScale(),
        y: this.playlistSurfaceScale(),
        centerX: 0,
        centerY: 0
      })
      .translate({ x: this.playlistSurfaceX(), y: this.playlistSurfaceY() })
      .renderGroup(this.playlistAnimating)
      .gesture(
        PanGesture({ direction: PanDirection.Right, distance: 16 })
          .onActionStart(() => {
            try {
              this.playlistCloseScrollY = Math.max(0, Math.min(180, this.detailScroller.currentOffset().yOffset));
            } catch (_) {
              this.playlistCloseScrollY = 0;
            }
            this.playlistAnimating = true;
          })
          .onActionUpdate((event: GestureEvent) => {
            if (event.offsetX > 0) {
              const travel = Math.max(220, this.shellWidth * 0.75);
              this.playlistMorphProgress = this.clamp01(1 - event.offsetX / travel);
            }
          })
          .onActionEnd((event: GestureEvent) => {
            if (this.playlistMorphProgress < 0.72 || event.velocityX > 420) {
              this.closePlaylistMorph();
            } else {
              const token = ++this.playlistAnimToken;
              this.getUIContext().animateTo({
                curve: curves.interpolatingSpring(0, 1, 220, 24),
                onFinish: () => {
                  if (token === this.playlistAnimToken) {
                    this.playlistAnimating = false;
                  }
                }
              }, () => {
                this.playlistMorphProgress = 1;
              });
            }
          })
      );

      // 3. COHESIVE SHARED-ELEMENT HERO COVER (pure GPU scale + compensated constant 16vp corner radius, ZERO box artifact!)
      if (this.activePlaylist) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          Column() {
            SymbolGlyph($r('sys.symbol.music')).fontSize(52).fontColor([MINT]);
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });

          if (this.activePlaylist!.coverUrl) {
            Image(resizeNeteaseCover(this.activePlaylist!.coverUrl, 400))
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
              .accessibilityLevel('no');
          }

          if (this.activePlaylist!.playCount > 0) {
            Row({ space: 3 }) {
              SymbolGlyph($r('sys.symbol.play_fill')).fontSize(9).fontColor(['#FFFFFF']);
              Text(formatPlayCount(this.activePlaylist!.playCount))
                .fontSize(10).fontWeight(FontWeight.Medium).fontColor('#FFFFFF');
            }
            .padding({ left: 7, right: 8, top: 3, bottom: 3 })
            .borderRadius(10)
            .backgroundColor('#990D1411')
            .margin({ right: 6, bottom: 6 })
            .opacity(this.clamp01((this.playlistMorphProgress - 0.35) / 0.55));
          }
        }
        .width(124)
        .height(124)
        .borderRadius(this.playlistHeroCoverRadius())
        .clip(true)
        .scale({
          x: this.playlistHeroCoverScale(),
          y: this.playlistHeroCoverScale(),
          centerX: 0,
          centerY: 0
        })
        .translate({ x: this.playlistHeroCoverX(), y: this.playlistHeroCoverY() })
        .opacity(
          this.playlistAnimating || this.playlistMorphProgress <= 0.99
            ? (this.playlistMorphFromBanner
              ? this.clamp01((this.playlistMorphProgress - 0.14) / 0.32)
              : this.clamp01(this.playlistMorphProgress / 0.10))
            : 0
        )
        .renderGroup(true)
        .hitTestBehavior(HitTestMode.None);

        // 4. COHESIVE SHARED-ELEMENT TITLE & INTRO
        Column({ space: 7 }) {
          Text(this.activePlaylist!.name)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().text)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Row({ space: 6 }) {
            Text(this.morphingIsWebSheet ? '网页端' : (this.activePlaylist!.isLocal ? '自建歌单' : (this.activePlaylist!.id.startsWith('qq:') ? 'QQ音乐' : '网易云')))
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().onAccent)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.t().accent);
            Text(this.activePlaylist!.creator)
              .fontSize(12)
              .fontColor(this.t().textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }
          .width('100%')
          .opacity(this.clamp01((this.playlistMorphProgress - 0.42) / 0.40));
          Text(this.playlistLoading
            ? (this.morphingIsWebSheet ? '网页端歌单加载中…' : '歌单加载中…')
            : (this.activePlaylist!.songs.length + ' 首可播' +
              (this.activePlaylist!.trackCount > this.activePlaylist!.songs.length
                ? ' / 共 ' + this.activePlaylist!.trackCount + ' 首' : '')))
            .fontSize(12)
            .fontColor(this.t().muted)
            .opacity(this.clamp01((this.playlistMorphProgress - 0.48) / 0.38));
        }
        .width(this.playlistHeroTitleWidth())
        .alignItems(HorizontalAlign.Start)
        .scale({
          x: this.playlistHeroTitleScale(),
          y: this.playlistHeroTitleScale(),
          centerX: 0,
          centerY: 0
        })
        .translate({ x: this.playlistHeroTitleX(), y: this.playlistHeroTitleY() })
        .opacity(
          this.playlistAnimating || this.playlistMorphProgress <= 0.99
            ? this.clamp01((this.playlistMorphProgress - 0.16) / 0.28)
            : 0
        )
        .renderGroup(true)
        .hitTestBehavior(HitTestMode.None);
      }
    }
    .width('100%')
    .height('100%')
    .onAppear(() => {
      if (this.playlistPendingOpen) {
        this.playlistPendingOpen = false;
        this.runOpenPlaylistAnim(this.playlistAnimToken);
      }
    });
  }

  @Builder
  favoritesOverlay() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%')
        .linearGradient({ angle: 165, colors: [[this.t().bgGradTop, 0], [this.t().bg, 0.36], [this.t().bg, 1]] });

      if (!this.neteaseAccount) {
        Column({ space: 16 }) {
          Blank().height(this.topSafeHeight() + 70);
          this.emptyMessage(
            $r('sys.symbol.heart_fill'),
            '同步你的网易云「我喜欢的音乐」',
            '登录后不再使用本地收藏，所有红心歌曲将直接与网易云喜欢歌单保持实时一致。'
          );
          ActionPill({
            label: '立即登录网易云',
            selected: true,
            onTap: () => {
              this.loginSheetOpen = true;
            }
          });
        }.width('100%').height('100%').padding({ left: 24, right: 24 }).alignItems(HorizontalAlign.Center);
      } else if (this.cloudLikeSyncing && this.saved.length === 0) {
        Column({ space: 12 }) {
          Blank().height(this.topSafeHeight() + 90);
          LoadingProgress().width(36).height(36).color(this.t().accent);
          Text('正在从网易云同步「我喜欢的音乐」…').fontSize(14).fontColor(this.t().muted);
        }.width('100%').height('100%').alignItems(HorizontalAlign.Center);
      } else if (this.saved.length === 0) {
        Column({ space: 14 }) {
          Blank().height(this.topSafeHeight() + 60);
          this.emptyMessage($r('sys.symbol.heart'), '网易云喜欢歌单为空', '在任意页面点击爱心，即可直接添加到你的网易云「我喜欢的音乐」。');
          ActionPill({ label: '重新同步', selected: true, onTap: () => this.syncNeteaseLikedPlaylist(false) });
        }.width('100%').height('100%').padding({ left: 20, right: 20 }).alignItems(HorizontalAlign.Center);
      } else {
        List({ scroller: this.detailScroller }) {
          ListItem() {
            Column({ space: 12 }) {
              Blank().height(this.topSafeHeight() + 8);
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text(this.cloudLikePlaylistName)
                    .fontSize(22)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Text('网易云云端同步 · 共 ' + (this.cloudLikeTotalCount || this.saved.length) + ' 首 · ' + this.neteaseAccount.nickname)
                    .fontSize(12)
                    .fontColor(this.t().muted)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }.alignItems(HorizontalAlign.Start).layoutWeight(1);
                ActionPill({
                  label: '播放全部',
                  selected: true,
                  onTap: () => this.selectSong(this.saved[0], this.saved, true)
                });
              }.width('100%').padding({ bottom: 6 });
            }.width('100%');
          }
          ForEach(this.saved, (song: Song) => {
            ListItem() {
              SongRowItem({
                title: song.title,
                subtitle: song.artist + (song.album ? ' · ' + song.album : ''),
                coverUrl: this.resolvedThumb(song),
                isCurrent: this.isCurrentSong(song),
                isFav: this.isFavorite(song),
                showMore: true,
                onPlay: () => this.selectSong(song, this.saved),
                onToggleFav: () => this.favorite(song),
                onMore: () => this.openDetailSheet(song),
                onVisible: () => this.fetchThumbnail(song)
              });
            }
          }, (song: Song) => 'fav:' + songKey(song) + ':' + this.cloudLikeVersion);
        }
        .width('100%').height('100%').padding({ left: 20, right: 20 })
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.bottomBase() + DOCK_BAR_HEIGHT + 32)
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.94, 0.055], [0.58, 0.105], [0.20, 0.15], [0, 0.195], [0, 1]]
        })
        .onDidScroll(() => {
          this.detailHeaderBlur = Math.min(1, Math.max(0, this.detailScroller.currentOffset().yOffset) / 50);
        });
      }

      Stack({ alignContent: Alignment.Top }) {
        Column()
          .width('100%').height(this.topSafeHeight() + 34)
          .linearGradient({
            angle: 180,
            colors: [[this.t().headerGrad0, 0], [this.t().headerGrad1, 0.42], [this.t().headerGrad2, 0.74], [this.t().headerGrad3, 1]]
          })
          .opacity(Math.max(0.55, this.detailHeaderBlur))
          .hitTestBehavior(HitTestMode.None);
        Row({ space: 10 }) {
          CircleIconButton({
            symbol: $r('sys.symbol.chevron_left'),
            label: '返回',
            iconColor: this.t().text,
            bgColor: this.t().headerBtnBg,
            btnSize: 40,
            glyphSize: 19,
            onTap: () => this.closeOverlay()
          });
          Text(this.neteaseAccount ? this.cloudLikePlaylistName : '我喜欢的音乐')
            .layoutWeight(1)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          if (this.neteaseAccount) {
            CircleIconButton({
              symbol: $r('sys.symbol.arrow_clockwise'),
              label: '同步网易云喜欢歌单',
              iconColor: this.t().text,
              bgColor: this.t().headerBtnBg,
              btnSize: 38,
              glyphSize: 17,
              onTap: () => this.syncNeteaseLikedPlaylist(false)
            });
          } else {
            Blank().width(40);
          }
        }.width('100%').height(HEADER_BAR_HEIGHT).margin({ top: this.statusBarHeight }).padding({ left: 16, right: 16 });
      }.width('100%').height(this.topSafeHeight() + 34).hitTestBehavior(HitTestMode.Transparent);
    }
    .width('100%').height('100%').backgroundColor(this.t().bg)
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 36 }))
          .animation({ curve: curves.springMotion(0.32, 0.88) }),
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 20 }))
          .animation({ duration: 110, curve: Curve.EaseIn })
      )
    );
  }

  @Builder
  dailyRecommendOverlay() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%')
        .linearGradient({ angle: 165, colors: [[this.t().bgGradTop, 0], [this.t().bg, 0.36], [this.t().bg, 1]] });

      if (this.dailyLoading && this.dailySongs.length === 0) {
        Column({ space: 12 }) {
          Blank().height(this.topSafeHeight() + 90);
          LoadingProgress().width(36).height(36).color(this.t().accent);
          Text('正在根据你的听歌品味生成今日推荐…').fontSize(14).fontColor(this.t().muted);
        }.width('100%').height('100%').alignItems(HorizontalAlign.Center);
      } else if (this.dailyError && this.dailySongs.length === 0) {
        Column({ space: 14 }) {
          Blank().height(this.topSafeHeight() + 60);
          this.emptyMessage($r('sys.symbol.calendar_badge_play'), '加载失败', this.dailyError);
          ActionPill({ label: '重新生成', selected: true, onTap: () => this.openDailyRecommend(true) });
        }.width('100%').height('100%').padding({ left: 20, right: 20 }).alignItems(HorizontalAlign.Center);
      } else {
        List({ scroller: this.detailScroller }) {
          ListItem() {
            Column({ space: 12 }) {
              Blank().height(this.topSafeHeight() + 8);
              Row({ space: 14 }) {
                Column({ space: 2 }) {
                  Text(this.todayShortDateLabel()).fontSize(12).fontWeight(FontWeight.Medium).fontColor(DARK);
                  Text('30').fontSize(26).fontWeight(FontWeight.Bold).fontColor(DARK);
                }
                .width(64)
                .height(64)
                .borderRadius(RADIUS_COVER)
                .justifyContent(FlexAlign.Center)
                .linearGradient({ angle: 145, colors: [['#B8F5BC', 0], ['#7ED98A', 1]] });

                Column({ space: 5 }) {
                  Text('每日歌曲推荐').fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.t().text);
                  Text(this.dailySubtitle)
                    .fontSize(12)
                    .fontColor(this.t().muted)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }.alignItems(HorizontalAlign.Start).layoutWeight(1);
              }.width('100%').alignItems(VerticalAlign.Center);

              Row({ space: 10 }) {
                ActionPill({
                  label: '播放全部',
                  selected: true,
                  onTap: () => {
                    if (this.dailySongs.length > 0) {
                      this.selectSong(this.dailySongs[0], this.dailySongs, true);
                    }
                  }
                });
                ActionPill({
                  label: this.dailyLoading ? '刷新中…' : '换一批',
                  selected: false,
                  onTap: () => this.openDailyRecommend(true)
                });
              }.width('100%').padding({ bottom: 4 });
            }.width('100%');
          }
          ForEach(this.dailySongs, (song: Song, index: number) => {
            ListItem() {
              SongRowItem({
                title: song.title,
                subtitle: song.artist + (song.album ? ' · ' + song.album : ''),
                coverUrl: this.resolvedThumb(song),
                isCurrent: this.isCurrentSong(song),
                isFav: this.isFavorite(song),
                rankIndex: index + 1,
                showMore: true,
                onPlay: () => this.selectSong(song, this.dailySongs),
                onToggleFav: () => this.favorite(song),
                onMore: () => this.openDetailSheet(song),
                onVisible: () => this.fetchThumbnail(song)
              });
            }
          }, (song: Song) => 'daily:' + songKey(song));
        }
        .width('100%').height('100%').padding({ left: 20, right: 20 })
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.bottomBase() + DOCK_BAR_HEIGHT + 36)
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.94, 0.055], [0.58, 0.105], [0.20, 0.15], [0, 0.195], [0, 1]]
        })
        .onDidScroll(() => {
          this.detailHeaderBlur = Math.min(1, Math.max(0, this.detailScroller.currentOffset().yOffset) / 50);
        });
      }

      Stack({ alignContent: Alignment.Top }) {
        Column()
          .width('100%').height(this.topSafeHeight() + 34)
          .linearGradient({
            angle: 180,
            colors: [[this.t().headerGrad0, 0], [this.t().headerGrad1, 0.42], [this.t().headerGrad2, 0.74], [this.t().headerGrad3, 1]]
          })
          .opacity(Math.max(0.55, this.detailHeaderBlur))
          .hitTestBehavior(HitTestMode.None);
        Row({ space: 10 }) {
          CircleIconButton({
            symbol: $r('sys.symbol.chevron_left'),
            label: '返回',
            iconColor: this.t().text,
            bgColor: this.t().headerBtnBg,
            btnSize: 40,
            glyphSize: 19,
            onTap: () => this.closeOverlay()
          });
          Text('每日推荐').layoutWeight(1).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.t().text);
          CircleIconButton({
            symbol: $r('sys.symbol.arrow_clockwise'),
            label: '换一批推荐',
            iconColor: this.t().text,
            bgColor: this.t().headerBtnBg,
            btnSize: 38,
            glyphSize: 17,
            onTap: () => this.openDailyRecommend(true)
          });
        }.width('100%').height(HEADER_BAR_HEIGHT).margin({ top: this.statusBarHeight }).padding({ left: 16, right: 16 });
      }.width('100%').height(this.topSafeHeight() + 34).hitTestBehavior(HitTestMode.Transparent);
    }
    .width('100%').height('100%').backgroundColor(this.t().bg)
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 36 }))
          .animation({ curve: curves.springMotion(0.32, 0.88) }),
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 20 }))
          .animation({ duration: 110, curve: Curve.EaseIn })
      )
    );
  }

  @Builder
  similarSongsOverlay() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%')
        .linearGradient({ angle: 165, colors: [[this.t().bgGradTopQq, 0], [this.t().bg, 0.36], [this.t().bg, 1]] });

      if (this.similarLoading) {
        Column({ space: 12 }) {
          Blank().height(this.topSafeHeight() + 90);
          LoadingProgress().width(36).height(36).color(this.t().accent);
          Text('正在查找相似曲目…').fontSize(14).fontColor(this.t().muted);
        }.width('100%').height('100%').alignItems(HorizontalAlign.Center);
      } else if (this.similarSongs.length === 0) {
        Column({ space: 14 }) {
          Blank().height(this.topSafeHeight() + 60);
          this.emptyMessage($r('sys.symbol.waveform'), '暂无相似曲目', this.similarError || '暂时未找到更多相似歌曲。');
          if (this.similarSeedSong) {
            ActionPill({
              label: '重试',
              selected: true,
              onTap: () => this.openSimilarSongs(this.similarSeedSong)
            });
          }
        }.width('100%').height('100%').padding({ left: 20, right: 20 }).alignItems(HorizontalAlign.Center);
      } else {
        List({ scroller: this.detailScroller }) {
          ListItem() {
            Column({ space: 12 }) {
              Blank().height(this.topSafeHeight() + 8);
              Row({ space: 12 }) {
                if (this.similarSeedSong) {
                  TrackCover({
                    dimension: 54,
                    radius: RADIUS_ROW_COVER,
                    imageUrl: this.resolvedThumb(this.similarSeedSong)
                  });
                }
                Column({ space: 4 }) {
                  Text('与《' + (this.similarSeedSong ? this.similarSeedSong.title : '') + '》相似')
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Text('网易云相似曲风推荐 · 共 ' + this.similarSongs.length + ' 首')
                    .fontSize(12)
                    .fontColor(this.t().muted);
                }.alignItems(HorizontalAlign.Start).layoutWeight(1);
              }.width('100%').alignItems(VerticalAlign.Center);

              Row({ space: 10 }) {
                ActionPill({
                  label: '播放全部',
                  selected: true,
                  onTap: () => {
                    if (this.similarSongs.length > 0) {
                      this.selectSong(this.similarSongs[0], this.similarSongs, true);
                    }
                  }
                });
              }.width('100%').padding({ bottom: 4 });
            }.width('100%');
          }
          ForEach(this.similarSongs, (song: Song) => {
            ListItem() {
              SongRowItem({
                title: song.title,
                subtitle: song.artist + (song.album ? ' · ' + song.album : ''),
                coverUrl: this.resolvedThumb(song),
                isCurrent: this.isCurrentSong(song),
                isFav: this.isFavorite(song),
                showMore: true,
                onPlay: () => this.selectSong(song, this.similarSongs),
                onToggleFav: () => this.favorite(song),
                onMore: () => this.openDetailSheet(song),
                onVisible: () => this.fetchThumbnail(song)
              });
            }
          }, (song: Song) => 'simi:' + songKey(song));
        }
        .width('100%').height('100%').padding({ left: 20, right: 20 })
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.bottomBase() + DOCK_BAR_HEIGHT + 36)
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.94, 0.055], [0.58, 0.105], [0.20, 0.15], [0, 0.195], [0, 1]]
        })
        .onDidScroll(() => {
          this.detailHeaderBlur = Math.min(1, Math.max(0, this.detailScroller.currentOffset().yOffset) / 50);
        });
      }

      Stack({ alignContent: Alignment.Top }) {
        Column()
          .width('100%').height(this.topSafeHeight() + 34)
          .linearGradient({
            angle: 180,
            colors: [[this.t().headerGrad0, 0], [this.t().headerGrad1, 0.42], [this.t().headerGrad2, 0.74], [this.t().headerGrad3, 1]]
          })
          .opacity(Math.max(0.55, this.detailHeaderBlur))
          .hitTestBehavior(HitTestMode.None);
        Row({ space: 10 }) {
          CircleIconButton({
            symbol: $r('sys.symbol.chevron_left'),
            label: '返回',
            iconColor: this.t().text,
            bgColor: this.t().headerBtnBg,
            btnSize: 40,
            glyphSize: 19,
            onTap: () => this.closeOverlay()
          });
          Text('相似歌曲').layoutWeight(1).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.t().text);
          Blank().width(40);
        }.width('100%').height(HEADER_BAR_HEIGHT).margin({ top: this.statusBarHeight }).padding({ left: 16, right: 16 });
      }.width('100%').height(this.topSafeHeight() + 34).hitTestBehavior(HitTestMode.Transparent);
    }
    .width('100%').height('100%').backgroundColor(this.t().bg)
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 36 }))
          .animation({ curve: curves.springMotion(0.32, 0.88) }),
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 20 }))
          .animation({ duration: 110, curve: Curve.EaseIn })
      )
    );
  }

  @Builder
  webPlaylistOverlay() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%')
        .linearGradient({ angle: 165, colors: [[this.t().bgGradTopQq, 0], [this.t().bg, 0.36], [this.t().bg, 1]] });

      if (!this.activeWebSheet || (this.activeWebSheet.loading && this.activeWebSheet.tracks.length === 0)) {
        Column({ space: 12 }) {
          Blank().height(this.topSafeHeight() + 90);
          LoadingProgress().width(36).height(36).color(this.t().accent);
          Text('正在从网页端加载歌单曲目…').fontSize(14).fontColor(this.t().muted);
        }.width('100%').height('100%').alignItems(HorizontalAlign.Center);
      } else if (this.activeWebSheet.tracks.length === 0) {
        Column({ space: 14 }) {
          Blank().height(this.topSafeHeight() + 60);
          this.emptyMessage(
            $r('sys.symbol.website'),
            this.activeWebSheet.name || '网页端歌单',
            this.activeWebSheet.error || '该网页歌单当前没有曲目。'
          );
          Row({ space: 10 }) {
            ActionPill({
              label: '重新加载',
              selected: true,
              onTap: () => this.reloadActiveWebSheet()
            });
          }
        }.width('100%').height('100%').padding({ left: 20, right: 20 }).alignItems(HorizontalAlign.Center);
      } else {
        List({ scroller: this.detailScroller }) {
          ListItem() {
            Column({ space: 12 }) {
              Blank().height(this.topSafeHeight() + 8);
              Row({ space: 14 }) {
                TrackCover({
                  dimension: 74,
                  radius: RADIUS_COVER,
                  imageUrl: this.activeWebSheet.cover
                });
                Column({ space: 5 }) {
                  Row({ space: 6 }) {
                    Text(this.activeWebSheet.name)
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().text)
                      .layoutWeight(1)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                  }.width('100%');
                  Row({ space: 6 }) {
                    Text('网页端播放')
                      .fontSize(10)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().onAccent)
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .borderRadius(6)
                      .backgroundColor(this.t().accent);
                    Text(this.activeWebSheet.tracks.length + ' 首 · ' + this.activeWebSheet.creator)
                      .fontSize(12)
                      .fontColor(this.t().muted)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                  }.alignItems(VerticalAlign.Center);
                }.alignItems(HorizontalAlign.Start).layoutWeight(1);
              }.width('100%').alignItems(VerticalAlign.Center);

              Row({ space: 10 }) {
                ActionPill({
                  label: '播放全部',
                  selected: true,
                  onTap: () => {
                    if (this.activeWebSheet && this.activeWebSheet.tracks.length > 0) {
                      this.playWebSheetTrack(this.activeWebSheet.sheetIndex, 0, true);
                    }
                  }
                });
                ActionPill({
                  label: this.activeWebSheet.loading ? '更新中…' : '更新歌单',
                  selected: false,
                  onTap: () => this.reloadActiveWebSheet()
                });
              }.width('100%').padding({ bottom: 4 });
            }.width('100%');
          }
          ForEach(this.activeWebSheet.tracks, (item: WebQueueItem) => {
            ListItem() {
              SongRowItem({
                title: item.title + (item.hasHires ? ' [Hi-Res]' : ''),
                subtitle: item.artist + (item.album ? ' · ' + item.album : ''),
                coverUrl: item.cover,
                isCurrent: this.isWebActiveMode() && this.webState.trackId === item.trackId,
                isFav: this.isFavorite(this.webQueueItemToSong(item)),
                rankIndex: item.index + 1,
                showMore: true,
                onPlay: () => {
                  if (this.activeWebSheet) {
                    this.playWebSheetTrack(this.activeWebSheet.sheetIndex, item.index, false);
                  }
                },
                onToggleFav: () => this.favorite(this.webQueueItemToSong(item)),
                onMore: () => this.openDetailSheet(this.webQueueItemToSong(item))
              });
            }
          }, (item: WebQueueItem) => 'wpl:' + item.index + ':' + item.trackId);
        }
        .width('100%').height('100%').padding({ left: 20, right: 20 })
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.bottomBase() + DOCK_BAR_HEIGHT + 36)
        .linearGradientBlur(44, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.94, 0.055], [0.58, 0.105], [0.20, 0.15], [0, 0.195], [0, 1]]
        })
        .onDidScroll(() => {
          this.detailHeaderBlur = Math.min(1, Math.max(0, this.detailScroller.currentOffset().yOffset) / 50);
        });
      }

      Stack({ alignContent: Alignment.Top }) {
        Column()
          .width('100%').height(this.topSafeHeight() + 34)
          .linearGradient({
            angle: 180,
            colors: [[this.t().headerGrad0, 0], [this.t().headerGrad1, 0.42], [this.t().headerGrad2, 0.74], [this.t().headerGrad3, 1]]
          })
          .opacity(Math.max(0.55, this.detailHeaderBlur))
          .hitTestBehavior(HitTestMode.None);
        Row({ space: 10 }) {
          CircleIconButton({
            symbol: $r('sys.symbol.chevron_left'),
            label: '返回',
            iconColor: this.t().text,
            bgColor: this.t().headerBtnBg,
            btnSize: 40,
            glyphSize: 19,
            onTap: () => this.closeOverlay()
          });
          Text(this.activeWebSheet ? this.activeWebSheet.name : '网页端歌单')
            .layoutWeight(1)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          CircleIconButton({
            symbol: $r('sys.symbol.arrow_clockwise'),
            label: '更新网页端歌单',
            iconColor: this.t().text,
            bgColor: this.t().headerBtnBg,
            btnSize: 38,
            glyphSize: 17,
            onTap: () => this.reloadActiveWebSheet()
          });
        }.width('100%').height(HEADER_BAR_HEIGHT).margin({ top: this.statusBarHeight }).padding({ left: 16, right: 16 });
      }.width('100%').height(this.topSafeHeight() + 34).hitTestBehavior(HitTestMode.Transparent);
    }
    .width('100%').height('100%').backgroundColor(this.t().bg)
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 36 }))
          .animation({ curve: curves.springMotion(0.32, 0.88) }),
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 20 }))
          .animation({ duration: 110, curve: Curve.EaseIn })
      )
    );
  }

  @Builder
  queueOverlay() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%')
        .backgroundColor(this.isDark ? '#F40E1411' : '#F8F4F7F5');
      Column({ space: 8 }) {
        Blank().height(this.topSafeHeight() + 6);
        if (this.isWebActiveMode()) {
          Row({ space: 8 }) {
            Text(this.webQueue.length > 0
              ? (this.webQueue.length + ' 首歌曲 · ' + (this.webQueueName || '无感播放队列') + ' · ' + this.playModeText())
              : ('多音源播放中 · ' + this.playModeText()))
              .fontSize(13)
              .fontColor(this.t().muted)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text('+ 追加推荐')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().accent)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(12)
              .backgroundColor(this.t().accentSoftBg)
              .onClick(() => this.maybeAutoContinueWebQueue(true));
          }.width('100%').alignItems(VerticalAlign.Center);

          if (this.webQueue.length > 0) {
            List({ initialIndex: Math.max(0, this.webQueueIndex - 2) }) {
              ForEach(this.webQueue, (item: WebQueueItem) => {
                ListItem() {
                  SongRowItem({
                    title: item.title,
                    subtitle: item.artist + (item.album ? ' · ' + item.album : ''),
                    coverUrl: item.cover,
                    isCurrent: item.index === this.webQueueIndex,
                    isFav: this.isFavorite(this.webQueueItemToSong(item)),
                    rankIndex: item.index + 1,
                    onPlay: () => this.playWebQueueIndex(item.index),
                    onToggleFav: () => this.favorite(this.webQueueItemToSong(item))
                  });
                }
              }, (item: WebQueueItem) => 'wq:' + item.index + ':' + item.trackId);
              ListItem() {
                Text('队列播完后将自动追加「每日推荐」与「无限漫游 FM」')
                  .fontSize(11)
                  .fontColor(this.t().muted)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .padding({ top: 14, bottom: 8 });
              }
            }.width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
              .contentEndOffset(this.bottomBase() + 24);
          } else {
            Column({ space: 12 }) {
              this.emptyMessage($r('sys.symbol.music_note_list'), '当前队列为空', '去首页、乐库或搜索点播任意歌曲，系统会自动加载完整歌单队列。');
              ActionPill({
                label: '去搜索歌曲',
                selected: true,
                onTap: () => {
                  this.closeOverlay();
                  this.goToTab(Tab.Search);
                }
              });
            }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center);
          }
        } else {
          Row({ space: 8 }) {
            Text(this.queue.length + ' 首歌曲 · ' + (this.fmActive ? '无限漫游 FM' : this.playModeText()))
              .fontSize(13)
              .fontColor(this.t().muted)
              .layoutWeight(1);
            Text(this.autoContinueLoading ? '续播加载中…' : (this.fmActive ? '加载更多 FM' : '+ 追加推荐'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().accent)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(12)
              .backgroundColor(this.t().accentSoftBg)
              .onClick(() => {
                if (this.fmActive) {
                  this.refillPrivateFmIfNeeded();
                } else {
                  this.appendAutoRecommendationsToQueue(true);
                }
              });
          }.width('100%').alignItems(VerticalAlign.Center);

          List({ initialIndex: Math.max(0, this.queueIndex - 2) }) {
            ForEach(this.queue, (song: Song, idx: number) => {
              ListItem() {
                Column({ space: 4 }) {
                  if (this.autoContinueStartIndex > 0 && idx === this.autoContinueStartIndex) {
                    Row({ space: 6 }) {
                      SymbolGlyph($r('sys.symbol.radiostation')).fontSize(12).fontColor([this.t().accent]);
                      Text('歌单播完后自动续播 · ' + (this.autoContinueLabel || '每日推荐 / 无限漫游 FM'))
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.t().accent);
                    }
                    .width('100%')
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                    .margin({ top: 6, bottom: 2 })
                    .borderRadius(10)
                    .backgroundColor(this.t().accentSoftBg);
                  }
                  SongRowItem({
                    title: song.title,
                    subtitle: song.artist + (song.album ? ' · ' + song.album : ''),
                    coverUrl: this.resolvedThumb(song),
                    isCurrent: this.isCurrentSong(song),
                    isFav: this.isFavorite(song),
                    rankIndex: idx + 1,
                    onPlay: () => this.selectSong(song, this.queue, true, this.fmActive, true),
                    onToggleFav: () => this.favorite(song),
                    onVisible: () => this.fetchThumbnail(song)
                  });
                }.width('100%');
              }
            }, (song: Song, idx: number) => 'q:' + idx + ':' + songKey(song));
            ListItem() {
              Text('队列播完后将自动续播「每日推荐」与「无限漫游 FM」')
                .fontSize(11)
                .fontColor(this.t().muted)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 14, bottom: 8 });
            }
          }.width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
            .contentEndOffset(this.bottomBase() + 24);
        }
      }.width('100%').height('100%').padding({ left: 20, right: 20 });

      Stack({ alignContent: Alignment.Bottom }) {
        Row({ space: 10 }) {
          CircleIconButton({
            symbol: $r('sys.symbol.chevron_left'),
            label: '返回',
            iconColor: this.t().text,
            bgColor: this.t().headerBtnBg,
            btnSize: 40,
            glyphSize: 19,
            onTap: () => this.closeOverlay()
          });
          Row({ space: 8 }) {
            Text('播放队列').fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            if (this.isWebActiveMode()) {
              Text('网页')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().onAccent)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
                .backgroundColor(this.t().accent);
            } else if (this.fmActive) {
              Text('私人 FM')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1C142B')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
                .backgroundColor('#D8C7FF');
            }
          }.layoutWeight(1).alignItems(VerticalAlign.Center);
          CircleIconButton({
            symbol: this.playModeSymbol(),
            label: '切换播放顺序',
            iconColor: this.t().text,
            bgColor: this.t().headerBtnBg,
            btnSize: 38,
            glyphSize: 18,
            onTap: () => this.cyclePlayMode()
          });
        }.width('100%').height(HEADER_BAR_HEIGHT).padding({ left: 16, right: 16 });
      }.width('100%').height(this.topSafeHeight());
    }
    .width('100%').height('100%')
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 48 }))
          .animation({ curve: curves.springMotion(0.32, 0.88) }),
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 32 }))
          .animation({ duration: 115, curve: Curve.EaseIn })
      )
    );
  }

  // ==================== 1-SHOT FINGER-TRACKING PLAYER MORPH GEOMETRY ====================
  private playerEdgeEase(): number {
    const t = this.clamp01((this.playerProgress - 0.62) / 0.38);
    return t * t * (3 - 2 * t);
  }

  private isMiniStackedAboveDock(): boolean {
    if (
      this.playlistSheetMounted ||
      this.entityOpen ||
      this.overlayMode === OverlayMode.Favorites ||
      this.overlayMode === OverlayMode.Discover ||
      this.overlayMode === OverlayMode.DailyRecommend ||
      this.overlayMode === OverlayMode.SimilarSongs ||
      this.overlayMode === OverlayMode.WebPlaylist
    ) {
      return false;
    }
    return !this.dockCollapsed;
  }

  private restingMiniHeight(): number {
    return this.isMiniStackedAboveDock() ? MINI_STACKED_HEIGHT : DOCK_BAR_HEIGHT;
  }

  private restingMiniWidth(): number {
    if (
      this.playlistSheetMounted ||
      this.entityOpen ||
      this.overlayMode === OverlayMode.Favorites ||
      this.overlayMode === OverlayMode.Discover ||
      this.overlayMode === OverlayMode.DailyRecommend ||
      this.overlayMode === OverlayMode.SimilarSongs ||
      this.overlayMode === OverlayMode.WebPlaylist
    ) {
      return this.dockWidth;
    }
    if (this.dockCollapsed) {
      // Leave exact space on the left for the official HdsTabs collapsed circle + 12vp clear gap!
      return Math.max(180, this.dockWidth - this.collapsedTabWidth - 12);
    }
    // Stacked above full bottom bar: noticeably sleeker & slightly inset (like Huawei Music!)
    return Math.max(248, this.dockWidth - 28);
  }

  private restingMiniBottom(): number {
    if (
      this.playlistSheetMounted ||
      this.entityOpen ||
      this.overlayMode === OverlayMode.Favorites ||
      this.overlayMode === OverlayMode.Discover ||
      this.overlayMode === OverlayMode.DailyRecommend ||
      this.overlayMode === OverlayMode.SimilarSongs ||
      this.overlayMode === OverlayMode.WebPlaylist
    ) {
      return this.bottomBase();
    }
    if (this.dockCollapsed) {
      return this.bottomBase();
    }
    return this.bottomBase() + DOCK_BAR_HEIGHT + 12;
  }

  private playerCardWidth(): number {
    const p = this.playerProgress;
    const miniW = this.restingMiniWidth();
    const bridge = Math.min(1, p / 0.32);
    const midW = miniW + (this.dockWidth - miniW) * bridge;
    return midW + (this.shellWidth - midW) * this.playerEdgeEase();
  }

  private playerCardHeight(): number {
    const miniH = this.restingMiniHeight();
    return miniH + (this.shellHeight - miniH) * this.playerProgress;
  }

  private playerCardRight(): number {
    const baseMargin = Math.max(0, (this.shellWidth - this.dockWidth) / 2);
    const extraInset = this.isMiniStackedAboveDock() ? 14 * (1 - Math.min(1, this.playerProgress / 0.32)) : 0;
    return (baseMargin + extraInset) * (1 - this.playerEdgeEase());
  }

  private playerCardBottom(): number {
    const p = this.playerProgress;
    return this.restingMiniBottom() * (1 - Math.pow(p, 1.32));
  }

  private playerCardRadius(): number {
    const p = this.playerProgress;
    const miniR = this.restingMiniHeight() / 2;
    const floatingRadius = miniR - 4 * Math.min(1, p * 2);
    return floatingRadius * (1 - this.playerEdgeEase());
  }

  private miniCoverSize(): number {
    return this.isMiniStackedAboveDock() ? 31 : 36;
  }

  private miniRingSize(): number {
    return this.miniCoverSize() + 6;
  }

  private miniRingOffset(): number {
    return (this.restingMiniHeight() - this.miniRingSize()) / 2;
  }

  private miniCoverOffset(): number {
    return (this.restingMiniHeight() - this.miniCoverSize()) / 2;
  }

  private fullCoverBigSize(): number {
    return Math.max(176, Math.min(Math.floor(this.shellWidth - 44), Math.floor(this.shellHeight * 0.415), 344));
  }

  private morphCoverSize(): number {
    const big = this.fullCoverBigSize();
    const fullSize = big + (50 - big) * this.lyricSwipeProgress;
    const start = this.miniCoverSize();
    return start + (fullSize - start) * this.playerProgress;
  }

  private morphCoverX(): number {
    const big = this.fullCoverBigSize();
    const bigX = (this.shellWidth - big) / 2;
    const fullX = bigX + (24 - bigX) * this.lyricSwipeProgress;
    const startX = this.miniCoverOffset() + 1;
    return startX + (fullX - startX) * this.playerProgress;
  }

  private morphCoverY(): number {
    const bigY = this.statusBarHeight + 62;
    const lyricY = this.statusBarHeight + 56;
    const fullY = bigY + (lyricY - bigY) * this.lyricSwipeProgress;
    const startY = this.miniCoverOffset();
    return startY + (fullY - startY) * this.playerProgress;
  }

  private morphCoverRadius(): number {
    const fullRadius = RADIUS_COVER + (RADIUS_ROW_COVER - RADIUS_COVER) * this.lyricSwipeProgress;
    const startR = this.miniCoverSize() / 2;
    return startR + (fullRadius - startR) * this.playerProgress;
  }

  private morphMetaCoverY(): number {
    return this.statusBarHeight + 62 + this.fullCoverBigSize() + 22;
  }

  private morphMetaX(): number {
    return 24 + (86 - 24) * this.lyricSwipeProgress;
  }

  private morphMetaY(): number {
    const coverY = this.morphMetaCoverY();
    const lyricY = this.statusBarHeight + 59;
    return coverY + (lyricY - coverY) * this.lyricSwipeProgress + (1 - this.playerProgress) * 32;
  }

  private morphMetaScale(): number {
    return 1 - 0.24 * this.lyricSwipeProgress;
  }

  private morphHeartY(): number {
    const coverY = this.morphMetaCoverY() + 6;
    const lyricY = this.statusBarHeight + 61;
    return coverY + (lyricY - coverY) * this.lyricSwipeProgress + (1 - this.playerProgress) * 32;
  }

  private activeCoverArt(): string {
    if (this.isWebActiveMode()) {
      return this.webState.cover || '';
    }
    if (this.cover) {
      return this.cover;
    }
    return this.current ? this.resolvedThumb(this.current) : '';
  }

  // ==================== HUAWEI MUSIC FULL-SCREEN LYRICS LIST ====================
  @Builder
  huaweiLyricsList() {
    if (this.activeDisplayLyrics().length > 0) {
      List({ scroller: this.lyricScroller, space: 14, initialIndex: Math.max(0, this.activeDisplayLyricIndex() - 1) }) {
        ForEach(this.activeDisplayLyrics(), (line: LyricLine, index: number) => {
          ListItem() {
            Column({ space: 6 }) {
              Text(line.text)
                .fontSize(index === this.activeDisplayLyricIndex() ? 23 : 18)
                .lineHeight(index === this.activeDisplayLyricIndex() ? 32 : 27)
                .fontWeight(index === this.activeDisplayLyricIndex() ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(index === this.activeDisplayLyricIndex() ? '#FFFFFF' : '#8CFFFFFF')
                .textAlign(TextAlign.Start)
                .width('100%');
              if (line.translation) {
                Text(line.translation)
                  .fontSize(13)
                  .lineHeight(19)
                  .fontColor(index === this.activeDisplayLyricIndex() ? '#D0FFFFFF' : '#6AFFFFFF')
                  .textAlign(TextAlign.Start)
                  .width('100%');
              }
            }
            .width('100%')
            .padding({ top: 5, bottom: 5 })
            .opacity(index === this.activeDisplayLyricIndex() ? 1 : this.browsingLyrics ? 0.85 :
              Math.max(0.26, 0.72 - 0.09 * Math.abs(index - this.activeDisplayLyricIndex())))
            .onClick(() => this.activeSeek(line.time));
          }
        }, (line: LyricLine, index: number) => (this.isWebActiveMode() ? 'wl:' : 'nl:') + line.time + ':' + index);
      }
      .width('100%')
      .height('100%')
      .padding({ left: 24, right: 24 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .contentStartOffset(48)
      .contentEndOffset(86)
      .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(72) })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Move) {
          this.browseLyrics();
        }
      })
      .onAppear(() => this.scrollLyrics());
    } else {
      Column({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(30).fontColor(['#B0FFFFFF']);
        Text(this.isWebActiveMode() ? '等待网页端同步歌词…' : this.noLyrics)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#D0FFFFFF');
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center);
    }
  }

  @Builder
  castPickerIcon() {
    Row() {
      SymbolGlyph($r('sys.symbol.music_note_radiowaves_left_and_right'))
        .fontSize(22)
        .fontColor(['#CCFFFFFF']);
    }
    .width(42)
    .height(42)
    .justifyContent(FlexAlign.Center);
  }

  // ==================== UNIFIED 1-SHOT MORPHING MINI-PLAYER <-> HUAWEI FULL-SCREEN PLAYER ====================
  @Builder
  unifiedPlayerLayer() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 1. Mini-Player Liquid Frosted Glass optically matched to official HdsTabs IMMERSIVE material (Light & Dark!)
      if (this.playerProgress < 0.30) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(this.playerCardRadius())
          .linearGradient(this.isDark
            ? {
              angle: 180,
              colors: [['#18FFFFFF', 0], ['#04FFFFFF', 0.44], ['#00000000', 0.76], ['#10FFFFFF', 1]]
            }
            : {
              angle: 180,
              colors: [['#38FFFFFF', 0], ['#14FFFFFF', 0.48], ['#04FFFFFF', 0.82], ['#1CFFFFFF', 1]]
            })
          .clip(true)
          .opacity(this.clamp01(1 - this.playerProgress / 0.26))
          .attributeModifier(this.isDark ? this.miniGlassDark : this.miniGlassLight)
          .hitTestBehavior(HitTestMode.None);
      }

      // 2. Full-Screen Dreamy Gaussian-Blurred Album Backdrop (emerges smoothly from Frame 1 -> 2 -> 3 -> 5/7)
      if (this.playerProgress > 0.02) {
        Stack() {
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({ angle: 155, colors: [['#544E50', 0], ['#3D393B', 0.48], ['#2B282A', 1]] });
          if (this.activeCoverArt()) {
            Image(this.activeCoverArt())
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
              .sourceSize({ width: 120, height: 120 })
              .scale({ x: 1.48, y: 1.48 })
              .blur(95)
              .brightness(0.86)
              .saturate(1.12)
              .accessibilityLevel('no');
          }
          // Soft neutral atmospheric scrim guaranteeing crisp white readability on bright or dark covers
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({
              angle: 180,
              colors: [['#581B1A1D', 0], ['#3C1B1A1D', 0.36], ['#5C19181B', 0.72], ['#7A141316', 1]]
            });
        }
        .width('100%')
        .height('100%')
        .opacity(this.clamp01((this.playerProgress - 0.03) / 0.32))
        .hitTestBehavior(HitTestMode.None);
      }

      // 3. Mini-Player Ring Progress (around circular cover at p = 0, dynamically tracks stacked 48vp <-> full 56vp height!)
      if (this.playerProgress < 0.20) {
        Progress({ value: this.activeDisplayPermille(), total: 1000, type: ProgressType.Ring })
          .value(this.activeDisplayPermille())
          .width(this.miniRingSize())
          .height(this.miniRingSize())
          .color(this.t().accent)
          .backgroundColor(this.isDark ? '#32FFFFFF' : '#20111C16')
          .style({ strokeWidth: 2.2, enableSmoothEffect: true })
          .position({ x: this.miniRingOffset() + 1, y: this.miniRingOffset() })
          .opacity(this.clamp01(1 - this.playerProgress / 0.16))
          .scale({ x: 1 + this.playerProgress * 0.45, y: 1 + this.playerProgress * 0.45 })
          .hitTestBehavior(HitTestMode.None);
      }

      // 4. Mini-Player Text & Controls ([上一首] [播放/暂停] [下一首] [队列])
      if (this.playerProgress < 0.34) {
        Row({ space: 1 }) {
          Column({ space: 1 }) {
            Row({ space: 5 }) {
              if (this.isWebActiveMode()) {
                Text('网页')
                  .fontSize(9)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().onAccent)
                  .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                  .borderRadius(5)
                  .backgroundColor(this.t().accent);
              } else if (this.fmActive) {
                Text('FM')
                  .fontSize(9)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#1C142B')
                  .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                  .borderRadius(5)
                  .backgroundColor('#D8C7FF');
              }
              Text(this.activeDisplaySong() ? this.activeDisplaySong()!.title : '')
                .fontSize(this.isMiniStackedAboveDock() ? 13 : 14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().text)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }.width('100%').alignItems(VerticalAlign.Center);

            Text(!this.isWebActiveMode() && this.phase === PlayPhase.Error
              ? '播放失败 · 点击查看'
              : (this.activeDisplaySong() ? this.activeDisplaySong()!.artist : ''))
              .fontSize(11).fontColor(this.t().muted).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .alignItems(HorizontalAlign.Start)
          .justifyContent(FlexAlign.Center)
          .layoutWeight(1)
          .height(this.restingMiniHeight())
          .padding({ left: this.miniRingOffset() + this.miniRingSize() + 8, right: 2 })
          .accessibilityText('打开音乐播放页')
          .onClick(() => this.openPlayer());

          CircleIconButton({
            symbol: $r('sys.symbol.backward_end_fill'),
            label: '上一首',
            iconColor: this.isDark ? '#E8F2EC' : '#1E2D25',
            bgColor: 'transparent',
            btnSize: this.dockCollapsed ? 25 : 28,
            glyphSize: this.dockCollapsed ? 14 : 15,
            available: this.activeHasPrev(),
            onTap: () => this.activeStep(-1)
          });

          if (this.activeDisplayPhase() === PlayPhase.Loading) {
            LoadingProgress().width(24).height(24).color(this.t().text).margin({ left: 2, right: 2 })
              .accessibilityText('正在加载音频');
          } else {
            CircleIconButton({
              symbol: this.activeDisplayPhase() === PlayPhase.Playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
              label: this.activeDisplayPhase() === PlayPhase.Playing ? '暂停' : '播放',
              iconColor: this.isDark ? '#121514' : '#FFFFFF',
              bgColor: this.isDark ? '#F2F7F3' : '#111C16',
              btnSize: this.dockCollapsed ? 28 : 30,
              glyphSize: 13,
              onTap: () => this.activeTogglePlayback()
            });
          }
          CircleIconButton({
            symbol: $r('sys.symbol.forward_end_fill'),
            label: '下一首',
            iconColor: this.isDark ? '#F2F7F3' : '#1E2D25',
            bgColor: 'transparent',
            btnSize: this.dockCollapsed ? 25 : 28,
            glyphSize: this.dockCollapsed ? 14 : 15,
            available: this.activeHasNext(),
            onTap: () => this.activeStep(1)
          });
          CircleIconButton({
            symbol: $r('sys.symbol.list_bullet'),
            label: '播放队列',
            iconColor: this.isDark ? '#C5CFC9' : '#4E6056',
            bgColor: 'transparent',
            btnSize: this.dockCollapsed ? 25 : 28,
            glyphSize: this.dockCollapsed ? 15 : 16,
            available: this.activeHasQueue(),
            onTap: () => this.openOverlay(OverlayMode.Queue)
          });
        }
        .width('100%')
        .height(this.restingMiniHeight())
        .padding({ right: 6 })
        .opacity(this.clamp01(1 - this.playerProgress / 0.25))
        .hitTestBehavior(this.playerProgress < 0.12 ? HitTestMode.Default : HitTestMode.None);
      }

      // 5. FULL-SCREEN HUAWEI MUSIC CHROME (mounted progressively as p > 0.30, unified for BOTH Native & Web!)
      if (this.playerProgress > 0.30) {
        // 5A. Top Navigation Bar (⌄ left | dead-center ━ • | optional [返回网页] + Share icon right)
        Stack({ alignContent: Alignment.Center }) {
          Row({ space: 6 }) {
            CircleIconButton({
              symbol: $r('sys.symbol.chevron_down'),
              label: '收起播放器',
              iconColor: '#EBFFFFFF',
              bgColor: 'transparent',
              btnSize: 40,
              glyphSize: 22,
              onTap: () => this.closePlayer()
            });

            if (this.fmActive && !this.isWebActiveMode()) {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.radiostation')).fontSize(12).fontColor(['#1C142B']);
                Text('私人 FM').fontSize(11).fontWeight(FontWeight.Bold).fontColor('#1C142B');
              }
              .height(26)
              .padding({ left: 8, right: 9 })
              .borderRadius(13)
              .backgroundColor('#E6D8C7FF');
            }

            Blank();

            CircleIconButton({
              symbol: $r('sys.symbol.share'),
              label: '系统分享歌曲',
              iconColor: '#EBFFFFFF',
              bgColor: 'transparent',
              btnSize: 40,
              glyphSize: 21,
              onTap: () => this.shareSong(this.activeDisplaySong())
            });
          }
          .width('100%')
          .height('100%')
          .padding({ left: 14, right: 14 })
          .alignItems(VerticalAlign.Center);

          // Dead-center 2-Dot Page Indicator (━ • <-> • ━), tappable to switch Cover <-> Lyrics
          Row({ space: 6 }) {
            Row()
              .width(14 - 8 * this.lyricSwipeProgress)
              .height(5)
              .borderRadius(2.5)
              .backgroundColor(this.lyricSwipeProgress < 0.5 ? '#F2FFFFFF' : '#56FFFFFF');
            Row()
              .width(6 + 8 * this.lyricSwipeProgress)
              .height(5)
              .borderRadius(2.5)
              .backgroundColor(this.lyricSwipeProgress >= 0.5 ? '#F2FFFFFF' : '#56FFFFFF');
          }
          .height(34)
          .padding({ left: 14, right: 14 })
          .alignItems(VerticalAlign.Center)
          .accessibilityText(this.lyricSwipeProgress < 0.5 ? '切换到歌词页' : '切换到封面页')
          .onClick(() => this.showLyrics(this.lyricSwipeProgress < 0.5));
        }
        .width('100%')
        .height(44)
        .position({ x: 0, y: this.statusBarHeight * this.playerProgress + 8 })
        .opacity(this.clamp01((this.playerProgress - 0.36) / 0.42))
        .hitTestBehavior(this.playerProgress > 0.72 ? HitTestMode.Default : HitTestMode.None);

        // 5B. UNIFIED 1-SHOT MORPHING SONG TITLE & ARTIST (glides smoothly from below Cover <-> beside 50x50 Lyrics Cover!)
        Column({ space: 4 }) {
          Text(this.activeDisplaySong() ? this.activeDisplaySong()!.title : '')
            .fontSize(23)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Row({ space: 6 }) {
            Text(this.activeDisplaySong() ? this.activeDisplaySong()!.artist : '')
              .fontSize(14)
              .fontColor('#C8FFFFFF')
              .constraintSize({ maxWidth: '76%' })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            if (this.activeDisplaySong() && this.lyricSwipeProgress < 0.65) {
              Text(this.isWebActiveMode()
                ? '网页版'
                : (this.lxResolvedBadge || sourceLabel(this.activeDisplaySong()!.source)))
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor((this.isWebActiveMode() || this.lxResolvedBadge.length > 0) ? DARK : '#D0FFFFFF')
                .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                .borderRadius(4)
                .backgroundColor((this.isWebActiveMode() || this.lxResolvedBadge.length > 0) ? MINT : '#24FFFFFF')
                .opacity(this.clamp01(1 - this.lyricSwipeProgress * 2.2));
            }
          }
        }
        .width(Math.max(180, this.shellWidth - 118))
        .alignItems(HorizontalAlign.Start)
        .scale({
          x: this.morphMetaScale(),
          y: this.morphMetaScale(),
          centerX: 0,
          centerY: 0
        })
        .position({ x: this.morphMetaX(), y: this.morphMetaY() })
        .opacity(this.clamp01((this.playerProgress - 0.42) / 0.36))
        .hitTestBehavior(this.playerProgress > 0.78 ? HitTestMode.Default : HitTestMode.None)
        .onClick(() => {
          if (this.lyricSwipeProgress > 0.5) {
            this.showLyrics(false);
          } else {
            this.openOfficialEntity('artist', this.activeDisplaySong());
          }
        });

        // 5C. Shared Right-Side Actions (Queue fades cleanly on Cover view; Heart glides smoothly up with Title to Lyrics header!)
        if (this.lyricSwipeProgress < 0.72) {
          CircleIconButton({
            symbol: $r('sys.symbol.list_bullet'),
            label: '播放队列',
            iconColor: '#E8FFFFFF',
            bgColor: 'transparent',
            btnSize: 38,
            glyphSize: 21,
            onTap: () => this.openOverlay(OverlayMode.Queue)
          })
            .position({ x: this.shellWidth - 96, y: this.morphHeartY() })
            .opacity(this.clamp01((this.playerProgress - 0.42) / 0.36) * this.clamp01(1 - this.lyricSwipeProgress * 1.8))
            .hitTestBehavior(this.playerProgress > 0.78 && this.lyricSwipeProgress < 0.25 ? HitTestMode.Default : HitTestMode.None);
        }

        if (this.activeDisplaySong()) {
          CircleIconButton({
            symbol: this.isFavorite(this.activeDisplaySong()!) ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
            label: this.isFavorite(this.activeDisplaySong()!) ? '取消收藏' : '收藏',
            iconColor: this.isFavorite(this.activeDisplaySong()!) ? '#FF647A' : '#E8FFFFFF',
            bgColor: 'transparent',
            btnSize: 40,
            glyphSize: 22,
            onTap: () => this.activeToggleFavorite()
          })
            .position({ x: this.shellWidth - 56, y: this.morphHeartY() })
            .opacity(this.clamp01((this.playerProgress - 0.42) / 0.36))
            .hitTestBehavior(this.playerProgress > 0.78 ? HitTestMode.Default : HitTestMode.None);
        }

        // 5D. Seamless Lyrics Viewport (uses List fadingEdge ONLY -> ZERO rectangular backdrop-blur edge during swipe, ZERO title overlap!)
        if (this.lyricSwipeProgress > 0.08) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            Column() {
              this.huaweiLyricsList();
            }
            .width('100%')
            .height('100%');

            // Subtle bottom-right Queue + [词] cover-toggle button
            Row({ space: 10 }) {
              CircleIconButton({
                symbol: $r('sys.symbol.list_bullet'),
                label: '播放队列',
                iconColor: '#C8FFFFFF',
                bgColor: 'transparent',
                btnSize: 32,
                glyphSize: 18,
                onTap: () => this.openOverlay(OverlayMode.Queue)
              });
              Row() {
                Text('词')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#E8FFFFFF');
              }
              .width(26)
              .height(26)
              .borderRadius(6)
              .justifyContent(FlexAlign.Center)
              .border({ width: 1, color: '#99FFFFFF' })
              .accessibilityText('返回封面视图')
              .onClick(() => {
                this.showLyrics(false);
              });
            }
            .padding({ right: 24, bottom: 6 });
          }
          .width('100%')
          .height(Math.max(190, this.shellHeight - (this.statusBarHeight + 122) - (148 + Math.max(14, this.navIndicatorHeight + 4))))
          .position({ x: 0, y: this.statusBarHeight + 122 })
          .translate({ x: (1 - this.lyricSwipeProgress) * this.shellWidth * 0.48 })
          .opacity(this.clamp01((this.lyricSwipeProgress - 0.16) / 0.54) * this.clamp01((this.playerProgress - 0.55) / 0.35))
          .hitTestBehavior(this.playerProgress > 0.82 && this.lyricSwipeProgress > 0.55 ? HitTestMode.Default : HitTestMode.None);
        }

        // 5E. Persistent Bottom Playback Deck (anchored cleanly to bottom edge of morphing card)
        Column() {
          Blank().hitTestBehavior(HitTestMode.None);
          Column({ space: 8 }) {
            if (!this.isWebActiveMode() && this.playbackError) {
              Row({ space: 8 }) {
                Text(this.playbackError)
                  .fontSize(12)
                  .fontColor('#FFD2A9')
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
                Text('网页兜底 ›')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(MINT)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .borderRadius(RADIUS_PILL)
                  .backgroundColor('#33A9EFAD')
                  .onClick(() => {
                    const cur = this.current;
                    if (cur) {
                      const fallbackList = this.queue.length > 0 ? this.queue : [cur];
                      const fallbackIdx = Math.max(0, fallbackList.findIndex((item) => songKey(item) === songKey(cur)));
                      this.promptWebFallback(cur, fallbackList, fallbackIdx, 'GD 音乐台网页端兜底', false,
                        this.playbackError || '当前音源未能正常加载该曲目。');
                    }
                  });
              }.width('100%').alignItems(VerticalAlign.Center);
            }

            Slider({
              value: this.previewPermille >= 0 ? this.previewPermille : this.activeDisplayPermille(),
              min: 0,
              max: 1000,
              step: 1,
              style: SliderStyle.OutSet
            })
              .width('100%')
              .trackThickness(3.8)
              .blockSize({ width: 10, height: 10 })
              .blockColor('#F5FFFFFF')
              .trackColor('#3DFFFFFF')
              .selectedColor('#F2FFFFFF')
              .enabled(this.activeDisplayDuration() > 0 && this.activeDisplayPhase() !== PlayPhase.Error)
              .accessibilityText('播放进度')
              .onChange((value: number, mode: SliderChangeMode) => {
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  const targetMs = Math.round((value / 1000) * this.activeDisplayDuration());
                  this.previewPermille = -1;
                  this.activeSeek(targetMs);
                } else {
                  this.previewPermille = value;
                }
              });

            Row() {
              Text(durationLabel(this.activeDisplayElapsedMs())).fontSize(11).fontColor('#B8FFFFFF');
              Blank();
              Text(durationLabel(this.activeDisplayDuration())).fontSize(11).fontColor('#B8FFFFFF');
            }.width('100%').margin({ top: -12 });

            // Transport Controls: [ ⏮ (or 🗑 不感兴趣 in Private FM)   ( ▶ )   ⏭ ]
            Row({ space: 44 }) {
              if (this.fmActive && !this.isWebActiveMode()) {
                CircleIconButton({
                  symbol: $r('sys.symbol.trash'),
                  label: '不感兴趣并换一首',
                  iconColor: '#E8FFFFFF',
                  bgColor: 'transparent',
                  btnSize: 52,
                  glyphSize: 25,
                  available: true,
                  onTap: () => this.dislikeCurrentFmSong()
                });
              } else {
                CircleIconButton({
                  symbol: $r('sys.symbol.backward_end_fill'),
                  label: '上一首',
                  iconColor: '#F5FFFFFF',
                  bgColor: 'transparent',
                  btnSize: 52,
                  glyphSize: 28,
                  available: this.activeHasPrev(),
                  onTap: () => this.activeStep(-1)
                });
              }

              if (this.activeDisplayPhase() === PlayPhase.Loading) {
                Row() {
                  LoadingProgress().color('#3E4040').width(32).height(32).accessibilityText('正在加载音频');
                }
                .width(72)
                .height(72)
                .justifyContent(FlexAlign.Center)
                .backgroundColor('#EFEFEF')
                .borderRadius({ topLeft: 32, topRight: 36, bottomLeft: 36, bottomRight: 30 })
                .shadow({ radius: 18, color: '#38000000', offsetY: 6 });
              } else {
                Row() {
                  SymbolGlyph(this.activeDisplayPhase() === PlayPhase.Playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
                    .fontSize(29)
                    .fontColor(['#3E4040']);
                }
                .width(72)
                .height(72)
                .justifyContent(FlexAlign.Center)
                .backgroundColor('#EFEFEF')
                .borderRadius({ topLeft: 32, topRight: 36, bottomLeft: 36, bottomRight: 30 })
                .scale({ x: this.playButtonScale, y: this.playButtonScale })
                .shadow({ radius: 18, color: '#38000000', offsetY: 6 })
                .accessibilityText(this.activeDisplayPhase() === PlayPhase.Playing ? '暂停' : '播放或重试')
                .onClick(() => this.activeTogglePlayback());
              }

              CircleIconButton({
                symbol: $r('sys.symbol.forward_end_fill'),
                label: '下一首',
                iconColor: '#F5FFFFFF',
                bgColor: 'transparent',
                btnSize: 52,
                glyphSize: 28,
                available: this.activeHasNext(),
                onTap: () => this.activeStep(1)
              });
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 10, bottom: 6 });

            // Bottom 4-Icon Utility Row: [投播与协同面板]  [播放模式]  [播放队列]  [歌曲详情面板]
            Row() {
              CircleIconButton({
                symbol: $r('sys.symbol.music_note_radiowaves_left_and_right'),
                label: '投播与协同',
                iconColor: '#CCFFFFFF',
                bgColor: 'transparent',
                btnSize: 42,
                glyphSize: 22,
                onTap: () => {
                  this.castSheetOpen = true;
                }
              });

              CircleIconButton({
                symbol: this.playModeSymbol(),
                label: '切换播放模式',
                iconColor: this.activePlayMode() === PlayMode.Order ? '#CCFFFFFF' : '#FFFFFF',
                bgColor: 'transparent',
                btnSize: 42,
                glyphSize: 21,
                onTap: () => this.cyclePlayMode()
              });

              CircleIconButton({
                symbol: $r('sys.symbol.list_bullet'),
                label: '播放队列',
                iconColor: '#CCFFFFFF',
                bgColor: 'transparent',
                btnSize: 42,
                glyphSize: 21,
                onTap: () => this.openOverlay(OverlayMode.Queue)
              });

              CircleIconButton({
                symbol: $r('sys.symbol.dot_grid_1x2_circle'),
                label: '歌曲详情与更多功能',
                iconColor: '#CCFFFFFF',
                bgColor: 'transparent',
                btnSize: 42,
                glyphSize: 22,
                onTap: () => this.openDetailSheet(this.activeDisplaySong())
              });
            }
            .width('100%')
            .height(44 * (1 - this.lyricSwipeProgress))
            .justifyContent(FlexAlign.SpaceBetween)
            .padding({ left: 8, right: 8 })
            .opacity(this.clamp01(1 - this.lyricSwipeProgress * 1.65))
            .clip(true)
            .hitTestBehavior(this.lyricSwipeProgress < 0.25 ? HitTestMode.Default : HitTestMode.None);
          }
          .width('100%')
          .padding({ left: 24, right: 24, bottom: Math.max(14, this.navIndicatorHeight + 4) })
          .translate({ y: (1 - this.playerProgress) * 28 })
          .opacity(this.clamp01((this.playerProgress - 0.56) / 0.38))
          .hitTestBehavior(this.playerProgress > 0.78 ? HitTestMode.Default : HitTestMode.None);
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent);
      }

      // 6. SINGLE SHARED HERO ALBUM COVER (morphs continuously across Mini 35x35 circle <-> Big Square <-> Lyrics 50x50!)
      Stack({ alignContent: Alignment.BottomStart }) {
        Column() {
          SymbolGlyph($r('sys.symbol.music'))
            .fontSize(Math.max(16, this.morphCoverSize() * 0.34))
            .fontColor([MINT]);
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .linearGradient({ angle: 145, colors: [['#376854', 0], ['#214234', 0.49], ['#162B22', 1]] });

        if (this.activeCoverArt()) {
          Image(this.activeCoverArt())
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .accessibilityText('专辑封面');
        }

        // Bottom Badge Overlay on Full-Screen Cover (tappable Quality Picker works for BOTH API & Web!)
        if (this.playerProgress > 0.50 && this.lyricSwipeProgress < 0.45) {
          Row({ space: 6 }) {
            Row() {
              Text(this.coverBadgePrimary())
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor('#2A1E08')
                .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                .linearGradient({ angle: 90, colors: [['#F1D292', 0], ['#D3A85A', 1]] });
              Text(this.coverBadgeSpec())
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor('#F2E0BD')
                .padding({ left: 6, right: 7, top: 3, bottom: 3 })
                .backgroundColor('#B01E1812');
            }
            .borderRadius(5)
            .clip(true)
            .onClick(() => {
              this.qualitySheetOpen = true;
            });

            if (this.isWebActiveMode()) {
              Row({ space: 3 }) {
                SymbolGlyph($r('sys.symbol.headphones')).fontSize(10).fontColor([DARK]);
                Text('无感多音源').fontSize(10).fontWeight(FontWeight.Bold).fontColor(DARK);
              }
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .borderRadius(5)
              .backgroundColor('#EBA9EFAD')
              .onClick(() => {
                this.qualitySheetOpen = true;
              });
            } else if (this.current) {
              Text(sourceLabel(this.current.source))
                .fontSize(10)
                .fontColor('#E8FFFFFF')
                .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                .borderRadius(5)
                .backgroundColor('#8A1A1A1C');
            }
          }
          .margin({ left: 10, bottom: 10 })
          .opacity(this.clamp01((this.playerProgress - 0.54) / 0.34) * this.clamp01(1 - this.lyricSwipeProgress * 2.4))
          .hitTestBehavior(this.playerProgress > 0.85 && this.lyricSwipeProgress < 0.2 ? HitTestMode.Default : HitTestMode.None);
        }
      }
      .width(this.morphCoverSize())
      .height(this.morphCoverSize())
      .borderRadius(this.morphCoverRadius())
      .clip(true)
      .shadow({
        radius: 26 * this.playerProgress,
        color: this.playerProgress > 0.2 ? '#5C000000' : '#00000000',
        offsetY: 12 * this.playerProgress
      })
      .scale({
        x: this.playerProgress > 0.85 && this.lyricSwipeProgress < 0.2 && this.activeDisplayPhase() !== PlayPhase.Playing ? 0.94 : 1,
        y: this.playerProgress > 0.85 && this.lyricSwipeProgress < 0.2 && this.activeDisplayPhase() !== PlayPhase.Playing ? 0.94 : 1
      })
      .position({ x: this.morphCoverX(), y: this.morphCoverY() })
      .hitTestBehavior(this.playerProgress > 0.85 ? HitTestMode.Default : HitTestMode.None)
      .onClick(() => {
        if (this.playerProgress > 0.85) {
          this.showLyrics(this.lyricSwipeProgress < 0.5);
        }
      });
    }
    .width(this.playerCardWidth())
    .height(this.playerCardHeight())
    .margin({ right: this.playerCardRight(), bottom: this.playerCardBottom() })
    .borderRadius(this.playerCardRadius())
    .shadow({
      radius: 22 * (1 - this.playerEdgeEase()),
      color: this.playerEdgeEase() < 0.98 ? (this.isDark ? '#66000000' : '#240A1610') : '#00000000',
      offsetY: 8 * (1 - this.playerEdgeEase())
    })
    .clip(true)
    .gesture(
      GestureGroup(
        GestureMode.Exclusive,
        PanGesture({ direction: PanDirection.Vertical, distance: 6 })
          .onActionStart(() => {
            this.verticalDragging = true;
            this.playerDragStart = this.playerProgress;
          })
          .onActionUpdate((event: GestureEvent) => {
            if (!this.verticalDragging) {
              return;
            }
            const travel = Math.max(260, this.shellHeight * 0.62);
            const next = this.clamp01(this.playerDragStart - event.offsetY / travel);
            this.playerProgress = next;
            if (next > 0.25 && this.lyricsLoadedForKey === '') {
              this.ensureLyricsLoaded();
            }
          })
          .onActionEnd((event: GestureEvent) => {
            if (!this.verticalDragging) {
              return;
            }
            this.verticalDragging = false;
            const travel = Math.max(260, this.shellHeight * 0.62);
            const vy = event.velocityY;
            let shouldOpen = this.playerProgress > 0.5;
            if (vy < -360) {
              shouldOpen = true;
            } else if (vy > 360) {
              shouldOpen = false;
            } else if (this.playerDragStart < 0.5) {
              shouldOpen = this.playerProgress > 0.22;
            } else {
              shouldOpen = this.playerProgress > 0.78;
            }
            const initVel = Math.max(-10, Math.min(10, -vy / travel));
            if (shouldOpen) {
              this.openPlayer(initVel);
            } else {
              this.closePlayer(initVel);
            }
          })
          .onActionCancel(() => {
            if (this.verticalDragging) {
              this.verticalDragging = false;
              if (this.playerProgress > 0.5) {
                this.openPlayer(0);
              } else {
                this.closePlayer(0);
              }
            }
          }),
        PanGesture({ direction: PanDirection.Horizontal, distance: 10 })
          .onActionStart(() => {
            if (this.playerProgress < 0.88) {
              this.horizontalDragging = false;
              return;
            }
            this.horizontalDragging = true;
            this.lyricDragStart = this.lyricSwipeProgress;
            this.ensureLyricsLoaded();
          })
          .onActionUpdate((event: GestureEvent) => {
            if (!this.horizontalDragging) {
              return;
            }
            const width = Math.max(220, this.shellWidth * 0.78);
            this.lyricSwipeProgress = this.clamp01(this.lyricDragStart - event.offsetX / width);
          })
          .onActionEnd((event: GestureEvent) => {
            if (!this.horizontalDragging) {
              return;
            }
            this.horizontalDragging = false;
            const width = Math.max(220, this.shellWidth * 0.78);
            const vx = event.velocityX;
            let openLyrics = this.lyricSwipeProgress > 0.5;
            if (vx < -360) {
              openLyrics = true;
            } else if (vx > 360) {
              openLyrics = false;
            } else if (this.lyricDragStart < 0.5) {
              openLyrics = this.lyricSwipeProgress > 0.24;
            } else {
              openLyrics = this.lyricSwipeProgress > 0.76;
            }
            const initVel = Math.max(-10, Math.min(10, -vx / width));
            this.showLyrics(openLyrics, initVel);
          })
          .onActionCancel(() => {
            if (this.horizontalDragging) {
              this.horizontalDragging = false;
              this.showLyrics(this.lyricSwipeProgress > 0.5, 0);
            }
          })
      )
    );
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column().width('100%').height('100%')
        .linearGradient({ angle: 161, colors: [[this.t().bgGradTop, 0], [this.t().bg, 0.34], [this.t().bgGradBottom, 1]] });

      // Centered Viewport Shell hosting Main App + Overlays + 1-Shot Morphing Playlist & Player + Detail Sheet
      Stack({ alignContent: Alignment.BottomEnd }) {
        // 1. Main 4-Tab Shell (Official HdsTabs Q-Elastic Floating Bar)
        Column() {
          this.mainShell();
        }
        .width('100%')
        .height('100%')
        .scale({ x: 1 - 0.04 * this.playerProgress, y: 1 - 0.04 * this.playerProgress })
        .borderRadius(this.playerProgress > 0.02 && this.playerProgress < 0.99 ? 20 : 0)
        .opacity(1 - 0.32 * this.playerProgress)
        .clip(true);

        // 2. NetEase Discover Square, Favorites, Daily Recommend & Similar Songs (direct root -> crisp asymmetric exit, ZERO ghost blur!)
        if (this.overlayMode === OverlayMode.Discover) {
          NeteaseDiscoverView({
            statusBarHeight: this.statusBarHeight,
            bottomReserve: this.bottomBase() + (this.hasMiniPlayer() ? DOCK_BAR_HEIGHT + 24 : 24),
            platform: this.discoverPlatform,
            subTab: this.discoverSubTab,
            charts: this.allCharts,
            chartsLoading: this.chartsLoading,
            styleGroups: this.styleGroups,
            selectedStyle: this.discoverStyle,
            wySortMode: this.wySortMode,
            squarePlaylists: this.squarePlaylists,
            squareLoading: this.squareLoading,
            squareHasMore: this.squareHasMore,
            hqPlaylists: this.hqPlaylists,
            hqLoading: this.hqLoading,
            hqHasMore: this.hqHasMore,
            qqCharts: this.qqCharts,
            qqChartsLoading: this.qqChartsLoading,
            qqTagGroups: this.qqTagGroups,
            qqSelectedTagId: this.qqSelectedTagId,
            qqSelectedTagName: this.qqSelectedTagName,
            qqSortId: this.qqSortId,
            qqPlaylists: this.qqFilteredPlaylists,
            qqPlaylistsLoading: this.qqFilteredLoading,
            qqPlaylistsHasMore: this.qqFilteredHasMore,
            loadingPlaylistId: this.loadingPlaylistId,
            hiddenPlaylistId: this.playlistSheetMounted ? this.morphingPlaylistId : '',
            hiddenPlaylistOpacity: this.clamp01(1 - this.playlistMorphProgress / 0.16),
            onClose: () => this.closeOverlay(),
            onPlatformChange: (platform: number) => {
              this.discoverPlatform = platform === 1 ? 1 : 0;
              this.loadActiveDiscoverView();
            },
            onSubTabChange: (subTab: number) => {
              this.discoverSubTab = subTab === 1 ? 1 : 0;
              this.loadActiveDiscoverView();
            },
            onSelectWyStyle: (style: string) => {
              this.discoverStyle = style;
              if (this.wySortMode === 'hq') {
                this.loadHqPlaylists(style, false);
              } else {
                this.loadSquarePlaylists(style, this.wySortMode === 'new' ? 'new' : 'hot', false);
              }
            },
            onToggleWySort: (mode: string) => {
              if (this.wySortMode !== mode) {
                this.wySortMode = mode;
                if (mode === 'hq') {
                  this.loadHqPlaylists(this.discoverStyle, false);
                } else {
                  this.loadSquarePlaylists(this.discoverStyle, mode === 'new' ? 'new' : 'hot', false);
                }
              }
            },
            onLoadMoreWy: () => {
              if (this.wySortMode === 'hq') {
                this.loadHqPlaylists(this.discoverStyle, true);
              } else {
                this.loadSquarePlaylists(this.discoverStyle, this.wySortMode === 'new' ? 'new' : 'hot', true);
              }
            },
            onSelectQqTag: (tagId: number, tagName: string) => {
              this.loadQqFilteredPlaylists(tagId, tagName, this.qqSortId, false);
            },
            onToggleQqSort: (sortId: number) => {
              if (this.qqSortId !== sortId) {
                this.loadQqFilteredPlaylists(this.qqSelectedTagId, this.qqSelectedTagName, sortId, false);
              }
            },
            onLoadMoreQq: () => {
              this.loadQqFilteredPlaylists(this.qqSelectedTagId, this.qqSelectedTagName, this.qqSortId, true);
            },
            onOpenPlaylist: (id: string, name: string, coverUrl: string, event?: ClickEvent) => {
              this.openPlaylistByIdWithMorph(id, name, coverUrl, event);
            }
          });
        } else if (this.overlayMode === OverlayMode.Favorites) {
          this.favoritesOverlay();
        } else if (this.overlayMode === OverlayMode.DailyRecommend) {
          this.dailyRecommendOverlay();
        } else if (this.overlayMode === OverlayMode.SimilarSongs) {
          this.similarSongsOverlay();
        } else if (this.overlayMode === OverlayMode.WebPlaylist) {
          this.webPlaylistOverlay();
        }

        // 3. 1-Shot Nonlinear Morphing Playlist Detail Sheet (expands cleanly from tapped card rect!)
        if (this.playlistSheetMounted && this.activePlaylist) {
          this.morphingPlaylistSheet();
        }

        // 3B. Official Artist / Album View (Dual Native UI: 网易云 & QQ音乐 Official APIs — placed BEFORE unifiedPlayerLayer so Mini-Player stays visible!)
        if (this.entityOpen) {
          OfficialEntityView({
            kind: this.entityKind,
            entityName: this.entityName,
            initialTab: this.entityInitialTab,
            neteaseLoading: this.entityNeteaseLoading,
            neteaseError: this.entityNeteaseError,
            neteaseArtist: this.entityNeteaseArtist,
            neteaseAlbum: this.entityNeteaseAlbum,
            neteaseUrl: this.entityNeteaseUrl,
            qqLoading: this.entityQqLoading,
            qqError: this.entityQqError,
            qqArtist: this.entityQqArtist,
            qqAlbum: this.entityQqAlbum,
            qqUrl: this.entityQqUrl,
            currentSongKey: this.activeDisplaySongKey(),
            favKeys: this.favoriteSongKeys(),
            statusBarHeight: this.statusBarHeight,
            bottomReserve: this.bottomBase() + (this.hasMiniPlayer() ? DOCK_BAR_HEIGHT + 24 : 24),
            onClose: () => this.closeOfficialEntity(),
            onTabChange: (tab: number) => {
              if (tab === 1 && !this.entityQqLoading && !this.entityQqArtist && !this.entityQqAlbum && !this.entityQqError) {
                this.retryOfficialEntityPlatform(1);
              } else if (tab === 0 && !this.entityNeteaseLoading && !this.entityNeteaseArtist && !this.entityNeteaseAlbum && !this.entityNeteaseError) {
                this.retryOfficialEntityPlatform(0);
              }
            },
            onRetryPlatform: (tab: number) => this.retryOfficialEntityPlatform(tab),
            onPlaySong: (song: Song, queue: Song[]) => this.selectSong(song, queue),
            onToggleFav: (song: Song) => this.favorite(song),
            onOpenSongDetail: (song: Song) => this.openDetailSheet(song),
            onOpenExternal: (targetUrl: string) => this.openOfficialExternalLink(targetUrl)
          });
        }

        // 4. Unified 1-Shot Finger-Tracking Mini-Player <-> Full-Screen Huawei Music Player (handles BOTH API & Web playback!)
        if (this.shouldShowUnifiedPlayerLayer()) {
          this.unifiedPlayerLayer();
        }

        // 5. Queue Overlay (always sits above both Mini-Player & Full-Screen Player; shows Web queue or Native queue!)
        if (this.overlayMode === OverlayMode.Queue) {
          this.queueOverlay();
        }

        // 5A. Persistent In-App ArkWeb Music Player (placed below Detail/Sleep/Quality sheets; hidden when minimized so unified Mini-Player takes over!)
        if (this.webPlayerMounted) {
          Column() {
            GdWebPlayerView({
              initialUrl: GD_WEB,
              statusBarHeight: this.statusBarHeight,
              navIndicatorHeight: this.navIndicatorHeight,
              webState: this.webState,
              isVisible: this.webPlayerVisible && this.appForeground,
              avSessionLinked: this.activeAudioOrigin === AudioOrigin.Web &&
                (this.webState.playing || this.webState.hasAudio),
              pendingHintQuery: this.webHintQuery,
              isCurrentWebFav: this.isCurrentWebSongFavorite(),
              sleepTimerLabel: this.sleepMinutes === 0 ? '' : this.sleepTimerText(),
              onMinimize: () => this.minimizeInAppGdWeb(),
              onCloseAndStop: () => this.closeInAppGdWeb(),
              onOpenExternal: (targetUrl: string) => this.openGdWeb(targetUrl),
              onPlaybackState: (state: WebPlaybackState) => this.handleWebPlaybackState(state),
              onWebSheets: (sheets: WebSheetSummary[]) => this.handleWebSheets(sheets),
              onWebSheetDetail: (detail: WebSheetDetailPayload) => this.handleWebSheetDetail(detail),
              onWebSearchResult: (result: WebSearchPayload) => this.handleWebSearchResult(result),
              onBridgeReady: () => this.handleWebBridgeReady(),
              onNativeAudioState: (playing: boolean) => this.handleWebNativeAudioState(playing),
              onRegisterController: (controller: WebPlaybackController) => {
                this.webController = controller;
                if (this.sleepMinutes === -1) {
                  controller.setSleepStopAfterTrack(true);
                }
              },
              onCopyHintQuery: (text: string) => this.copyHintQueryToClipboard(text),
              onClearHintQuery: () => {
                this.webHintQuery = '';
              },
              onToggleWebFav: () => this.toggleCurrentWebSongFavorite(),
              onOpenSleepTimer: () => {
                this.sleepSheetOpen = true;
              },
              onViewArtist: () => {
                const song = this.currentWebSongModel();
                if (song) {
                  this.webPlayerVisible = false;
                  this.syncWebUiTicker();
                  this.openOfficialEntity('artist', song);
                }
              },
              onViewAlbum: () => {
                const song = this.currentWebSongModel();
                if (song) {
                  this.webPlayerVisible = false;
                  this.syncWebUiTicker();
                  this.openOfficialEntity('album', song);
                }
              },
              onOpenSongMore: () => {
                const song = this.currentWebSongModel();
                if (song) {
                  this.openDetailSheet(song);
                }
              },
              onShareSong: () => {
                const song = this.currentWebSongModel();
                if (song) {
                  this.shareSong(song);
                }
              },
              onSeekTo: (positionMs: number) => this.handleSystemSeek(positionMs)
            });
          }
          .width('100%')
          .height('100%')
          .visibility(this.webPlayerVisible ? Visibility.Visible : Visibility.Hidden)
          .hitTestBehavior(this.webPlayerVisible ? HitTestMode.Default : HitTestMode.None);
        }

        // 6. Huawei-Music Style Song Detail Half-Modal Sheet (Gaussian blur above, ZERO white top strip)
        if (this.detailSheetOpen && this.detailSong) {
          SongDetailSheet({
            song: this.detailSong,
            isFav: this.isFavorite(this.detailSong),
            quality: this.activeConfiguredQuality(),
            streamQuality: this.isWebActiveMode()
              ? this.webState.actualBitrate
              : (this.current && songKey(this.current) === songKey(this.detailSong) ? this.streamQuality : 0),
            playModeLabel: this.playModeText(),
            sleepLabel: this.sleepTimerText(),
            downloading: this.downloadingSong,
            isWebPlaying: this.isWebActiveMode(),
            playlists: this.playlists,
            navIndicatorHeight: this.navIndicatorHeight,
            onClose: () => this.closeDetailSheet(),
            onToggleFav: () => {
              if (this.detailSong) {
                this.favorite(this.detailSong);
              }
            },
            onDownload: () => this.downloadSong(this.detailSong),
            onShare: () => {
              const target = this.detailSong;
              this.closeDetailSheet();
              this.shareSong(target);
            },
            onOpenQualityPicker: () => {
              this.closeDetailSheet();
              this.qualitySheetOpen = true;
            },
            onOpenSleepTimer: () => {
              this.closeDetailSheet();
              this.sleepSheetOpen = true;
            },
            onViewArtist: () => {
              if (this.webPlayerVisible) {
                this.webPlayerVisible = false;
                this.syncWebUiTicker();
              }
              this.openOfficialEntity('artist', this.detailSong);
            },
            onViewAlbum: () => {
              if (this.webPlayerVisible) {
                this.webPlayerVisible = false;
                this.syncWebUiTicker();
              }
              this.openOfficialEntity('album', this.detailSong);
            },
            onSearchSimilar: () => this.openSimilarSongs(this.detailSong),
            onCyclePlayMode: () => this.cyclePlayMode(),
            onAddToPlaylist: (playlistId: string) => {
              if (this.detailSong) {
                this.addSongToPlaylist(playlistId, this.detailSong);
              }
            },
            onCreatePlaylistWithSong: (name: string) => {
              if (this.detailSong) {
                this.createLocalPlaylistWithSong(name, this.detailSong);
              }
            },
            onCopyDetail: () => {
              if (this.detailSong) {
                this.copySongDetailText(this.detailSong);
              }
            },
            onPlayViaWebEngine: () => {
              const target = this.detailSong;
              this.closeDetailSheet();
              if (target) {
                const list = this.queue.length > 0 && this.queue.some((s) => songKey(s) === songKey(target))
                  ? this.queue
                  : [target];
                const idx = Math.max(0, list.findIndex((s) => songKey(s) === songKey(target)));
                this.playSongsViaWebEngine(list, idx, '无感多音源', false);
              }
            },
            onOpenInWeb: () => {
              const target = this.detailSong;
              const hint = target ? (target.title + (target.artist ? ' ' + target.artist : '')) : '';
              this.openNativeMultiSourceSearch(hint);
            }
          });
        }

        // 7. Dedicated Quality Picker Sheet (works for BOTH API & Web Playback!)
        if (this.qualitySheetOpen) {
          QualityPickerSheet({
            currentQuality: this.activeConfiguredQuality(),
            streamQuality: this.isWebActiveMode() ? this.webState.actualBitrate : this.streamQuality,
            navIndicatorHeight: this.navIndicatorHeight,
            onClose: () => {
              this.qualitySheetOpen = false;
            },
            onSelectQuality: (bitrate: number) => {
              this.applyUnifiedQuality(bitrate);
            }
          });
        }

        // 8. Dedicated Sleep Timer Sheet (Screenshot 3 layout + arbitrary custom duration wheel, works for BOTH Native & Web!)
        if (this.sleepSheetOpen) {
          SleepTimerSheet({
            sleepMinutes: this.sleepMinutes,
            sleepRemainSec: this.sleepRemainSec,
            lastSleepMinutes: this.lastSleepMinutes,
            finishTrackBeforeStop: this.finishTrackBeforeStop,
            navIndicatorHeight: this.navIndicatorHeight,
            onClose: () => {
              this.sleepSheetOpen = false;
            },
            onSetSleepTimer: (minutes: number) => this.setSleepTimer(minutes),
            onToggleFinishTrack: (enabled: boolean) => {
              this.finishTrackBeforeStop = enabled;
              this.toast(enabled ? '已开启：倒计时结束后播完本首再停止' : '已关闭：倒计时结束立即暂停');
            }
          });
        }

        // 9. Playlist Import Bottom Sheet (Huawei Music style matching SongDetailSheet!)
        if (this.importPanelOpen) {
          this.neteaseImportSheet();
        }

        // 10. NetEase Cloud Music Login Sheet (QR Code + Official Web Login -> Syncs Real '我喜欢的音乐' Playlist)
        if (this.loginSheetOpen) {
          NeteaseLoginSheet({
            statusBarHeight: this.statusBarHeight,
            navIndicatorHeight: this.navIndicatorHeight,
            onClose: () => {
              this.loginSheetOpen = false;
              this.pendingLikeAfterLogin = undefined;
            },
            onLoginSuccess: (account: NeteaseAccount) => {
              this.handleNeteaseLoginSuccess(account);
            }
          });
        }

        // 11. Huawei-Music Style Cast & Collaboration Sheet (Official AVCastPicker + AudioRouting + AVVolumePanel + Spatial Audio)
        if (this.castSheetOpen) {
          CastCollaborationSheet({
            navIndicatorHeight: this.navIndicatorHeight,
            onClose: () => {
              this.castSheetOpen = false;
            },
            onNotify: (msg: string) => this.toast(msg)
          });
        }

        // 12. Lightweight LX Music JS Sandbox Host (mounted ONLY when an LX source is active — 0 RAM when unused)
        if (this.activeLxSourceId.length > 0) {
          LxSandboxHost({
            onStatusChanged: (status: LxRuntimeStatus) => {
              this.lxRuntimeStatus = status;
            },
            onUpdateAlert: (scriptName: string, log: string, _url: string) => {
              this.toast(scriptName + ' 有新版本提示：' + log.slice(0, 48));
            },
            onRegisterController: (ctrl: LxEngineController) => {
              this.handleLxControllerReady(ctrl);
            }
          });
        }

        // 13. LX Music Custom Source Manager Sheet (Local .js / URL / Paste / Probe / Switch)
        if (this.lxManagerOpen) {
          LxSourceManagerSheet({
            scripts: this.lxScripts,
            activeScriptId: this.activeLxSourceId,
            runtimeStatus: this.lxRuntimeStatus,
            busy: this.lxBusy,
            testing: this.lxTesting,
            probeResult: this.lxProbeResult,
            navIndicatorHeight: this.navIndicatorHeight,
            onClose: () => {
              this.lxManagerOpen = false;
            },
            onPickLocalFile: () => {
              this.importLxFromLocalFile();
            },
            onImportUrl: (targetUrl: string) => {
              this.importLxFromUrl(targetUrl);
            },
            onImportRawCode: (code: string, fallbackName: string) => {
              this.importLxFromCode(code, fallbackName);
            },
            onActivateScript: (id: string) => {
              this.activateLxScript(id);
            },
            onDeactivateScript: () => {
              this.deactivateLxScript();
            },
            onReloadActive: () => {
              this.reloadActiveLxScript();
            },
            onRefreshFromUrl: (rec: LxScriptRecord) => {
              this.refreshLxScriptFromUrl(rec);
            },
            onDeleteScript: (id: string) => {
              this.deleteLxScript(id);
            },
            onTestActive: () => {
              this.runLxActiveProbe();
            },
            onOpenExternalUrl: (targetUrl: string) => {
              const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
              openExternalOfficialUrl(ctx, targetUrl).catch(() => {});
            }
          });
        }

        // 14. GD Web Fallback Confirmation Modal (asks user before activating GD Web engine!)
        if (this.webFallbackPromptOpen) {
          this.webFallbackConfirmModal();
        }

        // 15. Bottom Share Sheet (Official 5-Platform Share + SoundIsle CF Worker Web Player Share)
        if (this.shareSheetOpen && this.shareSongTarget) {
          ShareSongSheet({
            song: this.shareSongTarget,
            coverUrl: this.shareSongCover,
            shareDomain: 'symusic.531741.xyz',
            generating: this.shareGenerating,
            navIndicatorHeight: this.navIndicatorHeight,
            onClose: () => {
              if (!this.shareGenerating) {
                this.shareSheetOpen = false;
              }
            },
            onShareOfficial: (copyOnly: boolean) => {
              this.executeOfficialShare(copyOnly);
            },
            onShareSoundIsle: (copyOnly: boolean) => {
              this.executeSoundIsleWebShare(copyOnly);
            }
          });
        }
      }
      .width('100%')
      .height('100%')
      .constraintSize({ maxWidth: 620 })
      .onAreaChange((_, area) => {
        const width = parseFloat(area.width.toString());
        const height = parseFloat(area.height.toString());
        if (Number.isFinite(width) && width > 180) {
          this.syncDockMetrics(width, height);
        }
      });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.t().bg);
  }
}
