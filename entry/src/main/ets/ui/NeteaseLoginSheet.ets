import { curves } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import {
  hasNeteaseLoginCookie,
  NeteaseAccount,
  NeteaseAuthService
} from '../music/NeteaseAuth';
import { getAppTheme, ThemePalette } from './AppTheme';
import { RADIUS_CARD, RADIUS_PILL, RADIUS_SHEET } from './HdsModifiers';

@Component
export struct NeteaseLoginSheet {
  @StorageProp('isDarkTheme') private isDark: boolean = true;
  @Prop statusBarHeight: number = 36;
  @Prop navIndicatorHeight: number = 20;

  private t(): ThemePalette {
    return getAppTheme(this.isDark);
  }

  @State private tab: number = 0; // 0 = 扫码登录, 1 = 官方网页登录 (单机手机推荐)
  @State private qrUrl: string = '';
  @State private qrUnikey: string = '';
  @State private qrStatusText: string = '正在生成网易云登录二维码…';
  @State private qrScanNickname: string = '';
  @State private qrScanAvatar: string = '';
  @State private qrExpired: boolean = false;
  @State private verifying: boolean = false;
  @State private errorText: string = '';
  @State private webLoading: boolean = true;

  private auth: NeteaseAuthService = new NeteaseAuthService();
  private webController: webview.WebviewController = new webview.WebviewController();
  private pollTimer: number = -1;
  private webCookieTimer: number = -1;
  private completed: boolean = false;

  onClose: () => void = () => {};
  onLoginSuccess: (account: NeteaseAccount) => void = () => {};

  aboutToAppear(): void {
    this.startQrFlow();
  }

  aboutToDisappear(): void {
    this.stopAllTimers();
  }

  private stopAllTimers(): void {
    if (this.pollTimer >= 0) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
    if (this.webCookieTimer >= 0) {
      clearInterval(this.webCookieTimer);
      this.webCookieTimer = -1;
    }
  }

