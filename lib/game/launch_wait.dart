/// Окна запуска и сервер: сколько их можно ждать (проверка 06.12 по U-12).
///
/// Пока идут окна запуска, ряд колец не сворачивается, а мишка молчит
/// (U-07, U-12). Часть окон зависит от ответа сервера — праздник
/// пригласившего и код друга по ссылке (`my_referral`). Без предела
/// зависший запрос держал всё: ряд колец не сворачивался, мишка молчал,
/// «Сегодня» не открывалось, хотя окон на экране не было. Для Китая это
/// важно: сервер за рубежом, связь часто плохая.
library;

import 'dart:async';

import 'referral_info.dart';

/// Дольше этого окна запуска сервер не ждут. Не успел — окно пропускается
/// в этот раз, и запуск идёт дальше: «Сегодня», отсчёт колец, приветствие.
const Duration launchNetWait = Duration(seconds: 3);

/// Ответ сервера для окна запуска — не дольше [wait]; не успел — `null`.
/// Сам запрос не отменяется: дойдёт — сервер всё сделает, только окно
/// в этот запуск уже не покажется.
Future<T?> withinLaunchWait<T>(
  Future<T?> request, {
  Duration wait = launchNetWait,
}) =>
    // Через then<T?>: у запроса с типом Future<T> (без «?») timeout с
    // ответом `null` падал бы на проверке типа.
    request.then<T?>((value) => value).timeout(wait, onTimeout: () => null);

/// Мой код и сколько принесли приглашения — для окон запуска.
///
/// Запрос уходит заранее ([start]), как только открылся главный экран:
/// пока проявляется комната и идут рождение и имя, он обычно успевает
/// вернуться. Окна ждут ответ ([info]) не дольше [wait]; не дождались один
/// раз — дальше в этот запуск не ждут совсем, второе окно не стоит ещё
/// [wait].
class LaunchReferral {
  LaunchReferral(this._fetch, {this.wait = launchNetWait});

  final Future<ReferralInfo?> Function() _fetch;
  final Duration wait;

  Future<ReferralInfo?>? _request;
  ReferralInfo? _result;
  bool _done = false;
  bool _gaveUp = false;

  /// Отправить запрос, если он ещё не ушёл.
  void start() {
    if (_request != null) return;
    final request = _fetch();
    _request = request;
    unawaited(
      request.then<void>(
        (info) {
          _result = info;
          _done = true;
        },
        onError: (Object _) {
          _done = true;
        },
      ),
    );
  }

  /// Ответ сервера — не дольше [wait]; нет связи или не успел — `null`.
  Future<ReferralInfo?> get info async {
    start();
    if (_done) return _result;
    if (_gaveUp) return null;
    try {
      final info = await withinLaunchWait(_request!, wait: wait);
      if (!_done) _gaveUp = true;
      return info;
    } on Object {
      return null;
    }
  }
}
