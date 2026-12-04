import { LogLevel } from './LogLevel';

/** 0xAARRGGBB 配色，和 Android 版 ConsoleColors 字段一一对应。 */
export class ConsoleColors {
  panel: number;
  scrim: number;
  surface: number;
  stroke: number;
  divider: number;
  text: number;
  textSecondary: number;
  textTertiary: number;
  step: number;
  info: number;
  warn: number;
  error: number;
  debug: number;
  verbose: number;
  errorText: number;
  stepText: number;
  ballBackground: number;
  badge: number;

  constructor(
    panel: number = 0xFF14161A,
    scrim: number = 0xFF000000,
    surface: number = 0x14FFFFFF,
    stroke: number = 0x26FFFFFF,
    divider: number = 0x14FFFFFF,
    text: number = 0xFFE9EDF2,
    textSecondary: number = 0xFF98A2B0,
    textTertiary: number = 0xFF6B7480,
    step: number = 0xFF4ED8A0,
    info: number = 0xFF6EB4F7,
    warn: number = 0xFFF5B942,
    error: number = 0xFFFF6B6B,
    debug: number = 0xFF9AA0A6,
    verbose: number = 0xFF6B7480,
    errorText: number = 0xFFFFD9D9,
    stepText: number = 0xFFD8FFF0,
    ballBackground: number = 0xFF161A20,
    badge: number = 0xFFFF5D5D,
  ) {
    this.panel = panel;
    this.scrim = scrim;
    this.surface = surface;
    this.stroke = stroke;
    this.divider = divider;
    this.text = text;
    this.textSecondary = textSecondary;
    this.textTertiary = textTertiary;
    this.step = step;
    this.info = info;
    this.warn = warn;
    this.error = error;
    this.debug = debug;
    this.verbose = verbose;
    this.errorText = errorText;
    this.stepText = stepText;
    this.ballBackground = ballBackground;
    this.badge = badge;
  }

  colorOf(level: LogLevel): number {
    switch (level) {
      case LogLevel.VERBOSE:
        return this.verbose;
      case LogLevel.DEBUG:
        return this.debug;
      case LogLevel.INFO:
        return this.info;
      case LogLevel.STEP:
        return this.step;
      case LogLevel.WARN:
        return this.warn;
      case LogLevel.ERROR:
        return this.error;
      default:
        return this.info;
    }
  }

  /** 把 0xAARRGGBB 转成 ArkUI 需要的 '#AARRGGBB'，alphaScale 用于面板不透明度。 */
  static toCss(argb: number, alphaScale: number = 1): string {
    const baseAlpha: number = (argb >>> 24) & 0xFF;
    const alpha: number = Math.max(0, Math.min(255, Math.round(baseAlpha * alphaScale)));
    const red: number = (argb >>> 16) & 0xFF;
    const green: number = (argb >>> 8) & 0xFF;
    const blue: number = argb & 0xFF;
    return '#' + ConsoleColors.hex2(alpha) + ConsoleColors.hex2(red) +
      ConsoleColors.hex2(green) + ConsoleColors.hex2(blue);
  }

  private static hex2(value: number): string {
    const text: string = Math.max(0, Math.min(255, value)).toString(16).toUpperCase();
    return text.length === 1 ? '0' + text : text;
  }
}

/** 三套内置配色，和 Android 版 ConsolePalette 一致。 */
export class ConsolePalette {
  static readonly DARK: ConsoleColors = new ConsoleColors();
  static readonly TERMINAL: ConsoleColors = new ConsoleColors(
    0xFF07120B, 0xFF000000, 0x1A3DFF88, 0x3D31FF7A, 0x1F31FF7A,
    0xFF8CFFB8, 0xFF4FD98A, 0xFF2E8F5B, 0xFF35FF8F, 0xFF6FE3C6,
    0xFFFFD166, 0xFFFF6B6B, 0xFF4FD98A, 0xFF2E8F5B, 0xFFFFC9C9,
    0xFFB8FFD6, 0xFF0B1F14, 0xFFFF5D5D,
  );
  static readonly LIGHT: ConsoleColors = new ConsoleColors(
    0xFFF6F7F9, 0xFF000000, 0x0F000000, 0x1F000000, 0x14000000,
    0xFF1A1D21, 0xFF5B6470, 0xFF8A93A0, 0xFF0B8F5E, 0xFF1F6FB2,
    0xFF9A6A00, 0xFFC62828, 0xFF5B6470, 0xFF8A93A0, 0xFF8B1A1A,
    0xFF0A6B47, 0xFF2B3038, 0xFFD93A3A,
  );

  static byName(name: string): ConsoleColors {
    if (name === 'TERMINAL') {
      return ConsolePalette.TERMINAL;
    }
    if (name === 'LIGHT') {
      return ConsolePalette.LIGHT;
    }
    return ConsolePalette.DARK;
  }
}
