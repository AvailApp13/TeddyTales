import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app_version_stub.dart'
    if (dart.library.js_interop) 'app_version_web.dart';

/// Версия и номер сборки в настройках (КП 14.2): «0.1.0 (42)».
///
/// Берутся из самой сборки, а не константой из исходника (до 05.12 там
/// стояло «0.1.0» на любой сборке): на iPhone — `CFBundleShortVersionString`
/// и `CFBundleVersion`, на Android — `versionName` и `versionCode`, в вебе —
/// `version.json`. Номер сборки Codemagic ставит сам (`--build-number`), по
/// нему видно, какая сборка TestFlight или APK стоит на телефоне. Версию в
/// `pubspec.yaml` меняют руками.
class AppVersionText extends StatefulWidget {
  const AppVersionText({super.key, this.style});

  final TextStyle? style;

  @override
  State<AppVersionText> createState() => _AppVersionTextState();
}

class _AppVersionTextState extends State<AppVersionText> {
  late final Future<String> _label = loadAppVersion();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _label,
      builder: (context, snapshot) =>
          Text(snapshot.data ?? '', style: widget.style),
    );
  }
}

/// Строка версии этой сборки. Не прочиталась — пустая: подпись «Версия»
/// без числа честнее выдуманного.
///
/// В браузере модуль `package_info_plus` бывает не подключён к сборке
/// (тест 06.12, U-30: «Версия» без номера, в журнале `MissingPluginException`
/// — Flutter не пересобирает список модулей веб-сборки, пока в
/// `.dart_tool/flutter_build` лежит старый). Тогда версия читается прямо
/// из `version.json` сборки — тем же способом, что и сам модуль.
Future<String> loadAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    if (info.version.isNotEmpty) {
      return formatAppVersion(info.version, info.buildNumber);
    }
  } on Object catch (error) {
    debugPrint('[TeddyTales] версия сборки не прочитана: $error');
  }
  final json = await readVersionJson();
  return json == null ? '' : versionFromJson(json);
}

/// Версия из `version.json` веб-сборки: `{"version": "0.1.0",
/// "build_number": "42"}` → «0.1.0 (42)».
String versionFromJson(Map<String, dynamic> json) {
  final version = json['version']?.toString() ?? '';
  if (version.isEmpty) return '';
  return formatAppVersion(version, json['build_number']?.toString() ?? '');
}

/// «0.1.0 (42)». Без номера сборки (веб-сборка без `+N` в `pubspec.yaml`
/// его не знает) — просто «0.1.0».
String formatAppVersion(String version, String buildNumber) =>
    buildNumber.isEmpty ? version : '$version ($buildNumber)';
