import { ListenerHandle, ObservableValue } from './ObservableValue';

/**
 * 面板开合与悬浮球显隐。放在库里而不是 UI 内部，
 * 这样宿主可以在「版本号连点 7 次」这类入口直接调 show()。
 */
export class EasyLogConsoleController {
  private static readonly openState: ObservableValue<boolean> = new ObservableValue<boolean>(false);
  private static readonly ballOverrideState: ObservableValue<boolean> = new ObservableValue<boolean>(true);
  private static overrideSet: boolean = false;
  private static openedOnce: boolean = false;

  static get isOpen(): boolean {
    return EasyLogConsoleController.openState.value;
  }

  static get hasOpenedOnce(): boolean {
    return EasyLogConsoleController.openedOnce;
  }

  /** null = 听配置里的 ballVisibility；非 null = 宿主强制显隐。 */
  static get ballVisibleOverride(): boolean | null {
    return EasyLogConsoleController.overrideSet
      ? EasyLogConsoleController.ballOverrideState.value
      : null;
  }

  static show(): void {
    EasyLogConsoleController.openedOnce = true;
    EasyLogConsoleController.openState.value = true;
  }

  static hide(): void {
    EasyLogConsoleController.openState.value = false;
  }

  static toggle(): void {
    if (!EasyLogConsoleController.openState.value) {
      EasyLogConsoleController.openedOnce = true;
    }
    EasyLogConsoleController.openState.value = !EasyLogConsoleController.openState.value;
  }

  static setBallVisible(visible: boolean | null): void {
    if (visible === null) {
      EasyLogConsoleController.overrideSet = false;
      return;
    }
    EasyLogConsoleController.overrideSet = true;
    EasyLogConsoleController.ballOverrideState.value = visible;
  }

  static addOpenListener(listener: (value: boolean) => void): ListenerHandle {
    return EasyLogConsoleController.openState.addListener(listener);
  }

  static addBallVisibleListener(listener: (value: boolean) => void): ListenerHandle {
    return EasyLogConsoleController.ballOverrideState.addListener(listener);
  }
}
