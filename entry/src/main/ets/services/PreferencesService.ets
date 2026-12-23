import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

export class PreferencesService {
  private static readonly storeName: string = 'shuyo_prefs';
  private static readonly flushDelayMs: number = 50;
  private static prefs: preferences.Preferences | undefined = undefined;
  private static flushTimerId: number = -1;

  static isInitialized(): boolean {
    return PreferencesService.prefs !== undefined;
  }

  static init(context: common.Context): void {
    try {
      PreferencesService.prefs = preferences.getPreferencesSync(context, {
        name: PreferencesService.storeName
      });
    } catch (_err) {
      PreferencesService.prefs = undefined;
    }
  }

  private static cancelScheduledFlush(): void {
    if (PreferencesService.flushTimerId !== -1) {
      clearTimeout(PreferencesService.flushTimerId);
      PreferencesService.flushTimerId = -1;
    }
  }

  private static scheduleFlush(): void {
    if (PreferencesService.prefs === undefined) {
      return;
    }
    PreferencesService.cancelScheduledFlush();
    PreferencesService.flushTimerId = setTimeout(() => {
      PreferencesService.flushTimerId = -1;
      const store = PreferencesService.prefs;
      if (store === undefined) {
        return;
      }
      try {
        store.flush().catch(() => {});
      } catch (_err) {
        // Ignore async flush failure
      }
    }, PreferencesService.flushDelayMs);
  }

  static flushSyncNow(): void {
    PreferencesService.cancelScheduledFlush();
    if (PreferencesService.prefs === undefined) {
      return;
    }
    try {
      PreferencesService.prefs.flushSync();
    } catch (_err) {
      // Ignore sync flush failure
    }
  }

  static async flushAsync(): Promise<void> {
    PreferencesService.cancelScheduledFlush();
    const store = PreferencesService.prefs;
    if (store === undefined) {
      return;
    }
    try {
      await store.flush();
    } catch (_err) {
      // Ignore async flush failure
    }
  }

  /**
   * 跨进程强制刷新 Preferences 缓存（用于桌面卡片扩展进程读取主应用最新落盘数据）。
   */
  static reload(context: common.Context): void {
    PreferencesService.cancelScheduledFlush();
    try {
      preferences.removePreferencesFromCacheSync(context, {
        name: PreferencesService.storeName
      });
    } catch (_err) {
      // 忽略缓存清理异常
    }
    PreferencesService.init(context);
  }

  static getString(key: string, fallback: string = ''): string {
    if (PreferencesService.prefs === undefined) {
      return fallback;
    }
    try {
      const val = PreferencesService.prefs.getSync(key, fallback);
      return typeof val === 'string' ? val : fallback;
    } catch (_err) {
      return fallback;
    }
  }

  static setString(key: string, val: string): void {
    if (PreferencesService.prefs === undefined) {
      return;
    }
    try {
      PreferencesService.prefs.putSync(key, val);
      PreferencesService.scheduleFlush();
    } catch (_err) {
      // Ignore storage write error
    }
  }

  static getBoolean(key: string, fallback: boolean = false): boolean {
    if (PreferencesService.prefs === undefined) {
      return fallback;
    }
    try {
      const val = PreferencesService.prefs.getSync(key, fallback);
      return typeof val === 'boolean' ? val : fallback;
    } catch (_err) {
      return fallback;
    }
  }

  static setBoolean(key: string, val: boolean): void {
    if (PreferencesService.prefs === undefined) {
      return;
    }
    try {
      PreferencesService.prefs.putSync(key, val);
      PreferencesService.scheduleFlush();
    } catch (_err) {
      // Ignore storage write error
    }
  }

  static getNumber(key: string, fallback: number = 0): number {
    if (PreferencesService.prefs === undefined) {
      return fallback;
    }
    try {
      const val = PreferencesService.prefs.getSync(key, fallback);
      return typeof val === 'number' ? val : fallback;
    } catch (_err) {
      return fallback;
    }
  }

  static setNumber(key: string, val: number): void {
    if (PreferencesService.prefs === undefined) {
      return;
    }
    try {
      PreferencesService.prefs.putSync(key, val);
      PreferencesService.scheduleFlush();
    } catch (_err) {
      // Ignore storage write error
    }
  }

  static remove(key: string): void {
    if (PreferencesService.prefs === undefined) {
      return;
    }
    try {
      PreferencesService.prefs.deleteSync(key);
      PreferencesService.scheduleFlush();
    } catch (_err) {
      // Ignore
    }
  }

  static clearAll(): void {
    if (PreferencesService.prefs === undefined) {
      return;
    }
    try {
      PreferencesService.prefs.clearSync();
      PreferencesService.scheduleFlush();
    } catch (_err) {
      // Ignore
    }
  }
}
