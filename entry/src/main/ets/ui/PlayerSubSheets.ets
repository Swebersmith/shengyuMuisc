import { curves } from '@kit.ArkUI';
import { RADIUS_CARD, RADIUS_SHEET } from './HdsModifiers';

const TEXT = '#F3F7F4';
const MUTED = '#9FB0A6';
const MINT = '#A9EFAD';
const DARK = '#0E1F15';
const SHEET_BG = '#EB161C19';
const CARD_BG = '#212A25';
const PILL_BG = '#2B3630';

function buildRange(maxInclusive: number, suffix: string): string[] {
  const arr: string[] = [];
  for (let i = 0; i <= maxInclusive; i++) {
    arr.push(i.toString() + ' ' + suffix);
  }
  return arr;
}

const HOUR_RANGE: string[] = buildRange(23, '小时');
const MINUTE_RANGE: string[] = buildRange(59, '分钟');

interface StereoQualityOption {
  bitrate: number;
  title: string;
  subtitle: string;
}

const STEREO_QUALITIES: StereoQualityOption[] = [
  { bitrate: 320, title: '320 kbps', subtitle: 'HQ 高品质' },
  { bitrate: 192, title: '192 kbps', subtitle: '较高品质' },
  { bitrate: 128, title: '128 kbps', subtitle: '标准品质' }
];

interface SleepPresetItem {
  minutes: number;
  label: string;
}

const SLEEP_PRESETS: SleepPresetItem[] = [
  { minutes: -1, label: '本首' },
  { minutes: 10, label: '10' },
  { minutes: 30, label: '30' },
  { minutes: 45, label: '45' },
  { minutes: 60, label: '60' },
  { minutes: 90, label: '90' }
];

@Component
export struct QualityPickerSheet {
  @Prop currentQuality: number = 320;
  @Prop streamQuality: number = 0;
  @Prop navIndicatorHeight: number = 20;
  @State private infoHint: string = '';

  onClose: () => void = () => {};
  onSelectQuality: (bitrate: number) => void = () => {};

  private selectAndNotify(br: number): void {
    this.onSelectQuality(br);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Clean dark scrim (NO backdropBlur so closing never flashes a lingering frosted glass veil!)
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#76060A08')
        .onClick(() => this.onClose());

      // Borderless Huawei Music Style Quality Selection Sheet (NO VIP/Member badges, NO top white strip)
      Column({ space: 14 }) {
        // Header Row: 品质选择 + ×
        Row() {
          Text('品质选择')
            .fontSize(21)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT);
          Blank();
          Row() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([TEXT]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#28FFFFFF')
          .accessibilityText('关闭品质选择')
          .onClick(() => this.onClose());
        }
        .width('100%');

        if (this.infoHint) {
          Text(this.infoHint)
            .fontSize(12)
            .fontColor('#E4CFA2')
            .lineHeight(17)
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor('#2430251C');
        }

        // Top 2 Premium Featured Cards (超高清音频 999 / 无损音质 740 — ZERO VIP/diamond/S member icons)
        Row({ space: 10 }) {
          // Featured Left: 超高清音频 (999 kbps Hi-Res)
          Stack({ alignContent: Alignment.TopEnd }) {
            // Subtle decorative acoustic wave arcs
            Column()
              .width(110)
              .height(110)
              .borderRadius(55)
              .backgroundColor('#14E3C27A')
              .position({ x: 82, y: -22 })
              .hitTestBehavior(HitTestMode.None);

            Column({ space: 5 }) {
              Text('24bit')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor('#F7EBD2')
                .maxLines(1);
              Text('超高清母带 · 丰富的声音细节')
                .fontSize(11)
                .fontColor('#BEA986')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: 10 });

            Row() {
              SymbolGlyph($r('sys.symbol.info_circle')).fontSize(15).fontColor(['#B8A78B']);
            }
            .width(30)
            .height(30)
            .justifyContent(FlexAlign.Center)
            .margin({ top: 4, right: 4 })
            .onClick(() => {
              this.infoHint = '24bit：优先请求 999kbps 高解析母带无损流，若当前曲目不支持将自动回退至最高可用音质。';
            });
          }
          .layoutWeight(1)
          .height(92)
          .borderRadius(RADIUS_CARD)
          .clip(true)
          .linearGradient({ angle: 135, colors: [['#352C1F', 0], ['#221C14', 0.55], ['#19150F', 1]] })
          .border(this.currentQuality === 999 ? { width: 1.5, color: '#E3C27A' } : { width: 0 })
          .onClick(() => this.selectAndNotify(999));

          // Featured Right: 16bit (740 kbps FLAC/APE)
          Stack({ alignContent: Alignment.TopEnd }) {
            Column()
              .width(106)
              .height(106)
              .borderRadius(53)
              .backgroundColor('#12D7B983')
              .position({ x: 86, y: 24 })
              .hitTestBehavior(HitTestMode.None);

            Column({ space: 5 }) {
              Text('16bit')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor('#F5EAD4')
                .maxLines(1);
              Text('无损音质 · 48kHz 沉浸体验')
                .fontSize(11)
                .fontColor('#B8A587')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: 10 });

            Row() {
              SymbolGlyph($r('sys.symbol.info_circle')).fontSize(15).fontColor(['#B8A78B']);
            }
            .width(30)
            .height(30)
            .justifyContent(FlexAlign.Center)
            .margin({ top: 4, right: 4 })
            .onClick(() => {
              this.infoHint = '16bit：优先请求 740kbps FLAC/APE CD 级无损音质，保留完整声音动态范围。';
            });
          }
          .layoutWeight(1)
          .height(92)
          .borderRadius(RADIUS_CARD)
          .clip(true)
          .linearGradient({ angle: 145, colors: [['#2F281F', 0], ['#1F1B15', 0.58], ['#171410', 1]] })
          .border(this.currentQuality === 740 ? { width: 1.5, color: '#E3C27A' } : { width: 0 })
          .onClick(() => this.selectAndNotify(740));
        }
        .width('100%');

