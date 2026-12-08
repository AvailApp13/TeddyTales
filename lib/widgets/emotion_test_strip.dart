import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import '../game/baby_look.dart';
import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import 'growth_scene.dart';
import 'top_toast.dart';

/// ⚠ ПРОВЕРОЧНАЯ ЛЕНТА ЭМОЦИЙ — снять перед публикацией.
///
/// Заказчик 30.09: внизу под мишкой все 33 эмоции по порядку, с номерами и
/// подписями, лента листается влево-вправо — для заказчицы, чтобы
/// отработать и поправить каждую. Плитка: номер крупно сверху, подпись
/// снизу. Нажали — мишка играет эту эмоцию, плитка подсвечена. Над лентой —
/// какая группа сейчас на экране. Номера прежние (как в прежней
/// проверочной панели), по ним удобно писать правки.
class EmotionTestStrip extends StatefulWidget {
  const EmotionTestStrip({
    super.key,
    required this.cue,
    this.skin = BearSkin.boy,
    this.serverStage = BearStage.growing,
    this.growth,
    this.onGrow,
  });

  final BearFaceCue cue;

  /// ⚠ Макет анимации роста (ТЗ 5.6, план 05.12): третья плитка ленты —
  /// «Подрос», без номера, сразу за плиткой стадии. Тап — [onGrow]:
  /// следующий переход по кругу 1→2, 2→3, 3→4, 4→5 у героя на экране, на
  /// сервер ничего не уходит. Подпись — какой переход сыграет
  /// ([GrowthDirector.nextTest]). Нет [growth] — плитки нет. Снять вместе с
  /// лентой перед публикацией.
  final GrowthDirector? growth;
  final VoidCallback? onGrow;

  /// Настоящий герой (КП 2.4). Первая плитка ленты — «Мальчик /
  /// Девочка»: проверить второго героя (заказчик 14.10), до перезапуска
  /// ([BearFaceCue.hero]). Плитка «Мимика v2 / Прежняя» убрана: новое лицо
  /// утверждено заказчиком 01.12; номера эмоций 1–49 прежние.
  final BearSkin skin;

  /// Настоящая стадия (с сервера). Вторая плитка ленты — «Новорождённый →
  /// Малыш → Первые шаги → Подрастающий → Взрослый» (заказчик 01.12, показ
  /// Ирине; с 08.12 — все пять стадий мальчика, «ребёнок» растёт по
  /// стадиям): выбранная стадия во всех комнатах до перезапуска
  /// ([BearFaceCue.stage]), без номера — номера эмоций 1–49 прежние.
  final BearStage serverStage;

  /// Размер плитки и зазор между плитками, пт.
  static const double tileWidth = 84;
  static const double tileHeight = 64;
  static const double gap = 8;

  /// Полная высота ленты с подписью группы.
  static const double height = tileHeight + 22;

  @override
  State<EmotionTestStrip> createState() => _EmotionTestStripState();
}

/// Группы ленты: с какого номера начинается, название, цвет номера.
const List<(int, String, Color)> _groups = [
  (1, 'Эмоции 1–13', Color(0xFF6FA173)),
  (14, 'Покой с настроением 14–19', Color(0xFF6E8FC2)),
  (20, 'Разнообразие покоя 20–25', Color(0xFFC08A3E)),
  (26, 'Характер 26–31', Color(0xFFB0698B)),
  (32, 'Реакции характера 32–33', Color(0xFF8A6FB8)),
  (34, 'Мимика v2: новые эмоции 34–45', Color(0xFFD27A95)),
  // поднятые лапки (`docs/paws/plan.md`, Р6): клипы — у мальчика с новым
  // лицом; ⚠ лапки девочки — в работе, у неё плитки ничего не делают.
  // Плитка 50 «Ура (лапки с локтями)» — локоть-веер (замечание 02.12)
  (46, 'Лапки 46–50', Color(0xFF4E9A96)),
];

(int, String, Color) _groupOf(int number) =>
    _groups.lastWhere((g) => number >= g.$1);

