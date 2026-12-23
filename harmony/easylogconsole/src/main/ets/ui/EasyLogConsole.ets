import { display } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { ConsoleAppearance } from '../core/ConsoleAppearance';
import { ConsoleColors, ConsolePalette } from '../core/ConsoleColors';
import { ConsoleFilter } from '../core/ConsoleFilter';
import { EasyLog } from '../core/EasyLog';
import { EasyLogTrigger } from '../core/EasyLogConfig';
import { EasyLogConsoleController } from '../core/EasyLogConsoleController';
import { EasyLogTime } from '../core/EasyLogTime';
import { ListenerHandle } from '../core/ObservableValue';
import { LogEntry } from '../core/LogEntry';
import { LogLevel, LogLevels } from '../core/LogLevel';

const BALL_SIZE: number = 52;
const POLL_INTERVAL_MS: number = 200;
const POLICY_INTERVAL_MS: number = 500;
const MAX_VISIBLE_ROWS: number = 3000;
const LEVELS: LogLevel[] = [
  LogLevel.DEBUG,
  LogLevel.INFO,
  LogLevel.STEP,
  LogLevel.WARN,
  LogLevel.ERROR,
];

/**
 * 鸿蒙版日志台入口：一个可拖动的半透明 LOG 球 + 底部半透明日志面板。
 *
 * 宿主不需要在页面里挂本组件：`EasyLogOverlay` 会通过窗口级 OverlayManager 挂载，
 * 始终位于所有页面/弹窗之上。仅在需要把日志台嵌进某个特定页面时才直接放置。
 * 不挂载时不注册轮询、不占内存；release 包默认由 debugOnly + BuildProfile.DEBUG 关掉。
 */
@Component
export struct EasyLogConsole {
  @State consoleEnabled: boolean = true;
  @State ballVisible: boolean = true;
  @State ballX: number = 300;
  @State ballY: number = 500;
  @State showPanel: boolean = false;
  @State rows: LogEntry[] = [];
  @State traces: string[] = [];
  @State traceFilter: string = '';
  @State minLevel: LogLevel = LogLevel.DEBUG;
  @State query: string = '';
  @State paused: boolean = false;
  @State settingsOpen: boolean = false;
  @State totalCount: number = 0;
  @State errorCount: number = 0;
  @State appearance: ConsoleAppearance = new ConsoleAppearance();
  @State panelHeightPercent: number = 62;
  @State expandedIds: number[] = [];

  private lastId: number = 0;
  private pollTimer: number = -1;
  private listeners: ListenerHandle[] = [];
  private screenW: number = 360;
  private screenH: number = 780;
  private lastPolicyAt: number = 0;
  private seenErrors: number = 0;
  private dragStartX: number = 0;
  private dragStartY: number = 0;
  private dragging: boolean = false;
  private dragged: boolean = false;
  private suppressClick: boolean = false;
  private downTime: number = 0;

  aboutToAppear(): void {
    if (!EasyLog.isInstalled) {
      EasyLog.install(getContext(this) as Context, {});
    }
    this.computeBounds();
    this.appearance = EasyLog.appearance;
    this.panelHeightPercent = Math.round(EasyLog.currentConfig.panelHeightFraction * 100);
    this.consoleEnabled = EasyLog.isEnabled;
    this.traceFilter = EasyLog.filter.trace;
    this.minLevel = EasyLog.filter.minLevel;
    this.query = EasyLog.filter.query;
    this.showPanel = EasyLogConsoleController.isOpen;
    this.applyBallPosition();
    this.resetRows();
    this.updateBallVisibility();

    this.listeners.push(EasyLog.addEnabledListener((value: boolean) => {
      this.consoleEnabled = value;
    }));
    this.listeners.push(EasyLog.addAppearanceListener((value: ConsoleAppearance) => {
      this.appearance = value;
    }));
    this.listeners.push(EasyLogConsoleController.addOpenListener((value: boolean) => {
      this.showPanel = value;
      if (value) {
        this.seenErrors = EasyLog.errorCount();
        this.errorCount = this.seenErrors;
        this.resetRows();
      }
    }));
    // 200ms tick 仅允许调试策略执行；release 线上策略绝不注册定时器
    if (EasyLog.allowsOverlayPolling) {
      this.pollTimer = setInterval(() => {
        this.tick();
      }, POLL_INTERVAL_MS) as number;
    }
  }