  private switchTab(nextTab: number): void {
    if (this.tab === nextTab) {
      return;
    }
    this.errorText = '';
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.84) }, () => {
      this.tab = nextTab;
    });
    if (nextTab === 0) {
      if (this.webCookieTimer >= 0) {
        clearInterval(this.webCookieTimer);
        this.webCookieTimer = -1;
      }
      if (!this.qrUrl || this.qrExpired) {
        this.startQrFlow();
      } else {
        this.startQrPolling();
      }
    } else {
      if (this.pollTimer >= 0) {
        clearInterval(this.pollTimer);
        this.pollTimer = -1;
      }
      this.startWebCookieWatcher();
    }
  }

  private async startQrFlow(): Promise<void> {
    if (this.pollTimer >= 0) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
    this.qrUrl = '';
    this.qrUnikey = '';
    this.qrExpired = false;
    this.qrScanNickname = '';
    this.qrScanAvatar = '';
    this.errorText = '';
    this.qrStatusText = '正在生成网易云登录二维码…';
    try {
      const res = await this.auth.createQrKey();
      this.qrUnikey = res.unikey;
      this.qrUrl = res.qrUrl;
      this.qrStatusText = '请使用网易云音乐 App 扫一扫确认登录';
      this.startQrPolling();
    } catch (e) {
      this.qrExpired = true;
      this.qrStatusText = '二维码获取失败';
      this.errorText = (e as Error).message || '请检查网络连接后重试。';
    }
  }

  private startQrPolling(): void {
    if (this.pollTimer >= 0) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
    if (!this.qrUnikey || this.completed) {
      return;
    }
    const targetKey = this.qrUnikey;
    this.pollTimer = setInterval(() => {
      if (this.completed || this.tab !== 0 || this.qrUnikey !== targetKey || this.verifying) {
        return;
      }
      this.auth.checkQrStatus(targetKey).then((res) => {
        if (this.completed || this.qrUnikey !== targetKey) {
          return;
        }
        if (res.code === 800) {
          this.qrExpired = true;
          this.qrStatusText = '二维码已过期，点击刷新重新扫码';
          if (this.pollTimer >= 0) {
            clearInterval(this.pollTimer);
            this.pollTimer = -1;
          }
        } else if (res.code === 802) {
          this.qrScanNickname = res.nickname;
          this.qrScanAvatar = res.avatarUrl;
          this.qrStatusText = (res.nickname ? res.nickname + ' ' : '') + '已扫码，请在网易云 App 点击确认';
        } else if (res.code === 803 && res.cookie) {
          this.stopAllTimers();
          this.finishLoginWithCookie(res.cookie);
        }
      }).catch(() => {});
    }, 2000);
  }

  private startWebCookieWatcher(): void {
    if (this.webCookieTimer >= 0) {
      clearInterval(this.webCookieTimer);
      this.webCookieTimer = -1;
    }
    this.webCookieTimer = setInterval(() => {
      if (this.completed || this.tab !== 1 || this.verifying) {
        return;
      }
      this.tryReadWebCookie(false);
    }, 1800);
  }

  private tryReadWebCookie(showErrorIfMissing: boolean): void {
    if (this.completed || this.verifying) {
      return;
    }
    try {
      const c1 = webview.WebCookieManager.fetchCookieSync('https://music.163.com') || '';
      const c2 = webview.WebCookieManager.fetchCookieSync('https://interface.music.163.com') || '';
      const merged = [c1, c2].filter((s) => s.length > 0).join('; ');
      if (hasNeteaseLoginCookie(merged)) {
        this.stopAllTimers();
        this.finishLoginWithCookie(merged);
        return;
      }
      if (showErrorIfMissing) {
        this.errorText = '暂未检测到登录状态，请先在下方网页完成网易云登录后再点击同步。';
      }
    } catch (_) {
      if (showErrorIfMissing) {
        this.errorText = '读取网页登录凭证失败，请尝试切换扫码登录。';
      }
    }
  }

  private async finishLoginWithCookie(cookie: string): Promise<void> {
    if (this.completed || this.verifying) {
      return;
    }
    this.verifying = true;
    this.errorText = '';
    this.qrStatusText = '正在同步你的网易云账号与红心歌单…';
    try {
      const account = await this.auth.fetchAccountWithCookie(cookie);
      this.completed = true;
      this.stopAllTimers();
      this.onLoginSuccess(account);
    } catch (e) {
      this.verifying = false;
      this.errorText = (e as Error).message || '验证网易云登录状态失败，请重试。';
      if (this.tab === 0) {
        this.startQrFlow();
      } else {
        this.startWebCookieWatcher();
      }
    }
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
          Column({ space: 3 }) {
            Text('登录网易云音乐').fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.t().text);
            Text('登录后红心收藏将实时同步至你的网易云「我喜欢的音乐」')
              .fontSize(12)
              .fontColor(this.t().muted);
          }.alignItems(HorizontalAlign.Start).layoutWeight(1);

          Row() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([this.t().text]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.t().closeBtnBg)
          .accessibilityText('关闭登录面板')
          .onClick(() => this.onClose());
        }.width('100%');

        // Login Mode Switcher (QR vs Official Web Login)
        Row({ space: 6 }) {
          Button('扫码登录', { type: ButtonType.Capsule, stateEffect: false })
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .fontWeight(this.tab === 0 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.tab === 0 ? this.t().onAccent : this.t().muted)
            .backgroundColor(this.tab === 0 ? this.t().accent : 'transparent')
            .onClick(() => this.switchTab(0));
          Button('网页登录（推荐本机）', { type: ButtonType.Capsule, stateEffect: false })
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .fontWeight(this.tab === 1 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.tab === 1 ? this.t().onAccent : this.t().muted)
            .backgroundColor(this.tab === 1 ? this.t().accent : 'transparent')
            .onClick(() => this.switchTab(1));
        }
        .width('100%')
        .padding(4)
        .borderRadius(RADIUS_PILL)
        .backgroundColor(this.t().surfaceInset);

        if (this.errorText) {
          Text(this.errorText)
            .fontSize(12)
            .fontColor(this.t().warnText)
            .lineHeight(18)
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor(this.isDark ? '#2B2017' : '#FFF4E4');
        }

        if (this.tab === 0) {
          Column({ space: 14 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column() {
                if (this.qrUrl) {
                  QRCode(this.qrUrl)
                    .width(184)
                    .height(184)
                    .color('#111111')
                    .backgroundColor('#FFFFFF');
                } else {
                  LoadingProgress().width(36).height(36).color(this.t().accent);
                }
              }
              .width(208)
              .height(208)
              .borderRadius(RADIUS_CARD)
              .justifyContent(FlexAlign.Center)
              .backgroundColor('#FFFFFF')
              .border(this.isDark ? { width: 0 } : { width: 1, color: this.t().line });

              if (this.qrExpired || this.verifying) {
                Column({ space: 8 }) {
                  if (this.verifying) {
                    LoadingProgress().width(30).height(30).color(this.t().accent);
                    Text('正在同步账号…').fontSize(12).fontColor('#F1F7F3');
                  } else {
                    Text('二维码已失效').fontSize(13).fontWeight(FontWeight.Bold).fontColor('#F1F7F3');
                    Button('刷新二维码', { type: ButtonType.Capsule })
                      .height(32)
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().onAccent)
                      .backgroundColor(this.t().accent)
                      .onClick(() => this.startQrFlow());
                  }
                }
                .width(208)
                .height(208)
                .borderRadius(RADIUS_CARD)
                .justifyContent(FlexAlign.Center)
                .backgroundColor('#CC0E1411');
              }
            }

            if (this.qrScanAvatar || this.qrScanNickname) {
              Row({ space: 10 }) {
                if (this.qrScanAvatar) {
                  Image(this.qrScanAvatar)
                    .width(34)
                    .height(34)
                    .borderRadius(17)
                    .objectFit(ImageFit.Cover);
                }
                Text(this.qrStatusText).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.t().accent);
              }.alignItems(VerticalAlign.Center);
            } else {
              Text(this.qrStatusText)
                .fontSize(13)
                .fontColor(this.t().text)
                .textAlign(TextAlign.Center);
            }

            Text('提示：若只有当前一部手机，可截图后在网易云音乐 App 扫一扫，或直接切换上方「网页登录」用手机号验证码登录。')
              .fontSize(11)
              .fontColor(this.t().muted)
              .lineHeight(17)
              .textAlign(TextAlign.Center)
              .padding({ left: 8, right: 8 });

            Row({ space: 10 }) {
              Button('刷新二维码', { type: ButtonType.Capsule })
                .height(36)
                .fontSize(13)
                .fontColor(this.t().text)
                .backgroundColor(this.t().surfaceAlt)
                .onClick(() => this.startQrFlow());
              Button('改用网页登录', { type: ButtonType.Capsule })
                .height(36)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().onAccent)
                .backgroundColor(this.t().accent)
                .onClick(() => this.switchTab(1));
            }
          }
          .width('100%')
          .padding({ top: 14, bottom: 16 })
          .alignItems(HorizontalAlign.Center);
        } else {
          Column({ space: 10 }) {
            Stack({ alignContent: Alignment.Center }) {
              Web({ src: 'https://music.163.com/m/login', controller: this.webController })
                .width('100%')
                .height(390)
                .javaScriptAccess(true)
                .domStorageAccess(true)
                .databaseAccess(true)
                .mixedMode(MixedMode.Compatible)
                .onPageBegin(() => {
                  this.webLoading = true;
                })
                .onPageEnd(() => {
                  this.webLoading = false;
                  this.tryReadWebCookie(false);
                });
              if (this.webLoading) {
                LoadingProgress().width(32).height(32).color(this.t().accent);
              }
            }
            .width('100%')
            .height(390)
            .borderRadius(RADIUS_CARD)
            .clip(true)
            .backgroundColor(this.t().surfaceInset);

            Row({ space: 10 }) {
              Text('登录完成后会自动识别账号，也可手动点击同步')
                .fontSize(11)
                .fontColor(this.t().muted)
                .layoutWeight(1);
              Button(this.verifying ? '同步中…' : '我已登录，同步', { type: ButtonType.Capsule })
                .height(34)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().onAccent)
                .backgroundColor(this.t().accent)
                .enabled(!this.verifying)
                .onClick(() => this.tryReadWebCookie(true));
            }.width('100%').alignItems(VerticalAlign.Center);
          }.width('100%');
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 18, bottom: Math.max(20, this.navIndicatorHeight + 12) })
      .borderRadius({ topLeft: RADIUS_SHEET, topRight: RADIUS_SHEET })
      .backgroundColor(this.t().sheetBg)
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 40 }))
            .animation({ curve: curves.springMotion(0.32, 0.88) }),
          TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 28 }))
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
