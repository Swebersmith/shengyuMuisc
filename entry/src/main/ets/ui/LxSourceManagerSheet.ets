import { curves } from '@kit.ArkUI';
import {
  emptyLxRuntimeStatus,
  LxProbeResult,
  LxRuntimeStatus,
  LxScriptRecord,
  LxSourcePlatformInfo
} from '../music/LxSourceEngine';
import { lxQualityDisplayLabel, sourceLabel } from '../music/Songs';
import { getAppTheme, ThemePalette } from './AppTheme';
import { RADIUS_CARD, RADIUS_PILL, RADIUS_SHEET } from './HdsModifiers';

@Component
export struct LxSourceManagerSheet {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop scripts: LxScriptRecord[] = [];
  @Prop activeScriptId: string = '';
  @Prop runtimeStatus: LxRuntimeStatus = emptyLxRuntimeStatus();
  @Prop busy: boolean = false;
  @Prop testing: boolean = false;
  @Prop probeResult: LxProbeResult = { ok: false, latencyMs: 0, detail: '', resolvedQuality: '' };
  @Prop navIndicatorHeight: number = 20;

  @State private importTab: number = 0; // 0 = 本地文件, 1 = 在线链接, 2 = 粘贴脚本
  @State private urlDraft: string = '';
  @State private codeDraft: string = '';
  @State private nameDraft: string = '';

  onClose: () => void = () => {};
  onPickLocalFile: () => void = () => {};
  onImportUrl: (url: string) => void = () => {};
  onImportRawCode: (code: string, fallbackName: string) => void = () => {};
  onActivateScript: (id: string) => void = () => {};
  onDeactivateScript: () => void = () => {};
  onReloadActive: () => void = () => {};
  onRefreshFromUrl: (record: LxScriptRecord) => void = () => {};
  onDeleteScript: (id: string) => void = () => {};
  onTestActive: () => void = () => {};
  onOpenExternalUrl: (targetUrl: string) => void = () => {};

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  private bestQualityOf(platforms: LxSourcePlatformInfo[]): string {
    const order = ['flac24bit', 'hires', 'master', 'flac', '320k', '128k'];
    for (const q of order) {
      for (const p of platforms) {
        if (p.qualitys.includes(q)) {
          return lxQualityDisplayLabel(q);
        }
      }
    }
    return '';
  }

  private statusColor(): string {
    if (this.runtimeStatus.state === 'ready') {
      return this.t().accent;
    }
    if (this.runtimeStatus.state === 'error') {
      return this.t().errorText;
    }
    if (this.runtimeStatus.state === 'loading') {
      return this.t().warnText;
    }
    return this.t().muted;
  }

  private statusBadgeText(): string {
    if (this.runtimeStatus.state === 'ready') {
      return '已就绪';
    }
    if (this.runtimeStatus.state === 'error') {
      return '初始化失败';
    }
    if (this.runtimeStatus.state === 'loading') {
      return '初始化中…';
    }
    return '未启用';
  }

