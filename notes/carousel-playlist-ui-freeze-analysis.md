# 轮播图歌单「声音切了，标题/封面/歌词不更新」Bug 复盘

> 日期：2026-10-09
> 项目：kohane 音乐 App（Flutter + just_audio 0.10.6）
> 状态：已修复
> 相关文件：[player_provider.dart](../lib/app/features/player/player_provider.dart)、[audio_player_service.dart](../lib/app/features/player/services/audio_player_service.dart)
> 关联文档：[player-next-song-bug-analysis.md](./player-next-song-bug-analysis.md)（同一播放器体系的另一个 bug，建议一起读）

---

## 一句话结论

just_audio 的 `play()` 返回的 Future **要等暂停/停止/播放结束才会完成**，列表循环（`LoopMode.all`）下**永远不会完成**。本项目曾在持有 `_ignoreIndexChange` 守卫标志的状态下 `await play()`，导致标志永久卡死，之后所有切歌事件都被 handler 忽略 —— 音频在切，UI 状态（标题/封面/歌词）永远不动。

---

## 一、问题现象

首页轮播图卡片（[carousel_banner_card.dart](../lib/app/features/home/carousel_banner_card.dart)）生成的歌单，在播放页按「下一首」时：

- ✅ 声音切换到了下一首
- ❌ 歌曲标题、封面图片、歌词全部不更新
- ❌ 播放队列里的高亮也不移动（数据库里 `current_index` 永远停在 0）

**其他地方生成的歌单没有这个问题**（歌曲列表、播放队列页、金刚区入口均正常）。

---

## 二、排查过程（按时间线）

### 2.1 第一步：静态分析 App 层 —— 排除 UI 层

UI 的数据链是：

```
playerControllerProvider (PlaybackState)
  → currentSongIdProvider → queue[currentIndex]
  → currentSongProvider（按 ID 查歌）
  → 标题 / 封面 / 歌词
```

声音切了说明 just_audio 底层索引变了，但 UI 没变说明 `state.currentIndex` 没更新。于是问题锁定在 `PlayerController` 的 `_currentIndexSubscription`：

```dart
_currentIndexSubscription = _audioPlayer.currentIndexStream.listen((index) {
  if (index == null) return;
  if (_ignoreIndexChange) return;   // ← 可疑点：这个守卫是不是卡死了？
  ...
  state = current.copyWith(currentIndex: index, positionMs: 0);
});
```

所有 `_ignoreIndexChange = true` 的赋值点都配了 `finally` 复位，静态看是平衡的。**纯读代码没能定位**。

### 2.2 第二步：假平台测试 —— 排除事件流

写了临时测试（fake `JustAudioPlatform` + 真实 just_audio），复刻 App 的完整调用序列（`setPlayMode → setAudioSources → play → seekToNext`）并复刻 handler 逻辑。

结果：**四种场景（loop/sequence/shuffle/跨歌单切换）事件流全部正常**，`currentIndexStream` 正确发出新索引，handler 正确更新状态。

> 教训：这一步之所以「假阴性」，是因为 fake 平台的 `play()` 立即返回了 —— 而真实 Android 平台**不会**。测试替身（test double）如果简化了关键语义，会把你引向错误结论。

### 2.3 第三步：真机日志 —— 锁定守卫标志卡死

在真机（Android 15）上跑插桩版 App，复现步骤如下：首页轮播图「列表循环」卡片 → 点播放 → 打开播放页 → 点下一首。关键日志：

```
19:30:33.929 playSystemPlaylist(): mode=PlayMode.loop count=20 source=systemLoop
19:30:34.062 play(): before setPlaylist
19:30:34.219 play(): after setPlaylist, audioIdx=0
19:30:34.224 play(): before play()          ← 从此开始 await _audioPlayer.play()
19:30:36.822 indexStream: index=0 ignore=true stateIdx=0   ← 2 秒后标志仍是 true
19:30:48.905 indexStream: index=0 ignore=true stateIdx=0   ← 14 秒后标志仍是 true
19:35:00.582 indexStream: index=1 ignore=true stateIdx=0   ← 点下一首：音频切到 1，事件被忽略！
19:36:09.725 indexStream: index=2 ignore=true stateIdx=0   ← 循环自动切到 2，UI 永远停在 0
```

