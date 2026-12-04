import { LogLevel } from './LogLevel';

/**
 * 落盘配置。默认不落盘：不传 file 时库一个字节都不写。
 *
 * 与 Android 版的差异：HarmonyOS 没有对外暴露稳定的外部 files 目录，
 * directory 传宿主自己的沙箱路径（通常是 context.filesDir + '/easylog'）。
 * maxAgeHours 用 number：0 表示不按时间清理；正数表示保留小时数。
 */
export interface LogFileConfig {
  directory: string;
  fileNamePattern?: string;
  minLevel?: LogLevel;
  maxFileBytes?: number;
  maxFiles?: number;
  maxAgeHours?: number;
  flushIntervalMs?: number;
  includeThreadName?: boolean;
}

/** 内部使用的规范化配置，避免外部调用方改字段破坏约束。 */
export class InternalLogFileConfig {
  directory: string;
  fileNamePattern: string;
  minLevel: LogLevel;
  maxFileBytes: number;
  maxFiles: number;
  maxAgeHours: number;
  flushIntervalMs: number;
  includeThreadName: boolean;

  constructor(config: LogFileConfig) {
    const pattern: string | undefined = config.fileNamePattern;
    const minLevel: LogLevel | undefined = config.minLevel;
    const maxBytes: number | undefined = config.maxFileBytes;
    const maxFiles: number | undefined = config.maxFiles;
    const maxAge: number | undefined = config.maxAgeHours;
    const interval: number | undefined = config.flushIntervalMs;
    const includeThread: boolean | undefined = config.includeThreadName;

    this.directory = config.directory;
    this.fileNamePattern = pattern !== undefined && pattern.length > 0 ? pattern : 'easylog_{date}.log';
    this.minLevel = minLevel !== undefined ? minLevel : LogLevel.DEBUG;
    this.maxFileBytes = Math.max(64 * 1024, Math.min(64 * 1024 * 1024,
      maxBytes !== undefined ? maxBytes : 2 * 1024 * 1024));
    this.maxFiles = Math.max(1, Math.min(50, maxFiles !== undefined ? maxFiles : 5));
    const age: number = maxAge !== undefined ? maxAge : 0;
    this.maxAgeHours = age <= 0 ? 0 : Math.max(1, Math.min(24 * 30, age));
    this.flushIntervalMs = Math.max(100, Math.min(10000,
      interval !== undefined ? interval : 800));
    this.includeThreadName = includeThread !== undefined ? includeThread : false;
  }
}
