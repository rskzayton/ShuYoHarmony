import { common } from '@kit.AbilityKit';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PreferencesService } from './PreferencesService';

interface ChunkMeta {
  version: number;
  generation: number;
  count: number;
}

export interface EnvelopeParts {
  iv: Uint8Array;
  cipherAndTag: Uint8Array;
}

/**
 * 封装 HarmonyOS @kit.AssetStoreKit 硬件级凭据与会话存储：
 * 1) 短凭据（Cookie/Token 等）直接写入 AssetStore；
 * 2) 大体积缓存（课表合集、校园卡账单、学业进度、图书馆预约）采用
 *    AES-256-GCM 信封加密：AssetStore 仅存 1 枚 32 字节硬件保护 DEK，
 *    密文原子落盘至沙箱私有文件 `<filesDir>/shuyo_sec_cache/<key>.enc`，
 *    彻底避免大 JSON 分片触发数百次同步 TEE IPC 导致升级白屏 / AppFreeze。
 */
export class SecureStorageService {
  private static readonly chunkSize: number = 800;
  private static readonly aliasPrefix: string = 'shuyo_sec_';
  private static readonly serviceUnavailableCode: number = 24000001;
  private static readonly notFoundCode: number = 24000002;
  private static readonly databaseOperationFailedCode: number = 24000008;
  private static readonly unsupportedCode: number = 24000017;
  private static readonly logDomain: number = 0x5348;
  private static readonly readBatchSize: number = 8;
  private static readonly writeBatchSize: number = 6;
  private static readonly dekAlias: string = 'shuyo_sec_shuyo_cache_dek_v1';
  private static readonly cacheDirName: string = 'shuyo_sec_cache';
  private static readonly assetMigFlagPrefix: string = 'shuyo_sec_cache_mig_v1_';
  private static readonly envelopeMagic0: number = 0x53; // 'S'
  private static readonly envelopeMagic1: number = 0x59; // 'Y'
  private static readonly envelopeMagic2: number = 0x45; // 'E'
  private static readonly envelopeMagic3: number = 0x31; // '1'
  private static readonly envelopeMagicLen: number = 4;
  private static readonly gcmIvLen: number = 12;
  private static readonly gcmAuthTagLen: number = 16;
  private static readonly aesDekLen: number = 32;
  private static readonly maxCacheFileBytes: number = 8 * 1024 * 1024;
  private static assetAvailable: boolean = true;
  private static everSucceededAsset: boolean = false;
  private static cacheDirPath: string = '';
  private static cachedDekBytes: Uint8Array | undefined = undefined;
  private static dekLoadPromise: Promise<Uint8Array | undefined> | undefined = undefined;
  private static keyEpochs: Map<string, number> = new Map<string, number>();
  private static keyQueues: Map<string, Promise<void>> = new Map<string, Promise<void>>();

  static init(context: common.Context): void {
    try {
      const filesDir = context.filesDir;
      if (typeof filesDir === 'string' && filesDir.length > 0) {
        SecureStorageService.cacheDirPath = `${filesDir}/${SecureStorageService.cacheDirName}`;
      }
    } catch (_err) {
      SecureStorageService.cacheDirPath = '';
    }
  }

  static sanitizeCacheFileName(key: string): string {
    const cleaned = key.replace(new RegExp('[^A-Za-z0-9_-]', 'g'), '_');
    if (cleaned.length === 0) {
      return 'default';
    }
    return cleaned.length > 96 ? cleaned.substring(0, 96) : cleaned;
  }

  private static cacheFilePath(key: string): string {
    return `${SecureStorageService.cacheDirPath}/${SecureStorageService.sanitizeCacheFileName(key)}.enc`;
  }

  static packEnvelopeBytes(iv: Uint8Array, cipherAndTag: Uint8Array): Uint8Array {
    const out = new Uint8Array(SecureStorageService.envelopeMagicLen + iv.length + cipherAndTag.length);
    out[0] = SecureStorageService.envelopeMagic0;
    out[1] = SecureStorageService.envelopeMagic1;
    out[2] = SecureStorageService.envelopeMagic2;
    out[3] = SecureStorageService.envelopeMagic3;
    out.set(iv, SecureStorageService.envelopeMagicLen);
    out.set(cipherAndTag, SecureStorageService.envelopeMagicLen + iv.length);
    return out;
  }

