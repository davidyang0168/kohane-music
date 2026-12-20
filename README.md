# Kohane

Kohane 是一款基于 **Flutter** 的本地优先音乐播放器，支持本机曲库扫描、远程媒体源（如 OpenList）、歌词、歌单、收藏，以及 WebDAV 同步备份。

包名 / 工程名：`kohane`

---

## 功能概览

### 播放与曲库

- **本地音乐**：按目录扫描音频，解析标签、时长、内嵌封面
- **远程媒体源**：配置 OpenList 等服务器，快扫入库 + 可选深扫（Range 读头解析元数据）
- **换源播放**：同一逻辑曲目可切换本地 / 远程直链播放
- **播放页**：播放详情、歌词、播放队列三页滑动切换（无限循环 PageView）
- **系统媒体会话**：与通知栏 / 线控等系统播放栏联动（`audio_service`）

### 歌词

- 外置歌词目录与优先级可配
- 竖屏 / 横屏歌词样式独立配置
- 歌词锁定、横屏控件自动隐藏等

### 歌单与收藏

- 自建歌单、系统歌单入口
- 收藏状态与列表

### 设置与数据

- **主题**：跟随系统 / 浅色 / 深色，列表简单 / 炫彩样式
- **导航栏**：可配置 Tab 与布局
- **权限管理**：读取音频、存储、所有文件访问等
- **缓存管理**：远程音频与封面等缓存
- **同步备份**：WebDAV 上传 / 恢复；可选将服务器地址等写入 Music 目录隐藏文件（卸载重装后回填，密码不落盘）
- **播放统计**

---

## 技术栈

| 类别 | 选用 |
|------|------|
| 框架 | Flutter |
| 状态管理 | Riverpod（`flutter_riverpod`） |
| 路由 | `go_router` |
| 屏幕适配 | `flutter_screenutil`（设计稿 375×812） |
| 本地库 | SQLite（`app_database`） |
| 音频 | 自研 `AudioPlayerService` + `audio_service` 初始化 |

---

## 工程结构

```
lib/
├── main.dart                 # 入口：初始化 audio_service 后 runApp
└── app/
    ├── core/                 # 基础设施
    │   ├── audio/            # 音频服务初始化、handler
    │   ├── database/         # AppDatabase、默认 app_settings
    │   ├── permission/       # 权限服务、全盘扫描权限流程
    │   ├── theme/            # AppColors / AppTheme / themeMode
    │   ├── widgets/          # 通用 UI（对话框、加载、底栏、封面飞行等）
    │   ├── app.dart          # MyApp、ProviderScope、主题与路由
    │   └── router.dart       # GoRouter 路由表
    └── features/             # 按业务划分
        ├── shell/            # 主壳与底部导航
        ├── home/             # 首页
        ├── songs/            # 歌曲列表、分库浏览、封面/歌词解析
        ├── player/           # 播放页、队列、歌词页、播放状态
        ├── playlists/        # 歌单
        ├── favorites/        # 收藏
        ├── cache/            # 缓存管理页
        ├── user/             # 用户相关
        └── settings/         # 设置及子域
            ├── library/      # 本地扫描、媒体源、外置媒体、远程缓存
            ├── lyrics/       # 歌词样式
            ├── sync/         # WebDAV 同步
            ├── backup/       # 备份相关
            ├── statistics/   # 统计
            └── navigation_bar/
```

### Feature 约定

多数 feature 采用：

```
data/{datasources, models, repositories, services?}
presentation/{pages, widgets, providers}
```

- 无 UI 的模块也放 `presentation/providers`
- 页面只放在 `presentation/pages`
- 设置子域（library / lyrics / sync 等）同构

### UI 约定（节选）

- 加载中统一使用 `KohaneLoading`，不用系统 `CircularProgressIndicator`
- 弹窗统一使用 `KohaneDialog` / `KohaneConfirmDialog` / `KohaneInputDialog` / `KohaneAlertDialog`
- 颜色走 `context.appColors`（`AppColors` ThemeExtension），避免页面内大量 `isDark` 分支
- 主题、列表炫彩等配置修改后即时生效，无需重启

---

## 运行

本仓库当前主要包含 `lib/` 业务代码。完整 Flutter 工程需具备 `pubspec.yaml`、平台目录等。

```bash
# 在完整工程根目录
flutter pub get
flutter run
```

建议在真机或模拟器上验证：本地扫描需存储 / 所有文件访问权限；远程源与 WebDAV 需网络。

---

## 权限说明（Android）

| 权限 | 用途 |
|------|------|
| 读取音频 / 存储 | 扫描与播放本机音乐 |
| 所有文件访问（MANAGE_EXTERNAL_STORAGE） | 全盘递归扫描、写入 Music 目录隐藏配置等 |

「所有文件访问」通过系统「授予管理所有文件的权限」页开启，不要误导到普通应用信息页。

---

## 同步与「记住 WebDAV」

- 同步方案当前为 **WebDAV**
- 可选「记住服务器地址、用户名、远端目录到 Music 目录」：写入 `/storage/emulated/0/Music/.kohane_music.json`（**不含密码**）
- 该选项**默认关闭**；勾选时会按全盘权限流程检查「所有文件访问」

---

## 开发提示

- `app_settings`：**插入默认值**只在 `lib/app/core/database/app_database.dart`；**改 value** 用 settings 相关 database 层
- Riverpod：`AsyncValue` 避免使用会报错的 `valueOrNull`，改用 `hasValue ? value : null` 或 `value`
- 发代码前自检：方法是否写在正确 class 内、import 路径是否从当前文件可达、新增符号是否已导入

---

## 许可证

未在仓库中声明许可证时，默认保留所有权利。若需开源分发，请补充 `LICENSE` 文件。
