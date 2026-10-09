# 音乐播放器「点击下一首失效 + 播放按钮闪烁」Bug 复盘

> 日期：2026-10-09
> 项目：kohane 音乐 App（Flutter + just_audio 0.10.6）
> 状态：已修复
> 相关文件：[player_provider.dart](../lib/app/features/player/player_provider.dart)、[audio_player_service.dart](../lib/app/features/player/services/audio_player_service.dart)

---

## 一、问题现象

随机播放和顺序播放模式下，**放完几首歌后，点击下一首有概率不切换**，并且此时**播放按钮会在播放/暂停图标之间闪烁**。

- 「有概率」说明存在时序竞争（race condition），不是必现
- 「放完几首歌后」是一个关键线索：随机顺序耗尽、顺序队列播完都会走到同一个死路
- 历史上已修过一轮相关问题（commit `dc98be8` 修复「点击下一首歌曲信息不同步」），本次是残留的另一半问题

---

## 二、排查过程

排查顺序：App 层逻辑 → just_audio Dart 层 → iOS 原生层 → Android 原生层。每个平台都要看，因为两端行为不一致但都会踩坑。

### 2.1 App 层：`next()` 完全信任 `hasNext`

旧实现（`player_provider.dart`）：

```dart
Future<void> next() async {
  ...
  if (_audioPlayer.hasNext) {
    await _audioPlayer.next();   // seekToNext()
    return;
  }
  await _stopAtEnd();            // 只把 App 状态置为 isPlaying=false
}
```

两个疑点：

1. `hasNext == false` 时直接 `_stopAtEnd()` —— 但 `_stopAtEnd()` **并不会真的停掉 just_audio**，只是改 App 自己的状态；
2. 整个切换流程依赖 just_audio 广播的 `currentIndexStream` 来同步 UI，底层 seek 失败时没有任何兜底。

### 2.2 just_audio Dart 层：seek 在 loading 状态下被静默忽略

`just_audio-0.10.6/lib/just_audio.dart:1308`：

```dart
Future<void> seek(final Duration? position, {int? index}) async {
  if (_disposed) return;
  _pluginLoadRequest?.resetInitialSeekValues();
  switch (processingState) {
    case ProcessingState.loading:
      return;          // ← 静默 return！不抛错、不切换
    default:
      ...
      await (await _platform).seek(SeekRequest(position: position, index: index));
  }
}
```

`seekToNext()` 内部就是 `seek(Duration.zero, index: nextIndex)`。也就是说**点击下一首时如果恰好处于 loading 状态，这次点击会被直接吞掉** —— 这就是「有概率」的来源之一。

### 2.3 iOS 原生层：三个关键发现

`just_audio-0.10.6/darwin/.../AudioPlayer.m`：

**发现 1：播完后 `playing` 仍是 `true`**（`:1073`）

```objc
- (void)complete {
    [self updatePosition];
    _processingState = psCompleted;   // 只改处理状态
    [self broadcastPlaybackEvent];    // 不清 _playing！
}
```

just_audio 的设计语义是「playing 保持 true 直到你显式 pause/stop」（Dart 文档原话）。所以**播完（completed）后底层 playing=true，而 App 状态是 isPlaying=false，两者不一致**。之后任何携带 `playing=true` 的广播（例如 `loadedTimeRanges` 变化触发的 `broadcastPlaybackEvent`）都会把 App 的 `isPlaying` 打回 true —— **这就是播放按钮闪烁的直接原因**。

**发现 2：原生 seek 同样在 psIdle/psLoading 静默失败**（`:1208`）

```objc
- (void)seek:(CMTime)position index:(NSNumber *)newIndex completionHandler:... {
    if (_processingState == psIdle || _processingState == psLoading) {
        completionHandler(NO);   // ← 静默失败，不抛错
        return;
    }
    ...
}
```

**发现 3：seek 目标 index == 当前 `_index` 时走「歌曲内 seek」分支**（`:1219-1293`）

点击下一首恰好撞上原生自动切歌（`onComplete:` 已把 `_index` 推进）时，seek 的目标就是当前歌自己 → 走进 seek-within-item 分支 → **从头重播当前歌，而不是切歌**。用户感知就是「点了下一首没切换」。

### 2.4 Android 原生层：同样的静默失败 + 播完后 playWhenReady 仍为 true

