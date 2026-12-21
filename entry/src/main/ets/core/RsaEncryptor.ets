import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';

/**
 * Uses @kit.CryptoArchitectureKit for 1024-bit RSA PKCS#1 v1.5 encryption
 * (with pure ArkTS BigInt fallback for unsupported runtimes).
 */
export class RsaEncryptor {
  private static readonly rsaModulusHex: string =
    'e5fda0a0465f5fff838df4c7b0a159d5e7c38b394d802c18b614a739c88b1f4a' +
    '98af2b17bb03a162b498c7bdadd6a4cee0bd53a29cc7a1a7a89fd9434891b68d' +
    'fa99567f9230a84571b0d6697a2c5ce06b1b63d757124dd6b518f0192c832f24' +
    'b3104487fe4a49568c4eee28d162a53eda8491c1304d78f3a4d47f8b450a2481';

  private static readonly rsaExponent: bigint = BigInt(65537);

  static encryptPassword(password: string): string {
    const encoder = new util.TextEncoder();
    const messageBytes = encoder.encodeInto(password);
    const keyLen = 128; // 1024 bits = 128 bytes
    if (messageBytes.length > keyLen - 11) {
      throw new Error('密码过长，无法加密');
    }

    try {
      const rsaCommon: cryptoFramework.RSACommonParamsSpec = {
        algName: 'RSA',
        specType: cryptoFramework.AsyKeySpecType.COMMON_PARAMS_SPEC,
        n: BigInt('0x' + RsaEncryptor.rsaModulusHex)
      };
      const rsaPubSpec: cryptoFramework.RSAPubKeySpec = {
        algName: 'RSA',
        specType: cryptoFramework.AsyKeySpecType.PUBLIC_KEY_SPEC,
        params: rsaCommon,
        pk: RsaEncryptor.rsaExponent
      };
      const keyGen = cryptoFramework.createAsyKeyGeneratorBySpec(rsaPubSpec);
      const pubKey = keyGen.generatePubKeySync();
      const cipher = cryptoFramework.createCipher('RSA1024|PKCS1'); // 校方统一认证服务端强制要求 RSA1024/PKCS1
      cipher.initSync(cryptoFramework.CryptoMode.ENCRYPT_MODE, pubKey, null);
      const encrypted = cipher.doFinalSync({ data: messageBytes });
      return new util.Base64Helper().encodeToStringSync(encrypted.data);
    } catch (_err) {
      return RsaEncryptor.encryptPasswordFallback(messageBytes, keyLen);
    }
  }

  private static nextNonZeroRandomByte(): number {
    try {
      const rng = cryptoFramework.createRandom();
      for (let attempt = 0; attempt < 16; attempt++) {
        const blob = rng.generateRandomSync(1);
        if (blob.data.length > 0 && blob.data[0] !== 0) {
          return blob.data[0];
        }
      }
    } catch (_err) {
      // 若系统 CSPRNG 不可用，则退化至 Math.random 兜底
    }
    const randByte = Math.floor(Math.random() * 255) + 1;
    return randByte <= 0 ? 0x5a : randByte;
  }

  private static encryptPasswordFallback(messageBytes: Uint8Array, keyLen: number): string {
    // PKCS#1 v1.5 block: 0x00 || 0x02 || PS (>=8 non-zero bytes) || 0x00 || M
    const padded = new Uint8Array(keyLen);
    padded[0] = 0x00;
    padded[1] = 0x02;
    const psLen = keyLen - messageBytes.length - 3;
    for (let i = 0; i < psLen; i++) {
      padded[2 + i] = RsaEncryptor.nextNonZeroRandomByte();
    }
    padded[2 + psLen] = 0x00;
    for (let i = 0; i < messageBytes.length; i++) {
      padded[3 + psLen + i] = messageBytes[i];
    }

    const m = RsaEncryptor.bytesToBigInt(padded);
    const n = BigInt('0x' + RsaEncryptor.rsaModulusHex);
    const c = RsaEncryptor.modPow(m, RsaEncryptor.rsaExponent, n);
    const encryptedBytes = RsaEncryptor.bigIntToBytes(c, keyLen);

    const base64Helper = new util.Base64Helper();
    return base64Helper.encodeToStringSync(encryptedBytes);
  }

  private static bytesToBigInt(bytes: Uint8Array): bigint {
    let hex = '';
    for (let i = 0; i < bytes.length; i++) {
      const h = bytes[i].toString(16);
      hex += h.length === 1 ? '0' + h : h;
    }
    return BigInt('0x' + hex);
  }

  private static bigIntToBytes(val: bigint, targetLen: number): Uint8Array {
    let hex = val.toString(16);
    if (hex.length % 2 !== 0) {
      hex = '0' + hex;
    }
    while (hex.length < targetLen * 2) {
      hex = '00' + hex;
    }
    const out = new Uint8Array(targetLen);
    const offset = hex.length / 2 - targetLen;
    for (let i = 0; i < targetLen; i++) {
      const pos = (i + offset) * 2;
      out[i] = parseInt(hex.substring(pos, pos + 2), 16);
    }
    return out;
  }

  private static modPow(baseVal: bigint, expVal: bigint, modVal: bigint): bigint {
    let result = BigInt(1);
    let b = baseVal % modVal;
    let e = expVal;
    const zero = BigInt(0);
    const one = BigInt(1);
    const two = BigInt(2);
    while (e > zero) {
      if ((e % two) === one) {
        result = (result * b) % modVal;
      }
      e = e / two;
      b = (b * b) % modVal;
    }
    return result;
  }
}
