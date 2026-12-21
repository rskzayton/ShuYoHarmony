import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PreferencesService } from './PreferencesService';

interface ChunkMeta {
  version: number;
  generation: number;
  count: number;
}

/**
 * 封装 HarmonyOS @kit.AssetStoreKit 硬件级凭据与会话存储。
 * 超过 800 字节的值自动分片存储（带代际版本号防并发/中断脏读）；
 * 仅在设备确定不支持 ASSET 服务时允许降级，若已成功使用过硬件 ASSET 则严禁在瞬态异常下写明文 Preferences。
 */
export class SecureStorageService {
  private static readonly chunkSize: number = 800;
  private static readonly aliasPrefix: string = 'shuyo_sec_';
  private static readonly serviceUnavailableCode: number = 24000001;
  private static readonly notFoundCode: number = 24000002;
  private static readonly unsupportedCode: number = 24000017;
  private static readonly logDomain: number = 0x5348;
  private static assetAvailable: boolean = true;
  private static everSucceededAsset: boolean = false;

  static isHardwareBacked(): boolean {
    return SecureStorageService.assetAvailable;
  }

  private static aliasOf(key: string): string {
    return `${SecureStorageService.aliasPrefix}${key}`;
  }

  private static chunksMetaAlias(key: string): string {
    return `${SecureStorageService.aliasPrefix}${key}__chunks`;
  }

  private static chunkAlias(key: string, idx: number, generation: number = 0): string {
    return generation > 0
      ? `${SecureStorageService.aliasPrefix}${key}__g${generation}_c_${idx}`
      : `${SecureStorageService.aliasPrefix}${key}__c_${idx}`;
  }

  private static parseChunkMeta(raw: string): ChunkMeta {
    const trimmed = raw.trim();
    if (trimmed.startsWith('v2:')) {
      const parts = trimmed.split(':');
      if (parts.length === 3) {
        const gen = parseInt(parts[1], 10);
        const cnt = parseInt(parts[2], 10);
        if (!Number.isNaN(gen) && gen >= 0 && !Number.isNaN(cnt) && cnt > 0) {
          return { version: 2, generation: gen, count: cnt };
        }
      }
      return { version: 2, generation: 0, count: 0 };
    }
    const parsed = parseInt(trimmed, 10);
    return {
      version: 1,
      generation: 0,
      count: Number.isNaN(parsed) || parsed < 0 ? 0 : parsed
    };
  }

  private static canFallbackToPreferences(err: Object): boolean {
    if (SecureStorageService.everSucceededAsset) {
      return false;
    }
    const bErr = err as BusinessError;
    if (typeof bErr.code === 'number') {
      return bErr.code === SecureStorageService.serviceUnavailableCode ||
        bErr.code === SecureStorageService.unsupportedCode;
    }
    const msg = err instanceof Error ? err.message : '';
    return msg.includes(`:${SecureStorageService.serviceUnavailableCode}`) ||
      msg.includes(`:${SecureStorageService.unsupportedCode}`);
  }

  private static encodeUtf8(val: string): Uint8Array {
    return new util.TextEncoder().encodeInto(val);
  }

  private static decodeUtf8(bytes: Uint8Array): string {
    const decoder = util.TextDecoder.create('utf-8');
    return decoder.decodeToString(bytes);
  }

