import { curves } from '@kit.ArkUI';
import { audio, AVVolumePanel } from '@kit.AudioKit';
import { AVCastPicker, AVCastPickerColorMode, AVCastPickerStyle } from '@kit.AVSessionKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { getAppTheme, ThemePalette } from './AppTheme';
import { RADIUS_CARD, RADIUS_SHEET } from './HdsModifiers';

@Component
export struct CastCollaborationSheet {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop navIndicatorHeight: number = 20;
  onClose: () => void = () => {};
  onNotify: (message: string) => void = () => {};

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  @State private outputDeviceName: string = '手机扬声器';
  @State private outputDeviceType: number = audio.DeviceType.SPEAKER;
  @State private spatialSupported: boolean = false;
  @State private spatialEnabled: boolean = false;
  @State private spatialUiMode: number = 0; // 0 = 关闭, 1 = 固定, 2 = 头部跟踪
  @State private volumeLevel: number = 8;
  @State private panelTargetVolume: number = -1;
  @State private minVolume: number = 0;
  @State private maxVolume: number = 15;
  @State private helpVisible: boolean = false;

  private audioManager?: audio.AudioManager = undefined;
  private routingManager?: audio.AudioRoutingManager = undefined;
  private volumeManager?: audio.AudioVolumeManager = undefined;
  private spatialManager?: audio.AudioSpatializationManager = undefined;
  private readonly mediaRendererInfo: audio.AudioRendererInfo = {
    usage: audio.StreamUsage.STREAM_USAGE_MEDIA,
    rendererFlags: 0
  };
  private readonly onOutputDeviceChange = (devices: audio.AudioDeviceDescriptors): void => {
    this.applyOutputDevices(devices);
  };
  private readonly onVolumeChange = (event: audio.VolumeEvent): void => {
    if (event && event.volumeType === audio.AudioVolumeType.MEDIA) {
      this.volumeLevel = Math.max(this.minVolume, Math.min(this.maxVolume, event.volume));
    }
  };
  private readonly onSpatialChange = (enabled: boolean): void => {
    this.spatialEnabled = enabled;
    if (!enabled) {
      this.spatialUiMode = 0;
    } else if (this.spatialUiMode === 0) {
      this.spatialUiMode = 1;
    }
  };

  aboutToAppear(): void {
    this.initAudioState();
  }

  aboutToDisappear(): void {
    try {
      this.routingManager?.off('preferOutputDeviceChangeForRendererInfo', this.onOutputDeviceChange);
    } catch (_) {
      // Ignore unsubscribe errors.
    }
    try {
      this.volumeManager?.off('volumeChange', this.onVolumeChange);
    } catch (_) {
      // Ignore unsubscribe errors.
    }
    try {
      if (deviceInfo.apiAvailable(18)) {
        this.spatialManager?.off('spatializationEnabledChangeForCurrentDevice', this.onSpatialChange);
      }
    } catch (_) {
      // Ignore unsubscribe errors.
    }
  }

  private initAudioState(): void {
    try {
      const mgr = audio.getAudioManager();
      this.audioManager = mgr;
      const routing = mgr.getRoutingManager();
      this.routingManager = routing;
      const initialDevices = routing.getPreferredOutputDeviceForRendererInfoSync(this.mediaRendererInfo);
      this.applyOutputDevices(initialDevices);
      routing.on('preferOutputDeviceChangeForRendererInfo', this.mediaRendererInfo, this.onOutputDeviceChange);

      const volMgr = mgr.getVolumeManager();
      this.volumeManager = volMgr;
      const groupMgr = volMgr.getVolumeGroupManagerSync(audio.DEFAULT_VOLUME_GROUP_ID);
      const minV = groupMgr.getMinVolumeSync(audio.AudioVolumeType.MEDIA);
      const maxV = groupMgr.getMaxVolumeSync(audio.AudioVolumeType.MEDIA);
      const curV = groupMgr.getVolumeSync(audio.AudioVolumeType.MEDIA);
      this.minVolume = Number.isFinite(minV) ? minV : 0;
      this.maxVolume = Number.isFinite(maxV) && maxV > this.minVolume ? maxV : 15;
      this.volumeLevel = Math.max(this.minVolume, Math.min(this.maxVolume, curV));
      volMgr.on('volumeChange', this.onVolumeChange);

      if (deviceInfo.apiAvailable(18)) {
        const spMgr = mgr.getSpatializationManager();
        this.spatialManager = spMgr;
        const spOn = spMgr.isSpatializationEnabledForCurrentDevice();
        this.spatialEnabled = spOn;
        this.spatialUiMode = spOn ? 1 : 0;
        spMgr.on('spatializationEnabledChangeForCurrentDevice', this.onSpatialChange);
      }
    } catch (_) {
      // Fall back gracefully on devices without optional audio sub-capabilities.
    }
  }

