import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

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
Future<String> loadAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return formatAppVersion(info.version, info.buildNumber);
  } on Object catch (error) {
    debugPrint('[TeddyTales] версия сборки не прочитана: $error');
    return '';
  }
}

/// «0.1.0 (42)». Без номера сборки (веб-сборка без `+N` в `pubspec.yaml`
/// его не знает) — просто «0.1.0».
String formatAppVersion(String version, String buildNumber) =>
    buildNumber.isEmpty ? version : '$version ($buildNumber)';
