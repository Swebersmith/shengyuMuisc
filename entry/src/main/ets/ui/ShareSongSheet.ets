import { curves } from '@kit.ArkUI';
import { resizeNeteaseCover, Song, toLxPlatformId } from '../music/Songs';
import { officialSharePlatformName } from '../music/SystemActions';
import { getAppTheme, ThemePalette } from './AppTheme';
import { RADIUS_CARD, RADIUS_ROW_COVER, RADIUS_SHEET } from './HdsModifiers';

@Component
export struct ShareSongSheet {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop song?: Song = undefined;
  @Prop coverUrl: string = '';
  @Prop shareDomain: string = 'symusic.531741.xyz';
  @Prop generating: boolean = false;
  @Prop navIndicatorHeight: number = 20;

  onClose: () => void = () => {};
  onShareOfficial: (copyOnly: boolean) => void = () => {};
  onShareSoundIsle: (copyOnly: boolean) => void = () => {};

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  private platformAccent(): string {
    const plat = toLxPlatformId(this.song?.source ?? '');
    if (plat === 'tx') {
      return this.t().qqAccent;
    }
    if (plat === 'kg') {
      return this.isDark ? '#98CFFF' : '#1E73C8';
    }
    if (plat === 'kw') {
      return this.isDark ? '#FFD68A' : '#C47E14';
    }
    if (plat === 'mg') {
      return this.isDark ? '#F5B8C8' : '#C6476B';
    }
    return this.t().accent;
  }

  private officialName(): string {
    return officialSharePlatformName(this.song?.source ?? 'wy');
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrim)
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
            SymbolGlyph($r('sys.symbol.music')).fontSize(20).fontColor([this.t().accent]);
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
              .fontColor(this.t().text)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text((this.song?.artist || '') + (this.song?.album ? ' · ' + this.song.album : ''))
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
          .accessibilityText('关闭分享菜单')
          .onClick(() => this.onClose());
        }
        .width('100%');

        // Option 1: Official Platform Share
        Column({ space: 11 }) {
          Row({ space: 11 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.music_fill')).fontSize(20).fontColor([this.t().onAccent]);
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
                  .fontColor(this.t().text);
                Text('官方链接')
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.platformAccent())
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor(this.t().accentSoftBg);
              }
              Text('发送' + this.officialName() + '官方单曲链接，好友可直接跳转原平台打开')
                .fontSize(12)
                .fontColor(this.t().muted)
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
              .fontColor(this.t().onAccent)
              .backgroundColor(this.platformAccent())
              .enabled(!this.generating)
              .onClick(() => this.onShareOfficial(false));

            Button('复制链接', { type: ButtonType.Capsule, stateEffect: false })
              .height(36)
              .padding({ left: 16, right: 16 })
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().text)
              .backgroundColor(this.t().surfaceAlt)
              .enabled(!this.generating)
              .onClick(() => this.onShareOfficial(true));
          }.width('100%');
        }
        .width('100%')
        .padding(14)
        .borderRadius(RADIUS_CARD)
        .backgroundColor(this.t().cardBg);

        // Option 2: SoundIsle Web Player Share
        Column({ space: 11 }) {
          Row({ space: 11 }) {
            Row() {
              if (this.generating) {
                LoadingProgress().width(20).height(20).color(this.t().onAccent);
              } else {
                SymbolGlyph($r('sys.symbol.share')).fontSize(19).fontColor([this.t().onAccent]);
              }
            }
            .width(40)
            .height(40)
            .borderRadius(13)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.t().accent);

            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text('声屿Music 分享')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().text);
                Text('封面 · 歌词 · 在线听')
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().onAccent)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor(this.t().accent);
              }
              Text(this.generating
                ? '正在提取音频与同步歌词并生成分享页…'
                : ('生成 ' + this.shareDomain + ' 专属网页播放页，支持封面、歌词与试听'))
                .fontSize(12)
                .fontColor(this.generating ? this.t().accent : this.t().muted)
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
              .fontColor(this.t().onAccent)
              .backgroundColor(this.t().accent)
              .enabled(!this.generating)
              .onClick(() => this.onShareSoundIsle(false));

            Button('复制网页链接', { type: ButtonType.Capsule, stateEffect: false })
              .height(36)
              .padding({ left: 16, right: 16 })
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().text)
              .backgroundColor(this.t().surfaceAlt)
              .enabled(!this.generating)
              .onClick(() => this.onShareSoundIsle(true));
          }.width('100%');
        }
        .width('100%')
        .padding(14)
        .borderRadius(RADIUS_CARD)
        .backgroundColor(this.t().cardBg)
        .border({ width: 1, color: this.t().accentSoftBg });
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.navIndicatorHeight + 16) })
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor(this.t().sheetBg)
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
