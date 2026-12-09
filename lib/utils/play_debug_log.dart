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
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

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

  static int _mpvSeq = 0;

  /// 每创建一次播放器换一个文件，mpv 打开 log-file 会截断旧内容
  static Future<String> mpvLogFile() async {
    final d = await dir();
    _mpvSeq++;
    log('mpv-log', 'seq=$_mpvSeq');
    return path.join(d, 'mpv_${_stamp}_${_mpvSeq.toString().padLeft(2, '0')}.log');
  }

  static Future<void> init() async {
    if (_sink != null) return;
    final d = await dir();
    _sink = File(path.join(d, 'events_$_stamp.log'))
        .openWrite(mode: FileMode.append);
    log('init', 'requestSize=$requestSize dir=$d');
    await _sink!.flush();
    // 每次启动只提示一次，确认日志确实在写
    SmartDialog.showToast('调试日志已开启：$d');
  }

  /// 视频页 更多 -> 导出播放日志。
  /// Android 11+ 的文件管理器多半看不到 Android/data，所以直接走系统分享；
  /// 桌面端打开日志文件夹。
  static Future<void> export() async {
    try {
      await flush();
      final d = await dir();
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        Utils.copyText(d);
        await Process.run(
          Platform.isWindows
              ? 'explorer'
              : Platform.isMacOS
              ? 'open'
              : 'xdg-open',
          [d],
        );
        return;
      }
      final files =
          Directory(d)
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.log'))
              .toList()
            ..sort(
              (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
            );
      if (files.isEmpty) {
        SmartDialog.showToast('没有日志文件：$d');
        return;
      }
      // 优先当前这次启动的日志（事件日志 + 各个 mpv 日志），最多 6 个
      await SharePlus.instance.share(
        ShareParams(
          files: files
              .map((f) => f.path)
              .where((p) => path.basename(p).contains(_stamp ?? ''))
              .followedBy(files.map((f) => f.path))
              .toSet()
              .take(6)
              .map(XFile.new)
              .toList(),
          sharePositionOrigin: await ShareUtils.sharePositionOrigin,
        ),
      );
    } catch (e) {
      SmartDialog.showToast('导出日志失败：$e');
    }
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
