import { curves } from '@kit.ArkUI';
import {
  NeteasePlaylist,
  qualityLabel,
  Song,
  sourceLabel
} from '../music/Songs';
import { RADIUS_CARD, RADIUS_SHEET } from './HdsModifiers';

const TEXT = '#F3F7F4';
const MUTED = '#9FB0A6';
const MINT = '#A9EFAD';
const DARK = '#0E1F15';
const TILE_BG = '#232C27';
const SHEET_BG = '#EB161C19';
const DIVIDER_COLOR = '#16FFFFFF';

@Component
struct DetailQuickTile {
  @Prop icon: Resource = $r('sys.symbol.music');
  @Prop label: string = '';
  @Prop accent: string = TEXT;
  @Prop busy: boolean = false;
  onTap: () => void = () => {};

  build() {
    Column({ space: 8 }) {
      Row() {
        if (this.busy) {
          LoadingProgress().width(22).height(22).color(MINT);
        } else {
          SymbolGlyph(this.icon).fontSize(22).fontColor([this.accent]);
        }
      }
      .width(54)
      .height(54)
      .borderRadius(RADIUS_CARD)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(TILE_BG);

      Text(this.label)
        .fontSize(12)
        .fontColor('#DCE5DF')
        .maxLines(1);
    }
    .layoutWeight(1)
    .onClick(() => this.onTap());
  }
}

@Component
struct DetailActionRow {
  @Prop icon: Resource = $r('sys.symbol.info_circle');
  @Prop title: string = '';
  @Prop trailing: string = '';
  onTap: () => void = () => {};

