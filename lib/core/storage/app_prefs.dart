import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences 的轻量封装，统一管理本地 demo 数据的读写入口。
class AppPrefs {
  static late final SharedPreferences instance;

  static Future<void> init() async {
    instance = await SharedPreferences.getInstance();
  }

  /// 按前缀或条件批量清理键值，常用于重置某个模块的本地数据。
  static Future<void> removeKeysWhere(bool Function(String key) test) async {
    final keys = instance.getKeys().where(test).toList();
    for (final key in keys) {
      await instance.remove(key);
    }
  }
}
