import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../data/repositories/statistics_repository.dart';
import '../../../../../core/theme/app_colors.dart';

/// 数据统计页。
///
/// 展示：
/// 1. 累计听歌总览（总时长 / 次数 / 活跃天 / 日均）
/// 2. 本周活跃时段总结
/// 3. 本周节奏（最近 7 天柱图，可点选某天）
/// 4. 听歌时刻（所选天的 24 小时分布）
class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key});

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  final StatisticsRepository _repository = StatisticsRepository();

  late Future<ListeningSummary> _summaryFuture;

  /// 当前选中的天（默认今天 = 下标 6）。
  int _selectedDayIndex = 6;

  @override
  void initState() {
    super.initState();
    _summaryFuture = _repository.getSummary();
  }

  /// 星期标签。
  static const List<String> _weekdayLabels = [
    '日',
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
  ];

  String _weekdayLabel(DateTime date) => _weekdayLabels[date.weekday % 7];

  /// 时段标签。
  String _periodLabel(int hour) {
    if (hour >= 5 && hour < 9) return '清晨';
    if (hour >= 9 && hour < 12) return '上午';
    if (hour >= 12 && hour < 14) return '中午';
    if (hour >= 14 && hour < 18) return '下午';
    if (hour >= 18 && hour < 20) return '傍晚';
    if (hour >= 20 && hour < 24) return '晚上';
    return '凌晨';
  }

  /// 毫秒 -> "X时Y分" / "Y分" / "Y分Z秒"。
  String _formatDuration(int ms, {bool withSeconds = false}) {
    final totalSeconds = ms ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    if (hours > 0) {
      return '$hours 时 $minutes 分';
    }

    if (withSeconds) {
      return '$minutes 分 $seconds 秒';
    }

    if (minutes > 0) {
      return '$minutes 分';
    }

    return '$seconds 秒';
  }

  /// 紧凑时长（卡片右上角用）。
  String _formatCompact(int ms) {
    final totalMinutes = ms ~/ 60000;

    if (totalMinutes >= 60) {
      return '${totalMinutes ~/ 60}时${totalMinutes % 60}分';
    }

    return '${totalMinutes}m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '数据统计',
          style: TextStyle(
            color: context.appColors.primaryText,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: FutureBuilder<ListeningSummary>(
        future: _summaryFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF6C5CE7)),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                '统计数据加载失败：${snapshot.error}',
                style: const TextStyle(fontSize: 13, color: Colors.grey),
              ),
            );
          }

          final summary = snapshot.data!;

          if (summary.totalPlayCount == 0) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 48,
                    color: context.appColors.tertiaryText,
                  ),
                  SizedBox(height: 12),
                  Text(
                    '暂无播放记录，去听几首歌吧',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          final selectedDay = summary.days[_selectedDayIndex];

          final bottomInset = ProviderScope.containerOf(context).read(
            kohaneBottomInsetProvider(MediaQuery.sizeOf(context).width),
          );

          return ListView(
            // 底部留白：避开导航条 / 圆盘
            padding: EdgeInsets.fromLTRB(16, 8, 16, bottomInset),
            children: [
              // 1. 累计总览（蓝）
              _buildOverviewCard(summary),
              const SizedBox(height: 24),

              // 2. 本周活跃时段（绿）
              _buildDominantCard(summary),
              const SizedBox(height: 24),

              // 3. 本周节奏（紫）
              _buildWeekSection(summary),
              const SizedBox(height: 24),

              // 4. 听歌时刻（橙）
              _buildHourlySection(selectedDay),
            ],
          );
        },
      ),
    );
  }

  List<Color> _themeGradient(List<Color> lightColors) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) return lightColors;
    final blend = context.appColors.cardBg;
    return [for (final c in lightColors) Color.lerp(c, blend, 0.78)!];
  }

  /// 1. 累计总览卡（蓝色渐变）。
  Widget _buildOverviewCard(ListeningSummary summary) {
    final dominantHour = summary.dominantHour;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: _themeGradient(const [Color(0xFFDCEEFB), Color(0xFFEAF4FD)]),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOTAL LISTENING',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 2,
              color: context.appColors.secondaryText,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _formatDuration(summary.totalListeningMs),
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: context.appColors.primaryText,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${summary.totalPlayCount} 次播放 · '
            '活跃 ${summary.activeDays} 天 · '
            '日均 ${_formatDuration(summary.averageDailyMs)}',
            style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildTag('● 正在记录'),
              _buildTag('本周 ${_formatCompact(summary.weekListeningMs)}'),
              if (dominantHour != null)
                _buildTag('${_periodLabel(dominantHour)}型选手'),
            ],
          ),
          const SizedBox(height: 16),
          // 最近 7 天迷你柱图
          _buildMiniSparkline(summary),
        ],
      ),
    );
  }

  Widget _buildTag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: context.appColors.cardBg.withOpacity(0.75),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, color: context.appColors.secondaryText),
      ),
    );
  }

  /// 总览卡底部迷你柱图。
  Widget _buildMiniSparkline(ListeningSummary summary) {
    final maxMs = summary.days.fold(
      0,
      (max, day) => day.listeningMs > max ? day.listeningMs : max,
    );

    return SizedBox(
      height: 28,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: summary.days.map((day) {
          final ratio = maxMs == 0 ? 0.0 : day.listeningMs / maxMs;

          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Container(
                height: 4 + ratio * 24,
                decoration: BoxDecoration(
                  color: day.hasData
                      ? const Color(0xFF74B9FF)
                      : context.appColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  /// 2. 本周活跃时段卡（绿色渐变）。
  Widget _buildDominantCard(ListeningSummary summary) {
    final dominantHour = summary.dominantHour;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: _themeGradient([Color(0xFFD8F3E3), Color(0xFFEBFAF2)]),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'WEEKLY LISTENING',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 2,
                  color: context.appColors.secondaryText,
                ),
              ),
              Text(
                '最近 7 天',
                style: TextStyle(fontSize: 11, color: context.appColors.secondaryText),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (dominantHour == null)
            Text(
              '这周还没有听歌',
              style: TextStyle(fontSize: 14, color: context.appColors.secondaryText),
            )
          else ...[
            Text(
              '${_periodLabel(dominantHour)} ${dominantHour} 点',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: context.appColors.primaryText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '是你这周的主场',
              style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            '${_formatCompact(summary.weekListeningMs)} · '
            '${summary.weekPlayCount} 次播放 · '
            '活跃 ${summary.weekActiveDays} 天',
            style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
          ),
        ],
      ),
    );
  }

  /// 3. 本周节奏（紫色渐变）。
  Widget _buildWeekSection(ListeningSummary summary) {
    final selectedDay = summary.days[_selectedDayIndex];
    final isToday = _selectedDayIndex == 6;

    final avgPerPlay = selectedDay.playCount == 0
        ? 0
        : selectedDay.listeningMs ~/ selectedDay.playCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '本周节奏',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: context.appColors.primaryText,
              ),
            ),
            Text(
              '共 ${_formatCompact(summary.weekListeningMs)}',
              style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
          colors: _themeGradient([Color(0xFFE9E4FB), Color(0xFFF5F2FD)]),
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            children: [
              // 选中天摘要
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '周${_weekdayLabel(selectedDay.date)} · '
                        '${selectedDay.date.month}.'
                        '${selectedDay.date.day} · '
                        '${isToday ? '今天' : ''}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: context.appColors.primaryText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${selectedDay.playCount} 次播放 · '
                        '平均 ${_formatDuration(avgPerPlay)} / 次',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.appColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    _formatCompact(selectedDay.listeningMs),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF6C5CE7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // 7 天柱图（可点选）
              _buildWeekBarChart(summary),
            ],
          ),
        ),
      ],
    );
  }

  /// 7 天柱图（紫色系）。
  Widget _buildWeekBarChart(ListeningSummary summary) {
    final maxMs = summary.days.fold(
      0,
      (max, day) => day.listeningMs > max ? day.listeningMs : max,
    );

    return Row(
      children: List.generate(7, (index) {
        final day = summary.days[index];
        final selected = index == _selectedDayIndex;
        final ratio = maxMs == 0 ? 0.0 : day.listeningMs / maxMs;

        return Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() {
                _selectedDayIndex = index;
              });
            },
            child: Column(
              children: [
                SizedBox(
                  height: 80,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: 22,
                      height: day.hasData ? (8 + ratio * 70) : 8,
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFF6C5CE7)
                            : (day.hasData
                                  ? const Color(0xFFB8AEEF)
                                  : const Color(0xFFEFEAFB)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _weekdayLabel(day.date),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    color: selected
                        ? const Color(0xFF6C5CE7)
                        : const Color(0xFF8B84B3),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  /// 4. 听歌时刻（橙色渐变，所选天的 24 小时分布）。
  Widget _buildHourlySection(DayListeningStat day) {
    final maxMs = day.hours.fold(
      0,
      (max, hour) => hour.listeningMs > max ? hour.listeningMs : max,
    );

    // 最活跃小时
    HourListeningStat? peakHour;

    for (final hour in day.hours) {
      if (hour.listeningMs > 0 &&
          (peakHour == null || hour.listeningMs > peakHour.listeningMs)) {
        peakHour = hour;
      }
    }

    final percentage = day.listeningMs == 0 || peakHour == null
        ? 0
        : (peakHour.listeningMs * 100) ~/ day.listeningMs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '听歌时刻',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: context.appColors.primaryText,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
          colors: _themeGradient([Color(0xFFFCEFD9), Color(0xFFFDF7EC)]),
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            children: [
              // 24 小时柱图
              SizedBox(
                height: 90,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: day.hours.map((hour) {
                    final ratio = maxMs == 0 ? 0.0 : hour.listeningMs / maxMs;

                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Container(
                          height: hour.listeningMs > 0 ? (8 + ratio * 78) : 3,
                          decoration: BoxDecoration(
                            color: hour.listeningMs > 0
                                ? const Color(0xFFF5B041)
                                : const Color(0xFFF8F0E0),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 6),
              // 时刻刻度
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '0',
                      style: TextStyle(fontSize: 10, color: context.appColors.secondaryText),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '6',
                      style: TextStyle(fontSize: 10, color: context.appColors.secondaryText),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '12',
                      style: TextStyle(fontSize: 10, color: context.appColors.secondaryText),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '18',
                      style: TextStyle(fontSize: 10, color: context.appColors.secondaryText),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '24',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 10, color: context.appColors.secondaryText),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 摘要
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      peakHour == null
                          ? '这一天没有播放记录'
                          : '最活跃 ${_periodLabel(peakHour.hour)} '
                                '${peakHour.hour} 点 · '
                                '峰值 ${_formatDuration(peakHour.listeningMs, withSeconds: true)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.appColors.secondaryText,
                      ),
                    ),
                  ),
                  if (peakHour != null)
                    Text(
                      '$percentage%',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFE17055),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
