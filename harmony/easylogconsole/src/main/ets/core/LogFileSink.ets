import { fileIo as fs } from '@kit.CoreFileKit';
import { EasyLogTime } from './EasyLogTime';
import { InternalLogFileConfig } from './LogFileConfig';
import { LogEntry } from './LogEntry';
import { LogLevels } from './LogLevel';
import { LogFileNamer } from './LogFileNamer';
import { LogFileRetention } from './LogFileRetention';

/**
 * 文件落盘。打点线程只入队，定时线程批量写；队列满丢弃新日志并计数。
 * 清理同时看体积（滚动副本数）和时间（lastModified），避免长期运行占满磁盘。
 */
export class LogFileSink {
  private static readonly MAX_QUEUE: number = 20000;
  private static readonly MAX_BATCH_CHARS: number = 256 * 1024;
  private static readonly PRUNE_INTERVAL_MS: number = 5 * 60 * 1000;

  private readonly config: InternalLogFileConfig;
  private readonly packageName: string;
  private queue: string[] = [];
  private timerId: number = -1;
  private writer: fs.File | null = null;
  private currentPath: string = '';
  private lastPruneAtMs: number = 0;
  private lastErrorText: string = '';
  private dropped: number = 0;
  private disposed: boolean = false;

  constructor(config: InternalLogFileConfig, packageName: string) {
    this.config = config;
    this.packageName = packageName;
    this.timerId = setInterval(() => {
      try {
        this.flushBatch(LogFileSink.MAX_BATCH_CHARS);
      } catch (e) {
        this.lastErrorText = LogFileSink.errorText(e);
      }
    }, config.flushIntervalMs) as number;
  }

  get currentFilePath(): string {
    return this.currentPath;
  }

  get lastError(): string {
    return this.lastErrorText;
  }

  get droppedCount(): number {
    return this.dropped;
  }

  accept(entry: LogEntry): void {
    if (this.disposed) {
      return;
    }
    if (!LogLevels.covers(entry.level, this.config.minLevel)) {
      return;
    }
    if (this.queue.length >= LogFileSink.MAX_QUEUE) {
      this.dropped++;
      return;
    }
    this.queue.push(this.format(entry));
  }

  /** 进程退出 / 崩溃兜底用：立刻把队列写完并 flush。 */
  flushNow(): void {
    try {
      this.flushAll();
    } catch (e) {
      this.lastErrorText = LogFileSink.errorText(e);
    }
  }

  close(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
    this.flushNow();
    this.closeWriter();
  }

  private static errorText(e: Object): string {
    if (e instanceof Error) {
      return e.message.length > 0 ? e.message : '写入日志失败';
    }
    return '写入日志失败';
  }

  private format(entry: LogEntry): string {
    let text: string = EasyLogTime.formatClock(entry.timeMillis) + ' ' +
      LogLevels.label(entry.level) + ' ';
    if (entry.trace.length > 0) {
      text += '[' + entry.trace + '] ';
    }
    if (entry.module.length > 0) {
      text += '[' + entry.module + ']';
    }
    if (entry.category.length > 0) {
      text += '[' + entry.category + ']';
    }
    if (entry.module.length > 0 || entry.category.length > 0) {
      text += ' ';
    }
    if (this.config.includeThreadName && entry.threadName.length > 0) {
      text += '(@' + entry.threadName + ') ';
    }
    text += entry.message;
    if (entry.throwable.length > 0) {
      text += '\n' + entry.throwable;
    }
    return text;
  }

