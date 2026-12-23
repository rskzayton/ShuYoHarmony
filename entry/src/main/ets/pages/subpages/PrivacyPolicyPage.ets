import { ShuYoTopBar } from '../../components/ShuYoCommonViews';
import { ShuYoPrivacyPolicy, ShuYoPrivacySection } from '../../core/ShuYoPrivacyPolicy';
import { NativeSystemService } from '../../services/NativeSystemService';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';

@Builder
export function PrivacyPolicyPageBuilder(): void {
  PrivacyPolicyPage()
}

@ComponentV2
export struct PrivacyPolicyPage {
  @Local navStack: NavPathStack = new NavPathStack();
  private store: ShuYoAppStore = ShuYoAppStore.instance();

  private confirmRevokeConsent(): void {
    this.getUIContext().showAlertDialog({
      title: '撤回隐私同意并退出登录',
      message: '撤回同意后，应用将立即清除隐私同意记录、退出当前账号并清理本地会话与加密业务缓存，返回欢迎引导页。确定继续吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '确认撤回并退出',
        fontColor: this.store.colors.danger,
        action: () => {
          this.store.revokePrivacyConsent();
          try {
            this.navStack.pop();
          } catch (_err) {
            // 忽略返回栈空异常
          }
        }
      }
    });
  }

  build() {
    NavDestination() {
      Column() {
        ShuYoTopBar({
          headerTitle: '隐私政策',
          subtitleText: `版本 ${ShuYoPrivacyPolicy.policyVersion} · 生效于 ${ShuYoPrivacyPolicy.effectiveDate}`,
          showBack: true,
          onBackTap: () => {
            this.navStack.pop();
          }
        })

        Scroll() {
          Column({ space: 14 }) {
            // 个人移植声明置顶提示卡
            Column({ space: 8 }) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.info_circle'))
                  .fontSize(17)
                  .fontColor([this.store.colors.accent])
                Text(ShuYoPrivacyPolicy.appDisplayName)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.colors.textPrimary)
              }
              .width('100%')

              Text(ShuYoPrivacyPolicy.personalPortNotice)
                .fontSize(13)
                .lineHeight(21)
                .fontColor(this.store.colors.textPrimary)

              Text(ShuYoPrivacyPolicy.summaryText)
                .fontSize(13)
                .lineHeight(21)
                .fontColor(this.store.colors.textSecondary)
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.store.colors.accentSoft)
            .border({ width: 0.8, color: this.store.colors.border })
            .alignItems(HorizontalAlign.Start)

            // 政策正文分节（字号 ≥13vp、行高 21vp，保证易读性）
            ForEach(ShuYoPrivacyPolicy.sections, (section: ShuYoPrivacySection) => {
              Column({ space: 8 }) {
                Text(section.title)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.colors.textPrimary)
                Text(section.body)
                  .fontSize(13)
                  .lineHeight(21)
                  .fontColor(this.store.colors.textSecondary)
              }
              .width('100%')
              .padding(16)
              .borderRadius(16)
              .backgroundColor(this.store.colors.surface)
              .border({ width: 1, color: this.store.colors.border })
              .alignItems(HorizontalAlign.Start)
            }, (section: ShuYoPrivacySection): string => section.title)

            // 在线完整版链接与同意状态
            Column({ space: 10 }) {
              Text(
                this.store.privacyPolicyAccepted
                  ? `当前状态：已同意（版本 ${this.store.privacyAcceptedVersion}）`
                  : '当前状态：尚未确认最新版本隐私政策'
              )
                .fontSize(13)
                .fontColor(this.store.colors.textSecondary)

              Button('查看在线完整版隐私政策')
                .width('100%')
                .height(42)
                .fontSize(14)
                .fontColor(this.store.colors.accent)
                .backgroundColor(this.store.colors.accentSoft)
                .borderRadius(12)
                .onClick(() => {
                  NativeSystemService.openExternalUrl(ShuYoPrivacyPolicy.onlinePolicyUrl, this.getUIContext());
                })

              if (!this.store.privacyPolicyAccepted) {
                Button('同意当前隐私政策')
                  .width('100%')
                  .height(42)
                  .fontSize(14)
                  .fontColor(this.store.colors.onAccent)
                  .backgroundColor(this.store.colors.accent)
                  .borderRadius(12)
                  .onClick(() => {
                    this.store.acceptPrivacyPolicy();
                  })
              } else {
                Button('撤回同意并退出登录')
                  .width('100%')
                  .height(42)
                  .fontSize(14)
                  .fontColor(this.store.colors.onDanger)
                  .backgroundColor(this.store.colors.danger)
                  .borderRadius(12)
                  .onClick(() => {
                    this.confirmRevokeConsent();
                  })
              }
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.border })
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 28 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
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
