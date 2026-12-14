import { curves } from '@kit.ArkUI';
import {
  durationLabel,
  NeteaseAlbumDetail,
  NeteaseArtistDetail,
  resizeNeteaseCover,
  Song,
  songKey
} from '../music/Songs';
import { RADIUS_CARD, RADIUS_COVER, RADIUS_ROW_COVER } from './HdsModifiers';

const BG = '#0E1411';
const SURFACE = '#17211C';
const SURFACE_ALT = '#212E28';
const TEXT = '#F3F7F4';
const MUTED = '#9FB0A6';
const MINT = '#A9EFAD';
const QQ_ACCENT = '#9EE8E5';
const DARK = '#0E1F15';
const HEADER_HEIGHT = 54;

function formatReleaseDate(ms: number): string {
  if (!ms || ms <= 0) {
    return '';
  }
  const d = new Date(ms);
  const y = d.getFullYear();
  const m = (d.getMonth() + 1).toString().padStart(2, '0');
  const day = d.getDate().toString().padStart(2, '0');
  return y + '-' + m + '-' + day;
}

@Component
export struct OfficialEntityView {
  @Prop kind: string = 'artist'; // 'artist' | 'album'
  @Prop entityName: string = '';
  @Prop initialTab: number = 0; // 0 = 网易云, 1 = QQ音乐

  // NetEase Official API data
  @Prop neteaseLoading: boolean = false;
  @Prop neteaseError: string = '';
  @Prop neteaseArtist?: NeteaseArtistDetail = undefined;
  @Prop neteaseAlbum?: NeteaseAlbumDetail = undefined;
  @Prop neteaseUrl: string = '';

  // QQ Music Official API data
  @Prop qqLoading: boolean = false;
  @Prop qqError: string = '';
  @Prop qqArtist?: NeteaseArtistDetail = undefined;
  @Prop qqAlbum?: NeteaseAlbumDetail = undefined;
  @Prop qqUrl: string = '';

  @Prop currentSongKey: string = '';
  @Prop favKeys: string[] = [];
  @Prop statusBarHeight: number = 42;
  @Prop bottomReserve: number = 112;

  @State private activeTab: number = 0; // 0 = 网易云, 1 = QQ音乐
  @State private bioExpanded: boolean = false;
  @State private scrollBlur: number = 0;

  private listScroller: Scroller = new Scroller();

  onClose: () => void = () => {};
  onTabChange: (tab: number) => void = () => {};
  onRetryPlatform: (tab: number) => void = () => {};
  onPlaySong: (song: Song, queue: Song[]) => void = () => {};
  onToggleFav: (song: Song) => void = () => {};
  onOpenSongDetail: (song: Song) => void = () => {};
  onOpenExternal: (targetUrl: string) => void = () => {};

  aboutToAppear(): void {
    this.activeTab = this.initialTab === 1 ? 1 : 0;
  }

  private topSafe(): number {
    return this.statusBarHeight + HEADER_HEIGHT;
  }

  private isQqTab(): boolean {
    return this.activeTab === 1;
  }

  private activePlatformLabel(): string {
    return this.isQqTab() ? 'QQ音乐' : '网易云';
  }

  private otherPlatformLabel(): string {
    return this.isQqTab() ? '网易云' : 'QQ音乐';
  }

  private activeAccent(): string {
    return this.isQqTab() ? QQ_ACCENT : MINT;
  }

  private activeLoading(): boolean {
    return this.isQqTab() ? this.qqLoading : this.neteaseLoading;
  }

  private activeError(): string {
    return this.isQqTab() ? this.qqError : this.neteaseError;
  }

  private currentArtistDetail(): NeteaseArtistDetail | undefined {
    return this.isQqTab() ? this.qqArtist : this.neteaseArtist;
  }

  private currentAlbumDetail(): NeteaseAlbumDetail | undefined {
    return this.isQqTab() ? this.qqAlbum : this.neteaseAlbum;
  }

  private isFav(song: Song): boolean {
    return this.favKeys.indexOf(songKey(song)) >= 0;
  }

  private heroCover(): string {
    if (this.kind === 'artist') {
      return this.currentArtistDetail()?.avatarUrl ?? '';
    }
    return this.currentAlbumDetail()?.coverUrl ?? '';
  }