  /** 一次最多搬 MAX_BATCH_CHARS，避免长时间堆积后拼出超大字符串。 */
  private flushBatch(maxChars: number): boolean {
    if (this.queue.length === 0 && this.writer === null) {
      return false;
    }
    this.ensureDirectory();
    const fd: number = this.ensureWriter();

    const batch: string[] = [];
    let chars: number = 0;
    while (this.queue.length > 0) {
      const line: string = this.queue.shift() as string;
      batch.push(line);
      chars += line.length + 1;
      if (chars >= maxChars) {
        break;
      }
    }
    if (batch.length > 0) {
      fs.writeSync(fd, batch.join('\n') + '\n');
      this.lastErrorText = '';
    }
    this.rollIfNeeded();
    this.pruneExpiredIfDue();
    return this.queue.length > 0;
  }

  private flushAll(): void {
    let hasMore: boolean = true;
    let guard: number = 0;
    while (hasMore && guard < 1000) {
      hasMore = this.flushBatch(LogFileSink.MAX_BATCH_CHARS);
      guard++;
    }
  }

  private ensureDirectory(): void {
    const dir: string = this.config.directory;
    if (dir.length === 0) {
      throw new Error('未配置落盘目录');
    }
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
    } catch (e) {
      if (e instanceof Error && e.message.includes('exist')) {
        return;
      }
      throw new Error(e instanceof Error ? e.message : '创建日志目录失败');
    }
  }

  private ensureWriter(): number {
    if (this.writer !== null) {
      return this.writer.fd;
    }
    const name: string = LogFileNamer.resolve(
      this.config.fileNamePattern,
      Date.now(),
      this.packageName,
    );
    const path: string = this.config.directory + '/' + name;
    this.writer = fs.openSync(path,
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.APPEND);
    this.currentPath = path;
    return this.writer.fd;
  }

  private closeWriter(): void {
    if (this.writer !== null) {
      try {
        fs.closeSync(this.writer);
      } catch (e) {
        // 退出路径上不能因为关闭失败再抛异常
      }
      this.writer = null;
    }
    this.currentPath = '';
  }

  private rollIfNeeded(): void {
    if (this.currentPath.length === 0) {
      return;
    }
    let size: number = 0;
    try {
      size = Number(fs.statSync(this.currentPath).size);
    } catch (e) {
      return;
    }
    if (size < this.config.maxFileBytes) {
      return;
    }

    this.closeWriter();
    const current: string = this.currentPath;
    try {
      if (this.config.maxFiles <= 1) {
        if (fs.accessSync(current)) {
          fs.unlinkSync(current);
        }
        return;
      }
      for (let index: number = this.config.maxFiles - 1; index >= 1; index--) {
        const from: string = current + '.' + index;
        if (!fs.accessSync(from)) {
          continue;
        }
        if (index + 1 >= this.config.maxFiles) {
          fs.unlinkSync(from);
        } else {
          fs.renameSync(from, current + '.' + (index + 1));
        }
      }
      if (fs.accessSync(current)) {
        fs.renameSync(current, current + '.1');
      }
    } catch (e) {
      this.lastErrorText = LogFileSink.errorText(e as Object);
    } finally {
      // currentPath 在 closeWriter 里已清空，下一批会重新创建当前文件
    }
  }

  private pruneExpiredIfDue(): void {
    if (this.config.maxAgeHours <= 0) {
      return;
    }
    const now: number = Date.now();
    if (now - this.lastPruneAtMs < LogFileSink.PRUNE_INTERVAL_MS) {
      return;
    }
    this.lastPruneAtMs = now;
    const cutoff: number = now - this.config.maxAgeHours * 3600 * 1000;
    let names: string[] = [];
    try {
      names = fs.listFileSync(this.config.directory);
    } catch (e) {
      return;
    }
    for (const name of names) {
      const path: string = this.config.directory + '/' + name;
      if (path === this.currentPath) {
        continue;
      }
      if (!LogFileRetention.isOwnFile(name, this.config.fileNamePattern)) {
        continue;
      }
      try {
        const stat: fs.Stat = fs.statSync(path);
        if (Number(stat.mtime) < cutoff) {
          fs.unlinkSync(path);
        }
      } catch (e) {
        // 某个文件删不掉不影响后续日志落盘
      }
    }
  }
}
