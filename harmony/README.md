# easyLogConsole 鸿蒙版

和 Android 版放在同一个仓库里的 HarmonyOS / ArkTS 实现。目标一致：**真机上直接看日志，不连电脑、不开 DevEco**。

目录：

```
harmony/easylogconsole/    # HAR 模块，可整目录拷进宿主工程
```

能力对齐：

- 半透明可拖动 `LOG` 悬浮球 + 底部半透明日志面板；
- 日志级别 `VERBOSE / DEBUG / INFO / STEP / WARN / ERROR`，`STEP` 是关键节点；
- 链路（trace）、模块、分类、关键字组合过滤，过滤条件持久化；
- 环形缓冲默认 3000 条，单条正文默认截断 4000 字，避免内存爆炸；
- 异步落盘：打点只入队，单定时线程批量写，队列满丢新日志并计数；
- 体积 + 时间双维清理：滚动副本数、单文件大小、最大保留小时数；
- 只删按文件名模板识别为自己滚出来的文件，不碰宿主目录里的其它文件；
- 外观（面板/球/遮罩透明度、三套配色）运行时可调并持久化；
- 复制当前筛选结果、导出缓冲区到沙箱文件、崩溃兜底 `flush()`；
- 旁路 `sink`，方便把日志再上报或桥接到别的 SDK。

## 与 Android 版的一个差异

HarmonyOS 没有公开稳定的 hilog 流订阅接口，所以 Android 版「自动读 logcat、零代码接入」在鸿蒙端做不到。鸿蒙版提供两种替代方式：

1. 已有日志出口（推荐）：在宿主的 `LogUtil.write()` 里调一次 `EasyLog.accept(level, tag, message)`，业务代码不用改；
2. 直接使用 `EasyLog.d/i/w/e/step/fail`，这些方法会同时输出到 DevEco 控制台和日志台。

配置对象里的 `autoCaptureLogcat / logcatMinLevel / logcatTags / logcatIgnoreTags / autoAttachOverlay` 保留，是为了两端配置代码形状一致；鸿蒙版不生效。

## 接入

### 1. 拷贝模块

把 `harmony/easylogconsole/` 拷到宿主工程里，例如 `<project>/easylogconsole/`。

根目录 `build-profile.json5` 的 `modules` 增加：

```json5
{
  "name": "easylogconsole",
  "srcPath": "./easylogconsole",
  "targets": [
    { "name": "default", "applyToProducts": ["default", "release"] }
  ]
}
```

`entry/oh-package.json5` 增加依赖：

```json5
{
  "dependencies": {
    "@wwwvolley/easylog-console-ohos": "file:../easylogconsole"
  }
}
```

### 2. 初始化（可选）

`EntryAbility.onCreate()`：

```ts
import { EasyLog, LogLevel } from '@wwwvolley/easylog-console-ohos';

EasyLog.install(this.context, {
  capacity: 3000,
  file: {
    directory: this.context.filesDir + '/easylog',
    fileNamePattern: 'easylog_{date}.log',
    minLevel: LogLevel.DEBUG,
    maxFileBytes: 2 * 1024 * 1024,
    maxFiles: 5,
    maxAgeHours: 24,
    flushIntervalMs: 800,
  },
});
```

不调用也能用：根组件里的 `EasyLogConsole()` 会用默认配置自动初始化，但默认**不落盘**。想留存日志就传 `file`。

### 3. 挂到应用最顶层（推荐：窗口级浮层，不用改任何页面）

鸿蒙端默认在 `EasyLog.install()` 后自动把日志球挂到主窗口的 `OverlayManager`（窗口级浮层，
压在任意一级 / 二级页面与弹窗之上，**不需要在根 Stack 或业务页面嵌入组件**）。

推荐在拿到 `UIContext` 后显式挂一次（行为最确定；`loadContent` 回调里 `ToastUtil.init` 的位置）：

