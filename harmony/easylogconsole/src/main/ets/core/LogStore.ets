import { LogEntry } from './LogEntry';
import { LogLevel, LogLevels } from './LogLevel';

/**
 * 环形缓冲：只保留最近 capacity 条，满了从最旧的开始丢。
 *
 * JS 事件循环里同一时刻只有一个回调在跑，因此这里不需要显式锁；
 * 所有 public 方法都只做数组操作和赋值，不做格式化、不做 IO。
 */
export class LogStore {
  private readonly maxSize: number;
  private buffer: LogEntry[] = [];
  private nextId: number = 1;
  private errorSequence: number = 0;

  constructor(capacity: number) {
    this.maxSize = Math.max(200, Math.min(20000, Math.floor(capacity)));
  }

  get size(): number {
    return this.buffer.length;
  }

  get latestId(): number {
    return this.nextId - 1;
  }

  get errorCount(): number {
    return this.errorSequence;
  }

  append(entry: LogEntry): LogEntry {
    const stored: LogEntry = new LogEntry(
      this.nextId++,
      entry.timeMillis,
      entry.level,
      entry.trace,
      entry.module,
      entry.category,
      entry.message,
      entry.threadName,
      entry.throwable,
    );
    this.buffer.push(stored);
    if (this.buffer.length > this.maxSize) {
      this.buffer.shift();
    }
    if (LogLevels.covers(stored.level, LogLevel.WARN)) {
      this.errorSequence++;
    }
    return stored;
  }

  snapshot(): LogEntry[] {
    return this.buffer.slice();
  }

  /** 只要 id 大于 sinceId 的尾部增量；面板每 120~200ms 拉一次，不每次复制全量。 */
  snapshotSince(sinceId: number): LogEntry[] {
    const tail: LogEntry[] = [];
    for (let i: number = this.buffer.length - 1; i >= 0; i--) {
      const entry: LogEntry = this.buffer[i];
      if (entry.id <= sinceId) {
        break;
      }
      tail.push(entry);
    }
    tail.reverse();
    return tail;
  }

  clear(): void {
    this.buffer = [];
  }
}
