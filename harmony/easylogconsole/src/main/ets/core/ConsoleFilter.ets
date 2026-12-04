import { LogEntry } from './LogEntry';
import { LogLevel, LogLevels } from './LogLevel';

/** 过滤条件：链路 + 最低级别 + 关键字。会持久化。 */
export class ConsoleFilter {
  trace: string;
  minLevel: LogLevel;
  query: string;

  constructor(trace: string = '', minLevel: LogLevel = LogLevel.DEBUG, query: string = '') {
    this.trace = trace;
    this.minLevel = minLevel;
    this.query = query;
  }

  get isDefault(): boolean {
    return this.trace.length === 0 && this.minLevel === LogLevel.DEBUG && this.query.length === 0;
  }

  normalized(): ConsoleFilter {
    return new ConsoleFilter(this.trace.trim(), this.minLevel, this.query);
  }

  matches(entry: LogEntry): boolean {
    if (this.trace.length > 0 && entry.trace !== this.trace) {
      return false;
    }
    if (!LogLevels.covers(entry.level, this.minLevel)) {
      return false;
    }
    const q: string = this.query.trim().toLowerCase();
    if (q.length === 0) {
      return true;
    }
    return entry.message.toLowerCase().includes(q) ||
      entry.module.toLowerCase().includes(q) ||
      entry.category.toLowerCase().includes(q) ||
      entry.trace.toLowerCase().includes(q);
  }

  static fromJson(json: string): ConsoleFilter | null {
    if (json.length === 0) {
      return null;
    }
    try {
      const obj: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
      const level: number = Number(obj['minLevel']);
      const traceValue: Object | undefined = obj['trace'];
      const queryValue: Object | undefined = obj['query'];
      const trace: string = traceValue === undefined ? '' : String(traceValue);
      const query: string = queryValue === undefined ? '' : String(queryValue);
      const value: ConsoleFilter = new ConsoleFilter(
        trace,
        level >= LogLevel.VERBOSE && level <= LogLevel.ERROR
          ? LogLevels.fromNumber(level)
          : LogLevel.DEBUG,
        query,
      );
      return value.normalized();
    } catch (e) {
      return null;
    }
  }
}