```ts
import { EasyLogOverlay } from '@wwwvolley/easylog-console-ohos';

// EntryAbility.onWindowStageCreate → windowStage.loadContent 回调里
const ui = windowStage.getMainWindowSync().getUIContext();
EasyLogOverlay.mount(ui);

// EntryAbility.onWindowStageDestroy 里清理
EasyLogOverlay.unmount();
```

如果不想手动调用，`install` 时的 `autoAttachOverlay` 默认为 `true`，库会自动探测主窗口并重试挂载；
宿主自己控制挂载时机时传 `autoAttachOverlay: false`。

> 旧的「在根 `Stack` 末尾放 `EasyLogConsole()`」方式仍然可用，但只覆盖那个页面，
> `router.pushUrl` 打开二级页后会被盖住；需要全应用最顶层请用上面的窗口级浮层。

### 4. 隐藏入口（可选）

不想默认显示球时：

```ts
EasyLog.install(this.context, { trigger: EasyLogTrigger.HIDDEN });
// 在某个隐藏入口（例如版本号连点 7 次）里：
EasyLogConsoleController.show();
```

## 打点

```ts
import { EasyLog, LogLevel } from '@wwwvolley/easylog-console-ohos';

// 兼容旧格式：正文行首 [模块][分类] 会自动拆
EasyLog.accept(LogLevel.INFO, 'PROVISION', '[连接][流程] connectGatt(autoConnect=false)');

// 结构化：正文里的方括号不会被误拆
EasyLog.record(LogLevel.INFO, 'PROVISION', '连接', '数据', 'MTU=247');

EasyLog.step('PROVISION', '连接', '流程', '已连上，开始读 SN');
EasyLog.fail('PROVISION', '下发', 'WiFi 下发超时', 'java.io.IOException: timeout');

// 同时输出 DevEco 控制台
EasyLog.d('YBDL', 'debug');
EasyLog.i('YBDL', 'info');
EasyLog.w('YBDL', 'warn');
EasyLog.e('YBDL', 'error');

// 进程退出 / 崩溃兜底
EasyLog.flush();
```

已有日志出口桥接：

```ts
EasyLog.addSink((entry) => {
  // 上报、再落一份、桥接别的 SDK
});

// 宿主的 LogUtil 里调一次即可，业务代码不用改
EasyLog.accept(level, module, message);
```

## 运行时管理

```ts
EasyLog.setEnabled(false);
EasyLog.clear();
EasyLog.exportTo(this.context, 'easylog_snapshot.txt');

EasyLog.setFilter(new ConsoleFilter('PROVISION', LogLevel.INFO, '超时'));
EasyLog.resetFilter();

EasyLog.updateAppearance(0.7, undefined, undefined, 'TERMINAL');
EasyLog.resetAppearance();

EasyLogConsoleController.hide();
EasyLogConsoleController.setBallVisible(null);
```

## 捞日志

落盘目录是宿主传进去的 `context.filesDir`，例如：

```bash
hdc file recv /data/app/el2/100/base/<包名>/files/easylog/easylog_20261204.log ./easylog.log
```

面板「外观」页里的「导出缓冲」会把当前环形缓冲写到 `context.filesDir`，不需要知道沙箱路径。

## 性能与安全性

- 打点线程只做：级别判断 → 截断 → 环形缓冲 append → 文件队列入队，不执行磁盘 IO；
- 环形缓冲上限 200~20000（默认 3000），文件队列上限 20000，超出丢新日志并计入 `droppedFileCount`；
- 单批最多 256KB，默认 800ms 落一次盘，不会在 BLE / UI 回调里做批量写；
- 时间清理看文件 `mtime`，不看文件名里的日期；正在写的当前文件永远不删；
- release 包默认由 `debugOnly + 宿主 App 的 appInfo.debug` 关掉（等价于 Android 的 FLAG_DEBUGGABLE）；内部灰度包可用 `EasyLog.setDebugEnabled(true)` 强制打开。

## 测试

HAR 模块本身没有单测依赖；宿主持有 `@ohos/hypium` 时可以直接给 `LogStore / LogParser / LogFileRetention / LogFileNamer` 写纯逻辑用例，它们不依赖 UI 上下文。
