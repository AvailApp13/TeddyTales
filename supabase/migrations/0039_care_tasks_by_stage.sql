-- Уход и задания дня по итогам пользовательского теста 06.12
-- (docs/ux-test-2026-12-06.md, решения заказчика 06.12).
--
-- Выполнено 06.12 через execute_sql на сервере biqjakknougolmnaqyae —
-- ровно эти операторы, по порядку. Ничего не удаляется: уже выданные
-- задания игроков остаются как есть, правильным становится следующий
-- выпуск заданий (новый день игрока). Совместимо со сборкой TestFlight
-- (ветка claude/greeting-5sa20d): новые поля ответа она пропускает,
-- старые не менялись.
--
-- U-02 (девочка на стадиях 1–2 с кнопками «ребёнка»): проверено, что
-- сервер ест, готовит и купает на любой стадии — в feed_dish,
-- complete_recipe и record_care проверки стадии нет, check_hungry
-- выключен (food_rules.refuse_at = 0). Менять нечего.
--
-- 1. Настройка заданий (daily_tasks_meta): два новых поля.
--
--    off — какие задания не выдавать никому. U-03: «Поиграй с мишкой»
--    выполнить нельзя, пока в игре нет действия «поиграть», — убрано из
--    выдачи. Число раз и награда остаются в daily_tasks_target и
--    daily_tasks_reward. ВЕРНУТЬ вместе с «Поиграть»:
--      update public.game_config
--      set value = value || '{"off": []}'::jsonb
--      where key = 'daily_tasks_meta';
--
--    skip — какие задания не выдавать герою на стадии (U-04: задания
--    только выполнимые на этой стадии). Мальчик-новорождённый (стадия 1):
--    на кухне только «Бутылочка», в ванной только «Подгузник» — нет
--    «Приготовь блюдо», «Накорми готовым блюдом», «Искупай мишку».
--    Мальчик стадии 2: блюда и готовка есть, купания пока нет
--    («искупаем, когда подрастёт») — нет «Искупай мишку». Девочка: своего
--    малыша у неё пока нет, на стадиях 1–2 у неё кнопки «ребёнка» (U-02) —
--    и задания «ребёнка», ничего не пропускается. Когда появится малыш
--    девочки, ей добавляется своё "girl": {...}.
--    Админка (admin/index.html) правит только числа — эти поля при её
--    сохранении остаются как есть.
update public.game_config
set value = value || '{"off": ["play"], "skip": {"boy": {"newborn": ["cook", "feed", "wash"], "crawling": ["wash"]}}}'::jsonb
where key = 'daily_tasks_meta';

-- 2. Выдача заданий дня: без off и без skip героя на его стадии. Стадию
--    сервер к этому моменту уже обновил (pet_snapshot сначала зовёт
--    advance_growth, потом daily_outlook → ensure_tasks).
create or replace function public.ensure_tasks(p_player uuid)
 returns date
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_day date := public.player_now(p_player)::date;
  v_meta jsonb := coalesce(public.cfg('daily_tasks_meta'), '{}'::jsonb);
  v_off jsonb := coalesce(v_meta -> 'off', '[]'::jsonb);
  v_skip jsonb := '[]'::jsonb;
  v_skin text;
  v_stage text;
begin
  if not exists (select 1 from public.player_tasks
                 where player_id = p_player and day = v_day) then
    -- Задания по стадии (U-04): чего этому герою на этой стадии не сделать.
    select p.skin::text, p.stage::text into v_skin, v_stage
    from public.pets p
    where p.player_id = p_player
    order by p.created_at
    limit 1;
    if v_skin is not null and v_stage is not null then
      v_skip := coalesce(v_meta -> 'skip' -> v_skin -> v_stage, '[]'::jsonb);
    end if;

    insert into public.player_tasks (player_id, day, task, target)
    select p_player, v_day, t.key, greatest(1, (t.value)::text::integer)
    from jsonb_each(coalesce(public.cfg('daily_tasks_target'), '{}'::jsonb)) t
    where jsonb_typeof(t.value) = 'number'
      -- U-03: «Поиграй» и другие выключенные — никому
      and not (v_off ? t.key)
      -- U-04: только выполнимые на стадии героя
      and not (v_skip ? t.key)
    order by md5(p_player::text || v_day::text || t.key)
    limit public.cfg_num('daily_tasks_meta', 'per_day', 3)::integer
    on conflict do nothing;
  end if;
  return v_day;
end;
$function$;

-- 3. Бутылочка новорождённого — это уход «покормить» (record_care 'feed',
--    другого пути у feed в приложении нет: блюда и рецепты идут через
--    feed_dish и complete_recipe). U-04: бутылочка вовремя (завтрак, обед,
--    ужин) засчитывается за «Покорми вовремя» — тем же бонусом
--    распорядка, что блюдо (rhythm_bonus 'meal': монеты meal_bonus_coins,
--    любовь meal_bonus_love, шаг задания meal_on_time через книгу монет).
create or replace function public.record_care(p_pet_id uuid, p_action care_action)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_player uuid := public.pet_owner(p_pet_id);
  gain jsonb := public.cfg('care_gain');
  rewards jsonb := public.cfg('care_rewards');
  bonus real := 0;
  coins integer := 0;
  v_paid integer;
