import { bundleManager, common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import BuildProfile from 'BuildProfile';
import { ConsoleAppearance } from './ConsoleAppearance';
import { ConsoleFilter } from './ConsoleFilter';
import { EasyLogConfig, EasyLogStrategy, InternalEasyLogConfig } from './EasyLogConfig';
import { EasyLogPrefs } from './EasyLogPrefs';
import { ListenerHandle, ObservableValue } from './ObservableValue';
import { LogEntry } from './LogEntry';
import { InternalLogFileConfig, LogFileConfig } from './LogFileConfig';
import { LogFileSink } from './LogFileSink';
import { LogLevel } from './LogLevel';
import { LogParser } from './LogParser';
import { LogStore } from './LogStore';
import { EasyLogOverlay } from '../ui/EasyLogOverlay';

/**
 * 鸿蒙版 easyLog 唯一入口，API 尽量与 Android 版 EasyLog 对齐。
 *
 * 重要差异：HarmonyOS 不公开 hilog 流订阅接口，因此没有
 * startLogcatCapture() 的等价自动采集；宿主把已有日志出口桥到 accept()，
 * 或直接使用 d/i/w/e/step/fail 手动投递。其余环形缓冲、过滤、落盘、导出、
 * 悬浮球/面板、持久化策略与 Android 版一致。
 */
export class EasyLog {
  private static configValue: InternalEasyLogConfig = new InternalEasyLogConfig({});
  private static store: LogStore = new LogStore(3000);
  private static prefs: EasyLogPrefs | null = null;
  private static installed: boolean = false;
  private static debuggable: boolean = BuildProfile.DEBUG;
  private static forceDebug: boolean = false;
  private static fileSink: LogFileSink | null = null;
  private static packageNameValue: string = 'app';
  private static sinks: Array<(entry: LogEntry) => void> = [];

  private static enabledState: ObservableValue<boolean> = new ObservableValue<boolean>(true);
  private static appearanceState: ObservableValue<ConsoleAppearance> =
    new ObservableValue<ConsoleAppearance>(new ConsoleAppearance());
  private static filterState: ObservableValue<ConsoleFilter> =
    new ObservableValue<ConsoleFilter>(new ConsoleFilter());

  static get isEnabled(): boolean {
    return EasyLog.enabledState.value;
  }

  static get isInstalled(): boolean {
    return EasyLog.installed;
  }

  static get isAvailable(): boolean {
    return EasyLog.installed && (!EasyLog.configValue.debugOnly || EasyLog.debuggable || EasyLog.forceDebug);
  }

  static get canShow(): boolean {
    return EasyLog.isAvailable && EasyLog.enabledState.value;
  }

  static get currentConfig(): InternalEasyLogConfig {
    return EasyLog.configValue;
  }

  /** 当前生效的策略（由宿主 install 时显式选择）。 */
  static get strategy(): EasyLogStrategy {
    return EasyLog.configValue.strategy;
  }

  /**
   * 是否允许挂载日志浮层/面板。
   * 线上策略（RELEASE）恒为 false；其余看 overlayEnabled（宿主可用现有开关传入）。
   */
  static get isOverlayAllowed(): boolean {
    if (!EasyLog.isAvailable) {
      return false;
    }
    if (EasyLog.configValue.strategy === EasyLogStrategy.RELEASE) {
      return false;
    }
    return EasyLog.configValue.overlayEnabled;
  }

  /**
   * 是否允许日志台 200ms 轮询 tick。
   * 仅调试策略允许；NONE 时只有在可调试包内才允许，release 线上包绝对不跑。
   */
  static get allowsOverlayPolling(): boolean {
    if (!EasyLog.isAvailable) {
      return false;
    }
    if (EasyLog.configValue.strategy === EasyLogStrategy.DEBUG) {
      return true;
    }
    return EasyLog.configValue.strategy === EasyLogStrategy.NONE && EasyLog.debuggable;
  }

  static get appearance(): ConsoleAppearance {
    return EasyLog.appearanceState.value;
  }

  static get filter(): ConsoleFilter {
    return EasyLog.filterState.value;
  }

  static get fileLogPath(): string {
    return EasyLog.fileSink !== null ? EasyLog.fileSink.currentFilePath : '';
  }

  static get fileLogError(): string {
    return EasyLog.fileSink !== null ? EasyLog.fileSink.lastError : '';
  }

  static get droppedFileCount(): number {
    return EasyLog.fileSink !== null ? EasyLog.fileSink.droppedCount : 0;
  }

  static get isFileLogging(): boolean {
    return EasyLog.fileSink !== null;
  }

  /**
   * 强制允许日志台出现。仅用于内部灰度包：默认 debugOnly=true 时库按
   * BuildProfile.DEBUG 判断，HAR 以 release 形态集成但宿主想保留入口时可以调。
   */
  static setDebugEnabled(value: boolean): void {
    EasyLog.forceDebug = value;
  }

  /** 初始化（幂等）。建议放在 EntryAbility.onCreate。 */
  static install(context: Context, config: EasyLogConfig = {}): void {
    if (EasyLog.installed) {
      return;
    }
    const normalized: InternalEasyLogConfig = new InternalEasyLogConfig(config);
    EasyLog.configValue = normalized;
    EasyLog.store = new LogStore(normalized.capacity);
    EasyLog.packageNameValue = EasyLog.readPackageName(context);
    EasyLog.installed = true;
    EasyLog.debuggable = EasyLog.readDebuggable();

    EasyLog.enabledState.value = normalized.enabled && EasyLog.isAvailable;
    EasyLog.appearanceState.value = new ConsoleAppearance(
      normalized.panelAlpha,
      normalized.ballAlpha,
      normalized.scrimAlpha,
      'DARK',
      normalized.colors,
    ).normalized();
    EasyLog.filterState.value = new ConsoleFilter().normalized();

    EasyLog.prefs = new EasyLogPrefs();
    void EasyLog.prefs.init(context).then(() => {
      EasyLog.applySavedPreferences();
    });

    if (normalized.file !== null) {
      EasyLog.startFileLoggingNormalized(normalized.file);
    }

    // 窗口级浮层：宿主不需要在页面/根 Stack 里嵌组件，安装后自动挂到 OverlayManager，
    // 二级页、弹窗之上也常驻。UIContext 尚未就绪时由 overlay 内部延迟重试。
    if (normalized.autoAttachOverlay && EasyLog.isOverlayAllowed) {
      EasyLogOverlay.attach(context);
    }
  }

  private static readPackageName(context: Context): string {
    try {
      const abilityContext: common.UIAbilityContext = context as common.UIAbilityContext;
      return abilityContext.abilityInfo.bundleName;
    } catch (e) {
      return 'app';
    }
  }

  /**
   * 用宿主 App 的运行时调试标志判断，而不是 HAR 自己的 BuildProfile.DEBUG。
   * 这与 Android 版用 ApplicationInfo.FLAG_DEBUGGABLE 的口径一致。
   */
  private static readDebuggable(): boolean {
    try {
      const info: bundleManager.BundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      return info.appInfo.debug;
    } catch (e) {
      return BuildProfile.DEBUG;
    }
  }

  private static applySavedPreferences(): void {
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs === null) {
      return;
    }
    const savedEnabled: boolean = prefs.bool(EasyLogPrefs.keyEnabled(), EasyLog.isEnabled);
    EasyLog.enabledState.value = EasyLog.isAvailable && savedEnabled;

    const appearanceJson: string = prefs.string(EasyLogPrefs.keyAppearance(), '');
    const savedAppearance: ConsoleAppearance | null = ConsoleAppearance.fromJson(appearanceJson);
    if (savedAppearance !== null) {
      EasyLog.appearanceState.value = savedAppearance;
    }

    const filterJson: string = prefs.string(EasyLogPrefs.keyFilter(), '');
    const savedFilter: ConsoleFilter | null = ConsoleFilter.fromJson(filterJson);
    if (savedFilter !== null) {
      EasyLog.filterState.value = savedFilter.normalized();
    }
  }

  // ── 打点 ──────────────────────────────────────────────────────────

  /** 通用入口：从正文行首拆 `[模块][分类]`。不会向控制台重复输出。 */
  static accept(level: LogLevel, tag: string, message: string, throwableText: string = ''): void {
    if (!EasyLog.canShow) {
      return;
    }
    const parsed = LogParser.split(message);
    EasyLog.record(level, tag, parsed.module, parsed.category, parsed.message, throwableText);
  }

  /** 结构化入口：模块/分类直接给定，不做方括号解析。 */
  static record(
    level: LogLevel,
    trace: string,
    module: string,
    category: string,
    message: string,
    throwableText: string = '',
  ): void {
    if (!EasyLog.canShow) {
      return;
    }
    const limit: number = EasyLog.configValue.maxMessageChars;
    const text: string = message.length > limit
      ? message.substring(0, limit) + '…(' + message.length + '字)'
      : message;
    const stack: string = throwableText.length > limit
      ? throwableText.substring(0, limit) + '…'
      : throwableText;
    const entry: LogEntry = new LogEntry(
      0,
      Date.now(),
      level,
      trace,
      module,
      category,
      text,
      'ui',
      stack,
    );
    const stored: LogEntry = EasyLog.store.append(entry);
    const sink: LogFileSink | null = EasyLog.fileSink;
    if (sink !== null) {
      try {
        sink.accept(stored);
      } catch (e) {
        // 落盘异常不能影响业务线程
      }
    }
    const snapshot: Array<(entry: LogEntry) => void> = EasyLog.sinks.slice();
    for (const listener of snapshot) {
      try {
        listener(stored);
      } catch (e) {
        // 外部 sink 异常不能影响业务线程
      }
    }
  }

  /** 关键节点：面板里绿色显示，用来标记链路路标。 */
  static step(trace: string, module: string, category: string, message: string): void {
    EasyLog.record(LogLevel.STEP, trace, module, category, message);
  }

  /** 失败节点：红色，计入未读异常数。 */
  static fail(trace: string, module: string, message: string, throwableText: string = ''): void {
    EasyLog.record(LogLevel.ERROR, trace, module, '', message, throwableText);
  }

  /** 以下四个方法会同时输出到 DevEco 控制台，再旁路进日志台。 */
  static d(tag: string, message: string): void {
    if (!EasyLog.canShow) {
      return;
    }
    console.info('[' + tag + '][D] ' + message);
    EasyLog.accept(LogLevel.DEBUG, tag, message);
  }

  static i(tag: string, message: string): void {
    if (!EasyLog.canShow) {
      return;
    }
    console.info('[' + tag + '][I] ' + message);
    EasyLog.accept(LogLevel.INFO, tag, message);
  }

  static w(tag: string, message: string, throwableText: string = ''): void {
    if (!EasyLog.canShow) {
      return;
    }
    console.warn('[' + tag + '][W] ' + message);
    EasyLog.accept(LogLevel.WARN, tag, message, throwableText);
  }

  static e(tag: string, message: string, throwableText: string = ''): void {
    if (!EasyLog.canShow) {
      return;
    }
    console.error('[' + tag + '][E] ' + message);
    EasyLog.accept(LogLevel.ERROR, tag, message, throwableText);
  }

  // ── 读取与控制 ────────────────────────────────────────────────────

  static entries(): LogEntry[] {
    return EasyLog.store.snapshot();
  }

  static entriesSince(sinceId: number): LogEntry[] {
    return EasyLog.store.snapshotSince(sinceId);
  }

  static latestId(): number {
    return EasyLog.store.latestId;
  }

  static errorCount(): number {
    return EasyLog.store.errorCount;
  }

  static size(): number {
    return EasyLog.store.size;
  }

  static clear(): void {
    EasyLog.store.clear();
  }

  static setEnabled(value: boolean): void {
    if (value && !EasyLog.isAvailable) {
      return;
    }
    EasyLog.enabledState.value = value;
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs !== null) {
      prefs.setBool(EasyLogPrefs.keyEnabled(), value);
    }
  }

  static addEnabledListener(listener: (value: boolean) => void): ListenerHandle {
    return EasyLog.enabledState.addListener(listener);
  }

  static updateAppearance(
    panelAlpha?: number,
    ballAlpha?: number,
    scrimAlpha?: number,
    paletteName?: string,
  ): void {
    const next: ConsoleAppearance = EasyLog.appearanceState.value.copyWith(
      panelAlpha,
      ballAlpha,
      scrimAlpha,
      paletteName,
    );
    EasyLog.appearanceState.value = next;
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs !== null) {
      prefs.setString(EasyLogPrefs.keyAppearance(), JSON.stringify({
        panelAlpha: next.panelAlpha,
        ballAlpha: next.ballAlpha,
        scrimAlpha: next.scrimAlpha,
        paletteName: next.paletteName,
      }));
    }
  }

  static resetAppearance(): void {
    const config: InternalEasyLogConfig = EasyLog.configValue;
    EasyLog.appearanceState.value = new ConsoleAppearance(
      config.panelAlpha,
      config.ballAlpha,
      config.scrimAlpha,
      'DARK',
      config.colors,
    ).normalized();
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs !== null) {
      prefs.setString(EasyLogPrefs.keyAppearance(), '');
    }
  }

  static addAppearanceListener(listener: (value: ConsoleAppearance) => void): ListenerHandle {
    return EasyLog.appearanceState.addListener(listener);
  }

  static setFilter(filter: ConsoleFilter): void {
    const next: ConsoleFilter = filter.normalized();
    EasyLog.filterState.value = next;
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs !== null) {
      prefs.setString(EasyLogPrefs.keyFilter(), JSON.stringify({
        trace: next.trace,
        minLevel: next.minLevel,
        query: next.query,
      }));
    }
  }

  static resetFilter(): void {
    EasyLog.filterState.value = new ConsoleFilter();
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs !== null) {
      prefs.setString(EasyLogPrefs.keyFilter(), '');
    }
  }

  static addFilterListener(listener: (value: ConsoleFilter) => void): ListenerHandle {
    return EasyLog.filterState.addListener(listener);
  }

  /** 悬浮球纵向/横向归一化位置，0~1。面板 UI 按屏幕尺寸换算成 vp。 */
  static ballRatioX(defaultValue: number): number {
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs === null) {
      return defaultValue;
    }
    const value: number = prefs.number(EasyLogPrefs.keyBallX(), -1);
    return value < 0 ? defaultValue : Math.max(0, Math.min(1, value));
  }

  static ballRatioY(defaultValue: number): number {
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs === null) {
      return defaultValue;
    }
    const value: number = prefs.number(EasyLogPrefs.keyBallY(), -1);
    return value < 0 ? defaultValue : Math.max(0, Math.min(1, value));
  }

  static setBallRatio(x: number, y: number): void {
    const prefs: EasyLogPrefs | null = EasyLog.prefs;
    if (prefs === null) {
      return;
    }
    prefs.setNumber(EasyLogPrefs.keyBallX(), Math.max(0, Math.min(1, x)));
    prefs.setNumber(EasyLogPrefs.keyBallY(), Math.max(0, Math.min(1, y)));
  }

  /** 旁路消费外部日志出口：业务侧已有 LogUtil 时，在 LogUtil 里调 accept 即可。 */
  static addSink(sink: (entry: LogEntry) => void): ListenerHandle {
    EasyLog.sinks.push(sink);
    return new ListenerHandle(() => {
      const index: number = EasyLog.sinks.indexOf(sink);
      if (index >= 0) {
        EasyLog.sinks.splice(index, 1);
      }
    });
  }

  // ── 落盘 ──────────────────────────────────────────────────────────

  static startFileLogging(config: LogFileConfig): void {
    EasyLog.startFileLoggingNormalized(new InternalLogFileConfig(config));
  }

  /** 用已按策略规范化后的内部配置启动落盘，避免策略覆盖的 flushIntervalMs 丢失。 */
  private static startFileLoggingNormalized(config: InternalLogFileConfig): void {
    EasyLog.stopFileLogging();
    EasyLog.fileSink = new LogFileSink(config, EasyLog.packageNameValue);
  }

  static stopFileLogging(): void {
    if (EasyLog.fileSink !== null) {
      EasyLog.fileSink.close();
      EasyLog.fileSink = null;
    }
  }

  static flush(): void {
    if (EasyLog.fileSink !== null) {
      EasyLog.fileSink.flushNow();
    }
  }

  /** 把当前缓冲导出到 context.filesDir 下的相对路径，返回完整路径；失败返回空串。 */
  static exportTo(context: Context, relativeFile: string): string {
    if (relativeFile.length === 0) {
      return '';
    }
    try {
      const fullPath: string = context.filesDir + '/' + relativeFile;
      const slash: number = relativeFile.lastIndexOf('/');
      if (slash > 0) {
        const parent: string = context.filesDir + '/' + relativeFile.substring(0, slash);
        if (!fs.accessSync(parent)) {
          fs.mkdirSync(parent, true);
        }
      }
      const file: fs.File = fs.openSync(fullPath,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      const lines: string[] = [];
      for (const entry of EasyLog.entries()) {
        lines.push(entry.toPlainLine());
      }
      fs.writeSync(file.fd, lines.join('\n'));
      fs.closeSync(file);
      return fullPath;
    } catch (e) {
      return '';
    }
  }
}
