import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';

/**
 * RSA PKCS#1 v1.5 encryption using fail-closed OS CSPRNG
 * (@kit.CryptoArchitectureKit createRandom) and pure ArkTS BigInt modPow.
 * Required for compatibility with SHU newsso.shu.edu.cn 1024-bit RSA public key.
 */
export class RsaEncryptor {
  private static readonly rsaModulusHex: string =
    'e5fda0a0465f5fff838df4c7b0a159d5e7c38b394d802c18b614a739c88b1f4a' +
    '98af2b17bb03a162b498c7bdadd6a4cee0bd53a29cc7a1a7a89fd9434891b68d' +
    'fa99567f9230a84571b0d6697a2c5ce06b1b63d757124dd6b518f0192c832f24' +
    'b3104487fe4a49568c4eee28d162a53eda8491c1304d78f3a4d47f8b450a2481';

  private static readonly rsaExponent: bigint = BigInt(65537);

  static encryptPassword(password: string): string {
    const keyLen = 128; // 1024 bits = 128 bytes
    if (password.length > keyLen - 11) {
      throw new Error('密码过长，无法加密');
    }
    const encoder = new util.TextEncoder();
    const messageBytes = encoder.encodeInto(password);
    if (messageBytes.length > keyLen - 11) {
      throw new Error('密码过长，无法加密');
    }
    return RsaEncryptor.encryptPkcs1V15WithCsprng(messageBytes, keyLen);
  }

  private static fillNonZeroCsprngBytes(target: Uint8Array, offset: number, count: number): void {
    const rng = cryptoFramework.createRandom();
    let filled = 0;
    let attempts = 0;
    while (filled < count && attempts < 16) {
      attempts++;
      const need = count - filled;
      const batchSize = need + 16;
      const blob = rng.generateRandomSync(batchSize);
      for (let i = 0; i < blob.data.length && filled < count; i++) {
        const b = blob.data[i];
        if (b !== 0) {
          target[offset + filled] = b;
          filled++;
        }
      }
    }
    if (filled < count) {
      throw new Error('安全随机数生成器不可用');
    }
  }

  private static encryptPkcs1V15WithCsprng(messageBytes: Uint8Array, keyLen: number): string {
    // RFC 8017 EME-PKCS1-v1_5: 0x00 || 0x02 || PS (>=8 non-zero CSPRNG bytes) || 0x00 || M
    const padded = new Uint8Array(keyLen);
    padded[0] = 0x00;
    padded[1] = 0x02;
    const psLen = keyLen - messageBytes.length - 3;
    RsaEncryptor.fillNonZeroCsprngBytes(padded, 2, psLen);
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
