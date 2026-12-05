import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_phrases.dart' show BearLanguage;
import 'package:teddy_tales/game/learning_content.dart';

/// Контент обучения проверяется здесь, а не только в генераторе.
///
/// Генератор живёт вне сборки: его запускают руками, и если кто-то правит
/// `learning_content.dart` напрямую — а так и будет, когда понадобится
/// поменять одно задание, — генератор об этом не узнает. Эти проверки ловят
/// поломку при обычном прогоне тестов.
void main() {
  group('Контент обучения (КП 9)', () {
    test('три категории по десять уровней', () {
      expect(eduContent.keys.toSet(), {'colors', 'count', 'world'});
      for (final entry in eduContent.entries) {
        expect(
          entry.value.length,
          eduLevelsPerCategory,
          reason: 'категория ${entry.key}',
        );
      }
    });

    test('ровно 300 заданий — столько требует КП 9.4', () {
      final total = eduContent.values
          .expand((levels) => levels)
          .fold<int>(0, (sum, tasks) => sum + tasks.length);
      expect(total, 300);
    });

    test('в каждом уровне по десять заданий', () {
      for (final entry in eduContent.entries) {
        for (var level = 0; level < entry.value.length; level++) {
          expect(
            entry.value[level].length,
            eduTasksPerLevel,
            reason: '${entry.key}, уровень ${level + 1}',
          );
        }
      }
    });

    test('четыре разных варианта, верный — среди них', () {
      for (final task in _allTasks()) {
        expect(task.options.length, 4, reason: task.question(BearLanguage.ru));
        expect(
          task.options.toSet().length,
          4,
          reason: 'повтор среди вариантов: ${task.options}',
        );
        expect(task.correct, inInclusiveRange(0, 3));
      }
    });

    test('вопрос переведён на все три языка', () {
      for (final task in _allTasks()) {
        for (final language in BearLanguage.values) {
          expect(
            task.question(language).trim(),
            isNotEmpty,
            reason: 'пустой перевод на ${language.name}',
          );
        }
      }
    });

    test('русский и английский тексты действительно разные', () {
      // Числовые задания вроде «2 + 3» на всех языках выглядят одинаково,
      // поэтому сверяем только те, где есть буквы.
      final letters = RegExp(r'[A-Za-zА-Яа-я]');
      for (final task in _allTasks()) {
        final ru = task.question(BearLanguage.ru);
        final en = task.question(BearLanguage.en);
        if (!letters.hasMatch(ru)) continue;
        expect(ru, isNot(en), reason: 'не переведено: $ru');
      }
    });
  });

  // Проверка 05.12: в наборе были задания с двумя верными ответами —
  // «Кто больше?» с арбузом и автобусом, «Кто несёт яйца?» с крабом и акулой
  // среди «неверных», «Что светит днём?» с лампой и свечой. Ребёнок нажимал
  // верное и слышал «Не угадали». Знания здесь свои, не из генератора: тест
  // ловит и правку `learning_content.dart` руками.
  group('Нет второго верного ответа (КП 9.3)', () {
    test('«Кто больше?» — все неверные бесспорно меньше', () {
      final tasks = _tasksAsking('Кто больше?');
      expect(tasks, isNotEmpty);
      for (final task in tasks) {
        final right = task.options[task.correct];
        for (final wrong in _wrongOptions(task)) {
          expect(
            _clearlyBigger(right, wrong),
            isTrue,
            reason: 'Кто больше? $right или $wrong: ${task.options}',
          );
        }
      }
    });

    test('«Кто меньше?» — все неверные бесспорно больше', () {
      final tasks = _tasksAsking('Кто меньше?');
      expect(tasks, isNotEmpty);
      for (final task in tasks) {
        final right = task.options[task.correct];
        for (final wrong in _wrongOptions(task)) {
          expect(
            _clearlyBigger(wrong, right),
            isTrue,
            reason: 'Кто меньше? $right или $wrong: ${task.options}',
          );
        }
      }
    });

    final kinds = <String, Set<String>>{
      'Кто несёт яйца?': _layEggs,
      'Кто даёт молоко?': _giveMilk,
      'Что светит днём?': _shineByDay,
      'Кто живёт рядом с домом?': _liveByHouse,
      'Что бывает зимой?': _alsoInWinter,
    };
    for (final MapEntry(key: question, value: alsoRight) in kinds.entries) {
      test('«$question» — среди неверных нет верных', () {
        final tasks = _tasksAsking(question);
        expect(tasks, isNotEmpty, reason: 'нет заданий «$question»');
        for (final task in tasks) {
          for (final wrong in _wrongOptions(task)) {
            expect(
              alsoRight.contains(_bare(wrong)),
              isFalse,
              reason: '$question $wrong тоже верно: ${task.options}',
            );
          }
        }
      });
    }
  });
}

