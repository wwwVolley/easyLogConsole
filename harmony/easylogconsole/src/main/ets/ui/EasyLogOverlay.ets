import { ComponentContent, UIContext, window } from '@kit.ArkUI';
import { EasyLog } from '../core/EasyLog';
import { EasyLogConsole } from './EasyLogConsole';

class EasyLogOverlayParam {
}

@Builder
function easyLogOverlayBuilder(_param: EasyLogOverlayParam): void {
  EasyLogConsole()
}

/**
 * 窗口级全局日志浮层。
 *
 * 之前日志球是页面组件（宿主在根 Stack 里挂 `EasyLogConsole()`）：
 * 一旦 router.pushUrl 打开二级页，它就被压在新页面下面，不再可见。
 * 这里改挂到 UIContext 的 OverlayManager —— 与宿主页面、路由栈无关，
 * 永远盖在所有页面和弹窗之上，也不需要在任何页面里写代码。
 *
 * `EasyLog.install()` 在 autoAttachOverlay 打开时（默认）会自动探测主窗口并挂载；
 * 也可以由宿主显式调用 `EasyLogOverlay.mount(ui)` / `EasyLogOverlay.unmount()`。
 */
export class EasyLogOverlay {
  private static content: ComponentContent<Object> | null = null;
  private static ui: UIContext | null = null;
  private static retryTimer: number = -1;
  private static retryCount: number = 0;
  private static readonly RETRY_INTERVAL_MS: number = 100;
  private static readonly MAX_RETRY_COUNT: number = 80;

  static get isMounted(): boolean {
    return EasyLogOverlay.content !== null;
  }

  /**
   * 把日志浮层挂到窗口级 OverlayManager（幂等）。
   * 挂的是全屏透明层：球以外的区域事件透传，展开面板时才拦截触摸。
   */
  static mount(ui: UIContext): boolean {
    if (!EasyLog.isOverlayAllowed) {
      return false;
    }
    if (EasyLogOverlay.content !== null) {
      return true;
    }
    try {
      EasyLogOverlay.cancelRetry();
      const param: EasyLogOverlayParam = new EasyLogOverlayParam();
      const content: ComponentContent<EasyLogOverlayParam> =
        new ComponentContent<EasyLogOverlayParam>(ui, wrapBuilder(easyLogOverlayBuilder), param);
      ui.getOverlayManager().addComponentContent(content as ComponentContent<Object>);
      EasyLogOverlay.content = content as ComponentContent<Object>;
      EasyLogOverlay.ui = ui;
      console.info('[EasyLog] 全局浮层已挂载（窗口级 OverlayManager）');
      return true;
    } catch (e) {
      console.warn('[EasyLog] 全局浮层挂载失败: ' + (e as Error).message);
      return false;
    }
  }

  /**
   * 从宿主 context 自动探测主窗口 UIContext 后挂载。
   * install 发生在 onWindowStageCreate 早期，UI 根/UIContext 可能尚未就绪，
   * 因此失败时按 100ms 间隔重试（最多 8 秒），成功后停止。
   */
  static attach(context: Context): void {
    if (!EasyLog.isOverlayAllowed) {
      return;
    }
    if (EasyLogOverlay.content !== null || EasyLogOverlay.retryTimer >= 0) {
      return;
    }
    EasyLogOverlay.retryCount = 0;
    EasyLogOverlay.tryAttach(context);
  }

  /** 卸载日志浮层；应在窗口销毁（onWindowStageDestroy）时调用。 */
  static unmount(ui?: UIContext): void {
    EasyLogOverlay.cancelRetry();
    const content: ComponentContent<Object> | null = EasyLogOverlay.content;
    if (content === null) {
      return;
    }
    const targetUi: UIContext | null = ui !== undefined ? ui : EasyLogOverlay.ui;
    EasyLogOverlay.content = null;
    EasyLogOverlay.ui = null;
    if (targetUi !== null) {
      try {
        targetUi.getOverlayManager().removeComponentContent(content);
      } catch (e) {
        console.warn('[EasyLog] 全局浮层卸载失败: ' + (e as Error).message);
      }
    }
  }

  private static tryAttach(context: Context): void {
    if (EasyLogOverlay.content !== null) {
      return;
    }
    window.getLastWindow(context).then((win: window.Window) => {
      if (EasyLogOverlay.content !== null) {
        return;
      }
      try {
        const ui: UIContext = win.getUIContext();
        if (EasyLogOverlay.mount(ui)) {
          return;
        }
      } catch (e) {
        // UIContext 尚未就绪，继续重试
      }
      EasyLogOverlay.scheduleRetry(context);
    }).catch(() => {
      EasyLogOverlay.scheduleRetry(context);
    });
  }

  private static scheduleRetry(context: Context): void {
    if (EasyLogOverlay.retryTimer >= 0 || EasyLogOverlay.content !== null) {
      return;
    }
    if (EasyLogOverlay.retryCount >= EasyLogOverlay.MAX_RETRY_COUNT) {
      console.warn('[EasyLog] 全局浮层自动挂载超时，请调用 EasyLogOverlay.mount(ui) 手动挂载');
      return;
    }
    EasyLogOverlay.retryCount += 1;
    EasyLogOverlay.retryTimer = setTimeout(() => {
      EasyLogOverlay.retryTimer = -1;
      EasyLogOverlay.tryAttach(context);
    }, EasyLogOverlay.RETRY_INTERVAL_MS) as number;
  }

  private static cancelRetry(): void {
    if (EasyLogOverlay.retryTimer >= 0) {
      clearTimeout(EasyLogOverlay.retryTimer);
      EasyLogOverlay.retryTimer = -1;
    }
  }
}
