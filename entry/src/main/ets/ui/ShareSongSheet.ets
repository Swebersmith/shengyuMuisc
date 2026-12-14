import { curves } from '@kit.ArkUI';
import { resizeNeteaseCover, Song, toLxPlatformId } from '../music/Songs';
import { officialSharePlatformName } from '../music/SystemActions';
import { RADIUS_CARD, RADIUS_ROW_COVER, RADIUS_SHEET } from './HdsModifiers';

const SURFACE_CARD = '#1B2520';
const SURFACE_ALT = '#26342D';
const TEXT = '#F3F7F4';
const MUTED = '#9FB0A6';
const MINT = '#A9EFAD';
const QQ_ACCENT = '#9EE8E5';
const DARK = '#0E1F15';

@Component
export struct ShareSongSheet {
  @Prop song?: Song = undefined;
  @Prop coverUrl: string = '';
  @Prop shareDomain: string = 'symusic.531741.xyz';
  @Prop generating: boolean = false;
  @Prop navIndicatorHeight: number = 20;

  onClose: () => void = () => {};
  onShareOfficial: (copyOnly: boolean) => void = () => {};
  onShareSoundIsle: (copyOnly: boolean) => void = () => {};

  private platformAccent(): string {
    const plat = toLxPlatformId(this.song?.source ?? '');
    if (plat === 'tx') {
      return QQ_ACCENT;
    }
    if (plat === 'kg') {
      return '#98CFFF';
    }
    if (plat === 'kw') {
      return '#FFD68A';
    }
    if (plat === 'mg') {
      return '#F5B8C8';
    }
    return MINT;
  }

  private officialName(): string {
    return officialSharePlatformName(this.song?.source ?? 'wy');
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#7A060A08')
        .onClick(() => {
          if (!this.generating) {
            this.onClose();
          }
        });

      Column({ space: 14 }) {
        // Header: Cover + Song Info + Close Button
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width(48)
              .height(48)
              .borderRadius(RADIUS_ROW_COVER)
              .linearGradient({ angle: 135, colors: [['#2A4F3A', 0], ['#16261F', 1]] });
            SymbolGlyph($r('sys.symbol.music')).fontSize(20).fontColor([MINT]);
            if (this.coverUrl || this.song?.coverUrl) {
              Image(resizeNeteaseCover(this.coverUrl || this.song?.coverUrl || '', 200))
                .width(48)
                .height(48)
                .borderRadius(RADIUS_ROW_COVER)
                .objectFit(ImageFit.Cover)
                .accessibilityLevel('no');
            }
          }
          .width(48)
          .height(48)
          .borderRadius(RADIUS_ROW_COVER)
          .clip(true);

          Column({ space: 3 }) {
            Text(this.song?.title || '分享歌曲')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(TEXT)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text((this.song?.artist || '') + (this.song?.album ? ' · ' + this.song.album : ''))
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
          .accessibilityText('关闭分享菜单')
          .onClick(() => this.onClose());
        }
        .width('100%');

        // Option 1: Official Platform Share (dynamically matches NetEase / QQ / Kugou / Kuwo / Migu!)
        Column({ space: 11 }) {
          Row({ space: 11 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.music_fill')).fontSize(20).fontColor([DARK]);
            }
            .width(40)
            .height(40)
            .borderRadius(13)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.platformAccent());

            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text(this.officialName() + '官方分享')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(TEXT);
                Text('官方链接')
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.platformAccent())
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor('#1EFFFFFF');
              }
              Text('发送' + this.officialName() + '官方单曲链接，好友可直接跳转原平台打开')
                .fontSize(12)
                .fontColor(MUTED)
                .maxLines(2);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          Row({ space: 8 }) {
            Button('分享给好友', { type: ButtonType.Capsule, stateEffect: false })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(DARK)
              .backgroundColor(this.platformAccent())
              .enabled(!this.generating)
              .onClick(() => this.onShareOfficial(false));

            Button('复制链接', { type: ButtonType.Capsule, stateEffect: false })
              .height(36)
              .padding({ left: 16, right: 16 })
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(TEXT)
              .backgroundColor(SURFACE_ALT)
              .enabled(!this.generating)
              .onClick(() => this.onShareOfficial(true));
          }.width('100%');
        }
        .width('100%')
        .padding(14)
        .borderRadius(RADIUS_CARD)
        .backgroundColor(SURFACE_CARD);

        // Option 2: SoundIsle Web Player Share (Cloudflare Worker at symusic.531741.xyz)
        Column({ space: 11 }) {
          Row({ space: 11 }) {
            Row() {
              if (this.generating) {
                LoadingProgress().width(20).height(20).color(DARK);
              } else {
                SymbolGlyph($r('sys.symbol.share')).fontSize(19).fontColor([DARK]);
              }
            }
            .width(40)
            .height(40)
            .borderRadius(13)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(MINT);

            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text('声屿Music 分享')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(TEXT);
                Text('封面 · 歌词 · 在线听')
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(DARK)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor(MINT);
              }
              Text(this.generating
                ? '正在提取音频与同步歌词并生成分享页…'
                : ('生成 ' + this.shareDomain + ' 专属网页播放页，支持封面、歌词与试听'))
                .fontSize(12)
                .fontColor(this.generating ? MINT : MUTED)
                .maxLines(2);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          Row({ space: 8 }) {
            Button(this.generating ? '生成中…' : '生成网页并分享', { type: ButtonType.Capsule, stateEffect: false })
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(DARK)
              .backgroundColor(MINT)
              .enabled(!this.generating)
              .onClick(() => this.onShareSoundIsle(false));

            Button('复制网页链接', { type: ButtonType.Capsule, stateEffect: false })
              .height(36)
              .padding({ left: 16, right: 16 })
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(TEXT)
              .backgroundColor(SURFACE_ALT)
              .enabled(!this.generating)
              .onClick(() => this.onShareSoundIsle(true));
          }.width('100%');
        }
        .width('100%')
        .padding(14)
        .borderRadius(RADIUS_CARD)
        .backgroundColor(SURFACE_CARD)
        .border({ width: 1, color: '#38A9EFAD' });
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.navIndicatorHeight + 16) })
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor('#F21C2220')
      .clip(true)
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.translate({ y: 320 }).combine(TransitionEffect.OPACITY)
            .animation({ curve: curves.springMotion(0.32, 0.88) }),
          TransitionEffect.translate({ y: 220 }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 120, curve: Curve.EaseIn })
        )
      );
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut }),
        TransitionEffect.OPACITY.animation({ duration: 110, curve: Curve.EaseIn })
      )
    );
  }
}