        // Section Label: 立体声
        Text('立体声')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(MUTED)
          .width('100%')
          .padding({ top: 2 });

        // Row 1 of Stereo Cards: HQ 320 / 较高 192
        Row({ space: 10 }) {
          ForEach(STEREO_QUALITIES.slice(0, 2), (opt: StereoQualityOption) => {
            Column({ space: 5 }) {
              Text(opt.title)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.currentQuality === opt.bitrate ? MINT : TEXT)
                .maxLines(1);
              Text(opt.subtitle)
                .fontSize(12)
                .fontColor(MUTED)
                .maxLines(1);
            }
            .layoutWeight(1)
            .height(80)
            .padding({ left: 14, right: 14 })
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Start)
            .borderRadius(RADIUS_CARD)
            .backgroundColor(CARD_BG)
            .border(this.currentQuality === opt.bitrate ? { width: 1.5, color: MINT } : { width: 0 })
            .onClick(() => this.selectAndNotify(opt.bitrate));
          }, (opt: StereoQualityOption) => 'stereo_q:' + opt.bitrate);
        }
        .width('100%');

        // Row 2 of Stereo Cards: 标准 128 + Blank half
        Row({ space: 10 }) {
          Column({ space: 5 }) {
            Text(STEREO_QUALITIES[2].title)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.currentQuality === STEREO_QUALITIES[2].bitrate ? MINT : TEXT)
              .maxLines(1);
            Text(STEREO_QUALITIES[2].subtitle)
              .fontSize(12)
              .fontColor(MUTED)
              .maxLines(1);
          }
          .layoutWeight(1)
          .height(80)
          .padding({ left: 14, right: 14 })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Start)
          .borderRadius(RADIUS_CARD)
          .backgroundColor(CARD_BG)
          .border(this.currentQuality === STEREO_QUALITIES[2].bitrate ? { width: 1.5, color: MINT } : { width: 0 })
          .onClick(() => this.selectAndNotify(STEREO_QUALITIES[2].bitrate));

          Blank().layoutWeight(1);
        }
        .width('100%');
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: Math.max(26, this.navIndicatorHeight + 16) })
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor('#F21C2220')
      .clip(true)
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.translate({ y: 360 }).combine(TransitionEffect.OPACITY)
            .animation({ curve: curves.springMotion(0.32, 0.88) }),
          TransitionEffect.translate({ y: 240 }).combine(TransitionEffect.OPACITY)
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

