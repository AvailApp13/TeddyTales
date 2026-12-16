import 'package:flutter/widgets.dart';

import 'api.dart';
import 'models.dart';

/// Сервер и каталог вещей — для всех экранов (в тестах — подставные).
class AdminScope extends InheritedWidget {
  const AdminScope({super.key, required this.data, required this.catalog, required super.child});

  final AdminData data;
  final Catalog catalog;

  static AdminScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AdminScope>()!;

  @override
  bool updateShouldNotify(AdminScope old) => old.data != data || old.catalog != catalog;
}
