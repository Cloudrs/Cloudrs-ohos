import Constant from '../Constant';
import { ShowType, SortType } from '../MenuModel';

export interface CloudPreference {
  key: string;
  value: string | number | boolean;
}

/** Only explicitly selected portable preferences belong here, never an entire preferences dump. */
export class CloudPreferencePolicy {
  /** 排序方向在本机是一个 Map，线上拆成一条一条；前缀集中在这里，别再散着写字面量 */
  static readonly SORT_DIRECTION_PREFIX: string = 'sortDirection.';

  private static readonly SORT_DIRECTION_SUFFIX: Map<SortType, string> = new Map<SortType, string>([
    [SortType.SORT_BY_TIME, 'time'],
    [SortType.SORT_BY_TYPE, 'type'],
    [SortType.SORT_BY_NAME, 'name'],
    [SortType.SORT_BY_SIZE, 'size']
  ]);

  static sortDirectionKey(sort: SortType): string {
    const suffix = CloudPreferencePolicy.SORT_DIRECTION_SUFFIX.get(sort);
    if (!suffix) {
      throw new Error('Unsupported sort type');
    }
    return `${CloudPreferencePolicy.SORT_DIRECTION_PREFIX}${suffix}`;
  }

  /** 认不出来的 key 返回 undefined，调用方据此跳过而不是猜一个排序类型 */
  static sortTypeFromKey(key: string): SortType | undefined {
    for (const entry of CloudPreferencePolicy.SORT_DIRECTION_SUFFIX.entries()) {
      if (CloudPreferencePolicy.sortDirectionKey(entry[0]) === key) {
        return entry[0];
      }
    }
    return undefined;
  }
  static sanitize(preference: CloudPreference): CloudPreference {
    if (!preference || typeof preference !== 'object' || typeof preference.key !== 'string') {
      throw new Error('Invalid preference');
    }
    const value = preference.value;
    let valid = false;
    switch (preference.key) {
      case Constant.APP_THEME_MODE:
        valid = value === Constant.APP_THEME_LIGHT || value === Constant.APP_THEME_DARK;
        break;
      case Constant.CURRENT_SHOW_TYPE:
        valid = value === ShowType.SHOW_ICON || value === ShowType.SHOW_LIST;
        break;
      case Constant.CURRENT_SORT_TYPE:
        valid = value === SortType.SORT_BY_TIME || value === SortType.SORT_BY_TYPE ||
          value === SortType.SORT_BY_NAME || value === SortType.SORT_BY_SIZE;
        break;
      case Constant.TEXT_EDITOR_FONT_SIZE:
        valid = typeof value === 'number' && Number.isInteger(value) &&
          value >= Constant.TEXT_EDITOR_FONT_SIZE_MIN && value <= Constant.TEXT_EDITOR_FONT_SIZE_MAX;
        break;
      case Constant.TEXT_EDITOR_LINE_WRAP:
        valid = typeof value === 'boolean';
        break;
      default:
        // These wire keys represent entries of the local sort-direction Map, not storage keys.
        valid = CloudPreferencePolicy.sortTypeFromKey(preference.key) !== undefined &&
          typeof value === 'boolean';
        break;
    }
    if (!valid) {
      throw new Error('Unsupported preference key or value');
    }
    return { key: preference.key, value };
  }
}
