/// 应用时钟工具：统一处理“今天”和常用相对日期，避免页面里散落手写日期。
class AppClock {
  static DateTime get now => DateTime.now();

  static DateTime get today {
    final current = now;
    return DateTime(current.year, current.month, current.day);
  }

  static DateTime daysFromToday(int offset) {
    final base = today.add(Duration(days: offset));
    return DateTime(base.year, base.month, base.day);
  }

  static DateTime atTime({
    int dayOffset = 0,
    required int hour,
    int minute = 0,
    int second = 0,
  }) {
    final date = daysFromToday(dayOffset);
    return DateTime(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
      second,
    );
  }
}