`just_audio-0.10.6/android/.../AudioPlayer.java:1031`：

```java
public void seek(final long position, final Integer index, final Result result) {
    if (processingState == ProcessingState.idle || processingState == ProcessingState.loading) {
        result.success(new HashMap<String, Object>());   // ← 假装成功，实际没 seek
        return;
    }
    ...
}
```

`:373` 的 `STATE_ENDED` 处理只广播 `completed`，不重置 `playWhenReady` —— 和 iOS 一样，播完后 Dart 层 `playing` 仍是 true。

### 2.5 随机顺序耗尽后 `hasNext` 恒为 false，且不会自动重新洗牌

`just_audio.dart:599` 的 `_getRelativeIndex`：顺序/随机模式下（非 LoopMode.all）超出顺序范围直接返回 null → `hasNext == false`。

`DefaultShuffleOrder.shuffle()`（`just_audio.dart:3968`）会把 `initialIndex` 排在新顺序**队首**，但**只有主动调用 `_player.shuffle()` 才会重新生成顺序**。随机顺序播完一轮后，库不会自己洗牌 —— 于是 `next()` 永远走进 `_stopAtEnd()`，**点击下一首永久失效**。

### 2.6 为什么不能用 `stop()` 处理「播完」

`just_audio.dart:1473` 的 `_setPlatformActive(false)` 会**销毁底层原生播放器**（`:1628` `_disposePlatform`）。重新激活时按记录的 `(currentIndex, position)` 整表重载 —— 而播完时 position 是歌曲结尾，重载后立刻再次触发 completed → **死循环**。所以 `_stopAtEnd()` 不能调 `stop()`，UI 一致性要靠事件守卫解决。

---

## 三、根因总结

| # | 根因 | 造成的现象 |
|---|------|-----------|
| 1 | `next()` 依赖 `hasNext` + `seekToNext()`；随机顺序耗尽/队列播完后 `hasNext` 恒为 false，且库不会自动重新洗牌 | 点击下一首永远没反应 |
| 2 | 播完（completed）后 just_audio 的 `playing` 仍是 true，与 App 的 `isPlaying=false` 不一致，后续事件把 UI 打回 true | 播放按钮在播放/暂停之间闪烁，且没有声音 |
| 3 | seek 在 loading 状态下被静默忽略（Dart 层 return，iOS/Android 原生层也静默吞掉），不抛错、无返回值可判 | 点击恰好撞上切歌加载窗口时整次点击丢失（「有概率」） |
| 4 | iOS seek 目标 index == 当前 `_index` 时走「歌曲内 seek」分支 | 点击下一首撞上自动切歌时变成重播当前歌 |

---

## 四、修复方案

全部在 App 层修复，不升级依赖。

### 4.1 重写 `next()`：按模式确定目标，不依赖 `hasNext`

- **顺序播放**：`currentIndex + 1`，到队尾回到队首（保证点击总有响应）
- **列表循环**：`(currentIndex + 1) % queue.length`
- **单曲循环**：保持原有行为，从头重播当前歌
- **随机播放**：`hasNext == false`（顺序耗尽）时先 `_audioPlayer.shuffle()` 重新洗牌，再 `seekToNext()`

目标索引用 `_audioPlayer.currentIndex`（最新的底层索引）而不是 App state 的 `currentIndex`，缩小撞上自动切歌的窗口。

### 4.2 安全切歌：等 loading + 验证 + 重试

新增 `_playIndexSafely(index)` / `_seekToNextSafely()`：

1. 若 `processingState == loading`，先 `await playerStateStream.firstWhere(非 loading)`（带 3 秒超时兜底）；
2. seek 之后用 `_audioPlayer.currentIndex == target` **验证是否真的切过去了**；
3. 没切过去就等 200ms 重试，最多 5 次；
4. 全部失败则回滚 App 状态，避免 UI 显示的歌和声音不一致。

`play: false` 参数区分语义：点歌（`playAt`）、恢复播放用 `playAt()`（强制播放）；点击下一首用 `seekTo()`（保持原播放/暂停状态，与旧行为一致）。

### 4.3 completed 状态守卫，杜绝按钮闪烁

- position 监听：`completed` 状态下 `isPlaying` 取 App 自己的值，不采纳 `_audioPlayer.playing`；
- playerState 监听：completed 事件在进入播放/暂停同步之前就 return 了（原有逻辑），保持 `_stopAtEnd()` 置的 `false` 不被覆盖。

