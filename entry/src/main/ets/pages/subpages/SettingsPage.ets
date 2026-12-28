import { common } from '@kit.AbilityKit';
import { ShuYoAsyncRequestGuard } from '../../core/PageLifecycleGuards';
import { ShuYoThemeSpec, ShuYoThemes } from '../../core/ShuYoTheme';
import { ShuYoTrivia } from '../../core/ShuYoTrivia';
import { ShuYoCampusSystem } from '../../models/ShuYoModels';
import { AppUpdateService, ShuYoReleaseInfo, ShuYoUpdateCheckResult } from '../../services/AppUpdateService';
import { CampusCardService } from '../../services/CampusCardService';
import { CourseRecordingService } from '../../services/CourseRecordingService';
import { CourseReviewService } from '../../services/CourseReviewService';
import { ShuYoCookieJar } from '../../services/HttpClientService';
import { NativeSystemService, ShuYoBundleMeta } from '../../services/NativeSystemService';
import { PreferencesService } from '../../services/PreferencesService';
import { SecureStorageService } from '../../services/SecureStorageService';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { ShuYoTopBar } from '../../components/ShuYoCommonViews';
import { ShuYoKineticArrow, ShuYoRoomBoxBadge } from '../../components/ShuYoSignageBadges';
import { ShuYoSolariCharFlap } from '../../components/ShuYoSolariFlap';
import { ShuYoTrainArrivalBanner } from '../../components/ShuYoTrainArrivalBanner';
import { ShuYoFlipCounter } from '../../components/ShuYoTransitMotion';
import { ShuYoTriviaSheetContent } from '../../components/ShuYoTriviaSheet';

@Builder
export function SettingsPageBuilder(): void {
  SettingsPage()
}

@ComponentV2
export struct SettingsPage {
  @Local navStack: NavPathStack = new NavPathStack();
  @Local showNicknameSheet: boolean = false;
  @Local draftNickname: string = '';
  @Local betaToggleVisual: boolean = false;
  @Local includeBetaUpdates: boolean = false;
  @Local isCheckingUpdate: boolean = false;
  @Local updateResult: ShuYoUpdateCheckResult | undefined = undefined;
  @Local showUpdateSheet: boolean = false;
  @Local showTriviaSheet: boolean = false;
  @Local triviaInitialIndex: number = ShuYoTrivia.pickRandomIndex();
  @Local motionDemoTrigger: number = 0;
  @Local motionDemoCount: number = 18;
  @Local bundleMeta: ShuYoBundleMeta = NativeSystemService.getBundleMeta();
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private updateGuard: ShuYoAsyncRequestGuard = new ShuYoAsyncRequestGuard();
  private readonly leadMinuteOptions: number[] = [10, 15, 20, 30];
  private versionTapCount: number = 0;
  private lastVersionTapMs: number = 0;

  aboutToAppear(): void {
    this.updateGuard.activate();
    this.betaToggleVisual = this.store.betaLabEnabled;
    this.includeBetaUpdates = AppUpdateService.getIncludeBetaPreference(this.bundleMeta.versionName);
  }

  aboutToDisappear(): void {
    this.updateGuard.deactivate();
    this.isCheckingUpdate = false;
  }

  @Builder
  private triviaSheetBuilder() {
    ShuYoTriviaSheetContent({ initialIndex: this.triviaInitialIndex })
  }

  /**
   * 连续点击 3 次底部版本号解锁「上大校史小彩蛋」。
   */
  private handleVersionEasterEggTap(): void {
    const nowMs = Date.now();
    if (nowMs - this.lastVersionTapMs > 2500) {
      this.versionTapCount = 0;
    }
    this.lastVersionTapMs = nowMs;
    this.versionTapCount++;
    if (this.versionTapCount === 2) {
      this.getUIContext().getPromptAction().showToast({ message: '再点 1 次解锁「上大校史小彩蛋」' });
    } else if (this.versionTapCount >= 3) {
      this.versionTapCount = 0;
      this.triviaInitialIndex = ShuYoTrivia.randomDifferentIndex(this.triviaInitialIndex);
      this.getUIContext().getPromptAction().showToast({ message: '已解锁「上大校史小彩蛋」' });
      this.showTriviaSheet = true;
    }
  }

  private handleIncludeBetaToggle(val: boolean): void {
    if (val === this.includeBetaUpdates) {
      return;
    }
    this.updateGuard.invalidate();
    this.isCheckingUpdate = false;
    this.includeBetaUpdates = val;
    this.updateResult = undefined;
    this.showUpdateSheet = false;
    AppUpdateService.setIncludeBetaPreference(val);
    try {
      this.getUIContext().getPromptAction().showToast({
        message: val ? '已开启接收 Beta 预发布更新' : '已切换为仅接收正式版更新'
      });
    } catch (_err) {
      // 忽略页面退出后的提示异常
    }
  }

