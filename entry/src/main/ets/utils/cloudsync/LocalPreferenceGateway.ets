import { common, ConfigurationConstant } from '@kit.AbilityKit';
import Constant from '../../model/Constant';
import { ShowType, SortType } from '../../model/MenuModel';
import { CloudPreference, CloudPreferencePolicy } from '../../model/cloudsync/CloudPreferencePolicy';
import UserPreferences from '../../model/UserPreferences';
import AppLogger from '../AppLogger';

const TAG: string = 'CloudPreferenceGateway';
/** 主题只经镜像键驱动 UI，与 TabMine 保持同一个约定 */
const APP_THEME_MODE_MIRROR_KEY: string = 'appThemeModeMirror';

/**
 * 本机配置的读写口。配置分两条存储路径，导入时必须各走各的，还要触发生效：
 *   - 主题与编辑器偏好在 UserPreferences（sendablePreferences）
 *   - 文件视图与排序在 AppStorage + PersistentStorage
 * 主题尤其容易漏：只写存储不改镜像键、不调 setColorMode，界面不会变。
 */
export class LocalPreferenceGateway {
  private context?: common.UIAbilityContext;

  constructor(context?: common.UIAbilityContext) {
    this.context = context;
  }

  /** 读出本机当前的白名单配置。取不到的项跳过，不用默认值凑数。 */
  collect(): CloudPreference[] {
    const collected: CloudPreference[] = [];
    this.pushIfValid(collected, Constant.APP_THEME_MODE,
      UserPreferences.getSync(Constant.USER_PREFERENCES, Constant.APP_THEME_MODE,
        Constant.APP_THEME_LIGHT) as string);
    this.pushIfValid(collected, Constant.TEXT_EDITOR_FONT_SIZE,
      UserPreferences.getSync(Constant.USER_PREFERENCES, Constant.TEXT_EDITOR_FONT_SIZE,
        Constant.TEXT_EDITOR_FONT_SIZE_DEFAULT) as number);
    this.pushIfValid(collected, Constant.TEXT_EDITOR_LINE_WRAP,
      UserPreferences.getSync(Constant.USER_PREFERENCES, Constant.TEXT_EDITOR_LINE_WRAP, true) as boolean);

    const showType = AppStorage.get<ShowType>(Constant.CURRENT_SHOW_TYPE);
    if (showType !== undefined) {
      this.pushIfValid(collected, Constant.CURRENT_SHOW_TYPE, showType);
    }
    const sortType = AppStorage.get<SortType>(Constant.CURRENT_SORT_TYPE);
    if (sortType !== undefined) {
      this.pushIfValid(collected, Constant.CURRENT_SORT_TYPE, sortType);
    }
    const reverse = AppStorage.get<Map<SortType, boolean>>(Constant.CURRENT_SORT_TYPE_RESERVE);
    if (reverse) {
      for (const entry of reverse.entries()) {
        try {
          this.pushIfValid(collected, CloudPreferencePolicy.sortDirectionKey(entry[0]), entry[1]);
        } catch (_) {
          // Map 里混进了未知排序类型：跳过这一条，不影响其余配置
        }
      }
    }
    return collected;
  }

  /** 应用一组配置，返回真正写下去的条数。单条失败不影响其余条目。 */
  apply(preferences: CloudPreference[]): number {
    let applied = 0;
    // 排序方向要整体替换 Map，先攒齐再一次性写，避免每条都触发一次 UI 刷新
    let reverse: Map<SortType, boolean> | undefined = undefined;
    for (const preference of preferences) {
      try {
        const checked = CloudPreferencePolicy.sanitize(preference);
        const sortType = CloudPreferencePolicy.sortTypeFromKey(checked.key);
        if (sortType !== undefined) {
          if (!reverse) {
            reverse = new Map<SortType, boolean>(
              AppStorage.get<Map<SortType, boolean>>(Constant.CURRENT_SORT_TYPE_RESERVE) ??
                new Map<SortType, boolean>());
          }
          reverse.set(sortType, checked.value as boolean);
          applied++;
          continue;
        }
        if (this.applySingle(checked)) {
          applied++;
        }
      } catch (_) {
        // 不认识的配置项跳过；恢复不该因为一条陌生配置整体失败
      }
    }
    if (reverse) {
      AppStorage.setOrCreate(Constant.CURRENT_SORT_TYPE_RESERVE, reverse);
    }
    return applied;
  }

  private applySingle(preference: CloudPreference): boolean {
    if (preference.key === Constant.APP_THEME_MODE) {
      this.applyThemeMode(preference.value as string);
      return true;
    }
    if (preference.key === Constant.TEXT_EDITOR_FONT_SIZE ||
      preference.key === Constant.TEXT_EDITOR_LINE_WRAP) {
      UserPreferences.putSync(Constant.USER_PREFERENCES, preference.key,
        preference.value as number | boolean);
      return true;
    }
    if (preference.key === Constant.CURRENT_SHOW_TYPE || preference.key === Constant.CURRENT_SORT_TYPE) {
      AppStorage.setOrCreate(preference.key, preference.value as number);
      return true;
    }
    return false;
  }

  /** 写存储之外还要改镜像键并切系统色，否则设置存下了但界面纹丝不动 */
  private applyThemeMode(mode: string): void {
    UserPreferences.putSync(Constant.USER_PREFERENCES, Constant.APP_THEME_MODE, mode);
    AppStorage.setOrCreate(APP_THEME_MODE_MIRROR_KEY, mode);
    if (!this.context) {
      return;
    }
    try {
      this.context.setColorMode(mode === Constant.APP_THEME_DARK
        ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
        : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } catch (err) {
      AppLogger.error(TAG, `set color mode failed: ${(err as Error)?.message ?? err}`);
    }
  }

  private pushIfValid(target: CloudPreference[], key: string, value: string | number | boolean): void {
    try {
      target.push(CloudPreferencePolicy.sanitize({ key: key, value: value }));
    } catch (_) {
      // 本机存着越界或历史遗留的值：不导出，免得把坏值同步到别的设备
    }
  }
}