  private applyOutputDevices(devices: audio.AudioDeviceDescriptors): void {
    if (!devices || devices.length === 0) {
      this.outputDeviceName = '手机扬声器';
      this.outputDeviceType = audio.DeviceType.SPEAKER;
      this.spatialSupported = false;
      return;
    }
    const dev = devices[0];
    this.outputDeviceType = dev.deviceType;
    const rawName = (dev.name && dev.name.trim()) ? dev.name.trim()
      : ((dev.displayName && dev.displayName.trim()) ? dev.displayName.trim() : '');
    if (dev.deviceType === audio.DeviceType.SPEAKER) {
      this.outputDeviceName = '手机扬声器';
    } else if (rawName) {
      this.outputDeviceName = rawName;
    } else if (dev.deviceType === audio.DeviceType.BLUETOOTH_A2DP) {
      this.outputDeviceName = '蓝牙音频设备';
    } else if (dev.deviceType === audio.DeviceType.WIRED_HEADSET || dev.deviceType === audio.DeviceType.WIRED_HEADPHONES) {
      this.outputDeviceName = '有线耳机';
    } else if (dev.deviceType === audio.DeviceType.USB_HEADSET) {
      this.outputDeviceName = 'USB 音频设备';
    } else {
      this.outputDeviceName = '音频输出设备';
    }
    this.spatialSupported = Boolean(dev.spatializationSupported);
  }

  private isWirelessDevice(): boolean {
    return this.outputDeviceType === audio.DeviceType.BLUETOOTH_A2DP ||
      this.outputDeviceType === audio.DeviceType.BLUETOOTH_SCO ||
      this.outputDeviceType === audio.DeviceType.HEARING_AID;
  }

  private deviceSymbol(): Resource {
    if (this.isWirelessDevice()) {
      return $r('sys.symbol.bluetooth_earphone');
    }
    if (this.outputDeviceType === audio.DeviceType.WIRED_HEADSET ||
      this.outputDeviceType === audio.DeviceType.WIRED_HEADPHONES ||
      this.outputDeviceType === audio.DeviceType.USB_HEADSET) {
      return $r('sys.symbol.headphones');
    }
    return $r('sys.symbol.speaker_wave_2');
  }

  private handleSpatialSelect(targetMode: number): void {
    if (targetMode === this.spatialUiMode) {
      return;
    }
    const modeLabel = targetMode === 0 ? '关闭' : (targetMode === 1 ? '固定' : '头部跟踪');
    this.spatialUiMode = targetMode;
    if (!this.spatialSupported && targetMode > 0) {
      this.onNotify('当前输出设备（' + this.outputDeviceName + '）未上报空间音频能力，请连接支持空间音频的耳机并在系统控制中心切换');
      return;
    }
    this.onNotify('鸿蒙暂未对三方开放耳机空间音频写入接口；请在系统控制中心长按耳机音量条切换为「' + modeLabel + '」');
  }