  private hasFoundUpdate(): boolean {
    return this.updateResult !== undefined &&
      this.updateResult.status === 'has_update' &&
      this.updateResult.latestRelease !== undefined;
  }

  private isUpdateCheckError(): boolean {
    return this.updateResult !== undefined &&
      (this.updateResult.status === 'rate_limited' || this.updateResult.status === 'error');
  }

  private getUpdateSubtitle(): string {
    if (this.isCheckingUpdate) {
      return '正在检查 GitHub Releases...';
    }
    if (this.updateResult === undefined) {
      return '点击检查 GitHub Releases 新版本';
    }
    if (this.updateResult.status === 'has_update' && this.updateResult.latestRelease !== undefined) {
      return `发现新版本 ${this.updateResult.latestRelease.tagName}（点击查看）`;
    }
    return this.updateResult.message;
  }

  private getLatestRelease(): ShuYoReleaseInfo | undefined {
    return this.updateResult !== undefined ? this.updateResult.latestRelease : undefined;
  }

  private getReleaseMetaText(): string {
    const rel = this.getLatestRelease();
    if (rel === undefined) {
      return '';
    }
    const dateStr = AppUpdateService.formatReleaseDate(rel.publishedAt);
    const sizeStr = AppUpdateService.formatFileSize(rel.hapSizeBytes);
    const parts: string[] = [`当前 v${this.bundleMeta.versionName} → 最新 ${rel.tagName}`];
    if (dateStr.length > 0) {
      parts.push(`发布于 ${dateStr}`);
    }
    if (rel.hapAssetName.length > 0) {
      parts.push(sizeStr.length > 0 ? `${rel.hapAssetName} (${sizeStr})` : rel.hapAssetName);
    }
    return parts.join(' · ');
  }

  private getReleaseNotesPreview(): string {
    const rel = this.getLatestRelease();
    if (rel === undefined || rel.body.length === 0) {
      return '暂无更新说明，可前往 GitHub Releases 页面查看完整内容。';
    }
    if (rel.body.length > 2000) {
      return `${rel.body.substring(0, 2000)}\n\n…内容较长，请前往 GitHub Releases 查看完整说明。`;
    }
    return rel.body;
  }

  private async handleCheckForUpdates(): Promise<void> {
    if (this.isCheckingUpdate) {
      return;
    }
    const gen = this.updateGuard.begin();
    const requestedIncludeBeta = this.includeBetaUpdates;
    this.isCheckingUpdate = true;
    try {
      const res = await AppUpdateService.checkForUpdates(
        this.bundleMeta.versionName,
        requestedIncludeBeta
      );
      if (!this.updateGuard.isCurrent(gen) || requestedIncludeBeta !== this.includeBetaUpdates) {
        return;
      }
      this.updateResult = res;
      if (res.status === 'has_update' && res.latestRelease !== undefined) {
        this.showUpdateSheet = true;
      } else {
        try {
          this.getUIContext().getPromptAction().showToast({ message: res.message });
        } catch (_err) {
          // 忽略页面退出后的提示异常
        }
      }
    } finally {
      if (this.updateGuard.isCurrent(gen)) {
        this.isCheckingUpdate = false;
      }
    }
  }

