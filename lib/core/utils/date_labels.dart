const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

/// 月份标题文案，例如“2026 年 7 月”。
String monthLabel(DateTime date) => '${date.year} 年 ${date.month} 月';

/// 星期文案，例如“周六”。
String weekdayLabel(DateTime date) => '周${_weekdays[date.weekday - 1]}';

/// 日级标题文案，例如“7 月 18 日”。
String dayLabel(DateTime date) => '${date.month} 月 ${date.day} 日';

/// 完整日期文案，用于计划和日记标题显示。
String fullDateLabel(DateTime date) =>
    '${date.month} 月 ${date.day} 日 · ${weekdayLabel(date)}';

/// 判断两个时间是否落在同一天。
bool isSameDay(DateTime left, DateTime right) {
  return left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}
