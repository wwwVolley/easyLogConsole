import { EasyLogTime } from './EasyLogTime';
import { LogLevel, LogLevels } from './LogLevel';

/**
 * 一条进入环形缓冲后的不可变日志。字段与 Android 版 LogEntry 一一对应。
 */
export class LogEntry {
  id: number;
  timeMillis: number;
  level: LogLevel;
  trace: string;
  module: string;
  category: string;
  message: string;
  threadName: string;
  throwable: string;

  constructor(
    id: number,
    timeMillis: number,
    level: LogLevel,
    trace: string,
    module: string,
    category: string,
    message: string,
    threadName: string,
    throwable: string = '',
  ) {
    this.id = id;
    this.timeMillis = timeMillis;
    this.level = level;
    this.trace = trace;
    this.module = module;
    this.category = category;
    this.message = message;
    this.threadName = threadName;
    this.throwable = throwable;
  }

  get scopeLabel(): string {
    if (this.module.length > 0 && this.category.length > 0) {
      return this.module + ' · ' + this.category;
    }
    if (this.module.length > 0) {
      return this.module;
    }
    if (this.category.length > 0) {
      return this.category;
    }
    return this.trace;
  }

  toPlainLine(): string {
    let text: string = EasyLogTime.formatClock(this.timeMillis) + ' ' + LogLevels.label(this.level) + ' ';
    if (this.trace.length > 0) {
      text += '[' + this.trace + '] ';
    }
    if (this.module.length > 0) {
      text += '[' + this.module + ']';
    }
    if (this.category.length > 0) {
      text += '[' + this.category + ']';
    }
    if (this.module.length > 0 || this.category.length > 0) {
      text += ' ';
    }
    text += this.message;
    if (this.throwable.length > 0) {
      text += '\n' + this.throwable;
    }
    return text;
  }
}
