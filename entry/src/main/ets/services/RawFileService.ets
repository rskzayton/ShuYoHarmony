import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

export class RawFileService {
  private static readonly maxCacheEntries: number = 24;
  private static appContext: common.Context | undefined = undefined;
  private static textCache: Map<string, string> = new Map<string, string>();

  static init(context: common.Context): void {
    RawFileService.appContext = context;
  }

  static readText(relativePath: string): string {
    const cached = RawFileService.textCache.get(relativePath);
    if (cached !== undefined) {
      return cached;
    }
    if (RawFileService.appContext === undefined) {
      return '';
    }
    try {
      const bytes = RawFileService.appContext.resourceManager.getRawFileContentSync(relativePath);
      const decoder = util.TextDecoder.create('utf-8');
      const text = decoder.decodeToString(bytes);
      if (text.length > 0) {
        if (RawFileService.textCache.size >= RawFileService.maxCacheEntries) {
          const firstKey = RawFileService.textCache.keys().next();
          if (!firstKey.done && firstKey.value !== undefined) {
            RawFileService.textCache.delete(firstKey.value);
          }
        }
        RawFileService.textCache.set(relativePath, text);
      }
      return text;
    } catch (_err) {
      return '';
    }
  }

  static clearCache(): void {
    RawFileService.textCache.clear();
  }
}