  @Builder
  private castRowBuilder() {
    Row({ space: 12 }) {
      Row() {
        SymbolGlyph($r('sys.symbol.music_note_radiowaves_left_and_right'))
          .fontSize(20)
          .fontColor([this.t().text]);
      }
      .width(34)
      .height(34)
      .borderRadius(17)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.t().surfaceAlt);

      Text('音频投播')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.t().text)
        .layoutWeight(1);

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(15)
        .fontColor([this.t().muted]);
    }
    .width('100%')
    .height(58)
    .padding({ left: 14, right: 14 })
    .borderRadius(RADIUS_CARD)
    .backgroundColor(this.t().cardBg)
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private spatialOption(mode: number, icon: Resource, label: string) {
    Column({ space: 6 }) {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([this.spatialUiMode === mode ? this.t().accent : this.t().textSecondary]);
      Text(label)
        .fontSize(12)
        .fontWeight(this.spatialUiMode === mode ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.spatialUiMode === mode ? this.t().accent : this.t().muted);
    }
    .layoutWeight(1)
    .height(70)
    .justifyContent(FlexAlign.Center)
    .borderRadius(14)
    .backgroundColor(this.spatialUiMode === mode ? this.t().accentSoftBg : 'transparent')
    .onClick(() => this.handleSpatialSelect(mode));
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Hidden system AVVolumePanel bridges our custom Huawei-Music slider directly to real HarmonyOS media volume.
      if (this.panelTargetVolume >= 0) {
        AVVolumePanel({
          volumeLevel: this.panelTargetVolume,
          volumeParameter: { position: { x: -1000, y: -1000 } }
        })
          .width(1)
          .height(1)
          .opacity(0)
          .hitTestBehavior(HitTestMode.None);
      }

      // Clean dim scrim
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrim)
        .onClick(() => this.onClose());

      Column({ space: 14 }) {
        // Sheet Header: 投播与协同  [?] [×]
        Row({ space: 10 }) {
          Text('投播与协同')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().text)
            .layoutWeight(1);

          Row() {
            SymbolGlyph($r('sys.symbol.questionmark_circle'))
              .fontSize(19)
              .fontColor([this.t().textSecondary]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().closeBtnBg)
          .accessibilityText('投播与协同说明')
          .onClick(() => {
            this.helpVisible = !this.helpVisible;
          });

          Row() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .fontColor([this.t().text]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().closeBtnBg)
          .accessibilityText('关闭投播与协同')
          .onClick(() => this.onClose());
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        if (this.helpVisible) {
          Text('音频投播与设备音量已接入鸿蒙官方 AVSession AVCastPicker 与 AudioKit AVVolumePanel；空间音频状态实时同步系统检测结果，固件模式切换受系统权限限制，需在控制中心或蓝牙设置中调整。')
            .fontSize(12)
            .lineHeight(18)
            .fontColor(this.t().textSecondary)
            .padding(12)
            .borderRadius(12)
            .backgroundColor(this.t().surfaceInset)
            .width('100%');
        }

        // Section 1: 音频投播
        Column({ space: 8 }) {
          Text('音频投播')
            .fontSize(13)
            .fontColor(this.t().muted)
            .padding({ left: 4 });

          Stack() {
            AVCastPicker({
              normalColor: this.t().text,
              activeColor: this.t().accent,
              pickerStyle: AVCastPickerStyle.STYLE_PANEL,
              colorMode: this.isDark ? AVCastPickerColorMode.DARK : AVCastPickerColorMode.LIGHT,
              sessionType: 'audio',
              customPicker: (): void => this.castRowBuilder()
            })
              .width('100%')
              .height(58);
          }
          .width('100%')
          .height(58);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        // Section 2: 设备协同
        Column({ space: 8 }) {
          Text('设备协同')
            .fontSize(13)
            .fontColor(this.t().muted)
            .padding({ left: 4 });

          Column({ space: 16 }) {
            Row({ space: 12 }) {
              Row() {
                SymbolGlyph(this.deviceSymbol())
                  .fontSize(22)
                  .fontColor([this.isWirelessDevice() ? this.t().accent : this.t().text]);
              }
              .width(36)
              .height(36)
              .borderRadius(18)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(this.t().surfaceAlt);

              Column({ space: 3 }) {
                Text((this.isWirelessDevice() ? '已协同：' : '当前输出：') + this.outputDeviceName)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().text)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
                Text(this.isWirelessDevice() ? '便捷操控 高清聆听' : '点击上方「音频投播」切换耳机或音箱')
                  .fontSize(12)
                  .fontColor(this.t().muted)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);
            }
            .width('100%')
            .alignItems(VerticalAlign.Center);

            // Official-style thick capsule volume slider synced to HarmonyOS media volume
            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.speaker_wave_1'))
                .fontSize(18)
                .fontColor([this.t().muted]);

              Slider({
                value: this.volumeLevel,
                min: this.minVolume,
                max: this.maxVolume,
                step: 1,
                style: SliderStyle.InSet
              })
                .layoutWeight(1)
                .trackThickness(14)
                .blockSize({ width: 14, height: 14 })
                .blockColor('#FFFFFF')
                .trackColor(this.isDark ? '#3DFFFFFF' : '#24111C16')
                .selectedColor(this.t().accent)
                .accessibilityText('媒体音量')
                .onChange((val: number, mode: SliderChangeMode) => {
                  const rounded = Math.max(this.minVolume, Math.min(this.maxVolume, Math.round(val)));
                  this.volumeLevel = rounded;
                  if (mode === SliderChangeMode.Moving || mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                    this.panelTargetVolume = rounded;
                  }
                });

              SymbolGlyph($r('sys.symbol.speaker_wave_3'))
                .fontSize(18)
                .fontColor([this.t().muted]);
            }
            .width('100%')
            .alignItems(VerticalAlign.Center);
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 14 })
          .borderRadius(RADIUS_CARD)
          .backgroundColor(this.t().cardBg);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        // Section 3: 声音 -> 高清空间音频
        Column({ space: 8 }) {
          Row() {
            Text('声音')
              .fontSize(13)
              .fontColor(this.t().muted)
              .padding({ left: 4 });
            Blank();
            Text(this.spatialEnabled ? '系统空间音频已开启' : (this.spatialSupported ? '设备支持空间音频' : '系统控制中心可调'))
              .fontSize(11)
              .fontColor(this.spatialEnabled ? this.t().accent : this.t().muted);
          }
          .width('100%');

          Column({ space: 14 }) {
            Text('高清空间音频')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().text)
              .width('100%');

            Row({ space: 4 }) {
              this.spatialOption(0, $r('sys.symbol.spatial_off'), '关闭');
              this.spatialOption(1, $r('sys.symbol.spatial_fix'), '固定');
              this.spatialOption(2, $r('sys.symbol.move_spatial'), '头部跟踪');
            }
            .width('100%')
            .padding(4)
            .borderRadius(16)
            .backgroundColor(this.t().surfaceInset);
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 16 })
          .borderRadius(RADIUS_CARD)
          .backgroundColor(this.t().cardBg);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 20, bottom: Math.max(24, this.navIndicatorHeight + 16) })
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor(this.t().sheetBg)
      .clip(true)
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.translate({ y: 360 }).combine(TransitionEffect.OPACITY)
            .animation({ curve: curves.springMotion(0.32, 0.88) }),
          TransitionEffect.translate({ y: 260 }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 135, curve: Curve.EaseIn })
        )
      );
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.EaseOut }),
        TransitionEffect.OPACITY.animation({ duration: 120, curve: Curve.EaseIn })
      )
    );
  }
}