**`play(): flags cleared` 这行日志从未出现** —— `await _audioPlayer.play()` 一直没有返回，`finally` 里的标志复位永远执行不到。铁证。

---

## 三、根因分析

两个知识点叠加导致：

### 3.1 just_audio 的 `play()` Future 不是「已开始播放」的信号

文档原话：play() 返回的 Future **在播放暂停/停止/播放完成时 complete**。

- Dart 层（`just_audio.dart:1121`）：`await playCompleter.future;`
- Android 层（`AudioPlayer.java:971`）：

```java
public void play(Result result) {
    if (player.getPlayWhenReady()) {
        result.success(...);   // 只有「已经在播放」才立即完成
        return;
    }
    playResult = result;       // ← 否则只是存起来，不完成！
    player.setPlayWhenReady(true);
    ...
}
```

`playResult` 只在 `STATE_ENDED`（播完）、`pause()`、`stop()`、`dispose()` 时被 `success()`。

### 3.2 列表循环下「播完」永远不会发生

轮播图「列表循环」卡片 → `PlayMode.loop` → `LoopMode.all` → ExoPlayer `REPEAT_MODE_ALL`。播放到尾自动接回队首，**永远到不了 `STATE_ENDED`** → `playResult` 永不完成 → `play()` 的 Future 永不返回。

### 3.3 两者叠加：守卫标志永久卡死

[player_provider.dart](../lib/app/features/player/player_provider.dart) 旧代码把 `await _audioPlayer.play()` 放在了守卫区内：

```dart
_ignoreIndexChange = true;      // 防止切歌事件重复处理
_ignorePlayingChange = true;    // 防止播放按钮闪烁
try {
  await _audioPlayer.setPlaylist(...);
  await _applyPlayMode(...);
  await _audioPlayer.play();    // ← 列表循环下永不返回
  state = newState.copyWith(isPlaying: true, positionMs: 0);
} finally {
  _ignoreIndexChange = false;   // ← 永远执行不到
  _ignorePlayingChange = false;
}
```

标志卡死后，`currentIndexStream` 的所有切歌事件在 handler 第一道 `if (_ignoreIndexChange) return;` 就被丢弃。音频照常切换（底层 ExoPlayer 不依赖 App 状态），UI 永远停留在第一首歌。

### 3.4 为什么只有轮播图歌单有问题

1. 轮播图是**唯一以 `LoopMode.all` 启动播放**的入口 —— 只有这里的 `play()` Future 永不完成。
2. 其他入口（歌曲列表、播放队列、金刚区）按顺序/单曲播放：`play()` 的 Future 在**列表播完**（`STATE_ENDED`）或**用户暂停**时完成，标志最终能复位；而且「播放器已在播放时点歌」是最常见操作路径，此时 Android 端 `getPlayWhenReady()==true`，`play()` **立即返回**，标志根本不会卡。
3. 轮播图卡片恰恰是「从暂停/停止状态启动播放」的入口，必然走进会挂起的分支。

---

## 四、修复方案

核心原则：**守卫标志只保护「必然结束」的代码段；await 可能永不完成的 Future 之前，必须先复位标志。**

`play()`（[player_provider.dart](../lib/app/features/player/player_provider.dart)）改为：

```dart
_ignoreIndexChange = true;
_ignorePlayingChange = true;

try {
  await _audioPlayer.setPlaylist(...);            // 必然结束
  await _applyPlayMode(...);                      // 必然结束
  state = newState.copyWith(isPlaying: true, positionMs: 0);
} finally {
  _ignoreIndexChange = false;
  _ignorePlayingChange = false;
}

// just_audio 的 play() Future 要等暂停/停止/播完才会完成。
// 列表循环（LoopMode.all）下播放永远不会「播完」，
// 如果带着 _ignoreIndexChange 等待 play()，
// 切歌的 currentIndex 事件会被永久忽略，
// 出现「声音切了但标题/封面/歌词不更新」的问题。
unawaited(
  _audioPlayer.play().catchError((Object e) {
    debugPrint('开始播放失败: $e');
  }),
);
```