  static unpackEnvelopeBytes(raw: Uint8Array): EnvelopeParts | undefined {
    const minLen = SecureStorageService.envelopeMagicLen +
      SecureStorageService.gcmIvLen +
      SecureStorageService.gcmAuthTagLen + 1;
    if (raw.length < minLen) {
      return undefined;
    }
    if (raw[0] !== SecureStorageService.envelopeMagic0 ||
      raw[1] !== SecureStorageService.envelopeMagic1 ||
      raw[2] !== SecureStorageService.envelopeMagic2 ||
      raw[3] !== SecureStorageService.envelopeMagic3) {
      return undefined;
    }
    const ivStart = SecureStorageService.envelopeMagicLen;
    const ivEnd = ivStart + SecureStorageService.gcmIvLen;
    return {
      iv: raw.slice(ivStart, ivEnd),
      cipherAndTag: raw.slice(ivEnd)
    };
  }

  static async encryptWithDekAsync(dekBytes: Uint8Array, keyName: string, plainText: string): Promise<Uint8Array> {
    if (dekBytes.length !== SecureStorageService.aesDekLen) {
      throw new Error('Invalid DEK length');
    }
    const rng = cryptoFramework.createRandom();
    const ivBlob = await rng.generateRandom(SecureStorageService.gcmIvLen);
    if (ivBlob.data.length !== SecureStorageService.gcmIvLen) {
      throw new Error('CSPRNG IV generation failed');
    }
    const symGen = cryptoFramework.createSymKeyGenerator('AES256');
    const symKey = await symGen.convertKey({ data: dekBytes });
    const aadBytes = SecureStorageService.encodeUtf8(`shuyo_sec_cache_v1:${keyName}`);
    const gcmParams: cryptoFramework.GcmParamsSpec = {
      iv: { data: ivBlob.data },
      aad: { data: aadBytes },
      authTag: { data: new Uint8Array(0) },
      algName: 'GcmParamsSpec'
    };
    const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
    await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, gcmParams);
    const plainBytes = SecureStorageService.encodeUtf8(plainText);
    const encrypted = await cipher.doFinal({ data: plainBytes });
    return SecureStorageService.packEnvelopeBytes(ivBlob.data, encrypted.data);
  }

  static async decryptWithDekAsync(
    dekBytes: Uint8Array,
    keyName: string,
    envelopeBytes: Uint8Array
  ): Promise<string | undefined> {
    if (dekBytes.length !== SecureStorageService.aesDekLen) {
      return undefined;
    }
    const parts = SecureStorageService.unpackEnvelopeBytes(envelopeBytes);
    if (parts === undefined) {
      return undefined;
    }
    try {
      const cipherLen = parts.cipherAndTag.length - SecureStorageService.gcmAuthTagLen;
      if (cipherLen <= 0) {
        return undefined;
      }
      const actualCipher = parts.cipherAndTag.slice(0, cipherLen);
      const authTag = parts.cipherAndTag.slice(cipherLen);
      const symGen = cryptoFramework.createSymKeyGenerator('AES256');
      const symKey = await symGen.convertKey({ data: dekBytes });
      const aadBytes = SecureStorageService.encodeUtf8(`shuyo_sec_cache_v1:${keyName}`);
      const gcmParams: cryptoFramework.GcmParamsSpec = {
        iv: { data: parts.iv },
        aad: { data: aadBytes },
        authTag: { data: authTag },
        algName: 'GcmParamsSpec'
      };
      const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
      await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, gcmParams);
      const plainBlob = await cipher.doFinal({ data: actualCipher });
      return SecureStorageService.decodeUtf8(plainBlob.data);
    } catch (_err) {
      return undefined;
    }
  }

  private static getEpoch(key: string): number {
    return SecureStorageService.keyEpochs.get(key) ?? 0;
  }

  private static bumpEpoch(key: string): number {
    const next = SecureStorageService.getEpoch(key) + 1;
    SecureStorageService.keyEpochs.set(key, next);
    return next;
  }

  private static enqueueKeyOp(key: string, op: () => Promise<void>): Promise<void> {
    const prev = SecureStorageService.keyQueues.get(key) ?? Promise.resolve();
    const next = prev.then(() => op(), () => op());
    const guarded = next.then(() => {
      if (SecureStorageService.keyQueues.get(key) === guarded) {
        SecureStorageService.keyQueues.delete(key);
      }
    }, () => {
      if (SecureStorageService.keyQueues.get(key) === guarded) {
        SecureStorageService.keyQueues.delete(key);
      }
    });
    SecureStorageService.keyQueues.set(key, guarded);
    return guarded;
  }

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
      if (bErr.code === SecureStorageService.notFoundCode ||
        (bErr.code === SecureStorageService.databaseOperationFailedCode && !SecureStorageService.everSucceededAsset)) {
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

  private static async queryAliasBytesAsync(alias: string): Promise<Uint8Array | undefined> {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, SecureStorageService.encodeUtf8(alias));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const results = await asset.query(query);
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
      if (bErr.code === SecureStorageService.notFoundCode ||
        (bErr.code === SecureStorageService.databaseOperationFailedCode && !SecureStorageService.everSucceededAsset)) {
        return undefined;
      }
      throw err as Error;
    }
  }

  private static async putAliasBytesAsync(alias: string, data: Uint8Array): Promise<void> {
    const attr: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attr.set(asset.Tag.ALIAS, SecureStorageService.encodeUtf8(alias));
    attr.set(asset.Tag.SECRET, data);
    attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    attr.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    await asset.add(attr);
  }

  private static async removeAliasSilentAsync(alias: string): Promise<void> {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, SecureStorageService.encodeUtf8(alias));
    try {
      await asset.remove(query);
    } catch (_err) {
      // Ignore missing alias cleanup failure
    }
  }

  private static async readOldChunkMetaAsync(key: string): Promise<ChunkMeta> {
    try {
      const bytes = await SecureStorageService.queryAliasBytesAsync(SecureStorageService.chunksMetaAlias(key));
      if (bytes === undefined) {
        return { version: 1, generation: 0, count: 0 };
      }
      return SecureStorageService.parseChunkMeta(SecureStorageService.decodeUtf8(bytes));
    } catch (_err) {
      return { version: 1, generation: 0, count: 0 };
    }
  }

  private static async cleanupChunkMetaAsync(key: string, meta: ChunkMeta): Promise<void> {
    if (meta.count <= 0) {
      return;
    }
    for (let i = 0; i < meta.count; i += SecureStorageService.writeBatchSize) {
      const end = Math.min(i + SecureStorageService.writeBatchSize, meta.count);
      const batch: Promise<void>[] = [];
      for (let idx = i; idx < end; idx++) {
        batch.push(SecureStorageService.removeAliasSilentAsync(SecureStorageService.chunkAlias(key, idx, meta.generation)));
      }
      await Promise.all(batch);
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
        SecureStorageService.setStringAsync(key, legacy).catch(() => {});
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

  static async getStringAsync(key: string, fallback: string = ''): Promise<string> {
    try {
      const metaBytes = await SecureStorageService.queryAliasBytesAsync(SecureStorageService.chunksMetaAlias(key));
      if (metaBytes !== undefined) {
        const meta = SecureStorageService.parseChunkMeta(SecureStorageService.decodeUtf8(metaBytes));
        if (meta.count > 0) {
          const decodedParts: string[] = new Array<string>(meta.count);
          let complete = true;
          for (let i = 0; i < meta.count; i += SecureStorageService.readBatchSize) {
            const end = Math.min(i + SecureStorageService.readBatchSize, meta.count);
            const batch: Promise<Uint8Array | undefined>[] = [];
            for (let idx = i; idx < end; idx++) {
              batch.push(SecureStorageService.queryAliasBytesAsync(
                SecureStorageService.chunkAlias(key, idx, meta.generation)
              ));
            }
            const results = await Promise.all(batch);
            for (let offset = 0; offset < results.length; offset++) {
              const partBytes = results[offset];
              if (partBytes === undefined) {
                complete = false;
                break;
              }
              decodedParts[i + offset] = SecureStorageService.decodeUtf8(partBytes);
            }
            if (!complete) {
              break;
            }
          }
          if (complete) {
            const b64 = decodedParts.join('');
            if (b64.length > 0) {
              const rawBytes = new util.Base64Helper().decodeSync(b64);
              SecureStorageService.assetAvailable = true;
              SecureStorageService.everSucceededAsset = true;
              return SecureStorageService.decodeUtf8(rawBytes);
            }
          }
          return fallback;
        }
      }

      const singleBytes = await SecureStorageService.queryAliasBytesAsync(SecureStorageService.aliasOf(key));
      if (singleBytes !== undefined) {
        SecureStorageService.assetAvailable = true;
        SecureStorageService.everSucceededAsset = true;
        return SecureStorageService.decodeUtf8(singleBytes);
      }

      SecureStorageService.assetAvailable = true;
      SecureStorageService.everSucceededAsset = true;
      const legacy = PreferencesService.getString(key, '');
      if (legacy.length > 0) {
        SecureStorageService.setStringAsync(key, legacy).catch(() => {});
        return legacy;
      }
      return fallback;
    } catch (err) {
      if (SecureStorageService.canFallbackToPreferences(err as Object)) {
        SecureStorageService.assetAvailable = false;
        return PreferencesService.getString(key, fallback);
      }
      hilog.warn(SecureStorageService.logDomain, 'ShuYoSec', 'ASSET 异步读取瞬态失败，跳过明文降级 key=%{public}s', key);
      return fallback;
    }
  }

  static setString(key: string, val: string): void {
    SecureStorageService.bumpEpoch(key);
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

  static async setStringAsync(key: string, val: string): Promise<void> {
    if (val.length === 0) {
      await SecureStorageService.removeAsync(key);
      return;
    }
    const myEpoch = SecureStorageService.bumpEpoch(key);
    await SecureStorageService.enqueueKeyOp(key, async () => {
      if (SecureStorageService.getEpoch(key) !== myEpoch) {
        return;
      }
      try {
        const oldMeta = await SecureStorageService.readOldChunkMetaAsync(key);
        if (SecureStorageService.getEpoch(key) !== myEpoch) {
          return;
        }
        const utf8 = SecureStorageService.encodeUtf8(val);
        if (utf8.length <= SecureStorageService.chunkSize) {
          await SecureStorageService.putAliasBytesAsync(SecureStorageService.aliasOf(key), utf8);
          await SecureStorageService.removeAliasSilentAsync(SecureStorageService.chunksMetaAlias(key));
          await SecureStorageService.cleanupChunkMetaAsync(key, oldMeta);
        } else {
          const b64 = new util.Base64Helper().encodeToStringSync(utf8);
          const parts: string[] = [];
          for (let offset = 0; offset < b64.length; offset += SecureStorageService.chunkSize) {
            parts.push(b64.substring(offset, offset + SecureStorageService.chunkSize));
          }
          const nextGen = oldMeta.generation + 1;
          for (let i = 0; i < parts.length; i += SecureStorageService.writeBatchSize) {
            if (SecureStorageService.getEpoch(key) !== myEpoch) {
              await SecureStorageService.cleanupChunkMetaAsync(key, { version: 2, generation: nextGen, count: i });
              return;
            }
            const end = Math.min(i + SecureStorageService.writeBatchSize, parts.length);
            const batch: Promise<void>[] = [];
            for (let idx = i; idx < end; idx++) {
              batch.push(SecureStorageService.putAliasBytesAsync(
                SecureStorageService.chunkAlias(key, idx, nextGen),
                SecureStorageService.encodeUtf8(parts[idx])
              ));
            }
            await Promise.all(batch);
          }
          if (SecureStorageService.getEpoch(key) !== myEpoch) {
            await SecureStorageService.cleanupChunkMetaAsync(key, { version: 2, generation: nextGen, count: parts.length });
            return;
          }
          await SecureStorageService.putAliasBytesAsync(
            SecureStorageService.chunksMetaAlias(key),
            SecureStorageService.encodeUtf8(`v2:${nextGen}:${parts.length}`)
          );
          await SecureStorageService.removeAliasSilentAsync(SecureStorageService.aliasOf(key));
          await SecureStorageService.cleanupChunkMetaAsync(key, oldMeta);
        }
        SecureStorageService.assetAvailable = true;
        SecureStorageService.everSucceededAsset = true;
        PreferencesService.remove(key);
      } catch (err) {
        if (SecureStorageService.canFallbackToPreferences(err as Object)) {
          if (SecureStorageService.getEpoch(key) === myEpoch) {
            SecureStorageService.assetAvailable = false;
            PreferencesService.setString(key, val);
          }
          return;
        }
        hilog.warn(SecureStorageService.logDomain, 'ShuYoSec', 'ASSET 异步写入瞬态失败，拒绝明文落盘 key=%{public}s', key);
      }
    });
  }

  static remove(key: string): void {
    SecureStorageService.bumpEpoch(key);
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

  static async removeAsync(key: string): Promise<void> {
    SecureStorageService.bumpEpoch(key);
    await SecureStorageService.enqueueKeyOp(key, async () => {
      try {
        const oldMeta = await SecureStorageService.readOldChunkMetaAsync(key);
        await SecureStorageService.removeAliasSilentAsync(SecureStorageService.aliasOf(key));
        await SecureStorageService.removeAliasSilentAsync(SecureStorageService.chunksMetaAlias(key));
        await SecureStorageService.cleanupChunkMetaAsync(key, oldMeta);
      } catch (_err) {
        // 忽略不支持运行时的清理异常
      }
      PreferencesService.remove(key);
    });
  }

  private static async ensureDekBytesAsync(): Promise<Uint8Array | undefined> {
    if (SecureStorageService.cachedDekBytes !== undefined) {
      return SecureStorageService.cachedDekBytes;
    }
    const existing = SecureStorageService.dekLoadPromise;
    if (existing !== undefined) {
      return existing;
    }
    const task = (async (): Promise<Uint8Array | undefined> => {
      try {
        const stored = await SecureStorageService.queryAliasBytesAsync(SecureStorageService.dekAlias);
        if (stored !== undefined && stored.length === SecureStorageService.aesDekLen) {
          SecureStorageService.assetAvailable = true;
          SecureStorageService.everSucceededAsset = true;
          SecureStorageService.cachedDekBytes = stored;
          return stored;
        }
        const rng = cryptoFramework.createRandom();
        const blob = await rng.generateRandom(SecureStorageService.aesDekLen);
        if (blob.data.length !== SecureStorageService.aesDekLen) {
          throw new Error('CSPRNG DEK generation failed');
        }
        await SecureStorageService.putAliasBytesAsync(SecureStorageService.dekAlias, blob.data);
        SecureStorageService.assetAvailable = true;
        SecureStorageService.everSucceededAsset = true;
        SecureStorageService.cachedDekBytes = blob.data;
        return blob.data;
      } catch (err) {
        if (SecureStorageService.canFallbackToPreferences(err as Object)) {
          SecureStorageService.assetAvailable = false;
          return undefined;
        }
        hilog.warn(SecureStorageService.logDomain, 'ShuYoSec', 'ASSET DEK 访问瞬态失败，拒绝明文降级');
        return undefined;
      }
    })();
    SecureStorageService.dekLoadPromise = task;
    try {
      return await task;
    } finally {
      if (SecureStorageService.dekLoadPromise === task) {
        SecureStorageService.dekLoadPromise = undefined;
      }
    }
  }

  private static async ensureCacheDirAsync(): Promise<void> {
    if (SecureStorageService.cacheDirPath.length === 0) {
      return;
    }
    try {
      const exists = await fileIo.access(SecureStorageService.cacheDirPath);
      if (exists) {
        return;
      }
    } catch (_err) {
      // Directory does not exist yet
    }
    try {
      await fileIo.mkdir(SecureStorageService.cacheDirPath, true);
    } catch (_err) {
      // Ignore concurrent mkdir race
    }
  }

  private static async readFileBytesAsync(path: string): Promise<Uint8Array | undefined> {
    let exists = false;
    try {
      exists = await fileIo.access(path);
    } catch (_err) {
      return undefined;
    }
    if (!exists) {
      return undefined;
    }
    let file: fileIo.File | undefined = undefined;
    try {
      file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
      const st = await fileIo.stat(file.fd);
      if (st.size <= 0 || st.size > SecureStorageService.maxCacheFileBytes) {
        return undefined;
      }
      const buf = new ArrayBuffer(st.size);
      const bytesRead = await fileIo.read(file.fd, buf);
      if (bytesRead <= 0) {
        return undefined;
      }
      return new Uint8Array(buf, 0, bytesRead);
    } catch (_err) {
      return undefined;
    } finally {
      if (file !== undefined) {
        try {
          await fileIo.close(file);
        } catch (_closeErr) {
          // Ignore close error
        }
      }
    }
  }

  private static async writeFileAtomicAsync(path: string, data: Uint8Array, epoch: number): Promise<void> {
    await SecureStorageService.ensureCacheDirAsync();
    const tmpPath = `${path}.tmp.${epoch}`;
    let file: fileIo.File | undefined = undefined;
    let renamed = false;
    try {
      file = await fileIo.open(
        tmpPath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
      );
      const payload = data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength);
      await fileIo.write(file.fd, payload);
      await fileIo.close(file);
      file = undefined;
      await fileIo.rename(tmpPath, path);
      renamed = true;
    } finally {
      if (file !== undefined) {
        try {
          await fileIo.close(file);
        } catch (_closeErr) {
          // Ignore close error
        }
      }
      if (!renamed) {
        await SecureStorageService.unlinkSilentAsync(tmpPath);
      }
    }
  }

  private static async unlinkSilentAsync(path: string): Promise<void> {
    try {
      await fileIo.unlink(path);
    } catch (_err) {
      // Ignore missing file cleanup failure
    }
  }

  private static async readLegacyAssetOnlyAsync(key: string): Promise<string> {
    try {
      const metaBytes = await SecureStorageService.queryAliasBytesAsync(SecureStorageService.chunksMetaAlias(key));
      if (metaBytes !== undefined) {
        const meta = SecureStorageService.parseChunkMeta(SecureStorageService.decodeUtf8(metaBytes));
        if (meta.count > 0) {
          const decodedParts: string[] = new Array<string>(meta.count);
          let complete = true;
          for (let i = 0; i < meta.count; i += SecureStorageService.readBatchSize) {
            const end = Math.min(i + SecureStorageService.readBatchSize, meta.count);
            const batch: Promise<Uint8Array | undefined>[] = [];
            for (let idx = i; idx < end; idx++) {
              batch.push(SecureStorageService.queryAliasBytesAsync(
                SecureStorageService.chunkAlias(key, idx, meta.generation)
              ));
            }
            const results = await Promise.all(batch);
            for (let offset = 0; offset < results.length; offset++) {
              const partBytes = results[offset];
              if (partBytes === undefined) {
                complete = false;
                break;
              }
              decodedParts[i + offset] = SecureStorageService.decodeUtf8(partBytes);
            }
            if (!complete) {
              break;
            }
          }
          if (complete) {
            const b64 = decodedParts.join('');
            if (b64.length > 0) {
              const rawBytes = new util.Base64Helper().decodeSync(b64);
              SecureStorageService.assetAvailable = true;
              SecureStorageService.everSucceededAsset = true;
              return SecureStorageService.decodeUtf8(rawBytes);
            }
          }
          return '';
        }
      }
      const singleBytes = await SecureStorageService.queryAliasBytesAsync(SecureStorageService.aliasOf(key));
      if (singleBytes !== undefined) {
        SecureStorageService.assetAvailable = true;
        SecureStorageService.everSucceededAsset = true;
        return SecureStorageService.decodeUtf8(singleBytes);
      }
      SecureStorageService.assetAvailable = true;
      SecureStorageService.everSucceededAsset = true;
      return '';
    } catch (err) {
      if (SecureStorageService.canFallbackToPreferences(err as Object)) {
        SecureStorageService.assetAvailable = false;
      }
      return '';
    }
  }

  private static async removeLegacyAssetChunksAsync(key: string): Promise<void> {
    try {
      const oldMeta = await SecureStorageService.readOldChunkMetaAsync(key);
      await SecureStorageService.removeAliasSilentAsync(SecureStorageService.aliasOf(key));
      await SecureStorageService.removeAliasSilentAsync(SecureStorageService.chunksMetaAlias(key));
      await SecureStorageService.cleanupChunkMetaAsync(key, oldMeta);
    } catch (_err) {
      // Ignore unsupported runtime cleanup failure
    }
  }

  /**
   * 异步读取大体积信封加密缓存（AES-256-GCM 沙箱文件 + AssetStore DEK）。
   * 兼容从 v0.5.4/v0.7.0 Preferences 明文与 v0.7.1 分片 AssetStore 无感异步迁移。
   */
  static async getLargeStringAsync(key: string, fallback: string = ''): Promise<string> {
    const migFlagKey = `${SecureStorageService.assetMigFlagPrefix}${key}`;
    if (SecureStorageService.cacheDirPath.length > 0) {
      const encPath = SecureStorageService.cacheFilePath(key);
      const rawBytes = await SecureStorageService.readFileBytesAsync(encPath);
      if (rawBytes !== undefined) {
        const dek = await SecureStorageService.ensureDekBytesAsync();
        if (dek !== undefined) {
          const decrypted = await SecureStorageService.decryptWithDekAsync(dek, key, rawBytes);
          if (decrypted !== undefined) {
            return decrypted;
          }
          hilog.warn(SecureStorageService.logDomain, 'ShuYoSec', '信封密文校验失败，清理损坏缓存 key=%{public}s', key);
          await SecureStorageService.unlinkSilentAsync(encPath);
        }
      }
    }

    // 优先读取旧版 Preferences 明文（内存命中，避免 v0.5.4 -> 新版升级首帧阻塞于 TEE）
    const legacyPref = PreferencesService.getString(key, '');
    if (legacyPref.length > 0) {
      PreferencesService.setBoolean(migFlagKey, true);
      if (SecureStorageService.cacheDirPath.length > 0 && SecureStorageService.assetAvailable) {
        SecureStorageService.setLargeStringAsync(key, legacyPref).catch(() => {});
      }
      return legacyPref;
    }

    // 一次性从 v0.7.1 分片 AssetStore 无感迁移到信封加密文件
    if (!PreferencesService.getBoolean(migFlagKey, false)) {
      const legacyAsset = await SecureStorageService.readLegacyAssetOnlyAsync(key);
      PreferencesService.setBoolean(migFlagKey, true);
      if (legacyAsset.length > 0) {
        SecureStorageService.setLargeStringAsync(key, legacyAsset).then((ok: boolean) => {
          if (ok) {
            SecureStorageService.removeLegacyAssetChunksAsync(key).catch(() => {});
          }
        }).catch(() => {});
        return legacyAsset;
      }
    }

    return fallback;
  }

  /**
   * 异步写入大体积信封加密缓存，单键串行排队并按代际丢弃过期写入。
   */
  static async setLargeStringAsync(key: string, val: string): Promise<boolean> {
    if (val.length === 0) {
      await SecureStorageService.removeLargeAsync(key);
      return true;
    }
    const myEpoch = SecureStorageService.bumpEpoch(key);
    let succeeded = false;
    await SecureStorageService.enqueueKeyOp(key, async () => {
      if (SecureStorageService.getEpoch(key) !== myEpoch) {
        return;
      }
      const migFlagKey = `${SecureStorageService.assetMigFlagPrefix}${key}`;
      if (SecureStorageService.cacheDirPath.length > 0) {
        try {
          const dek = await SecureStorageService.ensureDekBytesAsync();
          if (SecureStorageService.getEpoch(key) !== myEpoch) {
            return;
          }
          if (dek !== undefined) {
            const encBytes = await SecureStorageService.encryptWithDekAsync(dek, key, val);
            if (SecureStorageService.getEpoch(key) !== myEpoch) {
              return;
            }
            const encPath = SecureStorageService.cacheFilePath(key);
            await SecureStorageService.writeFileAtomicAsync(encPath, encBytes, myEpoch);
            PreferencesService.setBoolean(migFlagKey, true);
            PreferencesService.remove(key);
            succeeded = true;
            return;
          }
          if (!SecureStorageService.assetAvailable && !SecureStorageService.everSucceededAsset) {
            PreferencesService.setString(key, val);
            succeeded = true;
            return;
          }
          hilog.warn(SecureStorageService.logDomain, 'ShuYoSec', '信封加密 DEK 暂不可用，拒绝明文落盘 key=%{public}s', key);
        } catch (_err) {
          hilog.warn(SecureStorageService.logDomain, 'ShuYoSec', '信封加密缓存写入失败 key=%{public}s', key);
        }
        return;
      }
      if (!SecureStorageService.assetAvailable && !SecureStorageService.everSucceededAsset) {
        PreferencesService.setString(key, val);
        succeeded = true;
      }
    });
    return succeeded;
  }

  /**
   * 异步删除大体积信封加密缓存，并清理可能残留的旧版分片 Asset 与 Preferences。
   */
  static async removeLargeAsync(key: string): Promise<void> {
    SecureStorageService.bumpEpoch(key);
    await SecureStorageService.enqueueKeyOp(key, async () => {
      if (SecureStorageService.cacheDirPath.length > 0) {
        await SecureStorageService.unlinkSilentAsync(SecureStorageService.cacheFilePath(key));
      }
      await SecureStorageService.removeLegacyAssetChunksAsync(key);
      PreferencesService.remove(key);
    });
  }
}