  private entityBio(): string {
    if (this.kind === 'artist') {
      return this.currentArtistDetail()?.briefDesc ?? '';
    }
    return this.currentAlbumDetail()?.description ?? '';
  }

  private activeTracks(): Song[] {
    if (this.kind === 'artist') {
      return this.currentArtistDetail()?.hotSongs ?? [];
    }
    return this.currentAlbumDetail()?.songs ?? [];
  }

  private currentExternalUrl(): string {
    if (this.isQqTab()) {
      return this.qqUrl || this.neteaseUrl;
    }
    return this.neteaseUrl || this.qqUrl;
  }

  private switchTab(tab: number): void {
    const safeTab = tab === 1 ? 1 : 0;
    if (this.activeTab === safeTab) {
      return;
    }
    this.bioExpanded = false;
    this.scrollBlur = 0;
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.84) }, () => {
      this.activeTab = safeTab;
    });
    try {
      this.listScroller.scrollEdge(Edge.Top);
    } catch (_) {
      // Ignore if list not attached during loading state.
    }
    this.onTabChange(safeTab);
  }

  @Builder
  segmentPill(label: string, index: number) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.activeTab === index ? DARK : '#D6E2DB')
        .maxLines(1);
    }
    .height(32)
    .padding({ left: 18, right: 18 })
    .borderRadius(16)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.activeTab === index ? (index === 1 ? QQ_ACCENT : MINT) : 'transparent')
    .onClick(() => this.switchTab(index));
  }

  @Builder
  artistHeroSection() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(114)
          .height(114)
          .borderRadius(57)
          .linearGradient({
            angle: 135,
            colors: this.isQqTab() ? [['#1D5450', 0], ['#122625', 1]] : [['#2D5944', 0], ['#16281F', 1]]
          });
        SymbolGlyph($r('sys.symbol.person')).fontSize(42).fontColor([this.activeAccent()]);
        if (this.heroCover()) {
          Image(resizeNeteaseCover(this.heroCover(), 400))
            .width(114)
            .height(114)
            .borderRadius(57)
            .objectFit(ImageFit.Cover)
            .accessibilityLevel('no');
        }
      }
      .width(114)
      .height(114)
      .borderRadius(57)
      .border({ width: 1.5, color: '#38FFFFFF' })
      .shadow({ radius: 28, color: '#68000000', offsetY: 10 });

      Text(this.currentArtistDetail()?.name || this.entityName || '艺人主页')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT)
        .textAlign(TextAlign.Center)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis });

      Row({ space: 8 }) {
        Text(this.activePlatformLabel() + '官方')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(DARK)
          .padding({ left: 9, right: 9, top: 3, bottom: 3 })
          .borderRadius(11)
          .backgroundColor(this.activeAccent());

        if (this.currentArtistDetail() && this.currentArtistDetail()!.musicSize > 0) {
          Text(this.currentArtistDetail()!.musicSize + ' 首单曲')
            .fontSize(11)
            .fontColor('#DCE9E1')
            .padding({ left: 10, right: 10, top: 3, bottom: 3 })
            .borderRadius(11)
            .backgroundColor('#28FFFFFF');
        }
        if (this.currentArtistDetail() && this.currentArtistDetail()!.albumSize > 0) {
          Text(this.currentArtistDetail()!.albumSize + ' 张专辑')
            .fontSize(11)
            .fontColor('#DCE9E1')
            .padding({ left: 10, right: 10, top: 3, bottom: 3 })
            .borderRadius(11)
            .backgroundColor('#28FFFFFF');
        }
      }
      .justifyContent(FlexAlign.Center);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: this.topSafe() + 18, bottom: 4 });
  }

  @Builder
  albumHeroSection() {
    Row({ space: 16 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(134)
          .height(134)
          .borderRadius(RADIUS_COVER)
          .linearGradient({
            angle: 135,
            colors: this.isQqTab() ? [['#1D5450', 0], ['#122625', 1]] : [['#2D5944', 0], ['#16281F', 1]]
          });
        SymbolGlyph($r('sys.symbol.opticaldisc')).fontSize(44).fontColor([this.activeAccent()]);
        if (this.heroCover()) {
          Image(resizeNeteaseCover(this.heroCover(), 400))
            .width(134)
            .height(134)
            .borderRadius(RADIUS_COVER)
            .objectFit(ImageFit.Cover)
            .accessibilityLevel('no');
        }
      }
      .width(134)
      .height(134)
      .borderRadius(RADIUS_COVER)
      .border({ width: 1, color: '#26FFFFFF' })
      .shadow({ radius: 24, color: '#64000000', offsetY: 9 });

      Column({ space: 7 }) {
        Row({ space: 6 }) {
          Text('专辑')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(DARK)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(this.activeAccent());
          Text(this.activePlatformLabel() + '官方')
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor('#DCE9E1')
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor('#28FFFFFF');
        }

        Text(this.currentAlbumDetail()?.name || this.entityName || '专辑详情')
          .fontSize(21)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis });

        if (this.currentAlbumDetail()?.artist) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.person')).fontSize(12).fontColor([this.activeAccent()]);
            Text(this.currentAlbumDetail()!.artist)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#D4E2D9')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }.width('100%').alignItems(VerticalAlign.Center);
        }

        if (this.currentAlbumDetail() && (this.currentAlbumDetail()!.publishTime > 0 || this.currentAlbumDetail()!.company)) {
          Text(
            (this.currentAlbumDetail()!.publishTime > 0 ? formatReleaseDate(this.currentAlbumDetail()!.publishTime) : '') +
              (this.currentAlbumDetail()!.publishTime > 0 && this.currentAlbumDetail()!.company ? ' · ' : '') +
              (this.currentAlbumDetail()!.company || '')
          )
            .fontSize(11)
            .fontColor(MUTED)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: this.topSafe() + 16, bottom: 6 });
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // Ambient Full-Bleed Gaussian-Blurred Hero Backdrop (adapts smoothly to NetEase or QQ Music hero artwork!)
      Stack({ alignContent: Alignment.Top }) {
        Column().width('100%').height('100%').backgroundColor(BG);
        if (this.heroCover()) {
          Column() {
            Image(resizeNeteaseCover(this.heroCover(), 400))
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
              .scale({ x: 1.24, y: 1.24 })
              .blur(58)
              .opacity(0.52)
              .accessibilityLevel('no');
          }
          .width('100%')
          .height('58%')
          .clip(true);

          Column()
            .width('100%')
            .height('100%')
            .linearGradient({
              angle: 180,
              colors: [['#480E1411', 0], ['#720E1411', 0.22], ['#E60E1411', 0.42], [BG, 0.54], [BG, 1]]
            });
        } else {
          Column()
            .width('100%')
            .height('52%')
            .linearGradient({
              angle: 165,
              colors: this.isQqTab()
                ? [['#163332', 0], [BG, 1]]
                : [['#1A3428', 0], [BG, 1]]
            });
        }
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None);

      // Unified Native Content Area (powers BOTH 网易云 and QQ音乐 tabs!)
      if (this.activeLoading() && this.activeTracks().length === 0) {
        Column({ space: 12 }) {
          Blank().height(this.topSafe() + 115);
          LoadingProgress().width(36).height(36).color(this.activeAccent());
          Text('正在从' + this.activePlatformLabel() + '官方获取' + (this.kind === 'artist' ? '艺人主页与热门曲目…' : '专辑详情与完整曲目…'))
            .fontSize(13)
            .fontColor(MUTED);
        }.width('100%').height('100%');
      } else {
        List({ scroller: this.listScroller }) {
          // Editorial Hero + Bio + Play All Bar
          ListItem() {
            Column({ space: 14 }) {
              if (this.kind === 'artist') {
                this.artistHeroSection();
              } else {
                this.albumHeroSection();
              }

              // Expandable Bio / Description Card
              if (this.entityBio()) {
                Column({ space: 6 }) {
                  Row() {
                    Text(this.kind === 'artist' ? '艺人简介' : '专辑介绍')
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor('#DCE9E1');
                    Blank();
                    Text(this.bioExpanded ? '收起' : '展开全部')
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.activeAccent());
                  }.width('100%');

                  Text(this.entityBio())
                    .fontSize(12)
                    .fontColor('#C3D0C8')
                    .lineHeight(19)
                    .maxLines(this.bioExpanded ? 24 : 3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%');
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding(14)
                .borderRadius(RADIUS_CARD)
                .backgroundColor('#9917211C')
                .onClick(() => {
                  this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.84) }, () => {
                    this.bioExpanded = !this.bioExpanded;
                  });
                });
              }

              // Action Row: Play All + Track Count + Cross-Platform Switch
              if (this.activeTracks().length > 0) {
                Row({ space: 10 }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.play_fill')).fontSize(14).fontColor([DARK]);
                    Text(this.kind === 'artist' ? '播放热门' : '播放专辑')
                      .fontSize(13)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(DARK);
                  }
                  .height(38)
                  .padding({ left: 18, right: 20 })
                  .borderRadius(19)
                  .backgroundColor(this.activeAccent())
                  .onClick(() => {
                    const tracks = this.activeTracks();
                    if (tracks.length > 0) {
                      this.onPlaySong(tracks[0], tracks);
                    }
                  });

                  Text('共 ' + this.activeTracks().length + ' 首')
                    .fontSize(12)
                    .fontColor(MUTED);

                  Blank();

                  Row({ space: 4 }) {
                    Text('切换 ' + this.otherPlatformLabel()).fontSize(11).fontWeight(FontWeight.Medium).fontColor('#D4E2D9');
                    SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(10).fontColor([this.activeAccent()]);
                  }
                  .height(30)
                  .padding({ left: 11, right: 9 })
                  .borderRadius(15)
                  .backgroundColor(SURFACE_ALT)
                  .onClick(() => this.switchTab(this.isQqTab() ? 0 : 1));
                }
                .width('100%')
                .alignItems(VerticalAlign.Center);
              } else {
                Column({ space: 14 }) {
                  Text(this.activeError() || ('未在' + this.activePlatformLabel() + '官方曲库匹配到相关' + (this.kind === 'artist' ? '艺人' : '专辑') + '曲目。'))
                    .fontSize(13)
                    .fontColor(MUTED)
                    .lineHeight(20)
                    .textAlign(TextAlign.Center);
                  Row({ space: 10 }) {
                    Row() {
                      Text('切换至 ' + this.otherPlatformLabel())
                        .fontSize(13)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(DARK);
                    }
                    .height(38)
                    .padding({ left: 18, right: 18 })
                    .borderRadius(19)
                    .backgroundColor(this.isQqTab() ? MINT : QQ_ACCENT)
                    .onClick(() => this.switchTab(this.isQqTab() ? 0 : 1));

                    Row() {
                      Text('重试').fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT);
                    }
                    .height(38)
                    .padding({ left: 18, right: 18 })
                    .borderRadius(19)
                    .backgroundColor(SURFACE_ALT)
                    .onClick(() => this.onRetryPlatform(this.activeTab));
                  }
                }
                .width('100%')
                .padding({ top: 22, bottom: 16 })
                .alignItems(HorizontalAlign.Center);
              }

              Divider().color('#16FFFFFF');
            }
            .width('100%')
            .padding({ bottom: 4 });
          }

          // Rich Native Track Rows with Artwork Thumbnails
          ForEach(this.activeTracks(), (song: Song, idx: number) => {
            ListItem() {
              Row({ space: 11 }) {
                Text((idx + 1).toString().padStart(2, '0'))
                  .width(24)
                  .fontSize(13)
                  .fontWeight(idx < 3 ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(idx < 3 ? this.activeAccent() : MUTED)
                  .textAlign(TextAlign.Center);

                Stack({ alignContent: Alignment.Center }) {
                  Column()
                    .width(46)
                    .height(46)
                    .borderRadius(RADIUS_ROW_COVER)
                    .linearGradient({ angle: 145, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
                  SymbolGlyph($r('sys.symbol.music')).fontSize(18).fontColor([this.activeAccent()]);
                  if (song.coverUrl) {
                    Image(resizeNeteaseCover(song.coverUrl, 160))
                      .width(46)
                      .height(46)
                      .borderRadius(RADIUS_ROW_COVER)
                      .objectFit(ImageFit.Cover)
                      .accessibilityLevel('no');
                  }
                }
                .width(46)
                .height(46)
                .clip(true);

                Column({ space: 3 }) {
                  Text(song.title)
                    .fontSize(15)
                    .fontWeight(this.currentSongKey === songKey(song) ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(this.currentSongKey === songKey(song) ? this.activeAccent() : TEXT)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Row({ space: 6 }) {
                    Text(song.artist + (song.album ? ' · ' + song.album : ''))
                      .fontSize(12)
                      .fontColor(MUTED)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1);
                    if (song.durationMs && song.durationMs > 0) {
                      Text(durationLabel(song.durationMs))
                        .fontSize(11)
                        .fontColor('#7A8E83');
                    }
                  }.width('100%').alignItems(VerticalAlign.Center);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);

                Row() {
                  SymbolGlyph(this.isFav(song) ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
                    .fontSize(18)
                    .fontColor([this.isFav(song) ? '#FF647A' : MUTED]);
                }
                .width(34)
                .height(34)
                .justifyContent(FlexAlign.Center)
                .onClick(() => this.onToggleFav(song));

                Row() {
                  SymbolGlyph($r('sys.symbol.dot_grid_1x2_circle'))
                    .fontSize(18)
                    .fontColor([MUTED]);
                }
                .width(32)
                .height(34)
                .justifyContent(FlexAlign.Center)
                .onClick(() => this.onOpenSongDetail(song));
              }
              .width('100%')
              .padding({ top: 7, bottom: 7 })
              .onClick(() => this.onPlaySong(song, this.activeTracks()));
            }
          }, (song: Song, idx: number) => 'ent_' + this.activeTab + ':' + songKey(song) + ':' + idx);
        }
        .width('100%')
        .height('100%')
        .padding({ left: 18, right: 18 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.bottomReserve)
        .linearGradientBlur(42, {
          direction: GradientDirection.Bottom,
          fractionStops: [[1, 0], [0.92, 0.055], [0.55, 0.11], [0.18, 0.16], [0, 0.21], [0, 1]]
        })
        .onDidScroll(() => {
          this.scrollBlur = Math.min(1, Math.max(0, this.listScroller.currentOffset().yOffset) / 50);
        });
      }

      // Sleek Single-Row Translucent Top Header (Back | Centered [网易云 | QQ音乐] Dual Pill | External Browser Link)
      Stack({ alignContent: Alignment.Top }) {
        Column()
          .width('100%')
          .height(this.topSafe() + 22)
          .linearGradient({
            angle: 180,
            colors: [['#B80E1411', 0], ['#6E0E1411', 0.48], ['#1C0E1411', 0.78], ['#000E1411', 1]]
          })
          .opacity(Math.max(0.55, this.scrollBlur))
          .hitTestBehavior(HitTestMode.None);

        Stack({ alignContent: Alignment.Center }) {
          Row() {
            Row() {
              SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(19).fontColor([TEXT]);
            }
            .width(38)
            .height(38)
            .borderRadius(19)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#5C1A2620')
            .accessibilityText('返回')
            .onClick(() => this.onClose());

            Blank();

            Row() {
              SymbolGlyph($r('sys.symbol.share')).fontSize(17).fontColor([TEXT]);
            }
            .width(38)
            .height(38)
            .borderRadius(19)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#5C1A2620')
            .accessibilityText('在外部浏览器打开官方页面')
            .onClick(() => this.onOpenExternal(this.currentExternalUrl()));
          }
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center);

          // Centered Sleek 2-Button Pill Switcher: 网易云 | QQ音乐
          Row({ space: 3 }) {
            this.segmentPill('网易云', 0);
            this.segmentPill('QQ音乐', 1);
          }
          .padding(3)
          .borderRadius(19)
          .backgroundColor('#8C18221D');
        }
        .width('100%')
        .height(HEADER_HEIGHT)
        .margin({ top: this.statusBarHeight });
      }
      .width('100%')
      .height(this.topSafe() + 22)
      .hitTestBehavior(HitTestMode.Transparent);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(BG)
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 36 }))
          .animation({ curve: curves.springMotion(0.32, 0.88) }),
        TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 24 }))
          .animation({ duration: 110, curve: Curve.EaseIn })
      )
    );
  }
}
