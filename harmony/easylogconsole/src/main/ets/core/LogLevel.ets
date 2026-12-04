/**
 * 日志级别。数值越大越严重，和 Android 版 LogLevel 的 ordinal 语义一致。
 */
export enum LogLevel {
  VERBOSE = 0,
  DEBUG = 1,
  INFO = 2,
  STEP = 3,
  WARN = 4,
  ERROR = 5,
}

/**
 * 级别工具。刻意不用 enum 的成员方法：ArkTS 对 enum 上挂复杂方法支持并不稳定，
 * 纯函数更利于 HAR 模块被不同 SDK 版本编译。
 */
export class LogLevels {
  static label(level: LogLevel): string {
    switch (level) {
      case LogLevel.VERBOSE:
        return 'V';
      case LogLevel.DEBUG:
        return 'D';
      case LogLevel.INFO:
        return 'I';
      case LogLevel.STEP:
        return '★';
      case LogLevel.WARN:
        return 'W';
      case LogLevel.ERROR:
        return 'E';
      default:
        return 'I';
    }
  }

  /** 是否达到门槛（含）。 */
  static covers(level: LogLevel, minLevel: LogLevel): boolean {
    return level >= minLevel;
  }

  static fromNumber(value: number): LogLevel {
    if (value <= LogLevel.VERBOSE) {
      return LogLevel.VERBOSE;
    }
    if (value <= LogLevel.DEBUG) {
      return LogLevel.DEBUG;
    }
    if (value <= LogLevel.INFO) {
      return LogLevel.INFO;
    }
    if (value <= LogLevel.STEP) {
      return LogLevel.STEP;
    }
    if (value <= LogLevel.WARN) {
      return LogLevel.WARN;
    }
    return LogLevel.ERROR;
  }
}
