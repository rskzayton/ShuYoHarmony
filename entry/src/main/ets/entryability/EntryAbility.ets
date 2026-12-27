import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { PerfTrace } from '../core/PerfTrace';
import { ShuYoWindowState } from '../core/WindowAdaptiveState';
import { NativeSystemService } from '../services/NativeSystemService';
import { PreferencesService } from '../services/PreferencesService';
import { RawFileService } from '../services/RawFileService';
import { SecureStorageService } from '../services/SecureStorageService';
import { ShuYoAppStore } from '../store/ShuYoAppStore';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined = undefined;

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const createTrace = PerfTrace.startSync('ShuYo_Ability_OnCreate');
    PreferencesService.init(this.context);
    SecureStorageService.init(this.context);
    RawFileService.init(this.context);
    NativeSystemService.init(this.context);
    if (want.parameters !== undefined && want.parameters['targetTab'] === 'schedule') {
      NativeSystemService.setPendingLaunchTab('schedule');
    }
    try {
      // 启动阶段仅记录系统深浅色，避免在读取持久化主题配置前强制切换 colorMode
      ShuYoAppStore.instance().recordSystemColorMode(this.context.config.colorMode);
    } catch (err) {
      hilog.error(DOMAIN, 'ShuYo', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    PerfTrace.finishSync(createTrace);
    hilog.info(DOMAIN, 'ShuYo', '%{public}s', 'Ability onCreate');
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    ShuYoAppStore.instance().recordSystemColorMode(newConfig.colorMode);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    if (want.parameters !== undefined && want.parameters['targetTab'] === 'schedule') {
      NativeSystemService.setPendingLaunchTab('schedule');
      ShuYoAppStore.instance().switchToScheduleTab();
    }
  }

  onDestroy(): void {
    PreferencesService.flushSyncNow();
    hilog.info(DOMAIN, 'ShuYo', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'ShuYo', 'Failed to load content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      try {
        this.mainWindow = windowStage.getMainWindowSync();
        ShuYoWindowState.instance().attachWindow(this.mainWindow);
      } catch (winErr) {
        hilog.error(DOMAIN, 'ShuYo', 'Failed to attach window state. Cause: %{public}s', JSON.stringify(winErr));
      }
      hilog.info(DOMAIN, 'ShuYo', 'Succeeded in loading ShuYo content.');
    });
  }

  onWindowStageDestroy(): void {
    ShuYoWindowState.instance().detachWindow();
    this.mainWindow = undefined;
    hilog.info(DOMAIN, 'ShuYo', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    NativeSystemService.setAppForeground(true);
    hilog.info(DOMAIN, 'ShuYo', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    NativeSystemService.setAppForeground(false);
    PreferencesService.flushSyncNow();
    hilog.info(DOMAIN, 'ShuYo', '%{public}s', 'Ability onBackground');
  }
}
