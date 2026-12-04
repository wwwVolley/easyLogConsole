/**
 * 时间格式化。纯函数，不依赖 SimpleDateFormat，避免线程安全问题。
 */
export class EasyLogTime {
  private static pad(value: number, length: number): string {
    let text: string = Math.floor(value).toString();
    while (text.length < length) {
      text = '0' + text;
    }
    return text;
  }

  /** `14:23:07.481` */
  static formatClock(timeMillis: number): string {
    const d: Date = new Date(timeMillis);
    return EasyLogTime.pad(d.getHours(), 2) + ':' +
      EasyLogTime.pad(d.getMinutes(), 2) + ':' +
      EasyLogTime.pad(d.getSeconds(), 2) + '.' +
      EasyLogTime.pad(d.getMilliseconds(), 3);
  }

  /** `20261204` */
  static formatDate(timeMillis: number): string {
    const d: Date = new Date(timeMillis);
    return d.getFullYear().toString() +
      EasyLogTime.pad(d.getMonth() + 1, 2) +
      EasyLogTime.pad(d.getDate(), 2);
  }

  /** `130531` */
  static formatTime(timeMillis: number): string {
    const d: Date = new Date(timeMillis);
    return EasyLogTime.pad(d.getHours(), 2) +
      EasyLogTime.pad(d.getMinutes(), 2) +
      EasyLogTime.pad(d.getSeconds(), 2);
  }

  /** 与上一条日志的间隔，排查链路耗时时比绝对时间更直观。 */
  static formatDelta(deltaMillis: number): string {
    if (deltaMillis < 0) {
      return '';
    }
    if (deltaMillis < 1000) {
      return '+' + deltaMillis + 'ms';
    }
    if (deltaMillis < 60000) {
      return '+' + (deltaMillis / 1000).toFixed(1) + 's';
    }
    const minutes: number = Math.floor(deltaMillis / 60000);
    const seconds: number = Math.floor((deltaMillis % 60000) / 1000);
    return '+' + minutes + 'm' + EasyLogTime.pad(seconds, 2) + 's';
  }
}