begin
  bonus := coalesce((gain ->> p_action::text)::real, 0);
  coins := coalesce((rewards ->> p_action::text)::integer, 0);

  perform public.settle_stats(p_pet_id,
    p_food    => case when p_action = 'feed'  then bonus else 0 end,
    p_hygiene => case when p_action = 'wash'  then bonus
                      when p_action = 'play'
                        then -public.cfg_num('hygiene_events', 'play', 0)::real
                      else 0 end,
    p_sleep   => case when p_action = 'sleep' then bonus else 0 end,
    p_play    => case when p_action = 'play'  then bonus else 0 end,
    p_love    => case when p_action = 'pet'   then bonus else 0 end);

  if p_action = 'sleep' then
    update public.pets set asleep_since = now() where id = p_pet_id;
    perform public.rhythm_bonus(p_pet_id, 'sleep');
  elsif p_action <> 'pet' then
    update public.pets set asleep_since = null where id = p_pet_id;
  end if;

  -- Бутылочка вовремя — «Покорми вовремя» (U-04, решение заказчика 06.12).
  if p_action = 'feed' then
    perform public.rhythm_bonus(p_pet_id, 'meal');
  end if;

  insert into public.care_events (pet_id, action) values (p_pet_id, p_action);

  -- Потолок за день (КП 11.1): сколько уже заплачено за уход сегодня.
  if coins > 0 then
    select coalesce(sum(amount), 0) into v_paid
    from public.coin_ledger
    where player_id = v_player and reason like 'care:%'
      and happened_at >= public.player_day_start(v_player);
    coins := least(coins, greatest(0,
      public.cfg_num('care_cap', 'coins_per_day', 1000000)::integer - v_paid));
  end if;

  if coins > 0 then
    perform public.wallet_change(v_player, coins, 'care:' || p_action::text);
  end if;

  return public.pet_snapshot(p_pet_id);
end;
$function$;

-- 4. Задания и подарок дня — плюс бонусы «вовремя», уже начисленные
--    сегодня (rhythm: [{"window": "breakfast", "coins": 5}, …]). По их
--    появлению приложение показывает плашку «Завтрак вовремя +5» (U-57:
--    монеты за завтрак приходили молча). Сборка TestFlight поле пропускает.
create or replace function public.daily_outlook(p_player uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_day date := public.ensure_tasks(p_player);
  v_week_start date := date_trunc('week', v_day)::date;
begin
  return jsonb_build_object(
    'day', v_day,
    'gift', jsonb_build_object(
      'available', not exists (select 1 from public.players
                               where id = p_player and gift_date = v_day),
      'next_day', public.next_gift_day(p_player),
      'claimed_day', (select gift_day from public.players where id = p_player),
      'last', (select gift_last from public.players where id = p_player),
      'rewards', (select jsonb_agg(public.cfg_num('daily_gift', 'day' || n, 0)
                                   order by n)
                  from generate_series(1, 7) n),
      'can_restore', public.gift_restorable(p_player),
      'restore_price', public.cfg_num('daily_gift', 'restore_price', 0)
    ),
    'tasks', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', t.task, 'target', t.target, 'progress', t.progress,
               'done', t.done_at is not null,
               'reward', public.cfg_num('daily_tasks_reward', t.task, 0))
             order by t.task)
      from public.player_tasks t
      where t.player_id = p_player and t.day = v_day), '[]'::jsonb),
    'weekly', jsonb_build_object(
      'days_done', (
        select count(distinct d.day) from public.player_tasks d
        where d.player_id = p_player
          and d.day between v_week_start and v_week_start + 6
          and not exists (select 1 from public.player_tasks x
                          where x.player_id = d.player_id and x.day = d.day
                            and x.done_at is null)),
      'target', public.cfg_num('daily_tasks_meta', 'weekly_days', 5),
      'reward', public.cfg_num('daily_tasks_meta', 'weekly_reward', 0),
      'claimed', exists (select 1 from public.coin_ledger
                         where player_id = p_player
                           and reason = 'weekly:' || v_week_start)),
    -- U-57: бонусы «вовремя» этого дня игрока (причина в книге монет —
    -- rhythm:<окно>:<день>)
    'rhythm', coalesce((
      select jsonb_agg(jsonb_build_object(
               'window', split_part(l.reason, ':', 2),
               'coins', l.amount)
             order by l.happened_at)
      from public.coin_ledger l
      where l.player_id = p_player
        and l.happened_at >= public.player_day_start(p_player) - interval '1 day'
        and l.reason like 'rhythm:%'
        and split_part(l.reason, ':', 3) = v_day::text), '[]'::jsonb)
  );
end;
$function$;
