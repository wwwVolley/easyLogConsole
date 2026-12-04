import { ConsoleColors, ConsolePalette } from './ConsoleColors';

/** 运行时外观：面板/球/遮罩不透明度 + 当前配色。会持久化。 */
export class ConsoleAppearance {
  panelAlpha: number;
  ballAlpha: number;
  scrimAlpha: number;
  paletteName: string;
  colors: ConsoleColors;

  constructor(
    panelAlpha: number = 0.82,
    ballAlpha: number = 0.55,
    scrimAlpha: number = 0.30,
    paletteName: string = 'DARK',
    colors: ConsoleColors = ConsolePalette.DARK,
  ) {
    this.panelAlpha = panelAlpha;
    this.ballAlpha = ballAlpha;
    this.scrimAlpha = scrimAlpha;
    this.paletteName = paletteName;
    this.colors = colors;
  }

  normalized(): ConsoleAppearance {
    return new ConsoleAppearance(
      Math.max(0.2, Math.min(1, this.panelAlpha)),
      Math.max(0.15, Math.min(1, this.ballAlpha)),
      Math.max(0, Math.min(0.8, this.scrimAlpha)),
      this.paletteName,
      this.colors,
    );
  }

  copyWith(
    panelAlpha?: number,
    ballAlpha?: number,
    scrimAlpha?: number,
    paletteName?: string,
  ): ConsoleAppearance {
    const next: ConsoleAppearance = new ConsoleAppearance(
      panelAlpha !== undefined ? panelAlpha : this.panelAlpha,
      ballAlpha !== undefined ? ballAlpha : this.ballAlpha,
      scrimAlpha !== undefined ? scrimAlpha : this.scrimAlpha,
      paletteName !== undefined ? paletteName : this.paletteName,
      paletteName !== undefined ? ConsolePalette.byName(paletteName) : this.colors,
    );
    return next.normalized();
  }

  static fromJson(json: string): ConsoleAppearance | null {
    if (json.length === 0) {
      return null;
    }
    try {
      const obj: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
      const panel: number = Number(obj['panelAlpha']);
      const ball: number = Number(obj['ballAlpha']);
      const scrim: number = Number(obj['scrimAlpha']);
      const name: string = String(obj['paletteName']);
      const value: ConsoleAppearance = new ConsoleAppearance(
        isNaN(panel) ? 0.82 : panel,
        isNaN(ball) ? 0.55 : ball,
        isNaN(scrim) ? 0.30 : scrim,
        name.length > 0 ? name : 'DARK',
        ConsolePalette.byName(name),
      );
      return value.normalized();
    } catch (e) {
      return null;
    }
  }
}
