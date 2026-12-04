/**
 * 从正文行首拆出 `[模块][分类]`。只认行首最多两段，每段 1~16 字，
 * 避免把 JSON 数组、报文里的方括号误拆。实现与 Android 版 LogParser 等价。
 */
export class ParsedLog {
  module: string;
  category: string;
  message: string;

  constructor(module: string, category: string, message: string) {
    this.module = module;
    this.category = category;
    this.message = message;
  }
}

export class LogParser {
  private static readonly MAX_SEGMENT: number = 16;

  private static oneSegment(text: string): string {
    if (text.length < 3 || text.charAt(0) !== '[') {
      return '';
    }
    const close: number = text.indexOf(']');
    if (close <= 1 || close > LogParser.MAX_SEGMENT + 1) {
      return '';
    }
    const value: string = text.substring(1, close);
    if (value.indexOf('[') >= 0 || value.indexOf('\n') >= 0 || value.trim().length === 0) {
      return '';
    }
    return value;
  }

  private static trimLeft(text: string): string {
    let start: number = 0;
    while (start < text.length && (text.charAt(start) === ' ' || text.charAt(start) === '\t' || text.charAt(start) === '\n')) {
      start++;
    }
    return text.substring(start);
  }

  static split(message: string): ParsedLog {
    const first: string = LogParser.oneSegment(message);
    if (first.length === 0) {
      return new ParsedLog('', '', message);
    }

    const rest: string = LogParser.trimLeft(message.substring(message.indexOf(']') + 1));
    const second: string = LogParser.oneSegment(rest);
    if (second.length > 0) {
      const body: string = LogParser.trimLeft(rest.substring(rest.indexOf(']') + 1));
      return new ParsedLog(first, second, body);
    }
    return new ParsedLog(first, '', rest);
  }
}