Iterable<EduTask> _allTasks() =>
    eduContent.values.expand((levels) => levels).expand((tasks) => tasks);

/// Задания с этим вопросом (по русскому тексту, последняя строка: у
/// заданий на счёт над вопросом стоит ряд картинок).
List<EduTask> _tasksAsking(String question) => [
  for (final task in _allTasks())
    if (task.question(BearLanguage.ru).split('\n').last == question) task,
];

Iterable<String> _wrongOptions(EduTask task) => [
  for (var i = 0; i < task.options.length; i++)
    if (i != task.correct) task.options[i],
];

/// Эмодзи без селектора вида (U+FE0F): «☀️» и «☀» — одно и то же солнце.
String _bare(String emoji) => emoji.replaceAll('\uFE0F', '');

/// Каким предмет бывает на самом деле: от и до, в метрах. Бесспорно больше —
/// только если самый маленький первый больше самого большого второго (кит
/// бывает с автобус, дерево — ниже слона, камень — с медведя).
const _sizes = <String, (double, double)>{
  '🗻': (500, 9000),
  '🐳': (5, 30),
  '🌳': (5, 30),
  '🏠': (6, 20),
  '🚌': (10, 15),
  '🐘': (5, 7.5),
  '🐻': (1, 3),
  '🚪': (2, 2.5),
  '🚲': (1.5, 2),
  '🪨': (0.2, 2),
  '🍉': (0.25, 0.5),
  '🐟': (0.05, 0.5),
  '🍇': (0.1, 0.2),
  '🐭': (0.06, 0.12),
  '🌱': (0.03, 0.15),
  '🐝': (0.01, 0.02),
};

bool _clearlyBigger(String a, String b) {
  final sa = _sizes[_bare(a)], sb = _sizes[_bare(b)];
  // Новый предмет в заданиях на размер — сначала его размер сюда.
  expect(sa, isNotNull, reason: 'нет размера для $a');
  expect(sb, isNotNull, reason: 'нет размера для $b');
  return sa!.$1 > sb!.$2;
}

/// Набор эмодзи из строки через пробел, без селекторов вида.
Set<String> _emojiSet(String list) => {
  for (final e in list.split(' '))
    if (e.isNotEmpty) _bare(e),
};

/// Откладывают яйца: птицы, рыбы, осьминоги, раки и крабы, черепахи, змеи,
/// ящерицы, лягушки, насекомые, улитки.
final _layEggs = _emojiSet(
  '🐔 🐓 🐣 🐤 🐥 🦆 🐦 🦅 🦉 🐧 🦢 🦜 🦃 🕊 '
  '🐟 🐠 🐡 🦈 🐙 🦑 🦀 🦞 🦐 🐢 🐍 🦎 🐊 🐸 '
  '🐝 🦋 🐞 🐜 🦗 🐛 🐌 🕷',
);

/// Кормят детёнышей молоком: звери, в том числе дельфин и кит.
final _giveMilk = _emojiSet(
  '🐄 🐮 🐐 🐑 🐖 🐷 🐕 🐶 🐈 🐱 🐇 🐰 '
  '🐬 🐳 🐋 🦭 🐘 🐭 🐁 🐀 🐻 🐼 🐨 🐎 '
  '🐴 🦒 🦓 🐪 🐫 🦙 🐒 🦍 🐿 🦔 🦇 🐆 '
  '🐅 🐯 🦁 🦊 🐺 🦌 🐃 🐂 🦛 🦏',
);

/// Светят и днём: лампа, фонарик, свеча, огонь, фонарь, молния, салют.
final _shineByDay = _emojiSet('💡 🔦 🕯 🔥 🏮 🪔 ⚡ 🎆 🎇');

/// Тоже живут у дома: птицы (скворечник), бабочки, пчёлы, жуки, мыши.
final _liveByHouse = _emojiSet('🐦 🕊 🐔 🐓 🦆 🦋 🐝 🐞 🐜 🐛 🐌 🐭 🐁');

/// Бывает и зимой: солнце, луна, звёзды, облака.
final _alsoInWinter = _emojiSet('☀ 🌤 ⛅ ☁ 🌙 ⭐');
