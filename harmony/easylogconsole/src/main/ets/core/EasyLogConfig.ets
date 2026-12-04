import { ConsoleColors, ConsolePalette } from './ConsoleColors';
import { InternalLogFileConfig, LogFileConfig } from './LogFileConfig';
import { LogLevel } from './LogLevel';

export enum EasyLogTrigger {
  FLOATING_BALL = 0,
  HIDDEN = 1,
}

/**
 * 初始化配置。字段与 Android 版对齐；HarmonyOS 无法公开订阅 hilog 流，
 * autoCaptureLogcat / logcatMinLevel / logcatTags / logcatIgnoreTags / autoAttachOverlay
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
  autoAttachOverlay?: boolean;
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
    this.file = config.file !== undefined ? new InternalLogFileConfig(config.file) : null;
  }
}