@Component
export struct SleepTimerSheet {
  @Prop sleepMinutes: number = 0; // 0 = off, -1 = after current song, >0 = timer minutes
  @Prop sleepRemainSec: number = 0;
  @Prop lastSleepMinutes: number = 30;
  @Prop finishTrackBeforeStop: boolean = false;
  @Prop navIndicatorHeight: number = 20;

  @State private customOpen: boolean = false;
  @State private pickHours: number = 0;
  @State private pickMinutes: number = 30;

  onClose: () => void = () => {};
  onSetSleepTimer: (minutes: number) => void = () => {};
  onToggleFinishTrack: (enabled: boolean) => void = () => {};

  private formatClock(totalSeconds: number): string {
    const safe = Math.max(0, Math.floor(totalSeconds));
    const h = Math.floor(safe / 3600);
    const m = Math.floor((safe % 3600) / 60);
    const s = safe % 60;
    if (h > 0) {
      return h.toString().padStart(2, '0') + ':' + m.toString().padStart(2, '0') + ':' + s.toString().padStart(2, '0');
    }
    return m.toString().padStart(2, '0') + ':' + s.toString().padStart(2, '0');
  }

  private headerStatusTitle(): string {
    if (this.sleepMinutes === -1) {
      return '本首播完后停止';
    }
    if (this.sleepMinutes > 0 && this.sleepRemainSec > 0) {
      return '剩余定时 ' + this.formatClock(this.sleepRemainSec);
    }
    const mins = this.lastSleepMinutes > 0 ? this.lastSleepMinutes : 30;
    return '上次定时 ' + this.formatClock(mins * 60);
  }

