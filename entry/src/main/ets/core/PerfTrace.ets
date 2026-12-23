import { hiTraceMeter } from '@kit.PerformanceAnalysisKit';

/**
 * Safe API 19+ HiTraceMeter wrapper for DevEco Profiler / hitrace real-device A/B comparisons.
 * Automatically no-ops when tracing is disabled or when running inside host unit tests.
 */
export class PerfTrace {
  private static readonly level: hiTraceMeter.HiTraceOutputLevel =
    hiTraceMeter.HiTraceOutputLevel.COMMERCIAL;
  private static nextTaskId: number = 1000;

  private static sanitize(text: string): string {
    const cleaned = text.replace(new RegExp('\\|', 'g'), '_');
    return cleaned.length > 160 ? cleaned.substring(0, 160) : cleaned;
  }

  static isEnabled(): boolean {
    try {
      return hiTraceMeter.isTraceEnabled();
    } catch (_err) {
      return false;
    }
  }

  static startSync(name: string, args: string = ''): boolean {
    if (!PerfTrace.isEnabled()) {
      return false;
    }
    try {
      hiTraceMeter.startSyncTrace(
        PerfTrace.level,
        PerfTrace.sanitize(name),
        PerfTrace.sanitize(args)
      );
      return true;
    } catch (_err) {
      return false;
    }
  }

  static finishSync(started: boolean): void {
    if (!started) {
      return;
    }
    try {
      hiTraceMeter.finishSyncTrace(PerfTrace.level);
    } catch (_err) {
      // Ignore trace completion failures
    }
  }

  static startAsync(name: string, category: string, args: string = ''): number {
    if (!PerfTrace.isEnabled()) {
      return -1;
    }
    const id = ++PerfTrace.nextTaskId;
    try {
      hiTraceMeter.startAsyncTrace(
        PerfTrace.level,
        PerfTrace.sanitize(name),
        id,
        PerfTrace.sanitize(category),
        PerfTrace.sanitize(args)
      );
      return id;
    } catch (_err) {
      return -1;
    }
  }

  static finishAsync(name: string, taskId: number): void {
    if (taskId < 0) {
      return;
    }
    try {
      hiTraceMeter.finishAsyncTrace(PerfTrace.level, PerfTrace.sanitize(name), taskId);
    } catch (_err) {
      // Ignore async trace completion failures
    }
  }

  static count(name: string, value: number): void {
    if (!PerfTrace.isEnabled()) {
      return;
    }
    try {
      hiTraceMeter.traceByValue(PerfTrace.level, PerfTrace.sanitize(name), Math.floor(value));
    } catch (_err) {
      // Ignore trace counter failures
    }
  }
}
