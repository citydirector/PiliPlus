// Range/断流排查用的临时日志（patch/range-request 分支）。
//
// 日志位置：
//   Android: /storage/emulated/0/Android/data/<包名>/files/play_debug/
//   其他平台: <应用支持目录>/play_debug/
// 每次启动生成一对文件：
//   mpv_<时间戳>.log    mpv 自己的完整日志（含 ffmpeg http 的 Range 请求头）
//   events_<时间戳>.log  Dart 侧事件：打开的地址、错误、缓冲变化、重试
import 'dart:io';

import 'package:PiliPlus/utils/path_utils.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

abstract final class PlayDebugLog {
  static String? _dir;
  static String? _stamp;
  static IOSink? _sink;

  /// 每次请求的最大字节数。Akamai 拒绝超过 62914561 字节的 Range，这里取 16 MiB。
  static const int requestSize = 16 * 1024 * 1024;

  static Future<String> dir() async {
    if (_dir != null) return _dir!;
    String base = appSupportDirPath;
    if (Platform.isAndroid) {
      try {
        base = (await getExternalStorageDirectory())?.path ?? base;
      } catch (_) {}
    }
    final d = Directory(path.join(base, 'play_debug'));
    await d.create(recursive: true);
    _stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    return _dir = d.path;
  }

  static Future<String> mpvLogFile() async =>
      path.join(await dir(), 'mpv_$_stamp.log');

  static Future<void> init() async {
    if (_sink != null) return;
    final d = await dir();
    _sink = File(path.join(d, 'events_$_stamp.log'))
        .openWrite(mode: FileMode.append);
    log('init', 'requestSize=$requestSize dir=$d');
  }

  static void log(String tag, String msg) {
    final line = '${DateTime.now().toIso8601String()} [$tag] $msg';
    _sink?.writeln(line);
  }

  static Future<void> flush() async {
    try {
      await _sink?.flush();
    } catch (_) {}
  }
}
