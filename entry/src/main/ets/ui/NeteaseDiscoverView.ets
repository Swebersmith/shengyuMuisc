import { curves } from '@kit.ArkUI';
import {
  DEFAULT_QQ_TAG_GROUPS,
  formatPlayCount,
  NeteaseChartItem,
  NeteaseChartTrackPreview,
  NeteasePlaylistSummary,
  NeteaseStyleGroup,
  QqTagGroup,
  QqTagItem,
  resizeNeteaseCover
} from '../music/Songs';
import { getAppTheme, ThemePalette } from './AppTheme';
import { RADIUS_CARD, RADIUS_COVER, RADIUS_PILL } from './HdsModifiers';

const PRIMARY_BAR_HEIGHT = 52;
const SUB_TAB_HEIGHT = 40;

const HOT_WY_STYLE_TAGS: string[] = [
  '全部', '华语', '流行', '民谣', '摇滚', '电子', '说唱', '轻音乐', '爵士', 'R&B/Soul', '古风', '治愈', 'ACG', '欧美', '日语', '粤语', '影视原声'
];

const HOT_QQ_TAGS: QqTagItem[] = [
  { id: 10000000, name: '全部' },
  { id: 165, name: '国语' },
  { id: 6, name: '流行' },
  { id: 28, name: '民谣' },
  { id: 11, name: '摇滚' },
  { id: 15, name: '轻音乐' },
  { id: 24, name: '电子' },
  { id: 39, name: 'ACG' },
  { id: 136, name: '经典' },
  { id: 116, name: '治愈' },
  { id: 52, name: '伤感' },
  { id: 166, name: '粤语' },
  { id: 167, name: '英语' },
  { id: 169, name: '日语' },
  { id: 168, name: '韩语' }
];

const FEATURED_CHART_COLORS: Array<[string, string]> = [
  ['#E9A84C', '#9E5D1A'],
  ['#D68C45', '#7D421C'],
  ['#4A4E9C', '#242559'],
  ['#2A7F78', '#144442'],
  ['#8A457E', '#471F45'],
  ['#3B6EA5', '#1B385C'],
  ['#B85450', '#5E2424'],
  ['#36825A', '#18402C']
];

@Component
struct StyleTagChip {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop label: string = '';
  @Prop selected: boolean = false;
  @Prop compact: boolean = false;
  @Prop accentColor: string = '#A9EFAD';
  onTap: () => void = () => {};

  build() {
    Row() {
      Text(this.label)
        .fontSize(this.compact ? 12 : 13)
        .fontWeight(this.selected ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.selected ? getAppTheme(this.isDark).onAccent : getAppTheme(this.isDark).text);
    }
    .height(this.compact ? 28 : 34)
    .padding({ left: this.compact ? 11 : 14, right: this.compact ? 11 : 14 })
    .borderRadius(RADIUS_PILL)
    .backgroundColor(this.selected
      ? this.accentColor
      : (this.compact ? getAppTheme(this.isDark).surfaceAlt : getAppTheme(this.isDark).surface))
    .animation({ duration: 150, curve: Curve.EaseOut })
    .onClick(() => this.onTap());
  }
}

@Component
export struct NeteaseDiscoverView {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop statusBarHeight: number = 36;
  @Prop bottomReserve: number = 96;

  // Dual-tier navigation: platform (0 = 网易云, 1 = QQ音乐) × subTab (0 = 榜单, 1 = 歌单)
  @Prop platform: number = 0;
  @Prop subTab: number = 0;

  // NetEase Charts & Playlists
  @Prop charts: NeteaseChartItem[] = [];
  @Prop chartsLoading: boolean = false;
  @Prop styleGroups: NeteaseStyleGroup[] = [];
  @Prop selectedStyle: string = '全部';
  @Prop wySortMode: string = 'hot'; // 'hot' | 'new' | 'hq'
  @Prop squarePlaylists: NeteasePlaylistSummary[] = [];
  @Prop squareLoading: boolean = false;
  @Prop squareHasMore: boolean = false;
  @Prop hqPlaylists: NeteasePlaylistSummary[] = [];
  @Prop hqLoading: boolean = false;
  @Prop hqHasMore: boolean = false;

