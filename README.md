# easyLogConsole

App 内悬浮日志台：半透明悬浮球 + 日志面板，真机上直接查看关键链路日志，
不用连电脑、不用开 IDE。为「蓝牙扫描 → 连接 → 读 SN → 上报 → 下发 WiFi → 云端激活」
这类跨层链路设计：按环节筛、按时间看间隔，关掉重开仍保留上次过滤条件。

本仓库**按端分目录**，每一端都是独立工程，各自带接入文档：

```
easyLogConsole/
├── android/                  Android 版（Gradle 工程：library + sample）
│   ├── README.md             Android 接入文档
│   ├── settings.gradle.kts
│   ├── library/              easylog-console 库本体
│   └── sample/               演示 / 自测 App
└── harmony/                  鸿蒙版（ArkTS HAR 模块）
    ├── README.md             鸿蒙接入文档
    └── easylogconsole/       @wwwvolley/easylog-console-ohos
```

## 两端对照

| 能力 | Android 版 | 鸿蒙版 |
| --- | --- | --- |
| 悬浮球 + 日志面板 | ✅ | ✅ |
| 链路 / 级别 / 关键字过滤 | ✅ | ✅ |
| 环形缓冲（默认 3000 条） | ✅ | ✅ |
| 结构化打点 `record/step/fail` | ✅ | ✅ |
| 异步落盘 + 体积/时间双维清理 | ✅ | ✅ |
| 运行时外观与配色切换 | ✅ | ✅ |
| 零代码接入 | ✅ 读 logcat | ❌ 需桥接日志出口或手动 `EasyLog.d/i/w/e` |
| debug 包门禁 | ✅ `FLAG_DEBUGGABLE` | ✅ 宿主 `BuildProfile.DEBUG` |
| 日志包分享 | ✅ 调试页打包 | ✅ 调试页打包 + 系统分享面板 |

HarmonyOS 不公开稳定的 hilog 流订阅接口，因此鸿蒙版不能像 Android 版那样自动采集日志；
其余核心策略两端一致。

## 接入文档

- Android：[`android/README.md`](android/README.md)
- HarmonyOS：[`harmony/README.md`](harmony/README.md)

## 许可证

MIT
