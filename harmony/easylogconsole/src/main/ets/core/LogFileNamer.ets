import { EasyLogTime } from './EasyLogTime';

/**
 * 文件名模板解析。占位符：{date} {time} {datetime} {pid} {package}。
 * HarmonyOS 不暴露进程号，{pid} 固定为 '0'；其余与 Android 版一致。
 */
export class LogFileNamer {
  private static readonly ILLEGAL: string = '/\\:*?"<>|\u0000';

  static resolve(pattern: string, timeMillis: number, packageName: string): string {
    let text: string = pattern;
    text = text.split('{date}').join(EasyLogTime.formatDate(timeMillis));
    text = text.split('{time}').join(EasyLogTime.formatTime(timeMillis));
    text = text.split('{datetime}').join(EasyLogTime.formatDate(timeMillis) + '-' + EasyLogTime.formatTime(timeMillis));
    text = text.split('{pid}').join('0');
    text = text.split('{package}').join(packageName.length > 0 ? packageName : 'app');

    for (let i: number = 0; i < LogFileNamer.ILLEGAL.length; i++) {
      text = text.split(LogFileNamer.ILLEGAL.charAt(i)).join('_');
    }
    return text.length > 0 ? text : 'easylog.log';
  }
}