同类隐患一并修复（都是「await 永不完成的 play()」）：

| 位置 | 问题 | 修法 |
|------|------|------|
| `PlayerController.play()` | 标志跨 `await play()` 持有 | 先复位标志，`unawaited(play())` + catchError |
| `PlayerController._reloadCurrentSongAndPlay()` | 同上 | 同上 |
| `PlayerController.resume()` | `await play()` 挂起，state 永远不更新 | 先更新 state/DB，`unawaited(play())`，失败仍走重新加载兜底 |
| `AudioPlayerService.playAt()` | seek 后 `await play()` 挂起 → 点队列里的歌也会卡标志 | seek 后 `unawaited(play())` |

防闪烁的 `_ignorePlayingChange` 语义保留不变，只是生命周期不再与 `play()` 的 Future 绑定。

---

## 五、给以后写代码的 AI 的踩坑清单（本项目专属）

1. **just_audio 的 `play()` 是「这一轮播放结束」的信号，不是「已开始播放」的信号。** 完成时机：
   - 已在播放时再次调用 → 立即完成；
   - 顺序/随机模式 → 整个列表播完（`STATE_ENDED`）时完成；
   - 列表循环（`LoopMode.all`）→ **永不完成**。
2. **任何 `await _audioPlayer.play()`（含 `AudioPlayerService.playAt()` 内部的）都要警惕**。如果要 await，必须先复位 `_ignoreIndexChange` / `_ignorePlayingChange`；本项目统一采用 `unawaited(play().catchError(...))`。
3. **守卫标志的生命周期必须由「必然结束」的操作界定。** 写代码时问自己：这个 await 有没有可能不返回？标志会不会因此永远不复位？
4. **排查「音频在动但 UI 不动」**：先确认事件流到达（`currentIndexStream` 有没有发出新索引），再检查 handler 的守卫是否卡死。日志里 `ignore=true` 长时间存在就是铁证。
5. **测试替身要复刻关键语义**。fake platform 如果让 `play()` 立即返回，就测不出这个 bug —— 测试替身对「Future 何时完成」的简化是最容易漏的。
6. 相关但不同的坑（seek 静默失败、`hasNext` 耗尽、completed 后 `playing` 仍为 true 等）见 [player-next-song-bug-analysis.md](./player-next-song-bug-analysis.md)。

### 关键源码位置速查（just_audio 0.10.6，位于 pub-cache）

| 行为 | 位置 |
|------|------|
| Dart `play()` 末尾 `await playCompleter.future` | `lib/just_audio.dart:1121` |
| Dart `_sendPlayRequest` 完成后才 complete playCompleter | `lib/just_audio.dart:1154-1162` |
| Android `play()`：`playResult` 只存不完成（除非已在播） | `android/.../AudioPlayer.java:971-985` |
| Android `playResult.success` 只在 ENDED/pause/stop/dispose | `android/.../AudioPlayer.java:392, 977, 983, 994, 1054` |
| `LoopMode.all` → ExoPlayer `REPEAT_MODE_ALL`，永不 STATE_ENDED | `AudioPlayerService.setPlayMode` → `setLoopMode` |

---

## 六、验证建议

修复后重点回归：

1. 首页轮播图「列表循环」卡片 → 播放 → 播放页点下一首 → 标题/封面/歌词应同步切换；
2. 同样场景等歌曲自动切歌（循环接下一首）→ UI 应同步更新；
3. 播放页点播放/暂停再恢复 → 不应闪烁、不应卡状态；
4. 列表循环下点播放队列里的其他歌 → 应正常切换且后续切歌正常；
5. 顺序/随机卡片各验证一轮，确认没有回归。
