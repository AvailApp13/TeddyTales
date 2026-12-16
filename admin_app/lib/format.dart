/// Подписи, значки и форматы админки: всё по-русски, без внешних пакетов.
library;

/// Флаг страны из двухбуквенного кода (regional indicator). Нет кода — 🌐.
String flagOf(String? code) {
  final c = (code ?? '').trim().toUpperCase();
  if (c.length != 2 || !RegExp(r'^[A-Z]{2}$').hasMatch(c)) return '🌐';
  const base = 0x1F1E6;
  return String.fromCharCodes([
    base + c.codeUnitAt(0) - 0x41,
    base + c.codeUnitAt(1) - 0x41,
  ]);
}

const Map<String, String> _countriesRu = {
  'CN': 'Китай', 'HK': 'Гонконг', 'TW': 'Тайвань', 'MO': 'Макао',
  'RU': 'Россия', 'BY': 'Беларусь', 'UA': 'Украина', 'KZ': 'Казахстан',
  'UZ': 'Узбекистан', 'KG': 'Киргизия', 'AM': 'Армения', 'GE': 'Грузия',
  'AZ': 'Азербайджан', 'MD': 'Молдова', 'TJ': 'Таджикистан', 'TM': 'Туркмения',
  'US': 'США', 'CA': 'Канада', 'MX': 'Мексика', 'BR': 'Бразилия',
  'AR': 'Аргентина', 'GB': 'Великобритания', 'IE': 'Ирландия', 'DE': 'Германия',
  'FR': 'Франция', 'IT': 'Италия', 'ES': 'Испания', 'PT': 'Португалия',
  'NL': 'Нидерланды', 'BE': 'Бельгия', 'CH': 'Швейцария', 'AT': 'Австрия',
  'PL': 'Польша', 'CZ': 'Чехия', 'SK': 'Словакия', 'HU': 'Венгрия',
  'RO': 'Румыния', 'BG': 'Болгария', 'RS': 'Сербия', 'HR': 'Хорватия',
  'GR': 'Греция', 'TR': 'Турция', 'CY': 'Кипр', 'IL': 'Израиль',
  'AE': 'ОАЭ', 'SA': 'Саудовская Аравия', 'QA': 'Катар', 'EG': 'Египет',
  'SE': 'Швеция', 'NO': 'Норвегия', 'FI': 'Финляндия', 'DK': 'Дания',
  'EE': 'Эстония', 'LV': 'Латвия', 'LT': 'Литва', 'JP': 'Япония',
  'KR': 'Южная Корея', 'SG': 'Сингапур', 'MY': 'Малайзия', 'TH': 'Таиланд',
  'VN': 'Вьетнам', 'ID': 'Индонезия', 'PH': 'Филиппины', 'IN': 'Индия',
  'MN': 'Монголия', 'AU': 'Австралия', 'NZ': 'Новая Зеландия',
  'ZA': 'ЮАР', 'ME': 'Черногория',
};

/// Страна по-русски; нет в таблице — английское имя с сервера; нет кода —
/// «не определена».
String countryName(String? code, [String? english]) {
  final c = (code ?? '').trim().toUpperCase();
  if (c.isEmpty || c == '??') return 'не определена';
  return _countriesRu[c] ?? (english?.trim().isNotEmpty == true ? english!.trim() : c);
}

const stageOrder = ['newborn', 'crawling', 'firstSteps', 'growing', 'adult'];

String stageIcon(String? stage) => switch (stage) {
  'newborn' => '🍼',
  'crawling' => '🧸',
  'firstSteps' => '👣',
  'growing' => '🌱',
  'adult' => '⭐',
  _ => '·',
};

/// Стадия; у девочки — в женском роде, где это слышно.
String stageName(String? stage, {String? skin}) {
  final girl = skin == 'girl';
  return switch (stage) {
    'newborn' => girl ? 'Новорождённая' : 'Новорождённый',
    'crawling' => 'Малыш',
    'firstSteps' => 'Первые шаги',
    'growing' => 'Подрастает',
    'adult' => girl ? 'Взрослая' : 'Взрослый',
    _ => '—',
  };
}

String stageShort(String stage) => switch (stage) {
  'newborn' => 'новорожд.',
  'crawling' => 'малыш',
  'firstSteps' => 'первые шаги',
  'growing' => 'подрастает',
  'adult' => 'взрослый',
  _ => stage,
};

int stageNumber(String? stage) {
  final i = stageOrder.indexOf(stage ?? '');
  return i < 0 ? 0 : i + 1;
}

String traitName(String? trait) => switch (trait) {
  'active' => 'активный, весёлый',
  'curious' => 'любознательный',
  'affectionate' => 'ласковый',
  'calm' => 'спокойный',
  'independent' => 'самостоятельный',
  'reserved' => 'сдержанный',
  _ => '—',
};