  aboutToDisappear(): void {
    if (this.pollTimer >= 0) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
    for (const handle of this.listeners) {
      handle.close();
    }
    this.listeners = [];
  }

  private computeBounds(): void {
    try {
      const d: display.Display = display.getDefaultDisplaySync();
      this.screenW = this.getUIContext().px2vp(d.width);
      this.screenH = this.getUIContext().px2vp(d.height);
    } catch (e) {
      this.screenW = 360;
      this.screenH = 780;
    }
  }

  private applyBallPosition(): void {
    const spanX: number = Math.max(0, this.screenW - BALL_SIZE);
    const spanY: number = Math.max(0, this.screenH - BALL_SIZE);
    this.ballX = spanX * EasyLog.ballRatioX(0.94);
    this.ballY = spanY * EasyLog.ballRatioY(0.62);
  }

  private saveBallPosition(): void {
    const spanX: number = Math.max(1, this.screenW - BALL_SIZE);
    const spanY: number = Math.max(1, this.screenH - BALL_SIZE);
    EasyLog.setBallRatio(this.ballX / spanX, this.ballY / spanY);
  }

  private updateBallVisibility(): void {
    if (!EasyLog.isAvailable) {
      this.ballVisible = false;
      return;
    }
    const override: boolean | null = EasyLogConsoleController.ballVisibleOverride;
    if (override !== null) {
      this.ballVisible = override;
      return;
    }
    if (EasyLog.currentConfig.trigger === EasyLogTrigger.HIDDEN) {
      this.ballVisible = false;
      return;
    }
    this.ballVisible = EasyLog.currentConfig.ballVisibility();
  }

  private currentFilter(): ConsoleFilter {
    return new ConsoleFilter(this.traceFilter, this.minLevel, this.query);
  }

  private resetRows(): void {
    const all: LogEntry[] = EasyLog.entries();
    this.lastId = EasyLog.latestId();
    this.totalCount = all.length;
    this.traces = [];
    const filter: ConsoleFilter = this.currentFilter();
    const next: LogEntry[] = [];
    for (let i: number = all.length - 1; i >= 0; i--) {
      const entry: LogEntry = all[i];
      if (entry.trace.length > 0 && this.traces.indexOf(entry.trace) < 0) {
        this.traces.push(entry.trace);
      }
      if (filter.matches(entry)) {
        next.push(entry);
      }
    }
    this.rows = next.slice(0, MAX_VISIBLE_ROWS);
  }

  private tick(): void {
    if (!EasyLog.isInstalled || !EasyLog.allowsOverlayPolling) {
      return;
    }
    this.consoleEnabled = EasyLog.isEnabled;
    this.totalCount = EasyLog.size();
    this.errorCount = EasyLog.errorCount();

    const now: number = Date.now();
    if (now - this.lastPolicyAt >= POLICY_INTERVAL_MS) {
      this.lastPolicyAt = now;
      this.updateBallVisibility();
    }

    if (!this.showPanel || this.paused) {
      return;
    }
    const fresh: LogEntry[] = EasyLog.entriesSince(this.lastId);
    if (fresh.length === 0) {
      return;
    }
    this.lastId = fresh[fresh.length - 1].id;
    const filter: ConsoleFilter = this.currentFilter();
    const matched: LogEntry[] = [];
    for (let i: number = fresh.length - 1; i >= 0; i--) {
      const entry: LogEntry = fresh[i];
      if (entry.trace.length > 0 && this.traces.indexOf(entry.trace) < 0) {
        this.traces.push(entry.trace);
      }
      if (filter.matches(entry)) {
        matched.push(entry);
      }
    }
    if (matched.length > 0) {
      this.rows = matched.concat(this.rows).slice(0, MAX_VISIBLE_ROWS);
    }
  }

  private openPanel(): void {
    EasyLogConsoleController.show();
  }

  private closePanel(): void {
    EasyLogConsoleController.hide();
  }

  private onFilterChanged(): void {
    const filter: ConsoleFilter = this.currentFilter();
    EasyLog.setFilter(filter);
    this.resetRows();
  }

  private clearAll(): void {
    EasyLog.clear();
    this.expandedIds = [];
    this.resetRows();
  }