  private openCustomPicker(): void {
    const baseMins = this.sleepMinutes > 0 ? this.sleepMinutes : (this.lastSleepMinutes > 0 ? this.lastSleepMinutes : 30);
    this.pickHours = Math.min(23, Math.floor(baseMins / 60));
    this.pickMinutes = baseMins % 60;
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.82) }, () => {
      this.customOpen = true;
    });
  }

  private applyCustomPicker(): void {
    const totalMins = this.pickHours * 60 + this.pickMinutes;
    if (totalMins <= 0) {
      return;
    }
    this.onSetSleepTimer(totalMins);
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.82) }, () => {
      this.customOpen = false;
    });
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Clean dark scrim (NO backdropBlur so closing never flashes a lingering frosted glass veil!)
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#76060A08')
        .onClick(() => this.onClose());

      // Borderless Huawei Music Style Sleep Timer Sheet (matches Screenshot 3 + Arbitrary Custom Time Picker)
      Column({ space: 14 }) {
        // Header Row: 定时关闭 + ×
        Row() {
          Text(this.customOpen ? '自定义定时关闭' : '定时关闭')
            .fontSize(21)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT);
          Blank();
          Row() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([TEXT]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#28FFFFFF')
          .accessibilityText('关闭定时设置')
          .onClick(() => this.onClose());
        }
        .width('100%');

        if (!this.customOpen) {
          // Card 1: Last timer switch + 6 circular duration presets + 自定义 >
          Column({ space: 18 }) {
            Row() {
              Text(this.headerStatusTitle())
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.sleepMinutes !== 0 ? MINT : TEXT)
                .layoutWeight(1);

              Toggle({ type: ToggleType.Switch, isOn: this.sleepMinutes !== 0 })
                .selectedColor(MINT)
                .switchPointColor('#FFFFFF')
                .onChange((isOn: boolean) => {
                  if (isOn) {
                    if (this.sleepMinutes === 0) {
                      this.onSetSleepTimer(this.lastSleepMinutes > 0 ? this.lastSleepMinutes : 30);
                    }
                  } else if (this.sleepMinutes !== 0) {
                    this.onSetSleepTimer(0);
                  }
                });
            }
            .width('100%')
            .alignItems(VerticalAlign.Center);

            // 6 Circular Presets: 本首 | 10 | 30 | 45 | 60 | 90
            Row() {
              ForEach(SLEEP_PRESETS, (preset: SleepPresetItem) => {
                Row() {
                  Text(preset.label)
                    .fontSize(preset.minutes === -1 ? 13 : 14)
                    .fontWeight(this.sleepMinutes === preset.minutes ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(this.sleepMinutes === preset.minutes ? DARK : TEXT);
                }
                .width(44)
                .height(44)
                .borderRadius(22)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.sleepMinutes === preset.minutes ? MINT : PILL_BG)
                .onClick(() => {
                  if (this.sleepMinutes === preset.minutes) {
                    this.onSetSleepTimer(0);
                  } else {
                    this.onSetSleepTimer(preset.minutes);
                  }
                });
              }, (preset: SleepPresetItem) => 'slp_circle:' + preset.minutes);
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween);

            // Centered 自定义 > trigger
            Row({ space: 4 }) {
              Text('自定义')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#DCE6DF');
              SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(13).fontColor([MUTED]);
            }
            .height(32)
            .padding({ left: 16, right: 16 })
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => this.openCustomPicker());
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 18, bottom: 12 })
          .borderRadius(RADIUS_CARD)
          .backgroundColor(CARD_BG);

          // Card 2: 播完整首内容再停止
          Row({ space: 12 }) {
            Column({ space: 4 }) {
              Text('播完整首内容再停止')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(TEXT);
              Text('倒计时结束后，会播完整首内容再停止')
                .fontSize(12)
                .fontColor(MUTED);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);

            Toggle({ type: ToggleType.Switch, isOn: this.finishTrackBeforeStop })
              .selectedColor(MINT)
              .switchPointColor('#FFFFFF')
              .onChange((isOn: boolean) => this.onToggleFinishTrack(isOn));
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 16, bottom: 16 })
          .borderRadius(RADIUS_CARD)
          .backgroundColor(CARD_BG);
        } else {
          // Arbitrary Custom Duration Picker (0..23 hours x 0..59 minutes)
          Column({ space: 16 }) {
            Text('滑动选择任意定时关闭时长（支持 1 分钟至 23 小时 59 分钟）')
              .fontSize(12)
              .fontColor(MUTED)
              .width('100%');

            TextPicker({
              range: [HOUR_RANGE, MINUTE_RANGE],
              selected: [this.pickHours, this.pickMinutes]
            })
              .width('100%')
              .height(176)
              .canLoop(true)
              .disappearTextStyle({ color: '#559FB0A6', font: { size: 14, weight: FontWeight.Normal } })
              .textStyle({ color: '#A0B2A8', font: { size: 16, weight: FontWeight.Medium } })
              .selectedTextStyle({ color: MINT, font: { size: 20, weight: FontWeight.Bold } })
              .divider({ strokeWidth: 0.8, color: '#24A9EFAD', startMargin: 24, endMargin: 24 })
              .onChange((_: string | string[], index: number | number[]) => {
                if (Array.isArray(index) && index.length >= 2) {
                  this.pickHours = index[0];
                  this.pickMinutes = index[1];
                }
              });

            Row({ space: 12 }) {
              Row() {
                Text('返回').fontSize(14).fontWeight(FontWeight.Medium).fontColor(TEXT);
              }
              .layoutWeight(1)
              .height(44)
              .borderRadius(22)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(PILL_BG)
              .onClick(() => {
                this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.82) }, () => {
                  this.customOpen = false;
                });
              });

              Row() {
                Text(this.pickHours * 60 + this.pickMinutes > 0
                  ? '开启 ' + (this.pickHours > 0 ? this.pickHours + '小时' : '') +
                    (this.pickMinutes > 0 ? this.pickMinutes + '分钟' : '')
                  : '请选择时长')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(DARK);
              }
              .layoutWeight(1.5)
              .height(44)
              .borderRadius(22)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(MINT)
              .opacity(this.pickHours * 60 + this.pickMinutes > 0 ? 1 : 0.45)
              .onClick(() => this.applyCustomPicker());
            }
            .width('100%');
          }
          .width('100%')
          .padding(18)
          .borderRadius(RADIUS_CARD)
          .backgroundColor(CARD_BG);
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: Math.max(26, this.navIndicatorHeight + 16) })
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor('#F21C2220')
      .clip(true)
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.translate({ y: 360 }).combine(TransitionEffect.OPACITY)
            .animation({ curve: curves.springMotion(0.32, 0.88) }),
          TransitionEffect.translate({ y: 240 }).combine(TransitionEffect.OPACITY)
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
