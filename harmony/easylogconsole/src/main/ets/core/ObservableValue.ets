/**
 * 可关闭的监听柄。HarmonyOS ArkTS 没有稳定的全局 AutoCloseable，
 * 这里自定义一个等价物：close() 幂等。
 */
export class ListenerHandle {
  private closed: boolean = false;
  private onClose: () => void;

  constructor(onClose: () => void) {
    this.onClose = onClose;
  }

  close(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.onClose();
  }
}

/**
 * 极简可观察值。日志台状态变化不频繁，用数组遍历即可，
 * 不需要引入响应式框架，也不会为每条日志触发一次通知。
 */
export class ObservableValue<T> {
  private current: T;
  private listeners: Array<(value: T) => void> = [];

  constructor(initial: T) {
    this.current = initial;
  }

  get value(): T {
    return this.current;
  }

  set value(next: T) {
    if (next === this.current) {
      return;
    }
    this.current = next;
    const snapshot: Array<(value: T) => void> = this.listeners.slice();
    for (const listener of snapshot) {
      listener(next);
    }
  }

  addListener(listener: (value: T) => void): ListenerHandle {
    this.listeners.push(listener);
    return new ListenerHandle(() => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    });
  }
}