String zodiacName(String? sign) => switch (sign) {
  'aries' => 'Овен',
  'taurus' => 'Телец',
  'gemini' => 'Близнецы',
  'cancer' => 'Рак',
  'leo' => 'Лев',
  'virgo' => 'Дева',
  'libra' => 'Весы',
  'scorpio' => 'Скорпион',
  'sagittarius' => 'Стрелец',
  'capricorn' => 'Козерог',
  'aquarius' => 'Водолей',
  'pisces' => 'Рыбы',
  _ => '—',
};

/// Способ входа: «через Apple», «по почте», «гость».
String providerName(String? p) => switch (p) {
  'apple' => 'вход через Apple',
  'google' => 'вход через Google',
  'email' => 'вход по почте',
  'wechat' => 'вход через WeChat',
  _ => 'гость',
};

String providerShort(String? p) => switch (p) {
  'apple' => 'Apple',
  'google' => 'Google',
  'email' => 'почта',
  'guest' => 'гость',
  _ => p ?? '—',
};

String languageName(String? locale) => switch (locale) {
  'ru' => 'русский',
  'en' => 'английский',
  'zh' => 'китайский',
  _ => '—',
};

String osName(String? os) => switch (os?.toLowerCase()) {
  'ios' => 'iOS',
  'android' => 'Android',
  _ => os ?? '—',
};

/// «📱 iPhone» / «🤖 Android» — для тега в списке.
String? deviceTag(String? os) => switch (os?.toLowerCase()) {
  'ios' => '📱 iPhone',
  'android' => '🤖 Android',
  _ => null,
};

String two(int n) => n.toString().padLeft(2, '0');

/// ДД.ММ по времени телефона.
String dayMonth(DateTime? t) {
  if (t == null) return '—';
  final l = t.toLocal();
  return '${two(l.day)}.${two(l.month)}';
}

/// ЧЧ:ММ по времени телефона.
String hourMinute(DateTime? t) {
  if (t == null) return '—';
  final l = t.toLocal();
  return '${two(l.hour)}:${two(l.minute)}';
}

/// «сегодня, 21:40» / «вчера, 09:05» / «12.12, 14:05».
String dateTime(DateTime? t, {DateTime? now}) {
  if (t == null) return '—';
  final l = t.toLocal();
  final n = (now ?? DateTime.now()).toLocal();
  final d0 = DateTime(n.year, n.month, n.day);
  final d = DateTime(l.year, l.month, l.day);
  final days = d0.difference(d).inDays;
  final day = days == 0 ? 'сегодня' : days == 1 ? 'вчера' : dayMonth(l);
  return '$day, ${hourMinute(l)}';
}

/// Коротко, сколько прошло: «5 мин», «7 ч», «вчера», «3 дн».
String ago(DateTime? t, {DateTime? now}) {
  if (t == null) return '—';
  final n = now ?? DateTime.now();
  final d = n.difference(t);
  if (d.inMinutes < 1) return 'сейчас';
  if (d.inMinutes < 60) return '${d.inMinutes} мин';
  if (d.inHours < 24) return '${d.inHours} ч';
  final nl = n.toLocal();
  final tl = t.toLocal();
  final days = DateTime(nl.year, nl.month, nl.day)
      .difference(DateTime(tl.year, tl.month, tl.day))
      .inDays;
  if (days <= 1) return 'вчера';
  return '$days дн';
}

/// Время в приложении: «6 ч 20 м», «14 м», «0 м».
String duration(num? seconds) {
  final s = (seconds ?? 0).round();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  if (h == 0) return '$m м';
  if (m == 0) return '$h ч';
  return '$h ч ${two(m)} м';
}

/// Склонение: plural(3, 'покупка', 'покупки', 'покупок').
String plural(int n, String one, String few, String many) {
  final m10 = n % 10;
  final m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

/// Цифру 4 в ценах избегаем (ТЗ 10.9, Китай: 四 звучит как «смерть»).
bool priceHasFour(int price) => price.toString().contains('4');

/// Смещение пояса из минут: «UTC+3», «UTC+5:30».
String utcOffset(num? minutes) {
  if (minutes == null) return '—';
  final m = minutes.round();
  final sign = m < 0 ? '−' : '+';
  final a = m.abs();
  return a % 60 == 0 ? 'UTC$sign${a ~/ 60}' : 'UTC$sign${a ~/ 60}:${two(a % 60)}';
}

DateTime? parseTime(Object? v) => v is String ? DateTime.tryParse(v) : null;

int toInt(Object? v) => v is num ? v.round() : int.tryParse('$v') ?? 0;

double? toDouble(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

String? str(Object? v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}
