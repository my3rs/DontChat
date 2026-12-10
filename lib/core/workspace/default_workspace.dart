import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 未手动指定目录时，本地工具默认使用的工作区文件夹名。
const String kDefaultWorkspaceFolderName = 'DontChat默认项目';

/// 默认工作区的用户友好展示路径。
const String kDefaultWorkspaceDisplayPath =
    '~/Documents/$kDefaultWorkspaceFolderName';

/// 解析默认工作区绝对路径（标准用户文稿目录下的 `DontChat默认项目`）。
Future<String> resolveDefaultWorkspacePath({
  Map<String, String>? environment,
}) async {
  final env = environment ?? Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'];
  if (home != null && home.trim().isNotEmpty) {
    return p.join(home.trim(), 'Documents', kDefaultWorkspaceFolderName);
  }
  final docsDir = await getApplicationDocumentsDirectory();
  return p.join(docsDir.path, kDefaultWorkspaceFolderName);
}

/// 确保默认工作区目录存在并返回该目录对象。
Future<Directory> ensureDefaultWorkspaceDirectory({
  Map<String, String>? environment,
}) async {
  final dir = Directory(
    await resolveDefaultWorkspacePath(environment: environment),
  );
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// 将绝对路径中的用户主目录前缀折叠为 `~`，便于在界面中展示。
String formatWorkspaceDisplayPath(
  String? workingDirectory, {
  Map<String, String>? environment,
}) {
  if (workingDirectory == null || workingDirectory.trim().isEmpty) {
    return kDefaultWorkspaceDisplayPath;
  }
  final normalized = workingDirectory.trim();
  final env = environment ?? Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'];
  if (home != null && home.isNotEmpty) {
    final cleanHome = home.endsWith(Platform.pathSeparator)
        ? home.substring(0, home.length - 1)
        : home;
    if (normalized == cleanHome) return '~';
    if (normalized.startsWith('$cleanHome${Platform.pathSeparator}')) {
      return '~${normalized.substring(cleanHome.length)}';
    }
  }
  return normalized;
}

/// 在系统文件管理器（macOS 访达 / Windows 资源管理器 / Linux）中打开指定目录。
/// 若 `directoryPath` 为空，则自动创建并打开默认工作区目录。
Future<void> openWorkspaceInFileManager(String? directoryPath) async {
  final targetPath = (directoryPath != null && directoryPath.trim().isNotEmpty)
      ? directoryPath.trim()
      : (await ensureDefaultWorkspaceDirectory()).path;
  final dir = Directory(targetPath);
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }

  if (Platform.isMacOS) {
    await Process.run('open', [dir.path]);
  } else if (Platform.isWindows) {
    await Process.run('explorer', [dir.path]);
  } else if (Platform.isLinux) {
    await Process.run('xdg-open', [dir.path]);
  }
}
