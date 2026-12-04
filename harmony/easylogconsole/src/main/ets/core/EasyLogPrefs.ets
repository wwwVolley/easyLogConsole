import { preferences } from '@kit.ArkData';

/**
 * 日志台偏好的轻量封装。读取全走内存缓存，写入异步落盘；
 * 初始化失败也不能阻断 App 启动，此时所有读写退化为内存态。
 */
export class EasyLogPrefs {
  private static readonly NAME: string = 'easylog_console_prefs';
  private static readonly ENABLED: string = 'enabled';
  private static readonly APPEARANCE: string = 'appearance';
  private static readonly FILTER: string = 'filter';
  private static readonly BALL_X: string = 'ball_x';
  private static readonly BALL_Y: string = 'ball_y';

  private prefs: preferences.Preferences | null = null;
  private cache: Map<string, Object> = new Map<string, Object>();

  async init(context: Context): Promise<void> {
    try {
      this.prefs = await preferences.getPreferences(context, EasyLogPrefs.NAME);
      const enabled: Object = await this.prefs.get(EasyLogPrefs.ENABLED, true);
      const appearance: Object = await this.prefs.get(EasyLogPrefs.APPEARANCE, '');
      const filter: Object = await this.prefs.get(EasyLogPrefs.FILTER, '');
      const ballX: Object = await this.prefs.get(EasyLogPrefs.BALL_X, -1);
      const ballY: Object = await this.prefs.get(EasyLogPrefs.BALL_Y, -1);
      this.cache.set(EasyLogPrefs.ENABLED, enabled);
      this.cache.set(EasyLogPrefs.APPEARANCE, appearance);
      this.cache.set(EasyLogPrefs.FILTER, filter);
      this.cache.set(EasyLogPrefs.BALL_X, ballX);
      this.cache.set(EasyLogPrefs.BALL_Y, ballY);
    } catch (e) {
      this.prefs = null;
    }
  }

  bool(key: string, defaultValue: boolean): boolean {
    const value: Object | undefined = this.cache.get(key);
    if (value === undefined) {
      return defaultValue;
    }
    return value as boolean;
  }

  number(key: string, defaultValue: number): number {
    const value: Object | undefined = this.cache.get(key);
    if (value === undefined) {
      return defaultValue;
    }
    const result: number = value as number;
    return isNaN(result) ? defaultValue : result;
  }

  string(key: string, defaultValue: string): string {
    const value: Object | undefined = this.cache.get(key);
    if (value === undefined) {
      return defaultValue;
    }
    const result: string = value as string;
    return result.length > 0 ? result : defaultValue;
  }

  setBool(key: string, value: boolean): void {
    this.cache.set(key, value);
    void this.write(key, value);
  }

  setNumber(key: string, value: number): void {
    this.cache.set(key, value);
    void this.write(key, value);
  }

  setString(key: string, value: string): void {
    this.cache.set(key, value);
    void this.write(key, value);
  }

  static keyEnabled(): string {
    return EasyLogPrefs.ENABLED;
  }

  static keyAppearance(): string {
    return EasyLogPrefs.APPEARANCE;
  }

  static keyFilter(): string {
    return EasyLogPrefs.FILTER;
  }

  static keyBallX(): string {
    return EasyLogPrefs.BALL_X;
  }

  static keyBallY(): string {
    return EasyLogPrefs.BALL_Y;
  }

  private async write(key: string, value: string | number | boolean): Promise<void> {
    const target: preferences.Preferences | null = this.prefs;
    if (target === null) {
      return;
    }
    try {
      await target.put(key, value);
      await target.flush();
    } catch (e) {
      // 偏好写失败不影响日志能力
    }
  }
}