  @Builder
  private updateSheetBuilder() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Text('发现新版本')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.store.colors.textPrimary)

        if (this.getLatestRelease() !== undefined) {
          Text(this.getLatestRelease()!.tagName)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.store.colors.accent)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(8)
            .backgroundColor(this.store.colors.accentSoft)

          if (this.getLatestRelease()!.isPrerelease) {
            Text('Beta')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.colors.warning)
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(8)
              .backgroundColor(this.store.colors.surfaceAlt)
              .border({ width: 1, color: this.store.colors.warning })
          }
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.getReleaseMetaText())
        .fontSize(12)
        .fontColor(this.store.colors.textTertiary)
        .width('100%')

      Scroll() {
        Text(this.getReleaseNotesPreview())
          .fontSize(13)
          .lineHeight(20)
          .fontColor(this.store.colors.textSecondary)
          .width('100%')
          .padding(12)
      }
      .width('100%')
      .layoutWeight(1)
      .borderRadius(12)
      .backgroundColor(this.store.colors.surfaceAlt)
      .border({ width: 1, color: this.store.colors.border })
      .scrollBar(BarState.Auto)

      Button('前往 GitHub Releases 下载')
        .width('100%')
        .height(42)
        .fontSize(14)
        .fontColor(this.store.colors.onAccent)
        .backgroundColor(this.store.colors.accent)
        .borderRadius(12)
        .onClick(() => {
          const rel = this.getLatestRelease();
          const url = rel !== undefined ? rel.releaseUrl : AppUpdateService.releasesPageUrl;
          NativeSystemService.openExternalUrl(url, this.getUIContext());
        })

      if (this.getLatestRelease() !== undefined && this.getLatestRelease()!.hapDownloadUrl.length > 0) {
        Button('复制 HAP 下载链接')
          .width('100%')
          .height(38)
          .fontSize(13)
          .fontColor(this.store.colors.accent)
          .backgroundColor(this.store.colors.accentSoft)
          .borderRadius(12)
          .onClick(() => {
            const rel = this.getLatestRelease();
            if (rel !== undefined && rel.hapDownloadUrl.length > 0) {
              NativeSystemService.copyToClipboard(rel.hapDownloadUrl);
              this.getUIContext().getPromptAction().showToast({
                message: '已复制 HAP 安装包下载链接'
              });
            }
          })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.store.colors.surface)
  }

  private handleBetaToggle(val: boolean): void {
    if (val === this.store.betaLabEnabled) {
      this.betaToggleVisual = val;
      return;
    }
    if (!val) {
      this.betaToggleVisual = false;
      this.store.setBetaLabEnabled(false);
      this.getUIContext().getPromptAction().showToast({
        message: '已关闭 Beta 实验性功能并清除实验性充值链接'
      });
      return;
    }
    this.betaToggleVisual = true;
    this.getUIContext().showAlertDialog({
      title: '开启 Beta 实验性功能',
      message: '这里有67级别的功能，但不建议使用。\n\n以下内容均为实验性功能且安全性未知，可能随时失效或存在未知风险，请谨慎使用。确定开启吗？',
      primaryButton: {
        value: '取消',
        action: () => {
          this.betaToggleVisual = false;
        }
      },
      secondaryButton: {
        value: '知晓风险并开启',
        action: () => {
          this.betaToggleVisual = true;
          this.store.setBetaLabEnabled(true);
          this.getUIContext().getPromptAction().showToast({
            message: '已开启 Beta 实验性功能（谨慎使用）'
          });
        }
      }
    });
  }

  private openNicknameEditor(): void {
    this.draftNickname = this.store.customNickname.length > 0
      ? this.store.customNickname
      : this.store.studentName;
    this.showNicknameSheet = true;
  }

  private saveNickname(): void {
    this.store.setCustomNickname(this.draftNickname);
    this.showNicknameSheet = false;
    this.getUIContext().getPromptAction().showToast({
      message: this.store.customNickname.length > 0 ? '昵称已更新' : '已恢复默认姓名'
    });
  }

  private resetNickname(): void {
    this.store.setCustomNickname('');
    this.showNicknameSheet = false;
    this.getUIContext().getPromptAction().showToast({ message: '已恢复默认姓名' });
  }

  @Builder
  private nicknameSheetBuilder() {
    Column({ space: 14 }) {
      Text('修改个人昵称')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.store.colors.textPrimary)

      Text(`系统姓名：${this.store.studentName}（留空将显示系统默认姓名）`)
        .fontSize(12)
        .fontColor(this.store.colors.textTertiary)

      TextInput({ placeholder: '输入自定义昵称（最多 20 字）', text: this.draftNickname })
        .height(44)
        .maxLength(20)
        .fontSize(15)
        .fontColor(this.store.colors.textPrimary)
        .backgroundColor(this.store.colors.surfaceAlt)
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((val: string) => {
          this.draftNickname = val;
        })

      Row({ space: 10 }) {
        Button('恢复默认')
          .height(42)
          .fontSize(14)
          .fontColor(this.store.colors.textSecondary)
          .backgroundColor(this.store.colors.surfaceAlt)
          .border({ width: 1, color: this.store.colors.border })
          .borderRadius(12)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            this.resetNickname();
          })

        Button('保存昵称')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontColor(this.store.colors.onAccent)
          .backgroundColor(this.store.colors.accent)
          .borderRadius(12)
          .onClick(() => {
            this.saveNickname();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.store.colors.surface)
  }

  private getIdentityStatus(): string {
    if (this.store.isDemoMode) {
      return '演示模式 (DEMO0001)';
    }
    if (this.store.isLoggedIn) {
      return `已登录 (${this.store.studentId})`;
    }
    return '未登录';
  }

  private getSysBg(sys: ShuYoCampusSystem): string {
    return this.store.campusSystem === sys ? this.store.colors.selectedFill : this.store.colors.chipFill;
  }

  private getSysText(sys: ShuYoCampusSystem): string {
    return this.store.campusSystem === sys ? this.store.colors.onSelectedFill : this.store.colors.textSecondary;
  }

  private confirmLogout(): void {
    this.getUIContext().showAlertDialog({
      title: '退出当前账号',
      message: '退出后将清除本地认证会话并返回欢迎引导页，确定继续吗？',
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '退出登录',
        action: () => {
          this.store.logout();
          this.navStack.clear();
        }
      }
    });
  }

  private clearCache(): void {
    // 仅清理业务缓存，保留登录会话、课表合集与引导完成状态，防止内存与持久化状态撕裂
    this.store.clearBusinessCaches();
    this.getUIContext().getPromptAction().showToast({ message: '已清理业务缓存（保留登录状态）' });
  }

  private async handleReminderToggle(val: boolean): Promise<void> {
    if (val === this.store.reminderEnabled) {
      return;
    }
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const msg = await this.store.setReminderEnabled(val, ctx);
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private async handleLeadSelect(mins: number): Promise<void> {
    if (mins === this.store.reminderLeadMinutes) {
      return;
    }
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const msg = await this.store.setReminderLeadMinutes(mins, ctx);
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private async handleReloadWidgets(): Promise<void> {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const count = await this.store.refreshScheduleWidgets(true, ctx);
    try {
      this.getUIContext().getPromptAction().showToast({
        message: count > 0 ? `已刷新 ${count} 张桌面课表卡片` : '桌面卡片快照已更新，可从桌面添加“今日课表”'
      });
    } catch (_err) {
      // 忽略页面退出后的提示异常
    }
  }

  build() {
    NavDestination() {
      Column() {
        ShuYoTopBar({
          headerTitle: '设置与外观',
          subtitleText: 'SHU友 Next 数字导视实验版',
          showBack: true,
          rightLabel: '',
          rightSymbolName: '',
          onBackTap: () => {
            this.navStack.pop();
          },
          onRightTap: () => {}
        })

        Scroll() {
          Column({ space: 14 }) {
            // Account Card
            Column({ space: 12 }) {
              Row({ space: 10 }) {
                if (this.store.customAvatarUri.length > 0) {
                  Image(this.store.customAvatarUri)
                    .width(46)
                    .height(46)
                    .borderRadius(23)
                    .objectFit(ImageFit.Cover)
                    .onClick(() => {
                      this.navStack.pushDestination({ name: 'AvatarCropPage' });
                    })
                } else {
                  Column() {
                    SymbolGlyph($r('sys.symbol.person'))
                      .fontSize(22)
                      .minFontScale(1)
                      .constraintSize({ minWidth: 22, minHeight: 22 })
                      .fontColor([this.store.colors.accent])
                  }
                  .width(46)
                  .height(46)
                  .borderRadius(23)
                  .backgroundColor(this.store.colors.accentSoft)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(HorizontalAlign.Center)
                  .onClick(() => {
                    this.navStack.pushDestination({ name: 'AvatarCropPage' });
                  })
                }
                Column({ space: 2 }) {
                  Text(this.store.displayName)
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.store.colors.textPrimary)
                  Text(this.getIdentityStatus())
                    .fontSize(12)
                    .fontColor(this.store.colors.textTertiary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Button(this.store.isDemoMode ? '登录账号' : '切换账号')
                  .height(32)
                  .fontSize(12)
                  .fontColor(this.store.colors.onAccent)
                  .backgroundColor(this.store.colors.accent)
                  .borderRadius(16)
                  .padding({ left: 12, right: 12 })
                  .onClick(() => {
                    this.navStack.pushDestination({ name: 'NativeLoginPage' });
                  })
              }
              .width('100%')

              Row({ space: 8 }) {
                Button('修改昵称')
                  .layoutWeight(1)
                  .height(34)
                  .fontSize(12)
                  .fontColor(this.store.colors.textPrimary)
                  .backgroundColor(this.store.colors.surfaceAlt)
                  .border({ width: 1, color: this.store.colors.border })
                  .borderRadius(10)
                  .onClick(() => {
                    this.openNicknameEditor();
                  })

                Button('更换头像')
                  .layoutWeight(1)
                  .height(34)
                  .fontSize(12)
                  .fontColor(this.store.colors.accent)
                  .backgroundColor(this.store.colors.accentSoft)
                  .borderRadius(10)
                  .onClick(() => {
                    this.navStack.pushDestination({ name: 'AvatarCropPage' });
                  })
              }
              .width('100%')

              Row({ space: 10 }) {
                Text('学籍系统')
                  .fontSize(13)
                  .fontColor(this.store.colors.textSecondary)
                Blank()
                Button('本科生')
                  .height(30)
                  .fontSize(12)
                  .fontColor(this.getSysText(ShuYoCampusSystem.UNDERGRADUATE))
                  .backgroundColor(this.getSysBg(ShuYoCampusSystem.UNDERGRADUATE))
                  .borderRadius(14)
                  .padding({ left: 12, right: 12 })
                  .onClick(() => {
                    this.store.setCampusSystem(ShuYoCampusSystem.UNDERGRADUATE);
                  })
                Button('研究生')
                  .height(30)
                  .fontSize(12)
                  .fontColor(this.getSysText(ShuYoCampusSystem.GRADUATE))
                  .backgroundColor(this.getSysBg(ShuYoCampusSystem.GRADUATE))
                  .borderRadius(14)
                  .padding({ left: 12, right: 12 })
                  .onClick(() => {
                    this.store.setCampusSystem(ShuYoCampusSystem.GRADUATE);
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.border })
            .bindSheet($$this.showNicknameSheet, this.nicknameSheetBuilder(), {
              height: SheetSize.FIT_CONTENT,
              dragBar: true,
              showClose: true
            })

            // Theme Picker Card
            Column({ space: 12 }) {
              Text('主题配色')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)

              Grid() {
                ForEach(ShuYoThemes.all, (spec: ShuYoThemeSpec, idx: number) => {
                  GridItem() {
                    Column({ space: 6 }) {
                      Row({ space: 4 }) {
                        Column()
                          .width(12)
                          .height(12)
                          .borderRadius(3)
                          .backgroundColor(spec.colors.signageBoxBg)
                          .border({ width: 0.5, color: spec.colors.borderStrong })
                        Column()
                          .width(12)
                          .height(12)
                          .borderRadius(6)
                          .backgroundColor(spec.colors.accent)
                        Column()
                          .width(12)
                          .height(12)
                          .borderRadius(6)
                          .backgroundColor(spec.colors.transitTeal)
                      }
                      Text(spec.name)
                        .fontSize(11)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .fontWeight(this.store.themeId === spec.id ? FontWeight.Bold : FontWeight.Normal)
                        .fontColor(this.store.colors.textPrimary)
                    }
                    .width('100%')
                    .padding(10)
                    .borderRadius(12)
                    .backgroundColor(this.store.themeId === spec.id ? this.store.colors.accentSoft : this.store.colors.surfaceAlt)
                    .border({
                      width: this.store.themeId === spec.id ? 1.5 : 1,
                      color: this.store.themeId === spec.id ? this.store.colors.accent : this.store.colors.border
                    })
                    .onClick(() => {
                      this.store.setTheme(spec.id);
                    })
                  }
                }, (spec: ShuYoThemeSpec, idx: number): string => `thm-${spec.id}-${this.store.themeId}`)
              }
              .columnsTemplate('1fr 1fr 1fr')
              .columnsGap(8)
              .rowsGap(8)
              .width('100%')
              .height(292)

              // 动效模式开关：减弱动态效果
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text('减弱动态效果')
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.textPrimary)
                  Text('关闭箭头接力、扫光与翻牌，保留极简淡入')
                    .fontSize(11)
                    .fontColor(this.store.colors.textTertiary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Toggle({ type: ToggleType.Switch, isOn: this.store.reducedMotion })
                  .selectedColor(this.store.colors.accent)
                  .onChange((val: boolean) => {
                    if (val !== this.store.reducedMotion) {
                      this.store.setReducedMotion(val);
                    }
                  })
              }
              .width('100%')
              .padding({ top: 8 })
              .border({ width: { top: 0.6 }, color: this.store.colors.gridLine })

              // 上大淋浴低余额警告开关（默认开启，可关闭）
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text('淋浴余额低位警告（< ¥10）')
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.textPrimary)
                  Text('一卡通余额低于 10 元时提示「水箱压力过低，无法淋浴」')
                    .fontSize(11)
                    .fontColor(this.store.colors.textTertiary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Toggle({ type: ToggleType.Switch, isOn: this.store.showerLowBalanceAlertEnabled })
                  .selectedColor(this.store.colors.accent)
                  .onChange((val: boolean) => {
                    if (val !== this.store.showerLowBalanceAlertEnabled) {
                      this.store.setShowerLowBalanceAlertEnabled(val);
                    }
                  })
              }
              .width('100%')
              .padding({ top: 8 })
              .border({ width: { top: 0.6 }, color: this.store.colors.gridLine })

              // 数字导视动效实时体验台
              Row({ space: 10 }) {
                ShuYoRoomBoxBadge({ text: 'DEMO', sizeMode: 'compact', accentStripeColor: this.store.colors.transitTeal })
                ShuYoKineticArrow({
                  arrowColor: this.store.colors.accent,
                  arrowSize: 24,
                  variant: 'diagonal',
                  triggerCount: this.motionDemoTrigger
                })
                ShuYoKineticArrow({
                  arrowColor: this.store.colors.warning,
                  arrowSize: 24,
                  variant: 'uturn',
                  triggerCount: this.motionDemoTrigger
                })
                Row({ space: 4 }) {
                  ShuYoSolariCharFlap({
                    charText: String(Math.floor(this.motionDemoCount / 10) % 10),
                    flapBg: '#1A5FD0',
                    flapTextColor: '#FFFFFF',
                    flapWidth: 26,
                    flapHeight: 32,
                    fontSize: 17,
                    delayMs: 0
                  })
                  ShuYoSolariCharFlap({
                    charText: String(this.motionDemoCount % 10),
                    flapBg: '#0F766E',
                    flapTextColor: '#FFFFFF',
                    flapWidth: 26,
                    flapHeight: 32,
                    fontSize: 17,
                    delayMs: 55
                  })
                }
                .alignItems(VerticalAlign.Center)
                Blank()
                Button('演示一次')
                  .height(28)
                  .fontSize(11)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.colors.signageBoxText)
                  .backgroundColor(this.store.colors.signageBoxBg)
                  .borderRadius(6)
                  .padding({ left: 10, right: 10 })
                  .onClick(() => {
                    this.motionDemoTrigger++;
                    this.motionDemoCount = this.motionDemoCount >= 95 ? 12 : this.motionDemoCount + 7;
                  })
              }
              .width('100%')
              .padding(10)
              .borderRadius(9)
              .backgroundColor(this.store.colors.surfaceAlt)
              .border({ width: 0.8, color: this.store.colors.gridLine })
              .alignItems(VerticalAlign.Center)

              // 列车进站 · 下节课播报动效实时预览
              Column() {
                ShuYoTrainArrivalBanner({
                  mode: this.motionDemoCount % 2 === 0 ? 'arriving' : 'upcoming',
                  courseName: '高等数学 · 下节进站演示',
                  roomCode: 'DJ 302',
                  buildingColor: '#0078BE',
                  campusLineCode: '7',
                  campusLineColor: '#FF6900',
                  periodText: '1-2节 · 08:00-09:40',
                  countdownMinutes: Math.max(3, this.motionDemoCount % 25),
                  replayTrigger: this.motionDemoTrigger,
                  active: true,
                  compact: true
                })
              }
              .width('100%')
              .padding(10)
              .borderRadius(9)
              .backgroundColor(this.store.colors.surfaceAlt)
              .border({ width: 0.8, color: this.store.colors.gridLine })
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.border })
            .alignItems(HorizontalAlign.Start)

            // Native HarmonyOS Kits Card
            Column({ space: 12 }) {
              Text('鸿蒙原生系统能力 (Beta)')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)

              Row() {
                Column({ space: 2 }) {
                  Text('课前系统代理提醒')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.textPrimary)
                  Text(this.store.reminderStatusText.length > 0
                    ? this.store.reminderStatusText
                    : '基于 BackgroundTasksKit 自动调度未来 7 天上课提醒')
                    .fontSize(12)
                    .fontColor(this.store.colors.textTertiary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.store.reminderEnabled })
                  .selectedColor(this.store.colors.accent)
                  .onChange((val: boolean) => {
                    this.handleReminderToggle(val);
                  })
              }
              .width('100%')

              Row({ space: 6 }) {
                Text('提前时间')
                  .fontSize(12)
                  .fontColor(this.store.colors.textSecondary)
                Blank()
                ForEach(this.leadMinuteOptions, (mins: number) => {
                  Button(`${mins}分`)
                    .height(26)
                    .fontSize(11)
                    .fontColor(
                      this.store.reminderLeadMinutes === mins
                        ? this.store.colors.onSelectedFill
                        : this.store.colors.textSecondary
                    )
                    .backgroundColor(
                      this.store.reminderLeadMinutes === mins
                        ? this.store.colors.selectedFill
                        : this.store.colors.chipFill
                    )
                    .borderRadius(13)
                    .padding({ left: 10, right: 10 })
                    .onClick(() => {
                      this.handleLeadSelect(mins);
                    })
                }, (mins: number): string => `lead-${mins}`)
              }
              .width('100%')

              Divider().color(this.store.colors.border)

              Row() {
                Column({ space: 2 }) {
                  Text('桌面万能卡片 (Form Kit)')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.textPrimary)
                  Text('支持桌面 2×2 / 2×4 今日课表卡片及定时更新')
                    .fontSize(12)
                    .fontColor(this.store.colors.textTertiary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Button('刷新卡片')
                  .height(30)
                  .fontSize(12)
                  .fontColor(this.store.colors.accent)
                  .backgroundColor(this.store.colors.accentSoft)
                  .borderRadius(15)
                  .padding({ left: 12, right: 12 })
                  .onClick(() => {
                    this.handleReloadWidgets();
                  })
              }
              .width('100%')

              Divider().color(this.store.colors.border)

              Row() {
                Text('敏感会话加密存储')
                  .fontSize(13)
                  .fontColor(this.store.colors.textSecondary)
                Blank()
                Text(SecureStorageService.isHardwareBacked() ? 'Asset Store Kit 保护中' : '兼容存储模式')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(
                    SecureStorageService.isHardwareBacked()
                      ? this.store.colors.success
                      : this.store.colors.textTertiary
                  )
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.border })
            .alignItems(HorizontalAlign.Start)

            // Beta Lab Card
            Column({ space: 12 }) {
              Row({ space: 8 }) {
                Text('Beta 实验室')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.store.colors.textPrimary)
                Text('实验性 · 谨慎使用')
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.store.colors.warning)
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(8)
                  .backgroundColor(this.store.colors.surfaceAlt)
                  .border({ width: 1, color: this.store.colors.warning })
              }
              .width('100%')

              Row() {
                Column({ space: 2 }) {
                  Text('开启 Beta 功能开关')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.textPrimary)
                  Text('这里有67级别的功能，但不建议使用')
                    .fontSize(12)
                    .fontColor(this.store.colors.warning)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.betaToggleVisual })
                  .selectedColor(this.store.colors.warning)
                  .onChange((val: boolean) => {
                    this.handleBetaToggle(val);
                  })
              }
              .width('100%')

              if (this.store.betaLabEnabled) {
                Divider().color(this.store.colors.border)

                Text('声明：以下为实验性功能且安全性未知，谨慎使用')
                  .fontSize(11)
                  .fontColor(this.store.colors.textTertiary)
                  .width('100%')

                Row() {
                  Column({ space: 2 }) {
                    Text('校园卡自定义金额充值（实验性）')
                      .fontSize(14)
                      .fontColor(this.store.colors.textPrimary)
                    Text('基于校方 EPAY 官方页面的实验性自定义金额入口')
                      .fontSize(11)
                      .fontColor(this.store.colors.textTertiary)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(18)
                    .minFontScale(1)
                    .constraintSize({ minWidth: 18, minHeight: 18 })
                    .flexShrink(0)
                    .fontColor([this.store.colors.textMuted])
                }
                .width('100%')
                .onClick(() => {
                  this.navStack.pushDestination({ name: 'BetaCampusRechargePage' });
                })
              }
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.border })
            .alignItems(HorizontalAlign.Start)

            // Network & Layout Card
            Column({ space: 12 }) {
              Row() {
                Column({ space: 2 }) {
                  Text('默认启用 WebVPN')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.textPrimary)
                  Text('校外访问空教室与动态口令默认走校园 WebVPN')
                    .fontSize(12)
                    .fontColor(this.store.colors.textTertiary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.store.useWebVpn })
                  .selectedColor(this.store.colors.accent)
                  .onChange((val: boolean) => {
                    this.store.setUseWebVpn(val);
                  })
              }
              .width('100%')

              Divider().color(this.store.colors.border)

              Row() {
                Text('首页模块排版设置')
                  .fontSize(14)
                  .fontColor(this.store.colors.textPrimary)
                Blank()
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(18)
                  .minFontScale(1)
                  .constraintSize({ minWidth: 18, minHeight: 18 })
                  .flexShrink(0)
                  .fontColor([this.store.colors.textMuted])
              }
              .width('100%')
              .height(36)
              .onClick(() => {
                this.navStack.pushDestination({ name: 'HomeLayoutPage' });
              })

              Divider().color(this.store.colors.border)

              Row() {
                Text('项目贡献者')
                  .fontSize(14)
                  .fontColor(this.store.colors.textPrimary)
                Blank()
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(18)
                  .minFontScale(1)
                  .constraintSize({ minWidth: 18, minHeight: 18 })
                  .flexShrink(0)
                  .fontColor([this.store.colors.textMuted])
              }
              .width('100%')
              .height(36)
              .onClick(() => {
                this.navStack.pushDestination({ name: 'ContributorsPage' });
              })

              Divider().color(this.store.colors.border)

              Row() {
                Text('清除本地缓存')
                  .fontSize(14)
                  .fontColor(this.store.colors.warning)
                Blank()
                SymbolGlyph($r('sys.symbol.trash'))
                  .fontSize(18)
                  .minFontScale(1)
                  .constraintSize({ minWidth: 18, minHeight: 18 })
                  .flexShrink(0)
                  .fontColor([this.store.colors.warning])
              }
              .width('100%')
              .height(36)
              .onClick(() => {
                this.clearCache();
              })
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.border })

            // App Update Card
            Column({ space: 12 }) {
              Text('应用更新')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)

              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text('检查更新')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.textPrimary)
                  Text(this.getUpdateSubtitle())
                    .fontSize(12)
                    .fontColor(
                      this.hasFoundUpdate()
                        ? this.store.colors.accent
                        : (this.isUpdateCheckError() ? this.store.colors.warning : this.store.colors.textTertiary)
                    )
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                if (this.isCheckingUpdate) {
                  LoadingProgress()
                    .width(22)
                    .height(22)
                    .color(this.store.colors.accent)
                } else {
                  Button(this.hasFoundUpdate() ? '查看更新' : '检查更新')
                    .height(30)
                    .fontSize(12)
                    .fontColor(this.hasFoundUpdate() ? this.store.colors.onAccent : this.store.colors.accent)
                    .backgroundColor(this.hasFoundUpdate() ? this.store.colors.accent : this.store.colors.accentSoft)
                    .borderRadius(15)
                    .padding({ left: 12, right: 12 })
                    .onClick(() => {
                      if (this.hasFoundUpdate()) {
                        this.showUpdateSheet = true;
                      } else {
                        this.handleCheckForUpdates();
                      }
                    })
                }
              }
              .width('100%')
              .onClick(() => {
                if (this.isCheckingUpdate) {
                  return;
                }
                if (this.hasFoundUpdate()) {
                  this.showUpdateSheet = true;
                } else {
                  this.handleCheckForUpdates();
                }
              })

              if (this.isUpdateCheckError()) {
                Button('直接打开 GitHub Releases')
                  .height(30)
                  .fontSize(12)
                  .fontColor(this.store.colors.accent)
                  .backgroundColor(this.store.colors.surfaceAlt)
                  .border({ width: 1, color: this.store.colors.border })
                  .borderRadius(15)
                  .padding({ left: 12, right: 12 })
                  .onClick(() => {
                    NativeSystemService.openExternalUrl(AppUpdateService.releasesPageUrl, this.getUIContext());
                  })
              }

              Divider().color(this.store.colors.border)

              Row() {
                Column({ space: 2 }) {
                  Text('接收 Beta 预发布更新')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.store.colors.textPrimary)
                  Text('包含 GitHub Pre-release 测试版本')
                    .fontSize(12)
                    .fontColor(this.store.colors.textTertiary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.includeBetaUpdates })
                  .selectedColor(this.store.colors.accent)
                  .onChange((val: boolean) => {
                    this.handleIncludeBetaToggle(val);
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.store.colors.surface)
            .border({ width: 1, color: this.store.colors.border })
            .alignItems(HorizontalAlign.Start)
            .bindSheet($$this.showUpdateSheet, this.updateSheetBuilder(), {
              height: SheetSize.MEDIUM,
              dragBar: true,
              showClose: true
            })

            // About & Logout
            Column({ space: 6 }) {
              Text(`SHU友 HarmonyOS 原生版 v${this.bundleMeta.versionName} · Build ${this.bundleMeta.versionCode}`)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.colors.textSecondary)
                .onClick(() => {
                  this.handleVersionEasterEggTap();
                })
              Text(`改编自开源项目 shuosc/ShuYo · Bundle: ${this.bundleMeta.bundleName}`)
                .fontSize(11)
                .fontColor(this.store.colors.textMuted)
              Text('开源许可：GPL-3.0（源自 shuosc/ShuYo）')
                .fontSize(11)
                .fontColor(this.store.colors.accent)
                .onClick(() => {
                  NativeSystemService.openExternalUrl('https://github.com/shuosc/ShuYo/blob/main/LICENSE', this.getUIContext());
                })
              Text('查看 ShuYoHarmony 开源仓库')
                .fontSize(12)
                .fontColor(this.store.colors.accent)
                .onClick(() => {
                  NativeSystemService.openExternalUrl('https://github.com/rskzayton/ShuYoHarmony', this.getUIContext());
                })
            }
            .width('100%')
            .padding(12)
            .alignItems(HorizontalAlign.Center)
            .bindSheet($$this.showTriviaSheet, this.triviaSheetBuilder(), {
              height: SheetSize.LARGE,
              dragBar: true,
              showClose: true
            })

            Button('退出当前会话 / 重新选择身份')
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontColor(this.store.colors.onDanger)
              .backgroundColor(this.store.colors.danger)
              .borderRadius(12)
              .onClick(() => {
                this.confirmLogout();
              })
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