  @Builder
  private importSegmentButton(label: string, idx: number) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.importTab === idx ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.importTab === idx ? this.t().onAccent : this.t().muted)
      .layoutWeight(1)
      .height(32)
      .textAlign(TextAlign.Center)
      .borderRadius(16)
      .backgroundColor(this.importTab === idx ? this.t().accent : 'transparent')
      .onClick(() => {
        this.importTab = idx;
      });
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrim)
        .onClick(() => this.onClose());

      Column({ space: 14 }) {
        // Header
        Row({ space: 10 }) {
          Row() {
            SymbolGlyph($r('sys.symbol.music_note_list')).fontSize(18).fontColor([this.t().accent]);
          }
          .width(34)
          .height(34)
          .borderRadius(12)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().accentSoftBg);

          Column({ space: 2 }) {
            Text('LX Music 自定义音源')
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().text);
            Text('兼容洛雪音乐标准 .js 音源 · 支持五大平台原生无损播放')
              .fontSize(11)
              .fontColor(this.t().muted);
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);

          Row() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(15).fontColor([this.t().text]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().closeBtnBg)
          .accessibilityText('关闭 LX 音源管理')
          .onClick(() => this.onClose());
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        Scroll() {
          Column({ space: 14 }) {
            // Card 1: Active Runtime Diagnostics
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Text('当前运行状态')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().text)
                  .layoutWeight(1);
                Text(this.statusBadgeText())
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.statusColor())
                  .padding({ left: 9, right: 9, top: 3, bottom: 3 })
                  .borderRadius(10)
                  .backgroundColor(this.t().surfaceInset);
              }
              .width('100%')
              .alignItems(VerticalAlign.Center);

              Text(this.runtimeStatus.message || '尚未启用任何 LX Music 音源脚本')
                .fontSize(12)
                .lineHeight(18)
                .fontColor(this.runtimeStatus.state === 'error' ? this.t().errorText : this.t().muted)
                .width('100%');

              if (this.runtimeStatus.platforms.length > 0) {
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.runtimeStatus.platforms, (plat: LxSourcePlatformInfo) => {
                    Text(sourceLabel(plat.key) + (plat.qualitys.length > 0
                      ? ' · ' + lxQualityDisplayLabel(plat.qualitys[plat.qualitys.length - 1]) : ''))
                      .fontSize(11)
                      .fontColor(this.t().accent)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .borderRadius(8)
                      .backgroundColor(this.t().accentSoftBg)
                      .margin({ right: 6, bottom: 6 });
                  }, (plat: LxSourcePlatformInfo) => 'rt:' + plat.key);
                }
                .width('100%');
              }

              if (this.runtimeStatus.updateLog) {
                Column({ space: 6 }) {
                  Text('音源更新提示')
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().warnText);
                  Text(this.runtimeStatus.updateLog)
                    .fontSize(11)
                    .lineHeight(16)
                    .fontColor(this.t().textSecondary)
                    .maxLines(4)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  if (this.runtimeStatus.updateUrl) {
                    Text('前往查看更新 ›')
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.t().accent)
                      .onClick(() => this.onOpenExternalUrl(this.runtimeStatus.updateUrl));
                  }
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding(10)
                .borderRadius(10)
                .backgroundColor(this.isDark ? '#29241B' : '#FFF4E4');
              }

              if (this.activeScriptId) {
                Row({ space: 8 }) {
                  Button(this.testing ? '解析测速中…' : '解析测速验证', { type: ButtonType.Capsule, stateEffect: false })
                    .layoutWeight(1)
                    .height(36)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.t().onAccent)
                    .backgroundColor(this.t().accent)
                    .enabled(!this.testing && this.runtimeStatus.state === 'ready')
                    .onClick(() => this.onTestActive());

                  Button('重新初始化', { type: ButtonType.Capsule, stateEffect: false })
                    .height(36)
                    .padding({ left: 14, right: 14 })
                    .fontSize(12)
                    .fontColor(this.t().text)
                    .backgroundColor(this.t().surfaceAlt)
                    .onClick(() => this.onReloadActive());
                }
                .width('100%');

                if (this.probeResult.detail) {
                  Text((this.probeResult.ok ? '✓ ' : '✗ ') + this.probeResult.detail)
                    .fontSize(12)
                    .fontColor(this.probeResult.ok ? this.t().accent : this.t().errorText)
                    .width('100%');
                }
              }
            }
            .width('100%')
            .padding(14)
            .borderRadius(RADIUS_CARD)
            .backgroundColor(this.t().cardBg);

            // Card 2: 3-Way Import Panel
            Column({ space: 12 }) {
              Text('导入新的 LX 音源')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().text)
                .width('100%');

              Row({ space: 4 }) {
                this.importSegmentButton('本地 .js 文件', 0);
                this.importSegmentButton('在线脚本链接', 1);
                this.importSegmentButton('粘贴脚本代码', 2);
              }
              .width('100%')
              .padding(3)
              .borderRadius(RADIUS_PILL)
              .backgroundColor(this.t().inputBg);

              if (this.importTab === 0) {
                Column({ space: 8 }) {
                  Button(this.busy ? '读取中…' : '选择手机中的 .js 音源文件', { type: ButtonType.Capsule, stateEffect: false })
                    .width('100%')
                    .height(42)
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().onAccent)
                    .backgroundColor(this.t().accent)
                    .enabled(!this.busy)
                    .onClick(() => this.onPickLocalFile());
                  Text('支持从浏览器、微信、QQ 或网盘下载到本机的标准 LX Music 自定义音源脚本（.js / .txt）。')
                    .fontSize(11)
                    .lineHeight(17)
                    .fontColor(this.t().muted)
                    .width('100%');
                }
                .width('100%');
              } else if (this.importTab === 1) {
                Column({ space: 8 }) {
                  TextInput({ text: this.urlDraft, placeholder: '输入 .js 音源直链（自动兼容 GitHub 链接）' })
                    .width('100%')
                    .height(42)
                    .type(InputType.URL)
                    .fontSize(13)
                    .fontColor(this.t().text)
                    .placeholderColor(this.t().muted)
                    .caretColor(this.t().accent)
                    .backgroundColor(this.t().inputBg)
                    .borderRadius(12)
                    .onChange((val: string) => {
                      this.urlDraft = val;
                    });

                  Button(this.busy ? '下载解析中…' : '在线下载并导入', { type: ButtonType.Capsule, stateEffect: false })
                    .width('100%')
                    .height(40)
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().onAccent)
                    .backgroundColor(this.t().accent)
                    .enabled(!this.busy && this.urlDraft.trim().length > 8)
                    .onClick(() => {
                      const target = this.urlDraft.trim();
                      if (target) {
                        this.onImportUrl(target);
                        this.urlDraft = '';
                      }
                    });
                }
                .width('100%');
              } else {
                Column({ space: 8 }) {
                  TextInput({ text: this.nameDraft, placeholder: '可选：自定义名称（留空则自动读取 @name）' })
                    .width('100%')
                    .height(38)
                    .fontSize(12)
                    .fontColor(this.t().text)
                    .placeholderColor(this.t().muted)
                    .caretColor(this.t().accent)
                    .backgroundColor(this.t().inputBg)
                    .borderRadius(10)
                    .onChange((val: string) => {
                      this.nameDraft = val;
                    });

                  TextArea({ text: this.codeDraft, placeholder: '粘贴完整 LX Music 自定义源 JS 脚本内容…' })
                    .width('100%')
                    .height(110)
                    .fontSize(11)
                    .fontColor(this.t().text)
                    .placeholderColor(this.t().muted)
                    .caretColor(this.t().accent)
                    .backgroundColor(this.t().inputBg)
                    .borderRadius(10)
                    .onChange((val: string) => {
                      this.codeDraft = val;
                    });

                  Button(this.busy ? '解析中…' : '解析并导入脚本', { type: ButtonType.Capsule, stateEffect: false })
                    .width('100%')
                    .height(40)
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().onAccent)
                    .backgroundColor(this.t().accent)
                    .enabled(!this.busy && this.codeDraft.trim().length > 20)
                    .onClick(() => {
                      const code = this.codeDraft.trim();
                      if (code) {
                        this.onImportRawCode(code, this.nameDraft.trim());
                        this.codeDraft = '';
                        this.nameDraft = '';
                      }
                    });
                }
                .width('100%');
              }
            }
            .width('100%')
            .padding(14)
            .borderRadius(RADIUS_CARD)
            .backgroundColor(this.t().cardBg);

            // Card 3: Installed LX Sources List
            Column({ space: 10 }) {
              Row() {
                Text('已导入音源 (' + this.scripts.length + ')')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().text)
                  .layoutWeight(1);
                if (this.activeScriptId) {
                  Text('停用全部')
                    .fontSize(12)
                    .fontColor(this.t().muted)
                    .onClick(() => this.onDeactivateScript());
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center);

              if (this.scripts.length === 0) {
                Column({ space: 6 }) {
                  Text('暂未导入 LX Music 音源脚本')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.t().text);
                  Text('导入任意洛雪音乐自定义源（.js）后，可直接在声屿内搜索并原生播放网易云、QQ音乐、酷狗、酷我、咪咕五大平台高品质/无损音乐，并自动为网易云歌单提供智能换源解析。')
                    .fontSize(12)
                    .lineHeight(18)
                    .fontColor(this.t().muted)
                    .textAlign(TextAlign.Center);
                }
                .width('100%')
                .padding({ top: 18, bottom: 18, left: 10, right: 10 })
                .borderRadius(14)
                .backgroundColor(this.t().surfaceInset);
              } else {
                ForEach(this.scripts, (item: LxScriptRecord) => {
                  Column({ space: 8 }) {
                    Row({ space: 8 }) {
                      Column({ space: 3 }) {
                        Row({ space: 6 }) {
                          Text(item.name)
                            .fontSize(15)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(this.t().text)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis });
                          Text('v' + item.version)
                            .fontSize(10)
                            .fontColor(this.t().accent)
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(6)
                            .backgroundColor(this.t().accentSoftBg);
                        }
                        Text('作者：' + item.author + (item.sourceUrl ? ' · 在线导入' : ' · 本地导入'))
                          .fontSize(11)
                          .fontColor(this.t().muted)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis });
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1);

                      Button(item.id === this.activeScriptId ? '已启用' : '启用', { type: ButtonType.Capsule, stateEffect: false })
                        .height(30)
                        .padding({ left: 14, right: 14 })
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(item.id === this.activeScriptId ? this.t().onAccent : this.t().text)
                        .backgroundColor(item.id === this.activeScriptId ? this.t().accent : this.t().surfaceAlt)
                        .onClick(() => {
                          if (item.id === this.activeScriptId) {
                            this.onDeactivateScript();
                          } else {
                            this.onActivateScript(item.id);
                          }
                        });
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center);

                    if (item.description) {
                      Text(item.description)
                        .fontSize(12)
                        .lineHeight(17)
                        .fontColor(this.t().textSecondary)
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%');
                    }

                    Row({ space: 14 }) {
                      if (item.id === this.activeScriptId && this.runtimeStatus.state === 'ready' &&
                        this.bestQualityOf(this.runtimeStatus.platforms)) {
                        Text('最高 ' + this.bestQualityOf(this.runtimeStatus.platforms))
                          .fontSize(11)
                          .fontColor(this.t().accent);
                      }
                      Blank();
                      if (item.sourceUrl) {
                        Text('检查更新')
                          .fontSize(12)
                          .fontColor(this.t().qqAccent)
                          .onClick(() => this.onRefreshFromUrl(item));
                      }
                      if (item.homepage && /^https?:\/\//i.test(item.homepage)) {
                        Text('主页')
                          .fontSize(12)
                          .fontColor(this.t().muted)
                          .onClick(() => this.onOpenExternalUrl(item.homepage));
                      }
                      Text('删除')
                        .fontSize(12)
                        .fontColor(this.t().errorText)
                        .onClick(() => this.onDeleteScript(item.id));
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center);
                  }
                  .width('100%')
                  .padding(13)
                  .borderRadius(14)
                  .backgroundColor(item.id === this.activeScriptId
                    ? (this.isDark ? '#22362B' : '#E7F6EC')
                    : this.t().surface)
                  .border({
                    width: item.id === this.activeScriptId ? 1 : 0.6,
                    color: item.id === this.activeScriptId ? this.t().accent : this.t().line
                  });
                }, (item: LxScriptRecord) => item.id);
              }
            }
            .width('100%')
            .padding(14)
            .borderRadius(RADIUS_CARD)
            .backgroundColor(this.t().cardBg);
          }
          .width('100%')
          .padding({ bottom: 12 });
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);
      }
      .width('100%')
      .height('88%')
      .padding({ left: 16, right: 16, top: 18, bottom: Math.max(16, this.navIndicatorHeight + 8) })
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET, bottomLeft: 0, bottomRight: 0 })
      .backgroundColor(this.t().sheetBg)
      .clip(true)
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.translate({ y: 420 }).combine(TransitionEffect.OPACITY)
            .animation({ curve: curves.springMotion(0.32, 0.88) }),
          TransitionEffect.translate({ y: 300 }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 125, curve: Curve.EaseIn })
        )
      );
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut }),
        TransitionEffect.OPACITY.animation({ duration: 115, curve: Curve.EaseIn })
      )
    );
  }
}
