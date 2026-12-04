/**
 * 只识别本库按模板滚出来的文件，绝不删宿主目录里别人的文件。
 * 与 Android 版 LogFileRetention 逻辑一致。
 */
export class LogFileRetention {
  private static stripRollIndex(fileName: string): string {
    const dot: number = fileName.lastIndexOf('.');
    if (dot <= 0 || dot === fileName.length - 1) {
      return fileName;
    }
    const tail: string = fileName.substring(dot + 1);
    let allDigits: boolean = tail.length > 0;
    for (let i: number = 0; i < tail.length; i++) {
      const ch: string = tail.charAt(i);
      if (ch < '0' || ch > '9') {
        allDigits = false;
        break;
      }
    }
    return allDigits ? fileName.substring(0, dot) : fileName;
  }

  static isOwnFile(fileName: string, pattern: string): boolean {
    if (fileName.length === 0) {
      return false;
    }
    const open: number = pattern.indexOf('{');
    const close: number = pattern.lastIndexOf('}');
    if (open < 0 && close < 0) {
      return LogFileRetention.stripRollIndex(fileName) === pattern;
    }

    const prefix: string = open >= 0 ? pattern.substring(0, open) : pattern;
    const suffix: string = close >= 0 && close + 1 <= pattern.length
      ? pattern.substring(close + 1)
      : '';
    const core: string = LogFileRetention.stripRollIndex(fileName);
    if (!core.startsWith(prefix)) {
      return false;
    }
    if (suffix.length === 0) {
      return core.length > prefix.length;
    }
    if (!core.endsWith(suffix)) {
      return false;
    }
    return core.length > prefix.length + suffix.length;
  }
}
