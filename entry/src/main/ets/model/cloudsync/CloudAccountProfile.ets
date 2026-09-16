import { DbUserInfo } from '../net/ApiTypes';

/** Portable account information. Authentication fields deliberately have no representation here. */
export interface CloudAccountProfile {
  schemaVersion: number;
  siteUrl: string;
  username: string;
  displayName: string;
}

/** Initial restore only: additions and missing labels, never timestamp-based reconciliation. */
export class CloudAccountProfiles {
  static readonly MAX_PROFILES: number = 500;
  static readonly MAX_DOCUMENT_LENGTH: number = 2 * 1024 * 1024;

  static key(profile: CloudAccountProfile): string {
    // JSON tuple avoids delimiter collisions; preserve existing site/account semantics.
    return JSON.stringify([profile.siteUrl, profile.username]);
  }

  static project(user: DbUserInfo): CloudAccountProfile {
    const profile: CloudAccountProfile = {
      schemaVersion: 1,
      siteUrl: user.url,
      username: user.username,
      displayName: user.userinfo?.nickname ?? ''
    };
    return CloudAccountProfiles.validate(profile);
  }

  static validate(profile: CloudAccountProfile): CloudAccountProfile {
    if (!profile || typeof profile !== 'object' || profile.schemaVersion !== 1) {
      throw new Error('Unsupported account profile version');
    }
    if (typeof profile.siteUrl !== 'string' || profile.siteUrl.length > 2048 ||
      !/^https?:\/\/[A-Za-z0-9.\[\]:-]+(?:\/[^?#]*)?$/.test(profile.siteUrl) ||
      /[\s\\\u0000-\u001f\u007f]/.test(profile.siteUrl)) {
      // Reject credentials, query strings and fragments instead of guessing which are safe.
      throw new Error('Unsupported account site URL');
    }
    if (typeof profile.username !== 'string' || profile.username.trim().length === 0 ||
      profile.username.length > 320 || /[\u0000-\u001f\u007f]/.test(profile.username)) {
      throw new Error('Invalid account username');
    }
    if (typeof profile.displayName !== 'string' || profile.displayName.length > 256 ||
      /[\u0000-\u001f\u007f]/.test(profile.displayName)) {
      throw new Error('Invalid account display name');
    }
    // Reconstruct, never spread or return caller objects: unknown fields may contain credentials.
    return {
      schemaVersion: 1,
      siteUrl: profile.siteUrl,
      username: profile.username,
      displayName: profile.displayName
    };
  }

  static decode(document: string): CloudAccountProfile[] {
    if (document.length > CloudAccountProfiles.MAX_DOCUMENT_LENGTH) {
      throw new Error('Account profile document too large');
    }
    const parsed: CloudAccountProfile[] = JSON.parse(document) as CloudAccountProfile[];
    if (!Array.isArray(parsed)) {
      throw new Error('Expected account profile list');
    }
    return CloudAccountProfiles.checkedList(parsed);
  }

  static encode(profiles: CloudAccountProfile[]): string {
    return JSON.stringify(CloudAccountProfiles.checkedList(profiles));
  }

  static mergeInitial(existing: CloudAccountProfile[], incoming: CloudAccountProfile[]): CloudAccountProfile[] {
    const merged = new Map<string, CloudAccountProfile>();
    for (const profile of CloudAccountProfiles.checkedList(existing)) {
      merged.set(CloudAccountProfiles.key(profile), profile);
    }
    for (const profile of CloudAccountProfiles.checkedList(incoming)) {
      const key = CloudAccountProfiles.key(profile);
      const current = merged.get(key);
      if (!current || current.displayName.length === 0) {
        merged.set(key, profile);
      }
    }
    if (merged.size > CloudAccountProfiles.MAX_PROFILES) {
      throw new Error('Too many restored account profiles');
    }
    return Array.from(merged.values());
  }

  private static checkedList(profiles: CloudAccountProfile[]): CloudAccountProfile[] {
    if (profiles.length > CloudAccountProfiles.MAX_PROFILES) {
      throw new Error('Too many account profiles');
    }
    const unique = new Map<string, CloudAccountProfile>();
    for (const source of profiles) {
      const profile = CloudAccountProfiles.validate(source);
      const key = CloudAccountProfiles.key(profile);
      const previous = unique.get(key);
      if (previous && previous.displayName !== profile.displayName) {
        throw new Error('Conflicting duplicate account profiles');
      }
      unique.set(key, profile);
    }
    return Array.from(unique.values());
  }
}