### 4.4 播完后的播放按钮行为

- `togglePlayPause()`：completed 视为「未在播放」，点击走 `resume()`；
- `resume()`：completed 状态下改为 `_playIndexSafely(current.currentIndex)` 从头重播当前歌（旧行为是 `play()` 不出声但 UI 显示播放中）。

### 4.5 `_stopAtEnd()` 保持不调 `stop()`

原因见 2.6。注释里写清楚了，防止后人「好心」加上 stop 引入死循环。

---

## 五、给以后写代码的 AI 的踩坑清单

写这个项目的播放器代码（just_audio 0.10.6）时，务必记住：

1. **不要依赖 `hasNext`**。随机顺序耗尽/队列播完后它恒为 false，且库不会自动重新洗牌。下一首的目标要从 App 自己的 `queue` + 播放模式计算，随机模式耗尽时手动 `shuffle()`。
2. **completed 状态下 `playing` 不可信**。播完后它仍是 true，任何把 UI 状态直接同步为 `playerState.playing` 的代码都会造成按钮闪烁。同步前必须加 completed 守卫。
3. **seek 会静默失败（loading 状态）**，不抛错、无返回值。凡是「必须切过去」的场景，seek 后要用 `currentIndex == target` 验证，失败要重试。先等 loading 结束可以避免大部分丢失。
4. **不要用 `stop()` 处理「播完」**。它会销毁原生播放器，重新激活时从歌曲结尾整表重载，立刻再次 completed → 死循环。
5. **`play()` 的 Future 要等暂停/停止/播完才完成**，列表循环下永不完成。任何时候都不能 await 它（项目里已有注释，不要重蹈覆辙）。
6. **切歌时旧歌的 position 事件会打到新歌上**。切歌/重载期间用 `_ignorePlayingChange` / `_ignoreIndexChange` 屏蔽事件流，且切换完成后统一走 `_applyIndexSwitch()` 更新 state、播放统计和 SQLite。
7. **iOS 的 seek(index:) 当 index == 当前索引时是「歌曲内 seek」**（从头重播），不是切歌。计算目标索引时要用最新的 `_audioPlayer.currentIndex`，缩小撞上自动切歌的窗口。
8. **两端平台行为都要验证**。iOS 与 Android 在 completed 后的 playing、seek 静默失败上表现一致，但实现位置不同；改播放逻辑时两端都要过一遍。

### 关键源码位置速查（just_audio 0.10.6，位于 pub-cache）

| 行为 | 位置 |
|------|------|
| Dart `seek()` 在 loading 时静默 return | `lib/just_audio.dart:1308-1337` |
| `seekToNext()` = seek(0, nextIndex) | `lib/just_audio.dart:1339-1344` |
| `hasNext` / `_getRelativeIndex` 顺序耗尽返回 null | `lib/just_audio.dart:571-625` |
| `DefaultShuffleOrder.shuffle` 当前歌排队首 | `lib/just_audio.dart:3968-3981` |
| `stop()` → `_setPlatformActive(false)` 销毁原生播放器 | `lib/just_audio.dart:1166-1175, 1628-1631` |
| iOS 播完不清 `_playing`（闪烁根源） | `darwin/.../AudioPlayer.m:1073-1082` |
| iOS seek 在 psIdle/psLoading 静默失败 | `darwin/.../AudioPlayer.m:1208-1214` |
| iOS seek 目标 == 当前索引走歌曲内 seek | `darwin/.../AudioPlayer.m:1293` |
| Android seek 在 idle/loading 假装成功 | `android/.../AudioPlayer.java:1031-1035` |
| Android STATE_ENDED 只广播 completed | `android/.../AudioPlayer.java:373-395` |

---

## 六、验证建议

修复后建议真机重点回归以下场景（时序 bug 模拟器/单元测试难以覆盖）：

1. 随机播放：播完一整轮（顺序耗尽）后点下一首 → 应重新洗牌并继续播放；
2. 顺序播放：播到队尾后点下一首 → 应回到队首继续播放；
3. 歌曲切换瞬间快速连点下一首 → 不应丢点击、不应重播当前歌；
4. 播完后点播放按钮 → 应从头重播当前歌，按钮不再闪烁；
5. 暂停状态下点下一首 → 切换歌曲但保持暂停（与旧行为一致）。