  // QQ Music Charts & Filtered Playlists
  @Prop qqCharts: NeteaseChartItem[] = [];
  @Prop qqChartsLoading: boolean = false;
  @Prop qqTagGroups: QqTagGroup[] = DEFAULT_QQ_TAG_GROUPS;
  @Prop qqSelectedTagId: number = 10000000;
  @Prop qqSelectedTagName: string = '全部';
  @Prop qqSortId: number = 5; // 5 = 最热, 2 = 最新
  @Prop qqPlaylists: NeteasePlaylistSummary[] = [];
  @Prop qqPlaylistsLoading: boolean = false;
  @Prop qqPlaylistsHasMore: boolean = false;

  @Prop loadingPlaylistId: string = '';
  @Prop hiddenPlaylistId: string = '';
  @Prop hiddenPlaylistOpacity: number = 0;

  @State private catDrawerOpen: boolean = false;
  @State private headerBlur: number = 0;

  private scroller: Scroller = new Scroller();

  onClose: () => void = () => {};
  onPlatformChange: (platform: number) => void = () => {};
  onSubTabChange: (subTab: number) => void = () => {};
  onSelectWyStyle: (style: string) => void = () => {};
  onToggleWySort: (mode: string) => void = () => {};
  onLoadMoreWy: () => void = () => {};
  onSelectQqTag: (tagId: number, tagName: string) => void = () => {};
  onToggleQqSort: (sortId: number) => void = () => {};
  onLoadMoreQq: () => void = () => {};
  onOpenPlaylist: (id: string, name: string, coverUrl: string, event?: ClickEvent) => void = () => {};

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  private topSafeHeight(): number {
    return this.statusBarHeight + PRIMARY_BAR_HEIGHT + SUB_TAB_HEIGHT;
  }

  private activeAccent(): string {
    return this.platform === 1 ? this.t().qqAccent : this.t().accent;
  }

  private officialWyCharts(): NeteaseChartItem[] {
    return this.charts.filter((item) => item.tracks.length > 0);
  }

  private featuredWyCharts(): NeteaseChartItem[] {
    return this.charts.filter((item) => item.tracks.length === 0).slice(0, 10);
  }

  private moreWyCharts(): NeteaseChartItem[] {
    return this.charts.filter((item) => item.tracks.length === 0);
  }

  private qqOfficialTopCharts(): NeteaseChartItem[] {
    return this.qqCharts.filter((item) => item.tracks.length > 0).slice(0, 8);
  }

  private qqMoreCharts(): NeteaseChartItem[] {
    const topIds = new Set<string>(this.qqOfficialTopCharts().map((item) => item.id));
    return this.qqCharts.filter((item) => !topIds.has(item.id));
  }

  private activeWyPlaylists(): NeteasePlaylistSummary[] {
    return this.wySortMode === 'hq' ? this.hqPlaylists : this.squarePlaylists;
  }

  private activeWyLoading(): boolean {
    return this.wySortMode === 'hq' ? this.hqLoading : this.squareLoading;
  }

  private activeWyHasMore(): boolean {
    return this.wySortMode === 'hq' ? this.hqHasMore : this.squareHasMore;
  }

  private chunkSummaries(items: NeteasePlaylistSummary[], cols: number): NeteasePlaylistSummary[][] {
    const rows: NeteasePlaylistSummary[][] = [];
    for (let i = 0; i < items.length; i += cols) {
      rows.push(items.slice(i, i + cols));
    }
    return rows;
  }

  private chunkCharts(items: NeteaseChartItem[], cols: number): NeteaseChartItem[][] {
    const rows: NeteaseChartItem[][] = [];
    for (let i = 0; i < items.length; i += cols) {
      rows.push(items.slice(i, i + cols));
    }
    return rows;
  }

