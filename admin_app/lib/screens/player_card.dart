import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';

/// Карточка игрока — `admin_player` (миграция 0046). Только смотреть:
/// кнопок действий нет (заказчик 16.12 вопрос о кнопках пропустил).
class PlayerCardScreen extends StatefulWidget {
  const PlayerCardScreen(this.id, {super.key, this.title, this.now});
  final String id;
  final String? title;
  final DateTime? now;

  @override
  State<PlayerCardScreen> createState() => _PlayerCardScreenState();
}

class _PlayerCardScreenState extends State<PlayerCardScreen> {
  PlayerCard? _card;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_card == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final c = await AdminScope.of(context).data.player(widget.id);
      if (mounted) {
        setState(() {
          _card = c;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _card;
    return Scaffold(
      appBar: AppBar(title: Text(c?.petName ?? widget.title ?? 'Игрок')),
      body: c == null
          ? (_error != null ? StateView.error(_error, retry: _load) : const StateView.loading())
          : RefreshIndicator(onRefresh: _load, child: PlayerCardView(c, now: widget.now ?? DateTime.now())),
    );
  }
}

class PlayerCardView extends StatelessWidget {
  const PlayerCardView(this.c, {super.key, required this.now});
  final PlayerCard c;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final catalog = AdminScope.of(context).catalog;
    final p = c.player;
    final petDays = c.birthAt == null ? null : now.difference(c.birthAt!).inDays;
    final girl = c.skin == 'girl';
    final bought = c.bought;
    final paid = c.payments;
    final model = str(p['device_model']);
    final os = str(p['os_name']);
    final osVer = str(p['os_version']);
    final appVer = str(p['app_version']);
    final appBuild = str(p['app_build']);
    final place = [
      if (c.city != null) c.city!,
      if (c.countryCode != null) countryName(c.countryCode, c.countryEnglish),
    ].join(', ');

    return ListView(padding: const EdgeInsets.only(top: 6, bottom: 30), children: [
      // Шапка.
      Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 9),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: C.line),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BearAvatar(skin: c.skin, country: c.countryCode, size: 78),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.petName ?? 'Без имени', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(
                [if (c.email != null) c.email!, providerShort(c.provider)].join(' · '),
                style: const TextStyle(fontSize: 13.5, color: C.muted),
              ),
              const SizedBox(height: 7),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: c.id));
                  toast(context, 'ID скопирован');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(9)),
                  child: Row(children: [
                    Expanded(
                      child: Text('ID ${c.id}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'Menlo', fontSize: 11.5, color: Color(0xFFC9CAD2))),
                    ),
                    const Icon(Icons.copy_rounded, size: 14, color: C.muted),
                  ]),
                ),
              ),
              const SizedBox(height: 7),
              Wrap(spacing: 5, runSpacing: 5, children: [
                if (c.online)
                  const Tag('● в игре сейчас', tone: TagTone.green)
                else
                  Tag('был ${dateTime(c.onlineAt ?? c.lastSeenAt, now: now)}'),
                Tag('с ${dayMonth(c.createdAt)}'),
              ]),
            ]),
          ),
        ]),
      ),
      TileRow([
        NumTile(petDays == null ? '—' : '$petDays дн', 'мишке'),
        NumTile('${c.boughtCount}', plural(c.boughtCount, 'покупка', 'покупки', 'покупки')),
        NumTile(c.appSeconds == 0 ? '—' : '${(c.appSeconds / 3600).floor()} ч', 'в игре'),
        NumTile('${c.coins}', 'монет', highlight: true, badge: '🪙'),
      ]),
      const SizedBox(height: 4),
      Section('Мишка', [
        IconLine(girl ? '👧' : '👦', girl ? 'Девочка' : 'Мальчик · голубой капюшон'),
        IconLine(
          stageIcon(c.stage),
          stageName(c.stage, skin: c.skin),
          sub: 'стадия ${stageNumber(c.stage)} из 5 · с ${dateTime(c.stageSince, now: now)}',
        ),
        IconLine(
          '😊',
          'Характер: ${traitName(str(c.pet['trait']))}',
          sub: 'знак ${zodiacName(str(c.pet['zodiac']))} · родился ${dateTime(c.birthAt, now: now)}',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            StatRing('Еда', c.stat('food'), C.food),
            StatRing('Гигиена', c.stat('hygiene'), C.hygiene),
            StatRing('Сон', c.stat('sleep'), C.sleep),
            StatRing('Игра', c.stat('play'), C.play),
          ]),
        ),
      ]),
      Section('Покупки', [
        if (bought.isEmpty && paid.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Пока ничего не покупал', style: TextStyle(color: C.muted)),
          ),
        for (final i in bought.take(12))
          IconLine(
            '🛍',
            catalog.titleOf('${i['item_id']}'),
            sub: dateTime(parseTime(i['at']), now: now),
            trailing: Text(
              i['source'] == 'money' ? 'за деньги' : '${toInt(i['price'])} 🪙',
              style: const TextStyle(color: C.honey, fontWeight: FontWeight.w600),
            ),
          ),
        if (bought.length > 12)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('и ещё ${bought.length - 12}', style: const TextStyle(color: C.muted)),
          ),
        for (final m in paid)
          IconLine(
            '💳',
            str(m['item_id']) != null ? catalog.titleOf('${m['item_id']}') : '${m['product']}',
            sub: '${m['platform'] == 'apple' ? 'App Store' : m['platform']} · ${dateTime(parseTime(m['at']), now: now)}',
            trailing: Tag(
              m['status'] == 'verified' ? 'оплачено' : '${m['status']}',
              tone: m['status'] == 'verified' ? TagTone.green : TagTone.plain,
            ),
          ),
        if (paid.isEmpty && bought.isNotEmpty)
          const IconLine('💳', 'За деньги', sub: 'покупок нет'),
      ]),
      Section('Устройство и вход', [
        IconLine('📱', model == null && os == null ? '—' : [?model, if (os != null) '${osName(os)}${osVer != null ? ' $osVer' : ''}'].join(' · ')),
        IconLine('🧸', appVer == null ? 'TeddyTales —' : 'TeddyTales $appVer${appBuild != null ? ' ($appBuild)' : ''}'),
        IconLine(
          '🔑',
          c.provider == 'guest' ? 'Гость, без входа' : providerName(c.provider).replaceFirst('вход', 'Вход'),
          sub: c.email == null ? null : (c.emailConfirmed ? 'почта подтверждена' : 'почта не подтверждена'),
        ),
        IconLine(
          '🔔',
          'Уведомления',
          trailing: c.push.isEmpty
              ? const Tag('нет', size: 12.5)
              : const Tag('можно', tone: TagTone.green, size: 12.5),
        ),
        IconLine('🌐', 'Язык приложения: ${languageName(c.locale)}'),
        IconLine('📍', place.isEmpty ? '—' : place, sub: utcOffset(c.tzOffset as num?)),
      ]),
      Section('Активность', [
        KeyValue('Первый вход', dateTime(c.createdAt, now: now)),
        KeyValue('Последний вход', dateTime(c.onlineAt ?? c.lastSeenAt, now: now)),
        KeyValue('Дней в игре', c.days == 0 ? '—' : '${c.days}'),
        KeyValue(
          'В приложении',
          c.appSeconds == 0
              ? '—'
              : '${duration(c.appSeconds)}${c.sessions > 0 ? ' · ≈${duration(c.appSeconds / c.sessions)} за заход' : ''}',
        ),
        KeyValue('Задания дня', c.tasksTotal == 0 ? '—' : '${c.tasksDone} из ${c.tasksTotal}'),
        KeyValue('Обучение', c.eduLevels == 0 ? '—' : 'уровней пройдено: ${c.eduLevels}'),
      ]),
      Section('Откуда пришёл', [
        KeyValue('Источник', c.invitedBy != null ? 'по приглашению друга ›' : 'сам',
            vColor: c.invitedBy != null ? C.blue : null,
            onTap: c.invitedBy == null
                ? null
                : () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => PlayerCardScreen(c.invitedBy!))),
        ),
        KeyValue('Пригласил друзей', '${c.invited}'),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            const Expanded(child: Text('Ошибки за 7 дней', style: TextStyle(fontSize: 14, color: C.muted))),
            Tag('${c.errors7}', tone: c.errors7 == 0 ? TagTone.green : TagTone.red, size: 12.5),
          ]),
        ),
      ]),
    ]);
  }
}
