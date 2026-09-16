import Constant from '../Constant';
import { ShowType, SortType } from '../MenuModel';

export interface CloudPreference {
  key: string;
  value: string | number | boolean;
}

/** Only explicitly selected portable preferences belong here, never an entire preferences dump. */
export class CloudPreferencePolicy {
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
        valid = (preference.key === 'sortDirection.time' || preference.key === 'sortDirection.type' ||
          preference.key === 'sortDirection.name' || preference.key === 'sortDirection.size') &&
          typeof value === 'boolean';
        break;
    }
    if (!valid) {
      throw new Error('Unsupported preference key or value');
    }
    return { key: preference.key, value };
  }
}