  private static queryAliasBytes(alias: string): Uint8Array | undefined {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, SecureStorageService.encodeUtf8(alias));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const results = asset.querySync(query);
      if (results.length === 0) {
        return undefined;
      }
      const secretVal = results[0].get(asset.Tag.SECRET);
      if (secretVal instanceof Uint8Array) {
        return secretVal;
      }
      return undefined;
    } catch (err) {
      const bErr = err as BusinessError;
      if (bErr.code === SecureStorageService.notFoundCode) {
        return undefined;
      }
      // 保留原始 BusinessError 及其错误码，供上层精确判断是否允许降级
      throw err as Error;
    }
  }

  private static putAliasBytes(alias: string, data: Uint8Array): void {
    const attr: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attr.set(asset.Tag.ALIAS, SecureStorageService.encodeUtf8(alias));
    attr.set(asset.Tag.SECRET, data);
    attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    attr.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    asset.addSync(attr);
  }

  private static removeAliasSilent(alias: string): void {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, SecureStorageService.encodeUtf8(alias));
    try {
      asset.removeSync(query);
    } catch (_err) {
      // Ignore missing alias cleanup failure
    }
  }

  private static readOldChunkMeta(key: string): ChunkMeta {
    try {
      const bytes = SecureStorageService.queryAliasBytes(SecureStorageService.chunksMetaAlias(key));
      if (bytes === undefined) {
        return { version: 1, generation: 0, count: 0 };
      }
      return SecureStorageService.parseChunkMeta(SecureStorageService.decodeUtf8(bytes));
    } catch (_err) {
      return { version: 1, generation: 0, count: 0 };
    }
  }

  private static cleanupChunkMeta(key: string, meta: ChunkMeta): void {
    for (let i = 0; i < meta.count; i++) {
      SecureStorageService.removeAliasSilent(SecureStorageService.chunkAlias(key, i, meta.generation));
    }
  }

  static getString(key: string, fallback: string = ''): string {
    try {
      const metaBytes = SecureStorageService.queryAliasBytes(SecureStorageService.chunksMetaAlias(key));
      if (metaBytes !== undefined) {
        const meta = SecureStorageService.parseChunkMeta(SecureStorageService.decodeUtf8(metaBytes));
        if (meta.count > 0) {
          let b64 = '';
          let complete = true;
          for (let i = 0; i < meta.count; i++) {
            const partBytes = SecureStorageService.queryAliasBytes(
              SecureStorageService.chunkAlias(key, i, meta.generation)
            );
            if (partBytes === undefined) {
              complete = false;
              break;
            }
            b64 += SecureStorageService.decodeUtf8(partBytes);
          }
          if (complete && b64.length > 0) {
            const rawBytes = new util.Base64Helper().decodeSync(b64);
            SecureStorageService.assetAvailable = true;
            SecureStorageService.everSucceededAsset = true;
            return SecureStorageService.decodeUtf8(rawBytes);
          }
          // 分片缺失直接返回 fallback，避免拼接损坏数据
          return fallback;
        }
      }

      const singleBytes = SecureStorageService.queryAliasBytes(SecureStorageService.aliasOf(key));
      if (singleBytes !== undefined) {
        SecureStorageService.assetAvailable = true;
        SecureStorageService.everSucceededAsset = true;
        return SecureStorageService.decodeUtf8(singleBytes);
      }

      SecureStorageService.assetAvailable = true;
      SecureStorageService.everSucceededAsset = true;
      const legacy = PreferencesService.getString(key, '');
      if (legacy.length > 0) {
        SecureStorageService.setString(key, legacy);
        return legacy;
      }
      return fallback;
    } catch (err) {
      if (SecureStorageService.canFallbackToPreferences(err as Object)) {
        SecureStorageService.assetAvailable = false;
        return PreferencesService.getString(key, fallback);
      }
      hilog.warn(SecureStorageService.logDomain, 'ShuYoSec', 'ASSET 读取瞬态失败，跳过明文降级 key=%{public}s', key);
      return fallback;
    }
  }

  static setString(key: string, val: string): void {
    if (val.length === 0) {
      SecureStorageService.remove(key);
      return;
    }
    try {
      const oldMeta = SecureStorageService.readOldChunkMeta(key);
      const utf8 = SecureStorageService.encodeUtf8(val);
      if (utf8.length <= SecureStorageService.chunkSize) {
        SecureStorageService.putAliasBytes(SecureStorageService.aliasOf(key), utf8);
        SecureStorageService.removeAliasSilent(SecureStorageService.chunksMetaAlias(key));
        SecureStorageService.cleanupChunkMeta(key, oldMeta);
      } else {
        const b64 = new util.Base64Helper().encodeToStringSync(utf8);
        const parts: string[] = [];
        for (let offset = 0; offset < b64.length; offset += SecureStorageService.chunkSize) {
          parts.push(b64.substring(offset, offset + SecureStorageService.chunkSize));
        }
        // 写入新代际分片后再切换元数据指针，避免中途失败导致新旧分片混杂
        const nextGen = oldMeta.generation + 1;
        for (let i = 0; i < parts.length; i++) {
          SecureStorageService.putAliasBytes(
            SecureStorageService.chunkAlias(key, i, nextGen),
            SecureStorageService.encodeUtf8(parts[i])
          );
        }
        SecureStorageService.putAliasBytes(
          SecureStorageService.chunksMetaAlias(key),
          SecureStorageService.encodeUtf8(`v2:${nextGen}:${parts.length}`)
        );
        SecureStorageService.removeAliasSilent(SecureStorageService.aliasOf(key));
        SecureStorageService.cleanupChunkMeta(key, oldMeta);
      }
      SecureStorageService.assetAvailable = true;
      SecureStorageService.everSucceededAsset = true;
      PreferencesService.remove(key);
    } catch (err) {
      if (SecureStorageService.canFallbackToPreferences(err as Object)) {
        SecureStorageService.assetAvailable = false;
        PreferencesService.setString(key, val);
        return;
      }
      hilog.warn(SecureStorageService.logDomain, 'ShuYoSec', 'ASSET 写入瞬态失败，拒绝明文落盘 key=%{public}s', key);
    }
  }

  static remove(key: string): void {
    try {
      const oldMeta = SecureStorageService.readOldChunkMeta(key);
      SecureStorageService.removeAliasSilent(SecureStorageService.aliasOf(key));
      SecureStorageService.removeAliasSilent(SecureStorageService.chunksMetaAlias(key));
      SecureStorageService.cleanupChunkMeta(key, oldMeta);
    } catch (_err) {
      // 忽略不支持运行时的清理异常
    }
    PreferencesService.remove(key);
  }
}