class _EmotionTestStripState extends State<EmotionTestStrip> {
  final ScrollController _scroll = ScrollController();
  int _first = 1;

  @override
  void initState() {
    super.initState();
    widget.cue.addListener(_changed);
    widget.cue.hero.addListener(_changed);
    widget.cue.stage.addListener(_changed);
    widget.growth?.revision.addListener(_changed);
    _scroll.addListener(_scrolled);
  }

  @override
  void didUpdateWidget(EmotionTestStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue != widget.cue) {
      oldWidget.cue.removeListener(_changed);
      widget.cue.addListener(_changed);
      oldWidget.cue.hero.removeListener(_changed);
      widget.cue.hero.addListener(_changed);
      oldWidget.cue.stage.removeListener(_changed);
      widget.cue.stage.addListener(_changed);
    }
    if (oldWidget.growth != widget.growth) {
      oldWidget.growth?.revision.removeListener(_changed);
      widget.growth?.revision.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.cue.removeListener(_changed);
    widget.cue.hero.removeListener(_changed);
    widget.cue.stage.removeListener(_changed);
    widget.growth?.revision.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// Сколько плиток без номера перед плиткой 1: герой, стадия и — с
  /// макетом роста — «Подрос».
  int get _lead => widget.growth == null ? 2 : 3;

  /// Подпись группы — по первой плитке, которая видна слева больше чем
  /// наполовину; долистали до конца — последняя группа (иначе «Реакции
  /// 32–33» не показались бы никогда). Перед плиткой 1 — плитки без
  /// номера ([_lead]: герой, стадия, «Подрос»).
  void _scrolled() {
    const step = EmotionTestStrip.tileWidth + EmotionTestStrip.gap;
    final atEnd =
        _scroll.position.maxScrollExtent > 0 &&
        _scroll.offset >= _scroll.position.maxScrollExtent - step * 0.5;
    final first = atEnd
        ? BearFace.values.length
        : ((_scroll.offset + step * 0.5) / step).floor() - _lead + 1;
    final clamped = first.clamp(1, BearFace.values.length);
    if (clamped != _first) setState(() => _first = clamped);
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF4A3528);
    final current = widget.cue.face;
    final group = _groupOf(_first);
    return SizedBox(
      key: const ValueKey('emotion-test-strip'),
      height: EmotionTestStrip.height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [...previous, ?current],
                    ),
                    child: Text(
                      group.$2,
                      key: ValueKey(group.$1),
                      style: TextStyle(
                        color: group.$3,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        shadows: const [
                          Shadow(color: Color(0x99FFFFFF), blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                ),
                Text(
                  'листайте влево-вправо',
                  style: TextStyle(
                    color: ink.withValues(alpha: 0.7),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    shadows: const [
                      Shadow(color: Color(0x99FFFFFF), blurRadius: 4),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            // Края ленты тают — видно, что она продолжается.
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                colors: [
                  Colors.transparent,
                  Colors.black,
                  Colors.black,
                  Colors.transparent,
                ],
                stops: [0, 0.035, 0.9, 1],
              ).createShader(rect),
              // листается и пальцем, и мышью (песочница в браузере)
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                  },
                ),
                child: ListView.separated(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  // справа запас: последняя плитка выходит из-под затухания
                  padding: const EdgeInsets.only(left: 16, right: 56),
                  itemCount: BearFace.values.length + _lead,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: EmotionTestStrip.gap),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      final hero = widget.cue.heroOr(widget.skin);
                      return _HeroTile(
                        hero: hero,
                        onTap: () =>
                            widget.cue.hero.value = hero == BearSkin.girl
                            ? BearSkin.boy
                            : BearSkin.girl,
                      );
                    }
                    if (index == 1) return _stageTile(context);
                    if (index == 2 && widget.growth != null) {
                      return _GrowTile(
                        next: widget.growth!.nextTest.toString(),
                        girl: widget.cue.heroOr(widget.skin) == BearSkin.girl,
                        busy: widget.growth!.busy,
                        onTap: widget.onGrow,
                      );
                    }
                    // номер плитки — по [BearFace], не по месту в ленте:
                    // по номерам пишут правки
                    final i = index - _lead;
                    final face = BearFace.values[i];
                    return _EmotionTile(
                      number: i + 1,
                      face: face,
                      hero: widget.cue.heroOr(widget.skin),
                      color: _groupOf(i + 1).$3,
                      selected: face == current,
                      onTap: () => widget.cue.show(face),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension on _EmotionTestStripState {
  /// Вторая плитка: какая стадия мальчика на экране — новорождённый, малыш,
  /// «Первые шаги», «Подрастающий» или «Взрослый» (заказчик 08.12: рост
  /// «ребёнка» по стадиям); тап — следующая по кругу, на сервер не уходит.
  /// У девочки малыша нет (⚠ ждёт набора девочки): плитка ничего не
  /// меняет, вверху — уведомление.
  Widget _stageTile(BuildContext context) {
    final hero = widget.cue.heroOr(widget.skin);
    final shown = tileStage(
      server: widget.serverStage,
      picked: widget.cue.stage.value,
    );
    final girl = hero == BearSkin.girl;
    return _StageTile(
      shown: shown,
      girl: girl,
      onTap: () {
        if (girl) {
          showTopToast(context, kGirlBabyToast);
          return;
        }
        widget.cue.stage.value = nextPickedStage(shown);
      },
    );
  }
}

/// Строки плитки стадии на языке приложения (ru / en / zh; китайские — на
/// вычитку, `docs/zh-proofread/mainscreen.md`). Без делегатов локализации
/// (лента в тестах) — русские.
AppLocalizations _stageTileStrings(BuildContext context) =>
    Localizations.of<AppLocalizations>(context, AppLocalizations) ??
    lookupAppLocalizations(const Locale('ru'));

/// Подпись плитки стадии мальчика: кто сейчас на экране. Стадии 1, 3–5 —
/// те же названия, что в профиле; стадия 2 — коротко «Малыш».
@visibleForTesting
String stageTileTitle(AppLocalizations l, BearStage stage) => switch (stage) {
  BearStage.newborn => l.stageNewborn,
  BearStage.crawling => l.testStageTileBaby,
  BearStage.firstSteps => l.stageFirstSteps,
  BearStage.growing => l.stageGrowing,
  BearStage.adult => l.stageAdult,
};

/// Нижняя подпись плитки стадии: кого покажет тап («показать …»).
@visibleForTesting
String stageTileNext(AppLocalizations l, BearStage stage) => switch (stage) {
  BearStage.newborn => l.testStageTileShowNewborn,
  BearStage.crawling => l.testStageTileShowBaby,
  BearStage.firstSteps => l.testStageTileShowFirstSteps,
  BearStage.growing => l.testStageTileShowGrowing,
  BearStage.adult => l.testStageTileShowAdult,
};

/// Плитка стадии: сверху крупно — кто на экране, снизу — кого покажет тап.
/// У девочки — «Ребёнок» и «малыш — позже»: её малыша и стадий роста на
/// экране пока нет (⚠ ждёт её образцов и её таблицы роста).
class _StageTile extends StatelessWidget {
  const _StageTile({
    required this.shown,
    required this.girl,
    required this.onTap,
  });

  /// Стадия мальчика на экране ([tileStage]).
  final BearStage shown;
  final bool girl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF4A3528);
    const color = Color(0xFFB98A4A);
    final l = _stageTileStrings(context);
    // сверху — кто на экране, снизу — кого покажет тап
    final title = girl ? l.testStageTileChild : stageTileTitle(l, shown);
    final hint = girl
        ? l.testStageTileGirlLater
        : stageTileNext(l, nextPickedStage(shown));
    return GestureDetector(
      key: const ValueKey('emotion-test-stage'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: EmotionTestStrip.tileWidth,
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: color.withValues(alpha: girl ? 0.4 : 1),
            width: 1.5,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        // крупный шрифт не выталкивает подпись за плитку
        child: FittedBox(
          fit: BoxFit.scaleDown,
          // Колонка — во всю внутреннюю ширину плитки (поля 4 + 4, рамка
          // 1,5 + 1,5): длинный заголовок «Новорождённый» и длинная
          // подпись «показать новорождённого» ужимаются каждый сам по себе
          // (прежде ужималась вся плитка, и подпись «показать малыша» под
          // длинным заголовком выходила на телефоне в 5 pt — проверка
          // 01.12).
          child: SizedBox(
            width: EmotionTestStrip.tileWidth - 11,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: const TextStyle(
                      color: color,
                      fontSize: 13.5,
                      height: 1.1,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: ink.withValues(alpha: 0.75),
                      fontSize: 10.5,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Третья плитка (макет анимации роста, 05.12): «Подрос» и какой переход
/// сыграет тап — «стадия 1 → 2» … «стадия 4 → 5», по кругу.
class _GrowTile extends StatelessWidget {
  const _GrowTile({
    required this.next,
    required this.girl,
    required this.busy,
    required this.onTap,
  });

  /// Переход, который сыграет тап, — «1→2».
  final String next;
  final bool girl;

  /// Сцена уже идёт — тап её пропускает (как любое касание), новой нет.
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF4A3528);
    const color = Color(0xFFD9A23A);
    return GestureDetector(
      key: const ValueKey('emotion-test-grow'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: EmotionTestStrip.tileWidth,
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
        decoration: BoxDecoration(
          color: busy ? color : AppColors.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        // крупный шрифт не выталкивает подпись за плитку
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                girl ? 'Подросла' : 'Подрос',
                style: TextStyle(
                  color: busy ? Colors.white : color,
                  fontSize: 13.5,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'стадия\n${next.replaceAll('→', ' → ')}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: busy ? Colors.white : ink.withValues(alpha: 0.75),
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Первая плитка ленты: кто на экране — мальчик или девочка; тап меняет
/// героя (проверка второго героя, заказчик 14.10).
class _HeroTile extends StatelessWidget {
  const _HeroTile({required this.hero, required this.onTap});

  final BearSkin hero;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF4A3528);
    final girl = hero == BearSkin.girl;
    final color = girl ? const Color(0xFFD27A95) : const Color(0xFF5E8DC4);
    return GestureDetector(
      key: const ValueKey('emotion-test-hero'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: EmotionTestStrip.tileWidth,
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        // крупный шрифт не выталкивает подпись за плитку
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                girl ? 'Девочка' : 'Мальчик',
                style: TextStyle(
                  color: color,
                  fontSize: 13.5,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                girl ? 'показать\nмальчика' : 'показать\nдевочку',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ink.withValues(alpha: 0.75),
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmotionTile extends StatelessWidget {
  const _EmotionTile({
    required this.number,
    required this.face,
    required this.hero,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final int number;
  final BearFace face;

  /// Кто на экране: у девочки подписи в женском роде.
  final BearSkin hero;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF4A3528);
    // «Покой: радость» — «Покой:» на первой строке, настроение на второй;
    // длинные слова — с переносом, иначе в плитке они слишком мелкие;
    // у лапок — «Лапка / слева», «Развёртка / лапок»
    var label = face
        .labelFor(hero)
        .replaceFirst(': ', ':\n')
        .replaceFirst('Любознательн', 'Любо-\nзнательн')
        .replaceFirst('Самостоятельн', 'Само-\nстоятельн');
    if (face.paw) label = label.replaceFirst(' ', '\n');
    return GestureDetector(
      key: ValueKey('emotion-test-${face.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: EmotionTestStrip.tileWidth,
        padding: const EdgeInsets.fromLTRB(4, 5, 4, 5),
        decoration: BoxDecoration(
          color: selected ? color : AppColors.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.35),
            width: 1.5,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              '$number',
              style: TextStyle(
                color: selected ? Colors.white : color,
                fontSize: 21,
                height: 1.05,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      color: selected ? Colors.white : ink,
                      fontSize: 11.5,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