  @Builder
  platformPill(label: string, index: number) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontWeight(this.platform === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.platform === index ? this.t().onAccent : this.t().textSecondary)
        .maxLines(1);
    }
    .height(32)
    .padding({ left: 18, right: 18 })
    .borderRadius(16)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.platform === index ? (index === 1 ? this.t().qqAccent : this.t().accent) : 'transparent')
    .onClick(() => {
      if (this.platform === index) {
        return;
      }
      this.catDrawerOpen = false;
      this.headerBlur = 0;
      this.onPlatformChange(index);
      this.scroller.scrollEdge(Edge.Top);
    });
  }

  @Builder
  subTabItem(label: string, index: number) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(this.subTab === index ? 16 : 14)
        .fontWeight(this.subTab === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.subTab === index ? this.t().text : this.t().muted);
      Row()
        .width(this.subTab === index ? 22 : 0)
        .height(3)
        .borderRadius(1.5)
        .backgroundColor(this.activeAccent())
        .animation({ duration: 160, curve: Curve.EaseOut });
    }
    .height(SUB_TAB_HEIGHT)
    .padding({ left: 16, right: 16 })
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      if (this.subTab === index) {
        return;
      }
      if (index === 0) {
        this.catDrawerOpen = false;
      }
      this.headerBlur = 0;
      this.onSubTabChange(index);
      this.scroller.scrollEdge(Edge.Top);
    });
  }

  @Builder
  topBar() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height(this.topSafeHeight() + 22)
        .linearGradient({
          angle: 180,
          colors: [[this.t().headerGrad0, 0], [this.t().headerGrad1, 0.52], [this.t().headerGrad2, 0.82], [this.t().headerGrad3, 1]]
        })
        .opacity(Math.max(0.72, this.headerBlur))
        .hitTestBehavior(HitTestMode.None);

      Column() {
        Stack({ alignContent: Alignment.Center }) {
          Row() {
            Row() {
              SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(20).fontColor([this.t().text]);
            }
            .width(38)
            .height(38)
            .borderRadius(19)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.t().headerBtnBg)
            .accessibilityText('返回')
            .onClick(() => this.onClose());

            Blank();

            if (this.subTab === 1) {
              Row() {
                SymbolGlyph($r('sys.symbol.square_grid_2x2'))
                  .fontSize(18)
                  .fontColor([this.catDrawerOpen ? this.t().onAccent : this.t().text]);
              }
              .width(38)
              .height(38)
              .borderRadius(19)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(this.catDrawerOpen ? this.activeAccent() : this.t().headerBtnBg)
              .accessibilityText(this.platform === 1 ? 'QQ音乐全部分类筛选' : '网易云全部分类筛选')
              .onClick(() => {
                const currentY = this.scroller.currentOffset().yOffset;
                const scrolledFar = Number.isFinite(currentY) && currentY > 60;
                const shouldOpen = !this.catDrawerOpen || scrolledFar;
                this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.8) }, () => {
                  this.catDrawerOpen = shouldOpen;
                  if (shouldOpen) {
                    this.headerBlur = 0;
                  }
                });
                if (shouldOpen) {
                  this.scroller.scrollTo({
                    xOffset: 0,
                    yOffset: 0,
                    animation: { duration: 280, curve: Curve.EaseOut }
                  });
                }
              });
            } else {
              Blank().width(38).height(38);
            }
          }
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center);

          Row({ space: 3 }) {
            this.platformPill('网易云', 0);
            this.platformPill('QQ音乐', 1);
          }
          .padding(3)
          .borderRadius(19)
          .backgroundColor(this.t().headerPillBg);
        }
        .width('100%')
        .height(PRIMARY_BAR_HEIGHT);

        Row({ space: 18 }) {
          this.subTabItem('榜单', 0);
          this.subTabItem('歌单', 1);
        }
        .width('100%')
        .height(SUB_TAB_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center);
      }
      .width('100%')
      .margin({ top: this.statusBarHeight });
    }
    .width('100%')
    .height(this.topSafeHeight() + 22)
    .hitTestBehavior(HitTestMode.Transparent);
  }

  @Builder
  neteaseChartsContent() {
    Column({ space: 18 }) {
      if (this.chartsLoading && this.charts.length === 0) {
        Column({ space: 12 }) {
          LoadingProgress().width(36).height(36).color(this.t().accent);
          Text('网易云官方榜单加载中…').fontSize(13).fontColor(this.t().muted);
        }.width('100%').padding({ top: 90, bottom: 90 }).justifyContent(FlexAlign.Center);
      } else {
        if (this.featuredWyCharts().length > 0) {
          Column({ space: 12 }) {
            Text('榜单推荐').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text).padding({ left: 20, right: 20 });
            List({ space: 11 }) {
              ForEach(this.featuredWyCharts(), (chart: NeteaseChartItem, idx: number) => {
                ListItem() {
                  Stack({ alignContent: Alignment.Center }) {
                    Column()
                      .width(114)
                      .height(114)
                      .linearGradient({
                        angle: 145,
                        colors: [
                          [FEATURED_CHART_COLORS[idx % FEATURED_CHART_COLORS.length][0], 0],
                          [FEATURED_CHART_COLORS[idx % FEATURED_CHART_COLORS.length][1], 1]
                        ]
                      });
                    if (chart.coverUrl) {
                      Image(chart.coverUrl)
                        .width(114)
                        .height(114)
                        .objectFit(ImageFit.Cover)
                        .opacity(0.45)
                        .accessibilityLevel('no');
                    }
                    Column()
                      .width(114)
                      .height(114)
                      .linearGradient({ angle: 180, colors: [['#26000000', 0], ['#88000000', 1]] });
                    Text(chart.name.replace(/^网易云/, ''))
                      .fontSize(15)
                      .fontWeight(FontWeight.Bold)
                      .fontColor('#FFFFFF')
                      .textAlign(TextAlign.Center)
                      .maxLines(2)
                      .padding({ left: 10, right: 10 })
                      .textShadow({ radius: 10, color: '#80000000', offsetY: 2 });
                    Row() {
                      SymbolGlyph($r('sys.symbol.play_fill')).fontSize(12).fontColor(['#FFFFFF']);
                    }
                    .width(24)
                    .height(24)
                    .borderRadius(12)
                    .justifyContent(FlexAlign.Center)
                    .backgroundColor('#55000000')
                    .position({ x: 82, y: 82 });
                  }
                  .width(114)
                  .height(114)
                  .borderRadius(RADIUS_COVER)
                  .clip(true)
                  .opacity(this.hiddenPlaylistId === chart.id ? this.hiddenPlaylistOpacity : 1)
                  .onClick((event: ClickEvent) => this.onOpenPlaylist(chart.id, chart.name, chart.coverUrl, event));
                }
              }, (chart: NeteaseChartItem) => 'feat_chart:' + chart.id);
            }
            .listDirection(Axis.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
            .height(116)
            .contentStartOffset(20)
            .contentEndOffset(20);
          }.width('100%').alignItems(HorizontalAlign.Start);
        }

        if (this.officialWyCharts().length > 0) {
          Column({ space: 12 }) {
            Row({ space: 8 }) {
              Row() {
                SymbolGlyph($r('sys.symbol.flame_fill')).fontSize(13).fontColor([this.t().onAccent]);
              }.width(22).height(22).borderRadius(11).justifyContent(FlexAlign.Center).backgroundColor(this.t().accent);
              Text('网易云官方榜').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text);
              Text('· ' + this.officialWyCharts().length + ' 榜').fontSize(13).fontColor(this.t().muted);
            }.width('100%');

            ForEach(this.officialWyCharts(), (chart: NeteaseChartItem) => {
              this.officialChartCard(chart, this.t().accent);
            }, (chart: NeteaseChartItem) => 'off_wy:' + chart.id + ':' + (this.loadingPlaylistId === chart.id ? '1' : '0'));
          }.width('100%').padding({ left: 20, right: 20 });
        }

        if (this.moreWyCharts().length > 0) {
          Column({ space: 12 }) {
            Row() {
              Text('更多曲风与全球榜').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text);
              Blank();
              Text('共 ' + this.charts.length + ' 个榜单').fontSize(12).fontColor(this.t().muted);
            }.width('100%');

            this.chartGrid3Col(this.moreWyCharts(), 'wy_grid');
          }.width('100%').padding({ left: 20, right: 20 });
        }
      }
    }.width('100%');
  }

  @Builder
  qqChartsContent() {
    Column({ space: 18 }) {
      if (this.qqChartsLoading && this.qqCharts.length === 0) {
        Column({ space: 12 }) {
          LoadingProgress().width(36).height(36).color(this.t().qqAccent);
          Text('QQ 音乐官方榜单加载中…').fontSize(13).fontColor(this.t().muted);
        }.width('100%').padding({ top: 90, bottom: 90 }).justifyContent(FlexAlign.Center);
      } else {
        if (this.qqOfficialTopCharts().length > 0) {
          Column({ space: 12 }) {
            Row({ space: 8 }) {
              Row() {
                SymbolGlyph($r('sys.symbol.flame_fill')).fontSize(13).fontColor([this.t().onAccent]);
              }.width(22).height(22).borderRadius(11).justifyContent(FlexAlign.Center).backgroundColor(this.t().qqAccent);
              Text('QQ 音乐巅峰榜').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text);
              Text('· 共 ' + this.qqCharts.length + ' 榜').fontSize(13).fontColor(this.t().muted);
            }.width('100%');

            ForEach(this.qqOfficialTopCharts(), (chart: NeteaseChartItem) => {
              this.officialChartCard(chart, this.t().qqAccent);
            }, (chart: NeteaseChartItem) => 'off_qq:' + chart.id + ':' + (this.loadingPlaylistId === chart.id ? '1' : '0'));
          }.width('100%').padding({ left: 20, right: 20 });
        }

        if (this.qqMoreCharts().length > 0) {
          Column({ space: 12 }) {
            Row() {
              Text('地区与特色榜').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.t().text);
              Blank();
              Text(this.qqMoreCharts().length + ' 榜').fontSize(12).fontColor(this.t().muted);
            }.width('100%');

            this.chartGrid3Col(this.qqMoreCharts(), 'qq_grid');
          }.width('100%').padding({ left: 20, right: 20 });
        }
      }
    }.width('100%');
  }

  @Builder
  officialChartCard(chart: NeteaseChartItem, accent: string) {
    Column({ space: 10 }) {
      Row() {
        Text(chart.name).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.t().text);
        Blank();
        if (this.loadingPlaylistId === chart.id) {
          LoadingProgress().width(16).height(16).color(accent);
        } else {
          Text(chart.updateFrequency).fontSize(11).fontColor(this.t().muted);
        }
      }.width('100%');

      Row({ space: 13 }) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(82)
            .height(82)
            .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
          if (chart.coverUrl) {
            Image(chart.coverUrl)
              .width(82)
              .height(82)
              .objectFit(ImageFit.Cover)
              .accessibilityLevel('no');
          }
          Row() {
            SymbolGlyph($r('sys.symbol.play_fill')).fontSize(16).fontColor(['#FFFFFF']);
          }
          .width(30)
          .height(30)
          .borderRadius(15)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#66000000');
        }
        .width(82)
        .height(82)
        .borderRadius(RADIUS_COVER)
        .clip(true);

        Column({ space: 7 }) {
          ForEach(chart.tracks.slice(0, 3), (track: NeteaseChartTrackPreview, rank: number) => {
            Row({ space: 7 }) {
              Text(String(rank + 1))
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(rank === 0 ? accent : (rank === 1 ? this.t().textSecondary : this.t().muted))
                .width(14);
              Text(track.title + (track.artist ? ' - ' + track.artist : ''))
                .fontSize(13)
                .fontColor(this.t().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
            }.width('100%');
          }, (track: NeteaseChartTrackPreview, rank: number) => chart.id + ':' + rank + ':' + track.title);
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }.width('100%').alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .padding(14)
    .borderRadius(RADIUS_CARD)
    .backgroundColor(this.t().surface)
    .opacity(this.hiddenPlaylistId === chart.id ? this.hiddenPlaylistOpacity : 1)
    .onClick((event: ClickEvent) => this.onOpenPlaylist(chart.id, chart.name, chart.coverUrl, event));
  }

  @Builder
  chartGrid3Col(items: NeteaseChartItem[], keyPrefix: string) {
    ForEach(this.chunkCharts(items, 3), (row: NeteaseChartItem[], rowIdx: number) => {
      Row({ space: 10 }) {
        ForEach(row, (chart: NeteaseChartItem) => {
          Column({ space: 6 }) {
            Stack({ alignContent: Alignment.BottomStart }) {
              Column()
                .width('100%')
                .height('100%')
                .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
              if (chart.coverUrl) {
                Image(chart.coverUrl)
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Cover)
                  .accessibilityLevel('no');
              }
              Text(chart.updateFrequency)
                .fontSize(9)
                .fontColor('#F0FFFFFF')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
                .backgroundColor('#8C0D1411')
                .margin({ left: 6, bottom: 6 });
            }
            .width('100%')
            .aspectRatio(1)
            .borderRadius(RADIUS_COVER)
            .clip(true);

            Text(chart.name)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().text)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%');
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .opacity(this.hiddenPlaylistId === chart.id ? this.hiddenPlaylistOpacity : 1)
          .onClick((event: ClickEvent) => this.onOpenPlaylist(chart.id, chart.name, chart.coverUrl, event));
        }, (chart: NeteaseChartItem) => keyPrefix + ':' + chart.id);

        if (row.length < 3) {
          Blank().layoutWeight(3 - row.length);
        }
      }.width('100%').alignItems(VerticalAlign.Top);
    }, (_row: NeteaseChartItem[], rowIdx: number) => keyPrefix + '_row:' + rowIdx);
  }

  @Builder
  wyPlaylistFilterBar() {
    Column({ space: 10 }) {
      List({ space: 8 }) {
        ForEach(HOT_WY_STYLE_TAGS, (tag: string) => {
          ListItem() {
            StyleTagChip({
              label: tag,
              selected: this.selectedStyle === tag,
              compact: false,
              accentColor: this.t().accent,
              onTap: () => {
                this.catDrawerOpen = false;
                this.onSelectWyStyle(tag);
              }
            });
          }
        }, (tag: string) => 'wy_hot:' + tag);
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .height(36)
      .contentStartOffset(20)
      .contentEndOffset(20);

      if (this.catDrawerOpen) {
        Column({ space: 12 }) {
          Row() {
            Text('网易云歌单全部分类').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Blank();
            Text('收起').fontSize(12).fontColor(this.t().accent).onClick(() => {
              this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.8) }, () => {
                this.catDrawerOpen = false;
              });
            });
          }.width('100%');

          ForEach(this.styleGroups, (group: NeteaseStyleGroup) => {
            Column({ space: 8 }) {
              Text(group.name).fontSize(12).fontWeight(FontWeight.Bold).fontColor(this.t().accent).width('100%');
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(group.tags.slice(0, 18), (tag: string) => {
                  Row() {
                    StyleTagChip({
                      label: tag,
                      selected: this.selectedStyle === tag,
                      compact: true,
                      accentColor: this.t().accent,
                      onTap: () => {
                        this.catDrawerOpen = false;
                        this.onSelectWyStyle(tag);
                      }
                    });
                  }.margin({ right: 8, bottom: 8 });
                }, (tag: string) => 'wy_grp:' + group.id + ':' + tag);
              }.width('100%');
            }.width('100%').alignItems(HorizontalAlign.Start);
          }, (group: NeteaseStyleGroup) => 'wy_sgrp:' + group.id);
        }
        .width('100%')
        .padding(16)
        .margin({ left: 20, right: 20 })
        .borderRadius(RADIUS_CARD)
        .backgroundColor(this.t().surface)
        .transition(
          TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -12 }))
            .animation({ curve: curves.springMotion(0.36, 0.8) })
        );
      }

      Row({ space: 8 }) {
        Text('当前分类：' + this.selectedStyle).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().text);
        if (this.activeWyLoading()) {
          LoadingProgress().width(16).height(16).color(this.t().accent);
        }
        Blank();
        Row({ space: 4 }) {
          this.sortPill('最热', this.wySortMode === 'hot', this.t().accent, () => this.onToggleWySort('hot'));
          this.sortPill('最新', this.wySortMode === 'new', this.t().accent, () => this.onToggleWySort('new'));
          this.sortPill('精品', this.wySortMode === 'hq', this.t().accent, () => this.onToggleWySort('hq'));
        }.padding(3).borderRadius(15).backgroundColor(this.t().surface);
      }.width('100%').padding({ left: 20, right: 20 });
    }.width('100%');
  }

  @Builder
  qqPlaylistFilterBar() {
    Column({ space: 10 }) {
      List({ space: 8 }) {
        ForEach(HOT_QQ_TAGS, (tag: QqTagItem) => {
          ListItem() {
            StyleTagChip({
              label: tag.name,
              selected: this.qqSelectedTagId === tag.id,
              compact: false,
              accentColor: this.t().qqAccent,
              onTap: () => {
                this.catDrawerOpen = false;
                this.onSelectQqTag(tag.id, tag.name);
              }
            });
          }
        }, (tag: QqTagItem) => 'qq_hot:' + tag.id);
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .height(36)
      .contentStartOffset(20)
      .contentEndOffset(20);

      if (this.catDrawerOpen) {
        Column({ space: 12 }) {
          Row() {
            Text('QQ 音乐歌单全部分类').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Blank();
            Text('全部歌单')
              .fontSize(12)
              .fontColor(this.qqSelectedTagId === 10000000 ? this.t().qqAccent : this.t().muted)
              .margin({ right: 12 })
              .onClick(() => {
                this.catDrawerOpen = false;
                this.onSelectQqTag(10000000, '全部');
              });
            Text('收起').fontSize(12).fontColor(this.t().qqAccent).onClick(() => {
              this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.8) }, () => {
                this.catDrawerOpen = false;
              });
            });
          }.width('100%');

          ForEach(this.qqTagGroups, (group: QqTagGroup) => {
            Column({ space: 8 }) {
              Text(group.name).fontSize(12).fontWeight(FontWeight.Bold).fontColor(this.t().qqAccent).width('100%');
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(group.items.slice(0, 18), (item: QqTagItem) => {
                  Row() {
                    StyleTagChip({
                      label: item.name,
                      selected: this.qqSelectedTagId === item.id,
                      compact: true,
                      accentColor: this.t().qqAccent,
                      onTap: () => {
                        this.catDrawerOpen = false;
                        this.onSelectQqTag(item.id, item.name);
                      }
                    });
                  }.margin({ right: 8, bottom: 8 });
                }, (item: QqTagItem) => 'qq_t:' + group.name + ':' + item.id);
              }.width('100%');
            }.width('100%').alignItems(HorizontalAlign.Start);
          }, (group: QqTagGroup) => 'qq_tgrp:' + group.name);
        }
        .width('100%')
        .padding(16)
        .margin({ left: 20, right: 20 })
        .borderRadius(RADIUS_CARD)
        .backgroundColor(this.t().surface)
        .transition(
          TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -12 }))
            .animation({ curve: curves.springMotion(0.36, 0.8) })
        );
      }

      Row({ space: 8 }) {
        Text('当前分类：' + this.qqSelectedTagName).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().text);
        if (this.qqPlaylistsLoading) {
          LoadingProgress().width(16).height(16).color(this.t().qqAccent);
        }
        Blank();
        Row({ space: 4 }) {
          this.sortPill('最热', this.qqSortId === 5, this.t().qqAccent, () => this.onToggleQqSort(5));
          this.sortPill('最新', this.qqSortId === 2, this.t().qqAccent, () => this.onToggleQqSort(2));
        }.padding(3).borderRadius(15).backgroundColor(this.t().surface);
      }.width('100%').padding({ left: 20, right: 20 });
    }.width('100%');
  }

  @Builder
  sortPill(label: string, selected: boolean, accent: string, onTap: () => void) {
    Text(label)
      .fontSize(12)
      .fontWeight(selected ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(selected ? this.t().onAccent : this.t().muted)
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .backgroundColor(selected ? accent : 'transparent')
      .onClick(() => onTap());
  }

  @Builder
  playlistGridView(
    items: NeteasePlaylistSummary[],
    loading: boolean,
    hasMore: boolean,
    accent: string,
    platformName: string,
    onLoadMore: () => void
  ) {
    Column({ space: 14 }) {
      if (loading && items.length === 0) {
        Column({ space: 12 }) {
          LoadingProgress().width(34).height(34).color(accent);
          Text(platformName + '歌单加载中…').fontSize(13).fontColor(this.t().muted);
        }.width('100%').padding({ top: 70, bottom: 70 }).justifyContent(FlexAlign.Center);
      } else if (items.length === 0) {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(30).fontColor([this.t().muted]);
          Text('当前分类暂无歌单，试试点右上角切换其他分类').fontSize(13).fontColor(this.t().muted);
        }.width('100%').padding({ top: 70, bottom: 70 }).justifyContent(FlexAlign.Center);
      } else {
        ForEach(
          this.chunkSummaries(items, 2),
          (pair: NeteasePlaylistSummary[], idx: number) => {
            Row({ space: 13 }) {
              ForEach(pair, (pl: NeteasePlaylistSummary) => {
                Column({ space: 6 }) {
                  Stack({ alignContent: Alignment.TopEnd }) {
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
                    if (pl.playCount > 0) {
                      Row({ space: 3 }) {
                        SymbolGlyph($r('sys.symbol.play_fill')).fontSize(9).fontColor(['#FFFFFF']);
                        Text(formatPlayCount(pl.playCount)).fontSize(10).fontWeight(FontWeight.Medium).fontColor('#FFFFFF');
                      }
                      .padding({ left: 7, right: 8, top: 3, bottom: 3 })
                      .borderRadius(10)
                      .backgroundColor('#880D1411')
                      .margin({ top: 8, right: 8 });
                    }
                    if (this.loadingPlaylistId === pl.id) {
                      Row() {
                        LoadingProgress().width(24).height(24).color(accent);
                      }
                      .width('100%')
                      .height('100%')
                      .justifyContent(FlexAlign.Center)
                      .backgroundColor('#66000000');
                    }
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
                  Text((pl.trackCount > 0 ? pl.trackCount + ' 首 · ' : '') + pl.creator)
                    .fontSize(11)
                    .fontColor(this.t().muted)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%');
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                .opacity(this.hiddenPlaylistId === pl.id ? this.hiddenPlaylistOpacity : 1)
                .onClick((event: ClickEvent) => this.onOpenPlaylist(pl.id, pl.name, pl.coverUrl, event));
              }, (pl: NeteasePlaylistSummary) => 'pl_card:' + pl.id + ':' + (this.loadingPlaylistId === pl.id ? '1' : '0'));

              if (pair.length < 2) {
                Blank().layoutWeight(1);
              }
            }.width('100%').alignItems(VerticalAlign.Top);
          },
          (pair: NeteasePlaylistSummary[], idx: number) => 'pl_row:' + this.platform + ':' + idx + ':' + pair.map((p) => p.id).join('_')
        );

        if (hasMore) {
          Row() {
            if (loading) {
              LoadingProgress().width(26).height(26).color(accent);
            } else {
              Row({ space: 6 }) {
                Text('加载更多歌单').fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().text);
                SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(13).fontColor([accent]);
              }
              .height(38)
              .padding({ left: 20, right: 20 })
              .borderRadius(19)
              .backgroundColor(this.t().surface)
              .onClick(() => onLoadMore());
            }
          }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 6 });
        }
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20 })
    .opacity(loading && items.length > 0 ? 0.52 : 1)
    .animation({ duration: 150, curve: Curve.EaseOut });
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 165,
          colors: this.platform === 1
            ? [[this.t().bgGradTopQq, 0], [this.t().bgGradMid, 0.28], [this.t().bgGradBottom, 1]]
            : [[this.t().bgGradTop, 0], [this.t().bgGradMid, 0.28], [this.t().bgGradBottom, 1]]
        });

      Scroll(this.scroller) {
        Column({ space: 16 }) {
          Blank().height(this.topSafeHeight() + 6);

          if (this.subTab === 0) {
            if (this.platform === 0) {
              this.neteaseChartsContent();
            } else {
              this.qqChartsContent();
            }
          } else {
            if (this.platform === 0) {
              this.wyPlaylistFilterBar();
              this.playlistGridView(
                this.activeWyPlaylists(),
                this.activeWyLoading(),
                this.activeWyHasMore(),
                this.t().accent,
                '网易云',
                () => this.onLoadMoreWy()
              );
            } else {
              this.qqPlaylistFilterBar();
              this.playlistGridView(
                this.qqPlaylists,
                this.qqPlaylistsLoading,
                this.qqPlaylistsHasMore,
                this.t().qqAccent,
                'QQ 音乐',
                () => this.onLoadMoreQq()
              );
            }
          }
        }
        .width('100%')
        .constraintSize({ minHeight: '100%' })
        .padding({ bottom: this.bottomReserve + 24 })
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .height('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .linearGradientBlur(44, {
        direction: GradientDirection.Bottom,
        fractionStops: [[1, 0], [0.94, 0.08], [0.58, 0.14], [0.20, 0.19], [0, 0.24], [0, 1]]
      })
      .onDidScroll(() => {
        this.headerBlur = Math.min(1, Math.max(0, this.scroller.currentOffset().yOffset) / 48);
      });

      this.topBar();
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.t().bg)
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: 32 }))
          .animation({ curve: curves.springMotion(0.32, 0.88) }),
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: 24 }))
          .animation({ duration: 110, curve: Curve.EaseIn })
      )
    );
  }
}