  private toggleExpanded(id: number): void {
    const index: number = this.expandedIds.indexOf(id);
    if (index >= 0) {
      this.expandedIds.splice(index, 1);
    } else {
      this.expandedIds.push(id);
    }
    this.expandedIds = this.expandedIds.slice();
  }

  private isExpanded(id: number): boolean {
    return this.expandedIds.indexOf(id) >= 0;
  }

  private unreadCount(): number {
    return Math.max(0, this.errorCount - this.seenErrors);
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
    } catch (e) {
      // 日志工具本身不能因为提示失败而崩
    }
  }

  private async copyVisible(): Promise<void> {
    const rows: LogEntry[] = this.rows.slice(0, 500);
    const lines: string[] = [];
    for (const entry of rows) {
      lines.push(entry.toPlainLine());
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(
        pasteboard.MIMETYPE_TEXT_PLAIN,
        lines.join('\n'),
      );
      await pasteboard.getSystemPasteboard().setData(data);
      this.showToast('已复制 ' + rows.length + ' 条日志');
    } catch (e) {
      this.showToast('复制失败');
    }
  }

  private exportLogs(): void {
    const path: string = EasyLog.exportTo(
      getContext(this) as Context,
      'easylog_export_' + Date.now() + '.txt',
    );
    this.showToast(path.length > 0 ? '已导出：' + path : '导出失败');
  }

  private handlePanStart(): void {
    this.dragging = true;
    this.dragged = false;
    this.dragStartX = this.ballX;
    this.dragStartY = this.ballY;
  }

  private handlePanUpdate(event: GestureEvent): void {
    if (!this.dragging) {
      return;
    }
    if (Math.hypot(event.offsetX, event.offsetY) > 8) {
      this.dragged = true;
    }
    this.ballX = Math.max(0, Math.min(this.screenW - BALL_SIZE, this.dragStartX + event.offsetX));
    this.ballY = Math.max(0, Math.min(this.screenH - BALL_SIZE, this.dragStartY + event.offsetY));
  }

  private handlePanEnd(): void {
    if (!this.dragging) {
      return;
    }
    this.dragging = false;
    if (this.dragged) {
      this.suppressClick = true;
      this.saveBallPosition();
      setTimeout(() => {
        this.suppressClick = false;
        this.dragged = false;
      }, 150);
    } else {
      this.dragged = false;
    }
  }

  private handleBallClick(): void {
    if (this.suppressClick || this.dragged) {
      return;
    }
    if (this.downTime <= 0 || Date.now() - this.downTime > 300) {
      return;
    }
    this.openPanel();
  }

  @Builder
  ballView() {
    Stack() {
      Stack({ alignContent: Alignment.Center }) {
        Text('LOG')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFFFF')
        if (this.unreadCount() > 0) {
          Text(this.unreadCount() > 99 ? '99+' : this.unreadCount().toString())
            .fontSize(9)
            .fontColor('#FFFFFFFF')
            .backgroundColor(ConsoleColors.toCss(this.appearance.colors.badge, 1))
            .borderRadius(9)
            .padding({ left: 4, right: 4, top: 1, bottom: 1 })
            .position({ x: 40, y: -6 })
        }
      }
      .width(BALL_SIZE)
      .height(BALL_SIZE)
      .borderRadius(26)
      .backgroundColor(ConsoleColors.toCss(this.appearance.colors.ballBackground, this.appearance.ballAlpha))
      .border({ width: 1, color: ConsoleColors.toCss(this.appearance.colors.stroke, 1) })
      .shadow({ radius: 8, color: '#33000000', offsetY: 2 })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.downTime = Date.now();
        }
      })
      .onClick(() => {
        this.handleBallClick();
      })
      .gesture(
        PanGesture({ fingers: 1, direction: PanDirection.All, distance: 1 })
          .onActionStart(() => {
            this.handlePanStart();
          })
          .onActionUpdate((event: GestureEvent) => {
            this.handlePanUpdate(event);
          })
          .onActionEnd(() => {
            this.handlePanEnd();
          })
          .onActionCancel(() => {
            this.handlePanEnd();
          })
      )
    }
    .width(BALL_SIZE)
    .height(BALL_SIZE)
  }

  @Builder
  headerView() {
    Row() {
      Text('日志台 ' + this.totalCount + ' 条')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(ConsoleColors.toCss(this.appearance.colors.text, 1))
      Blank()
      Text(this.paused ? '继续' : '暂停')
        .fontSize(12)
        .fontColor(ConsoleColors.toCss(this.appearance.colors.step, 1))
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .onClick(() => {
          this.paused = !this.paused;
        })
      Text('清空')
        .fontSize(12)
        .fontColor(ConsoleColors.toCss(this.appearance.colors.warn, 1))
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .onClick(() => {
          this.clearAll();
        })
      Text('复制')
        .fontSize(12)
        .fontColor(ConsoleColors.toCss(this.appearance.colors.info, 1))
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .onClick(() => {
          void this.copyVisible();
        })
      Text(this.settingsOpen ? '日志' : '外观')
        .fontSize(12)
        .fontColor(ConsoleColors.toCss(this.appearance.colors.info, 1))
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .onClick(() => {
          this.settingsOpen = !this.settingsOpen;
        })
      Text('✕')
        .fontSize(14)
        .fontColor(ConsoleColors.toCss(this.appearance.colors.error, 1))
        .padding({ left: 8, right: 4, top: 4, bottom: 4 })
        .onClick(() => {
          this.closePanel();
        })
    }
    .width('100%')
    .height(36)
    .padding({ left: 10, right: 6 })
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  filtersView() {
    Column() {
      Scroll() {
        Row() {
          Text('全部链路')
            .fontSize(11)
            .fontColor(ConsoleColors.toCss(
              this.traceFilter.length === 0 ? this.appearance.colors.step : this.appearance.colors.textSecondary, 1))
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(10)
            .backgroundColor(ConsoleColors.toCss(this.appearance.colors.surface, 1))
            .onClick(() => {
              this.traceFilter = '';
              this.onFilterChanged();
            })
          ForEach(this.traces, (trace: string) => {
            Text(trace)
              .fontSize(11)
              .fontColor(ConsoleColors.toCss(
                this.traceFilter === trace ? this.appearance.colors.step : this.appearance.colors.textSecondary, 1))
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .margin({ left: 6 })
              .borderRadius(10)
              .backgroundColor(ConsoleColors.toCss(this.appearance.colors.surface, 1))
              .onClick(() => {
                this.traceFilter = this.traceFilter === trace ? '' : trace;
                this.onFilterChanged();
              })
          }, (trace: string) => trace)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .width('100%')
      .height(28)

      Row() {
        ForEach(LEVELS, (level: LogLevel) => {
          Text(LogLevels.label(level))
            .fontSize(11)
            .fontWeight(this.minLevel === level ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(ConsoleColors.toCss(
              this.minLevel === level
                ? this.appearance.colors.colorOf(level)
                : this.appearance.colors.textSecondary, 1))
            .padding({ left: 10, right: 10, top: 3, bottom: 3 })
            .margin({ right: 6 })
            .borderRadius(10)
            .backgroundColor(ConsoleColors.toCss(this.appearance.colors.surface, 1))
            .onClick(() => {
              this.minLevel = level;
              this.onFilterChanged();
            })
        }, (level: LogLevel) => level.toString())
      }
      .width('100%')
      .height(26)
      .padding({ left: 10 })

      TextInput({ text: this.query, placeholder: '搜索模块 / 分类 / 正文，忽略大小写' })
        .fontSize(11)
        .fontColor(ConsoleColors.toCss(this.appearance.colors.text, 1))
        .placeholderColor(ConsoleColors.toCss(this.appearance.colors.textTertiary, 1))
        .backgroundColor(ConsoleColors.toCss(this.appearance.colors.surface, 1))
        .height(30)
        .margin({ left: 10, right: 10, top: 4, bottom: 4 })
        .onChange((value: string) => {
          this.query = value;
          this.onFilterChanged();
        })
    }
    .width('100%')
  }

  @Builder
  logRowView(entry: LogEntry, index: number) {
    Row() {
      Column() {
        Row() {
          Text(EasyLogTime.formatClock(entry.timeMillis))
            .fontSize(10)
            .fontColor(ConsoleColors.toCss(this.appearance.colors.textTertiary, 1))
          Text(index + 1 < this.rows.length
            ? EasyLogTime.formatDelta(entry.timeMillis - this.rows[index + 1].timeMillis)
            : '+0ms')
            .fontSize(10)
            .margin({ left: 6 })
            .fontColor(ConsoleColors.toCss(this.appearance.colors.textTertiary, 1))
          Text(LogLevels.label(entry.level))
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .margin({ left: 8 })
            .fontColor(ConsoleColors.toCss(this.appearance.colors.colorOf(entry.level), 1))
          if (entry.trace.length > 0) {
            Text('[' + entry.trace + ']')
              .fontSize(10)
              .margin({ left: 6 })
              .fontColor(ConsoleColors.toCss(this.appearance.colors.textSecondary, 1))
          }
          if (entry.scopeLabel.length > 0) {
            Text(entry.scopeLabel)
              .fontSize(10)
              .margin({ left: 6 })
              .fontColor(ConsoleColors.toCss(this.appearance.colors.textSecondary, 1))
          }
        }
        .width('100%')

        Text(entry.message)
          .fontSize(11)
          .lineHeight(15)
          .width('100%')
          .maxLines(this.isExpanded(entry.id) ? 1000 : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor(ConsoleColors.toCss(this.appearance.colors.text, 1))
        if (this.isExpanded(entry.id) && entry.throwable.length > 0) {
          Text(entry.throwable)
            .fontSize(10)
            .lineHeight(14)
            .width('100%')
            .fontColor(ConsoleColors.toCss(this.appearance.colors.errorText, 1))
            .margin({ top: 3 })
        }
      }
      .layoutWeight(1)
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    }
    .width('100%')
    .borderRadius(4)
    .backgroundColor(ConsoleColors.toCss(this.appearance.colors.surface, 1))
    .onClick(() => {
      this.toggleExpanded(entry.id);
    })
  }

  @Builder
  listView() {
    Stack() {
      if (this.rows.length === 0) {
        Text('暂无日志 · 触发一次链路看看')
          .fontSize(12)
          .fontColor(ConsoleColors.toCss(this.appearance.colors.textTertiary, 1))
      } else {
        List({ space: 3 }) {
          ForEach(this.rows, (entry: LogEntry, index: number) => {
            ListItem() {
              this.logRowView(entry, index)
            }
          }, (entry: LogEntry) => entry.id.toString())
        }
        .width('100%')
        .height('100%')
        .padding({ left: 6, right: 6, bottom: 4 })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  settingsView() {
    Scroll() {
      Column() {
        Text('不透明度')
          .fontSize(12)
          .fontColor(ConsoleColors.toCss(this.appearance.colors.textSecondary, 1))
          .margin({ left: 10, top: 8, bottom: 4 })
        Row() {
          Text('面板').fontSize(11).width(48)
            .fontColor(ConsoleColors.toCss(this.appearance.colors.text, 1))
          Slider({ value: this.appearance.panelAlpha, min: 0.2, max: 1, step: 0.01 })
            .layoutWeight(1)
            .onChange((value: number) => {
              EasyLog.updateAppearance(value, undefined, undefined, undefined);
            })
        }
        .width('100%').padding({ left: 10, right: 10 })
        Row() {
          Text('悬浮球').fontSize(11).width(48)
            .fontColor(ConsoleColors.toCss(this.appearance.colors.text, 1))
          Slider({ value: this.appearance.ballAlpha, min: 0.15, max: 1, step: 0.01 })
            .layoutWeight(1)
            .onChange((value: number) => {
              EasyLog.updateAppearance(undefined, value, undefined, undefined);
            })
        }
        .width('100%').padding({ left: 10, right: 10 })
        Row() {
          Text('遮罩').fontSize(11).width(48)
            .fontColor(ConsoleColors.toCss(this.appearance.colors.text, 1))
          Slider({ value: this.appearance.scrimAlpha, min: 0, max: 0.8, step: 0.01 })
            .layoutWeight(1)
            .onChange((value: number) => {
              EasyLog.updateAppearance(undefined, undefined, value, undefined);
            })
        }
        .width('100%').padding({ left: 10, right: 10 })

        Text('配色')
          .fontSize(12)
          .fontColor(ConsoleColors.toCss(this.appearance.colors.textSecondary, 1))
          .margin({ left: 10, top: 12, bottom: 4 })
        Row() {
          ForEach(['DARK', 'TERMINAL', 'LIGHT'], (name: string) => {
            Text(name)
              .fontSize(11)
              .fontColor(ConsoleColors.toCss(
                this.appearance.paletteName === name
                  ? this.appearance.colors.step
                  : this.appearance.colors.textSecondary, 1))
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .margin({ right: 8 })
              .borderRadius(10)
              .backgroundColor(ConsoleColors.toCss(ConsolePalette.byName(name).surface, 1))
              .onClick(() => {
                EasyLog.updateAppearance(undefined, undefined, undefined, name);
              })
          }, (name: string) => name)
        }
        .width('100%').padding({ left: 10 })

        Text('落盘')
          .fontSize(12)
          .fontColor(ConsoleColors.toCss(this.appearance.colors.textSecondary, 1))
          .margin({ left: 10, top: 12, bottom: 4 })
        Text('文件：' + (EasyLog.fileLogPath.length > 0 ? EasyLog.fileLogPath : '未开启'))
          .fontSize(10)
          .lineHeight(14)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor(ConsoleColors.toCss(this.appearance.colors.textTertiary, 1))
          .padding({ left: 10, right: 10 })
        if (EasyLog.fileLogError.length > 0) {
          Text('写入异常：' + EasyLog.fileLogError)
            .fontSize(10)
            .fontColor(ConsoleColors.toCss(this.appearance.colors.error, 1))
            .padding({ left: 10, right: 10 })
        }
        Row() {
          Text('恢复默认')
            .fontSize(11)
            .fontColor(ConsoleColors.toCss(this.appearance.colors.step, 1))
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .onClick(() => {
              EasyLog.resetAppearance();
            })
          Text('导出缓冲')
            .fontSize(11)
            .fontColor(ConsoleColors.toCss(this.appearance.colors.info, 1))
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .onClick(() => {
              this.exportLogs();
            })
        }
        .width('100%')
        .margin({ top: 8, bottom: 16 })
      }
      .width('100%')
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  panelView() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ConsoleColors.toCss(this.appearance.colors.scrim, this.appearance.scrimAlpha))
        .onClick(() => {
          this.closePanel();
        })

      Column() {
        this.headerView()
        if (this.settingsOpen) {
          this.settingsView()
        } else {
          this.filtersView()
          this.listView()
        }
      }
      .width('100%')
      .height(this.panelHeightPercent + '%')
      .padding({ bottom: 8 })
      .borderRadius({ topLeft: 20, topRight: 20 })
      .backgroundColor(ConsoleColors.toCss(this.appearance.colors.panel, this.appearance.panelAlpha))
      .hitTestBehavior(HitTestMode.Default)
    }
    .width('100%')
    .height('100%')
  }

  private isBallShowing(): boolean {
    return this.consoleEnabled && EasyLog.isOverlayAllowed && this.ballVisible;
  }

  // OverlayManager 默认把浮层节点摆在页面正中，所以小尺寸根节点要减去居中基准偏移。
  private rootOffsetX(): number {
    if (this.showPanel || !this.isBallShowing()) {
      return 0;
    }
    return this.ballX - (this.screenW - BALL_SIZE) / 2;
  }

  private rootOffsetY(): number {
    if (this.showPanel || !this.isBallShowing()) {
      return 0;
    }
    return this.ballY - (this.screenH - BALL_SIZE) / 2;
  }

  build() {
    Stack() {
      if (this.consoleEnabled && EasyLog.isOverlayAllowed) {
        if (this.showPanel) {
          this.panelView()
        } else if (this.ballVisible) {
          this.ballView()
        }
      }
    }
    // 挂到窗口级 OverlayManager 后，组件根节点本身不能被铺成全屏：
    // 即使 hitTestBehavior 设为 Transparent，铺满窗口的浮层根节点仍会吃掉底层页面的
    // 触摸/点击。收起态只把根节点收缩到 LOG 球大小并平移到球的位置；
    // 隐藏态收缩为 0×0 且不参与命中；仅展开面板时才铺满全屏。
    .width(this.showPanel ? '100%' : (this.isBallShowing() ? BALL_SIZE : 0))
    .height(this.showPanel ? '100%' : (this.isBallShowing() ? BALL_SIZE : 0))
    .position({ x: this.rootOffsetX(), y: this.rootOffsetY() })
    .hitTestBehavior(this.showPanel
      ? HitTestMode.Default
      : (this.isBallShowing() ? HitTestMode.Transparent : HitTestMode.None))
  }
}
