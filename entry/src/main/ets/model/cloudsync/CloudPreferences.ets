import { CloudPreference, CloudPreferencePolicy } from './CloudPreferencePolicy';

/** 一组可移植配置的编解码。每条都过白名单，认不出的键一律丢弃而不是原样带走。 */
export class CloudPreferences {
  /** 白名单本身就只有个位数条目，留足余量即可；超出说明来源不可信 */
  static readonly MAX_ENTRIES: number = 32;
  static readonly MAX_DOCUMENT_LENGTH: number = 64 * 1024;

  static checkedList(preferences: CloudPreference[]): CloudPreference[] {
    if (!Array.isArray(preferences)) {
      throw new Error('Expected preference list');
    }
    if (preferences.length > CloudPreferences.MAX_ENTRIES) {
      throw new Error('Too many preferences');
    }
    const unique = new Map<string, CloudPreference>();
    for (const source of preferences) {
      const checked = CloudPreferencePolicy.sanitize(source);
      const previous = unique.get(checked.key);
      // 同一个键给出两个不同的值，说明快照本身是坏的，不能随便挑一个
      if (previous && previous.value !== checked.value) {
        throw new Error('Conflicting duplicate preferences');
      }
      unique.set(checked.key, checked);
    }
    return Array.from(unique.values());
  }

  static encode(preferences: CloudPreference[]): string {
    const document = JSON.stringify(CloudPreferences.checkedList(preferences));
    if (document.length > CloudPreferences.MAX_DOCUMENT_LENGTH) {
      throw new Error('Preference document too large');
    }
    return document;
  }

  static decode(document: string): CloudPreference[] {
    if (document.length > CloudPreferences.MAX_DOCUMENT_LENGTH) {
      throw new Error('Preference document too large');
    }
    const parsed = JSON.parse(document) as CloudPreference[];
    return CloudPreferences.checkedList(parsed);
  }

  /**
   * 宽容解码：单条不合法只丢那一条，不让整份快照作废。
   * 用于恢复侧——云端可能是更新版本写的，带了本机还不认识的键。
   */
  static decodeLenient(preferences: CloudPreference[]): CloudPreference[] {
    if (!Array.isArray(preferences) || preferences.length > CloudPreferences.MAX_ENTRIES) {
      return [];
    }
    const unique = new Map<string, CloudPreference>();
    for (const source of preferences) {
      try {
        const checked = CloudPreferencePolicy.sanitize(source);
        unique.set(checked.key, checked);
      } catch (_) {
        // 本机不认识或取值非法的配置项直接跳过，恢复不该因为一条陌生配置就失败
      }
    }
    return Array.from(unique.values());
  }
}
