import { webview } from '@kit.ArkWeb';
import { BetaCampusRechargeService } from '../../services/BetaCampusRechargeService';
import { HttpClientService } from '../../services/HttpClientService';
import { NativeSystemService } from '../../services/NativeSystemService';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { ShuYoTopBar } from '../../components/ShuYoCommonViews';

@Builder
export function BetaCampusRechargePageBuilder(): void {
  BetaCampusRechargePage()
}

@ComponentV2
export struct BetaCampusRechargePage {
  @Local navStack: NavPathStack = new NavPathStack();
  @Local epayUrlInput: string = '';
  @Local rememberLink: boolean = false;
  @Local showEntryPanel: boolean = true;
  @Local customAmountInput: string = '';
  @Local isPageLoading: boolean = false;
  @Local isOnEpayPage: boolean = false;
  @Local currentWebUrl: string = '';
  @Local statusText: string = '';
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private webController: webview.WebviewController = new webview.WebviewController();
  private readonly quickAmounts: string[] = ['1', '5', '15', '30', '50'];

  aboutToAppear(): void {
    const saved = BetaCampusRechargeService.loadSavedEpayUrl();
    if (saved.length > 0) {
      this.epayUrlInput = saved;
      this.rememberLink = true;
    }
  }

  private showToast(msg: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg });
    } catch (_err) {
      // Ignore toast failure if page dismissed
    }
  }

  private loadUrlInWeb(targetUrl: string): void {
    if (!BetaCampusRechargeService.isAllowedWebViewUrl(targetUrl)) {
      this.showToast('已拦截非受信任的充值页面地址');
      return;
    }
    this.isPageLoading = true;
    this.statusText = '正在加载官方充值页面...';
    try {
      this.webController.loadUrl(targetUrl);
      this.showEntryPanel = false;
    } catch (_err) {
      this.isPageLoading = false;
      this.statusText = '页面加载失败，请稍后重试';
      this.showToast('充值页面加载失败');
    }
  }

  private handleLoadPastedLink(): void {
    const normalized = BetaCampusRechargeService.validateAndNormalizeEpayUrl(this.epayUrlInput);
    if (normalized.length === 0) {
      this.showToast('请输入有效的 https://pay.shu.edu.cn/EPAY/Home/Query?code=... 链接');
      return;
    }
    this.epayUrlInput = normalized;
    if (this.rememberLink) {
      BetaCampusRechargeService.saveEpayUrl(normalized);
    }
    this.loadUrlInWeb(normalized);
  }

  private handleRememberToggle(val: boolean): void {
    this.rememberLink = val;
    if (!val) {
      BetaCampusRechargeService.clearSavedLink();
      this.showToast('已清除本机加密保存的充值链接');
      return;
    }
    const normalized = BetaCampusRechargeService.validateAndNormalizeEpayUrl(this.epayUrlInput);
    if (normalized.length > 0) {
      BetaCampusRechargeService.saveEpayUrl(normalized);
      this.showToast('已加密保存至本机安全存储');
    }
  }

  private handleClearSavedLink(): void {
    this.epayUrlInput = '';
    this.rememberLink = false;
    this.isOnEpayPage = false;
    this.currentWebUrl = '';
    this.showEntryPanel = true;
    BetaCampusRechargeService.clearSavedLink();
    try {
      this.webController.loadUrl('about:blank');
    } catch (_err) {
      // Ignore reset failure
    }
    this.showToast('已清除充值链接与当前页面');
  }

  private handleConfirmCustomRecharge(): void {
    const check = BetaCampusRechargeService.validateCustomAmount(this.customAmountInput);
    if (!check.valid) {
      this.showToast(check.message);
      return;
    }
    if (!this.isOnEpayPage) {
      this.showToast('请先加载上海大学一卡通 EPAY 充值页面');
      return;
    }
    const amountLabel = check.normalized;
    this.getUIContext().showAlertDialog({
      title: `确认发起 ¥${amountLabel} 充值？`,
      message: '本功能为实验性功能（67级别）且安全性未知，谨慎使用。\n\n请在跳转后的微信 / 支付宝官方收银台再次核对收款商户与实付金额后再完成支付。',
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '确认下单',
        action: () => {
          this.executeCustomRechargeScript(amountLabel);
        }
      }
    });
  }

  private executeCustomRechargeScript(amountStr: string): void {
    const script = BetaCampusRechargeService.buildInjectedCustomAmountScript(amountStr);
    if (script.length === 0) {
      this.showToast('金额校验失败，已取消下单');
      return;
    }
    this.statusText = `正在向官方页面提交 ¥${amountStr} 充值请求...`;
    try {
      this.webController.runJavaScript(script, (err, result) => {
        if (err) {
          this.statusText = '脚本执行失败，请确认页面已加载完成';
          this.showToast('发起充值失败，请刷新页面后重试');
          return;
        }
        const rawRes = result !== undefined ? result.replace(new RegExp('^"|"$', 'g'), '') : '';
        if (rawRes.startsWith('OK:')) {
          this.statusText = `已提交 ¥${amountStr} 订单，等待跳回收银台核对金额`;
          this.showToast(`已调用官方下单接口（¥${amountStr}），请核对收银台金额`);
        } else if (rawRes.includes('ACCOUNT_NOT_READY')) {
          this.statusText = '账户信息尚未加载完成，请稍后再试';
          this.showToast('请等待一卡通账户信息加载完成后再试');
        } else {
          this.statusText = '当前页面不支持自定义下单，请确认已进入个人 EPAY 充值页';
          this.showToast('无法调用官方下单接口，请检查当前页面');
        }
      });
    } catch (_err) {
      this.statusText = '调用页面脚本异常，请重试';
      this.showToast('调用页面脚本失败');
    }
  }

  private isEpayUrl(url: string): boolean {
    const host = HttpClientService.extractHost(url).toLowerCase();
    const path = HttpClientService.extractPath(url).toLowerCase();
    return host === BetaCampusRechargeService.epayHost && path.startsWith('/epay');
  }

  build() {
    NavDestination() {
      Column() {
        ShuYoTopBar({
          headerTitle: '自定义金额充值 (Beta)',
          subtitleText: '实验性功能且安全性未知，谨慎使用',
          showBack: true,
          rightLabel: this.showEntryPanel ? '收起' : '链接',
          rightSymbolName: '',
          onBackTap: () => {
            this.navStack.pop();
          },
          onRightTap: () => {
            this.showEntryPanel = !this.showEntryPanel;
          }
        })

        // Always-visible risk warning banner
        Column({ space: 4 }) {
          Text('实验性功能（67级别）· 安全性未知，谨慎使用')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.warning)
          Text('仅调用校方官方 pay.shu.edu.cn/EPAY 页面的 PlaceOrder 流程；本应用不保存任何支付密码，请务必在最终微信 / 支付宝收银台核对收款方与实付金额。')
            .fontSize(11)
            .fontColor(this.store.colors.textSecondary)
          if (BetaCampusRechargeService.isSettlementWindowNow()) {
            Text('提醒：当前处于 23:00–01:00 每日清算时段，校方可能暂停充值服务。')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.colors.danger)
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor(this.store.colors.surface)
        .border({ width: { top: 0, bottom: 1, left: 0, right: 0 }, color: this.store.colors.warning })
        .alignItems(HorizontalAlign.Start)

        if (this.showEntryPanel) {
          Column({ space: 10 }) {
            TextInput({
              placeholder: '粘贴个人链接：https://pay.shu.edu.cn/EPAY/Home/Query?code=...',
              text: this.epayUrlInput
            })
              .height(40)
              .fontSize(12)
              .fontColor(this.store.colors.textPrimary)
              .backgroundColor(this.store.colors.surfaceAlt)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((val: string) => {
                this.epayUrlInput = val;
              })

            Row({ space: 8 }) {
              Button('加载充值页')
                .layoutWeight(1)
                .height(36)
                .fontSize(13)
                .fontColor(this.store.colors.onAccent)
                .backgroundColor(this.store.colors.accent)
                .borderRadius(10)
                .onClick(() => {
                  this.handleLoadPastedLink();
                })

              Button('清除链接')
                .height(36)
                .fontSize(13)
                .fontColor(this.store.colors.danger)
                .backgroundColor(this.store.colors.surfaceAlt)
                .border({ width: 1, color: this.store.colors.border })
                .borderRadius(10)
                .padding({ left: 14, right: 14 })
                .onClick(() => {
                  this.handleClearSavedLink();
                })
            }
            .width('100%')

            Row() {
              Text('加密记住本机充值链接（硬件安全区）')
                .fontSize(12)
                .fontColor(this.store.colors.textSecondary)
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.rememberLink })
                .selectedColor(this.store.colors.accent)
                .onChange((val: boolean) => {
                  this.handleRememberToggle(val);
                })
            }
            .width('100%')

            Row({ space: 8 }) {
              Button('跳转企业微信一卡通')
                .layoutWeight(1)
                .height(34)
                .fontSize(12)
                .fontColor(this.store.colors.accent)
                .backgroundColor(this.store.colors.accentSoft)
                .borderRadius(10)
                .onClick(() => {
                  NativeSystemService.openAppSchemeLink(
                    BetaCampusRechargeService.weComCampusCardLink,
                    this.getUIContext()
                  );
                })

              Button('校方支付平台登录')
                .layoutWeight(1)
                .height(34)
                .fontSize(12)
                .fontColor(this.store.colors.textPrimary)
                .backgroundColor(this.store.colors.surfaceAlt)
                .border({ width: 1, color: this.store.colors.border })
                .borderRadius(10)
                .onClick(() => {
                  this.loadUrlInWeb(BetaCampusRechargeService.sppLoginUrl);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 12 })
          .backgroundColor(this.store.colors.surface)
          .border({ width: { top: 0, bottom: 1, left: 0, right: 0 }, color: this.store.colors.border })
        }

        if (this.isOnEpayPage) {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              TextInput({ placeholder: '输入金额 (0.01 - 5000)', text: this.customAmountInput })
                .type(InputType.NUMBER_DECIMAL)
                .layoutWeight(1)
                .height(38)
                .fontSize(14)
                .fontColor(this.store.colors.textPrimary)
                .backgroundColor(this.store.colors.surfaceAlt)
                .borderRadius(10)
                .padding({ left: 12, right: 12 })
                .onChange((val: string) => {
                  this.customAmountInput = val;
                })

              Button('自定义金额充值')
                .height(38)
                .fontSize(13)
                .fontColor(this.store.colors.onAccent)
                .backgroundColor(this.store.colors.warning)
                .borderRadius(10)
                .padding({ left: 14, right: 14 })
                .onClick(() => {
                  this.handleConfirmCustomRecharge();
                })
            }
            .width('100%')

            Row({ space: 6 }) {
              ForEach(this.quickAmounts, (amt: string) => {
                Button(`¥${amt}`)
                  .height(26)
                  .fontSize(11)
                  .fontColor(this.customAmountInput === amt ? this.store.colors.onSelectedFill : this.store.colors.textSecondary)
                  .backgroundColor(this.customAmountInput === amt ? this.store.colors.selectedFill : this.store.colors.chipFill)
                  .borderRadius(13)
                  .padding({ left: 10, right: 10 })
                  .onClick(() => {
                    this.customAmountInput = amt;
                  })
              }, (amt: string): string => `qa-${amt}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.store.colors.surface)
          .border({ width: { top: 0, bottom: 1, left: 0, right: 0 }, color: this.store.colors.border })
        }

        if (this.statusText.length > 0) {
          Row({ space: 6 }) {
            if (this.isPageLoading) {
              LoadingProgress()
                .width(14)
                .height(14)
                .color(this.store.colors.accent)
            }
            Text(this.statusText)
              .fontSize(11)
              .fontColor(this.store.colors.textTertiary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 6, bottom: 6 })
          .backgroundColor(this.store.colors.background)
        }

        Web({ src: 'about:blank', controller: this.webController })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(false)
          .geolocationAccess(false)
          .mixedMode(MixedMode.None)
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
            const reqUrl = event.data.getRequestUrl().trim();
            if (BetaCampusRechargeService.isPaymentDeepLink(reqUrl)) {
              NativeSystemService.openAppSchemeLink(reqUrl, this.getUIContext());
              return true;
            }
            if (BetaCampusRechargeService.isAllowedWebViewUrl(reqUrl)) {
              return false;
            }
            this.showToast('已拦截非白名单页面跳转');
            return true;
          })
          .onPageEnd((event: OnPageEndEvent) => {
            this.isPageLoading = false;
            this.currentWebUrl = event.url;
            this.isOnEpayPage = this.isEpayUrl(event.url);
            if (this.isOnEpayPage) {
              this.statusText = '已加载官方 EPAY 充值页，可在上方输入自定义金额';
            } else if (event.url === 'about:blank') {
              this.statusText = '';
            } else {
              this.statusText = '当前位于校方或收银台安全页面';
            }
          })
          .width('100%')
          .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.store.colors.background)
    }
    .hideTitleBar(true)
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
    })
  }
}