  build() {
    Row({ space: 14 }) {
      SymbolGlyph(this.icon).fontSize(21).fontColor(['#D2DDD7']);
      Text(this.title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(TEXT)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (this.trailing) {
        Text(this.trailing)
          .fontSize(12)
          .fontColor(MUTED)
          .maxLines(1);
      }
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor(['#66FFFFFF']);
    }
    .width('100%')
    .height(54)
    .padding({ left: 22, right: 20 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.onTap());
  }
}

@Component
export struct SongDetailSheet {
  @Prop song: Song = { id: '', title: '', artist: '', album: '', source: 'netease', coverId: '', lyricId: '' };
  @Prop isFav: boolean = false;
  @Prop quality: number = 320;
  @Prop streamQuality: number = 0;
  @Prop playModeLabel: string = '顺序播放';
  @Prop sleepLabel: string = '未开启';
  @Prop downloading: boolean = false;
  @Prop isWebPlaying: boolean = false;
  @Prop playlists: NeteasePlaylist[] = [];
  @Prop navIndicatorHeight: number = 20;

  @State private playlistPickerOpen: boolean = false;
  @State private newPlaylistName: string = '';

  onClose: () => void = () => {};
  onToggleFav: () => void = () => {};
  onDownload: () => void = () => {};
  onShare: () => void = () => {};
  onOpenQualityPicker: () => void = () => {};
  onOpenSleepTimer: () => void = () => {};
  onViewArtist: () => void = () => {};
  onViewAlbum: () => void = () => {};
  onSearchSimilar: () => void = () => {};
  onCyclePlayMode: () => void = () => {};
  onAddToPlaylist: (playlistId: string) => void = () => {};
  onCreatePlaylistWithSong: (name: string) => void = () => {};
  onCopyDetail: () => void = () => {};
  onPlayViaWebEngine: () => void = () => {};
  onOpenInWeb: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Clean dark scrim (NO full-screen backdropBlur so closing never flashes a lingering frosted glass veil!)
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#76060A08')
        .onClick(() => this.onClose());

      // Borderless Frosted Huawei Music Style Bottom Sheet (ZERO top white border strip!)
      Column() {
        // Header row: Song title + circular close button
        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text(this.song.title)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(TEXT)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(this.song.artist + (this.song.album ? ' · ' + this.song.album : ''))
              .fontSize(12)
              .fontColor(MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);

          Row() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([TEXT]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#28FFFFFF')
          .accessibilityText('关闭详情面板')
          .onClick(() => this.onClose());
        }
        .width('100%')
        .padding({ left: 22, right: 20, top: 20, bottom: 14 });

        // Scroll wrapped in Stack with soft top fade veil (NO nested linearGradientBlur+fadingEdge inside backgroundEffect!)
        Stack({ alignContent: Alignment.Top }) {
          Scroll() {
            Column() {
            // 4 Quick Action Tiles (加入歌单 / 收藏 / 下载歌曲 / 分享 — uniform crisp white icons)
            Row({ space: 8 }) {
              DetailQuickTile({
                icon: $r('sys.symbol.music_note_list'),
                label: '加入歌单',
                accent: this.playlistPickerOpen ? MINT : TEXT,
                busy: false,
                onTap: () => {
                  this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.8) }, () => {
                    this.playlistPickerOpen = !this.playlistPickerOpen;
                  });
                }
              });
              DetailQuickTile({
                icon: this.isFav ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
                label: this.isFav ? '已收藏' : '收藏',
                accent: this.isFav ? '#FF647A' : TEXT,
                busy: false,
                onTap: () => this.onToggleFav()
              });
              DetailQuickTile({
                icon: $r('sys.symbol.circle_and_arrow_down'),
                label: this.downloading ? '下载中…' : '下载歌曲',
                accent: TEXT,
                busy: this.downloading,
                onTap: () => {
                  if (!this.downloading) {
                    this.onDownload();
                  }
                }
              });
              DetailQuickTile({
                icon: $r('sys.symbol.share'),
                label: '分享',
                accent: TEXT,
                busy: false,
                onTap: () => this.onShare()
              });
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 4, bottom: 14 });

            // Inline Add-To-Playlist Drawer
            if (this.playlistPickerOpen) {
              Column({ space: 10 }) {
                Text('添加到歌单或新建本地歌单').fontSize(13).fontWeight(FontWeight.Bold).fontColor(MINT).width('100%');
                Row({ space: 8 }) {
                  TextInput({ placeholder: '输入新歌单名称（例如：深夜单曲）', text: this.newPlaylistName })
                    .layoutWeight(1)
                    .height(38)
                    .fontSize(13)
                    .fontColor(TEXT)
                    .placeholderColor(MUTED)
                    .backgroundColor('#1A0F1412')
                    .borderRadius(11)
                    .padding({ left: 12, right: 12 })
                    .onChange((val: string) => this.newPlaylistName = val);
                  Row() {
                    Text('新建并加入').fontSize(12).fontWeight(FontWeight.Bold).fontColor(DARK);
                  }
                  .height(38)
                  .padding({ left: 12, right: 12 })
                  .borderRadius(11)
                  .backgroundColor(MINT)
                  .onClick(() => {
                    const trimmed = this.newPlaylistName.trim();
                    if (trimmed) {
                      this.onCreatePlaylistWithSong(trimmed);
                      this.newPlaylistName = '';
                      this.playlistPickerOpen = false;
                    }
                  });
                }.width('100%');

                if (this.playlists.length > 0) {
                  ForEach(this.playlists.slice(0, 8), (pl: NeteasePlaylist) => {
                    Row({ space: 10 }) {
                      SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(16).fontColor([MINT]);
                      Text(pl.name)
                        .fontSize(14)
                        .fontColor(TEXT)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1);
                      Text(pl.songs.length + ' 首').fontSize(11).fontColor(MUTED);
                    }
                    .width('100%')
                    .height(40)
                    .padding({ left: 10, right: 10 })
                    .borderRadius(10)
                    .backgroundColor('#1AFFFFFF')
                    .onClick(() => {
                      this.onAddToPlaylist(pl.id);
                      this.playlistPickerOpen = false;
                    });
                  }, (pl: NeteasePlaylist) => 'add_pl:' + pl.id);
                }
              }
              .width('100%')
              .padding(14)
              .margin({ left: 18, right: 18, bottom: 10 })
              .borderRadius(RADIUS_CARD)
              .backgroundColor('#232D28');
            }

            Divider().color(DIVIDER_COLOR).margin({ left: 22, right: 22 });

            // 1. Online Audio Quality -> Opens dedicated QualityPickerSheet
            DetailActionRow({
              icon: $r('sys.symbol.waveform_circle'),
              title: '在线听歌品质：' + qualityLabel(this.streamQuality > 0 ? this.streamQuality : this.quality),
              trailing: '切换',
              onTap: () => this.onOpenQualityPicker()
            });
            Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });

            // 1B. Seamless headless Web engine play + native multi-source search (ZERO raw WebView needed!)
            if (!this.isWebPlaying) {
              DetailActionRow({
                icon: $r('sys.symbol.headphones'),
                title: '改用无感网页引擎播放',
                trailing: '免频控',
                onTap: () => this.onPlayViaWebEngine()
              });
              Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });
            }

            DetailActionRow({
              icon: $r('sys.symbol.magnifyingglass'),
              title: '多音源搜索同曲（QQ / 酷我 / 无损）',
              trailing: '原生搜索',
              onTap: () => this.onOpenInWeb()
            });
            Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });

            // 2. View Artist (Official NetEase & QQ Music Native Detail)
            DetailActionRow({
              icon: $r('sys.symbol.person'),
              title: '查看艺人：' + this.song.artist,
              trailing: '网易云 / QQ',
              onTap: () => this.onViewArtist()
            });
            Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });

            // 3. View Album (Official NetEase & QQ Music Native Detail)
            DetailActionRow({
              icon: $r('sys.symbol.opticaldisc'),
              title: '查看专辑：' + (this.song.album || '单曲'),
              trailing: '网易云 / QQ',
              onTap: () => this.onViewAlbum()
            });
            Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });

            // 4. Play Mode
            DetailActionRow({
              icon: $r('sys.symbol.order_play'),
              title: '播放模式',
              trailing: this.playModeLabel,
              onTap: () => this.onCyclePlayMode()
            });
            Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });

            // 5. Sleep Timer -> Opens dedicated Huawei-style SleepTimerSheet with arbitrary custom picker
            DetailActionRow({
              icon: $r('sys.symbol.clock'),
              title: '定时关闭',
              trailing: this.sleepLabel,
              onTap: () => this.onOpenSleepTimer()
            });
            Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });

            // 6. Similar Songs
            DetailActionRow({
              icon: $r('sys.symbol.waveform'),
              title: '相似歌曲推荐',
              trailing: '',
              onTap: () => this.onSearchSimilar()
            });
            Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });

            // 7. Song Technical Details
            DetailActionRow({
              icon: $r('sys.symbol.info_circle'),
              title: '歌曲详情 · ' + sourceLabel(this.song.source),
              trailing: 'ID ' + this.song.id,
              onTap: () => this.onCopyDetail()
            });
            Divider().color(DIVIDER_COLOR).margin({ left: 56, right: 22 });

            // 8. System Share
            DetailActionRow({
              icon: $r('sys.symbol.share'),
              title: '系统分享给好友',
              trailing: '',
              onTap: () => this.onShare()
            });
          }
            .width('100%')
            .padding({ bottom: Math.max(22, this.navIndicatorHeight + 12) });
          }
          .width('100%')
          .constraintSize({ maxHeight: '72%' })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring);

          // Soft top transition veil under sheet header (immune to Rosen nested blur-scroll disappearance)
          Column()
            .width('100%')
            .height(14)
            .linearGradient({
              angle: 180,
              colors: [['#D8161C19', 0], ['#00161C19', 1]]
            })
            .hitTestBehavior(HitTestMode.None);
        }
        .width('100%');
      }
      .width('100%')
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor('#F21C2220')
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
}
