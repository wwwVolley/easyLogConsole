import { ConsoleColors, ConsolePalette } from './ConsoleColors';
import { InternalLogFileConfig, LogFileConfig } from './LogFileConfig';
import { LogLevel } from './LogLevel';

export enum EasyLogTrigger {
  FLOATING_BALL = 0,
  HIDDEN = 1,
}

/**
 * 日志台运行策略（由宿主按分发版本显式选择；默认 NONE 不启用任何策略）：
 * - NONE：不套用策略，完全按显式配置运行；
 * - DEBUG：内部/调试版本，文件落盘间隔固定 800ms，允许浮层 200ms 轮询，便于现场调试；
 * - RELEASE：线上版本，保持日志写入本地但关闭 800ms 高频落盘（降为低频 5000ms），
 *            并禁止浮层挂载与轮询，避免额外耗电。
 */
export enum EasyLogStrategy {
  NONE = 0,
  DEBUG = 1,
  RELEASE = 2,
}

/**
 * 初始化配置。字段与 Android 版对齐；HarmonyOS 无法公开订阅 hilog 流，
 * autoCaptureLogcat / logcatMinLevel / logcatTags / logcatIgnoreTags
 * 这几个字段保留是为了让两端业务侧配置代码形状一致，鸿蒙版里不生效。
 */
export interface EasyLogConfig {
  debugOnly?: boolean;
  enabled?: boolean;
  capacity?: number;
  maxMessageChars?: number;
  panelAlpha?: number;
  ballAlpha?: number;
  scrimAlpha?: number;
  panelHeightFraction?: number;
  showThreadName?: boolean;
  trigger?: EasyLogTrigger;
  colors?: ConsoleColors;
  ballVisibility?: () => boolean;
  file?: LogFileConfig;
  autoCaptureLogcat?: boolean;
  logcatMinLevel?: LogLevel;
  logcatTags?: string[];
  logcatIgnoreTags?: string[];
  /** 是否自动把日志浮层挂到窗口级 OverlayManager，默认 true（无需在页面挂载组件）。 */
  autoAttachOverlay?: boolean;
  /** 运行策略；只有宿主显式设置后才会按策略覆盖落盘/浮层行为。默认 NONE。 */
  strategy?: EasyLogStrategy;
  /** 是否允许挂载日志悬浮窗/面板；线上策略下强制为 false。默认 true。 */
  overlayEnabled?: boolean;
}

/** 内部规范化配置。 */
export class InternalEasyLogConfig {
  debugOnly: boolean;
  enabled: boolean;
  capacity: number;
  maxMessageChars: number;
  panelAlpha: number;
  ballAlpha: number;
  scrimAlpha: number;
  panelHeightFraction: number;
  showThreadName: boolean;
  trigger: EasyLogTrigger;
  colors: ConsoleColors;
  ballVisibility: () => boolean;
  file: InternalLogFileConfig | null;
  autoAttachOverlay: boolean;
  strategy: EasyLogStrategy;
  overlayEnabled: boolean;

  constructor(config: EasyLogConfig) {
    const debugOnly: boolean | undefined = config.debugOnly;
    const enabled: boolean | undefined = config.enabled;
    const capacity: number | undefined = config.capacity;
    const maxChars: number | undefined = config.maxMessageChars;
    const panelAlpha: number | undefined = config.panelAlpha;
    const ballAlpha: number | undefined = config.ballAlpha;
    const scrimAlpha: number | undefined = config.scrimAlpha;
    const heightFraction: number | undefined = config.panelHeightFraction;
    const showThread: boolean | undefined = config.showThreadName;
    const trigger: EasyLogTrigger | undefined = config.trigger;
    const colors: ConsoleColors | undefined = config.colors;
    const visibility: (() => boolean) | undefined = config.ballVisibility;
    const autoAttach: boolean | undefined = config.autoAttachOverlay;
    const strategy: EasyLogStrategy | undefined = config.strategy;
    const overlayEnabled: boolean | undefined = config.overlayEnabled;

    this.debugOnly = debugOnly !== undefined ? debugOnly : true;
    this.enabled = enabled !== undefined ? enabled : true;
    this.capacity = Math.max(200, Math.min(20000, capacity !== undefined ? capacity : 3000));
    this.maxMessageChars = Math.max(200, Math.min(200000, maxChars !== undefined ? maxChars : 4000));
    this.panelAlpha = Math.max(0.2, Math.min(1, panelAlpha !== undefined ? panelAlpha : 0.82));
    this.ballAlpha = Math.max(0.15, Math.min(1, ballAlpha !== undefined ? ballAlpha : 0.55));
    this.scrimAlpha = Math.max(0, Math.min(0.8, scrimAlpha !== undefined ? scrimAlpha : 0.30));
    this.panelHeightFraction = Math.max(0.3, Math.min(0.9,
      heightFraction !== undefined ? heightFraction : 0.62));
    this.showThreadName = showThread !== undefined ? showThread : false;
    this.trigger = trigger !== undefined ? trigger : EasyLogTrigger.FLOATING_BALL;
    this.colors = colors !== undefined ? colors : ConsolePalette.DARK;
    this.ballVisibility = visibility !== undefined ? visibility : (): boolean => true;
    this.autoAttachOverlay = autoAttach !== undefined ? autoAttach : true;
    this.strategy = strategy !== undefined ? strategy : EasyLogStrategy.NONE;
    this.overlayEnabled = overlayEnabled !== undefined ? overlayEnabled : true;
    this.file = config.file !== undefined ? new InternalLogFileConfig(config.file) : null;
    InternalEasyLogConfig.applyStrategy(this);
  }

  /** 按显式选择的策略覆盖落盘间隔/浮层开关；NONE 不动任何配置。 */
  private static applyStrategy(cfg: InternalEasyLogConfig): void {
    if (cfg.strategy === EasyLogStrategy.DEBUG) {
      if (cfg.file !== null) {
        cfg.file.flushIntervalMs = 800;
      }
      return;
    }
    if (cfg.strategy === EasyLogStrategy.RELEASE) {
      if (cfg.file !== null) {
        // 线上仍写本地日志便于排查，但关闭 800ms 高频落盘，降低唤醒与写盘耗电
        cfg.file.flushIntervalMs = 5000;
      }
      cfg.overlayEnabled = false;
      cfg.autoAttachOverlay = false;
    }
  }
}
