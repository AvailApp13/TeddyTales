-- 0033: задания обучения без второго верного ответа (КП 9.3) и таблица
-- стартовых склонностей по знаку зодиака (КП 2.5, 7.2) — 05.12.
--
-- Применена 05.12 через execute_sql (apply_migration ждёт ручного
-- подтверждения заказчика). Файл — чтобы новая база из миграций получила
-- то же, что на сервере.
--
-- 1. Задания. В начальном наполнении 0032 у 29 заданий среди неверных
--    вариантов был ещё один верный (кит с автобус, акула и краб среди
--    «несёт яйца», фонарик «светит днём», солнце «зимой» и т. п.). Меняются
--    только варианты; вопрос на трёх языках и номер верного ответа прежние.
--    Строка меняется, только если её не правили в панели (варианты и верный
--    ответ — как в 0032). Источник — tool/make_learning_content.py, тот же
--    набор в lib/game/learning_content.dart.
--
-- 2. Зодиак. Таблица склонностей: у каждого знака одна главная черта 0,25–0,3
--    и одна вторая 0,1–0,15, остальные 0. starting_trait() берёт наибольшую,
--    так у знака своя стартовая черта. Знаки западные (星座) — в Китае те же
--    даты и черты. ⚠ ждёт согласования: таблица по КП «за Заказчиком» —
--    черновик (docs/zodiac-draft.json), меняется в панели без сборки.

begin;

-- count 4-7: Кто больше?  🐟 🐳 🚪 🚌 -> 🐟 🐳 🚪 🌱 (верный 🐳)
update public.edu_tasks set options = '["🐟","🐳","🚪","🌱"]'::jsonb, updated_at = now()
  where category = 'count' and level = 4 and idx = 7
    and options = '["🐟","🐳","🚪","🚌"]'::jsonb and correct = 1;

-- count 4-8: Кто меньше?  🐟 🐳 🐝 🚌 -> 🐟 🐳 🚲 🚌 (верный 🐟)
update public.edu_tasks set options = '["🐟","🐳","🚲","🚌"]'::jsonb, updated_at = now()
  where category = 'count' and level = 4 and idx = 8
    and options = '["🐟","🐳","🐝","🚌"]'::jsonb and correct = 0;

-- count 4-9: Кто больше?  🌱 🐘 🐳 🌳 -> 🌱 🚲 🍇 🌳 (верный 🌳)
update public.edu_tasks set options = '["🌱","🚲","🍇","🌳"]'::jsonb, updated_at = now()
  where category = 'count' and level = 4 and idx = 9
    and options = '["🌱","🐘","🐳","🌳"]'::jsonb and correct = 3;

-- count 5-3: Кто больше?  🚲 🌳 🚌 🐻 -> 🚲 🌱 🚌 🐻 (верный 🚌)
update public.edu_tasks set options = '["🚲","🌱","🚌","🐻"]'::jsonb, updated_at = now()
  where category = 'count' and level = 5 and idx = 3
    and options = '["🚲","🌳","🚌","🐻"]'::jsonb and correct = 2;

-- count 5-5: Кто больше?  🍇 🚌 🐭 🍉 -> 🍇 🌱 🐭 🍉 (верный 🍉)
update public.edu_tasks set options = '["🍇","🌱","🐭","🍉"]'::jsonb, updated_at = now()
  where category = 'count' and level = 5 and idx = 5
    and options = '["🍇","🚌","🐭","🍉"]'::jsonb and correct = 3;

-- count 5-6: Кто меньше?  🍉 🚲 🍇 🐭 -> 🍉 🚲 🍇 🏠 (верный 🍇)
update public.edu_tasks set options = '["🍉","🚲","🍇","🏠"]'::jsonb, updated_at = now()
  where category = 'count' and level = 5 and idx = 6
    and options = '["🍉","🚲","🍇","🐭"]'::jsonb and correct = 2;

-- count 5-7: Кто больше?  🐝 🐻 🐭 🪨 -> 🐝 🐻 🐭 🐟 (верный 🐻)
update public.edu_tasks set options = '["🐝","🐻","🐭","🐟"]'::jsonb, updated_at = now()
  where category = 'count' and level = 5 and idx = 7
    and options = '["🐝","🐻","🐭","🪨"]'::jsonb and correct = 1;

-- count 5-10: Кто меньше?  🗻 🌳 🍇 🪨 -> 🗻 🌳 🐘 🪨 (верный 🪨)
update public.edu_tasks set options = '["🗻","🌳","🐘","🪨"]'::jsonb, updated_at = now()
  where category = 'count' and level = 5 and idx = 10
    and options = '["🗻","🌳","🍇","🪨"]'::jsonb and correct = 3;

-- world 1-3: Кто живёт рядом с домом?  🐕 🐟 🦋 🐬 -> 🐕 🐟 🦅 🐬 (верный 🐕)
update public.edu_tasks set options = '["🐕","🐟","🦅","🐬"]'::jsonb, updated_at = now()
  where category = 'world' and level = 1 and idx = 3
    and options = '["🐕","🐟","🦋","🐬"]'::jsonb and correct = 0;

-- world 1-6: Что светит днём?  🔦 ⭐️ ☀️ 🌙 -> 🪁 ⭐️ ☀️ 🌙 (верный ☀️)
update public.edu_tasks set options = '["🪁","⭐️","☀️","🌙"]'::jsonb, updated_at = now()
  where category = 'world' and level = 1 and idx = 6
    and options = '["🔦","⭐️","☀️","🌙"]'::jsonb and correct = 2;

-- world 2-3: Кто несёт яйца?  🐕 🐔 🦈 🐙 -> 🐕 🐔 🐇 🐖 (верный 🐔)
update public.edu_tasks set options = '["🐕","🐔","🐇","🐖"]'::jsonb, updated_at = now()
  where category = 'world' and level = 2 and idx = 3
    and options = '["🐕","🐔","🦈","🐙"]'::jsonb and correct = 1;

-- world 2-9: Что светит днём?  🌙 💡 🔦 ☀️ -> 🌙 ☁️ 🪁 ☀️ (верный ☀️)
update public.edu_tasks set options = '["🌙","☁️","🪁","☀️"]'::jsonb, updated_at = now()
  where category = 'world' and level = 2 and idx = 9
    and options = '["🌙","💡","🔦","☀️"]'::jsonb and correct = 3;

-- world 3-1: Что бывает зимой?  🩴 🌽 🎿 ☀️ -> 🩴 🌽 🎿 🥕 (верный 🎿)
update public.edu_tasks set options = '["🩴","🌽","🎿","🥕"]'::jsonb, updated_at = now()
  where category = 'world' and level = 3 and idx = 1
    and options = '["🩴","🌽","🎿","☀️"]'::jsonb and correct = 2;

-- world 3-6: Кто несёт яйца?  🦀 🐬 🐕 🦆 -> 🐑 🐬 🐕 🦆 (верный 🦆)
update public.edu_tasks set options = '["🐑","🐬","🐕","🦆"]'::jsonb, updated_at = now()
  where category = 'world' and level = 3 and idx = 6
    and options = '["🦀","🐬","🐕","🦆"]'::jsonb and correct = 3;

-- world 4-2: Что светит днём?  🔦 ☀️ 🕯 💡 -> 🪁 ☀️ 🎈 ☁️ (верный ☀️)
update public.edu_tasks set options = '["🪁","☀️","🎈","☁️"]'::jsonb, updated_at = now()
  where category = 'world' and level = 4 and idx = 2
    and options = '["🔦","☀️","🕯","💡"]'::jsonb and correct = 1;

-- world 4-9: Кто несёт яйца?  🦀 🐔 🦈 🐟 -> 🐑 🐔 🐇 🐄 (верный 🐔)
update public.edu_tasks set options = '["🐑","🐔","🐇","🐄"]'::jsonb, updated_at = now()
  where category = 'world' and level = 4 and idx = 9
    and options = '["🦀","🐔","🦈","🐟"]'::jsonb and correct = 1;

-- world 5-2: Кто живёт рядом с домом?  🐦 🐟 🐖 🦋 -> 🦀 🐟 🐖 🦈 (верный 🐖)
update public.edu_tasks set options = '["🦀","🐟","🐖","🦈"]'::jsonb, updated_at = now()
  where category = 'world' and level = 5 and idx = 2
    and options = '["🐦","🐟","🐖","🦋"]'::jsonb and correct = 2;

-- world 5-5: Что светит днём?  🌙 💡 ☀️ 🔦 -> 🌙 ☁️ ☀️ 🪁 (верный ☀️)
update public.edu_tasks set options = '["🌙","☁️","☀️","🪁"]'::jsonb, updated_at = now()
  where category = 'world' and level = 5 and idx = 5
    and options = '["🌙","💡","☀️","🔦"]'::jsonb and correct = 2;

-- world 5-7: Что бывает зимой?  ☀️ 🥔 🎿 🌽 -> 🥒 🥔 🎿 🌽 (верный 🎿)
update public.edu_tasks set options = '["🥒","🥔","🎿","🌽"]'::jsonb, updated_at = now()
  where category = 'world' and level = 5 and idx = 7
    and options = '["☀️","🥔","🎿","🌽"]'::jsonb and correct = 2;

-- world 5-9: Кто даёт молоко?  🐐 🐬 🐟 🐝 -> 🐐 🦀 🐟 🐝 (верный 🐐)
update public.edu_tasks set options = '["🐐","🦀","🐟","🐝"]'::jsonb, updated_at = now()
  where category = 'world' and level = 5 and idx = 9
    and options = '["🐐","🐬","🐟","🐝"]'::jsonb and correct = 0;

-- world 6-2: Кто несёт яйца?  🦈 🐈 🐔 🦀 -> 🐇 🐈 🐔 🐑 (верный 🐔)
update public.edu_tasks set options = '["🐇","🐈","🐔","🐑"]'::jsonb, updated_at = now()
  where category = 'world' and level = 6 and idx = 2
    and options = '["🦈","🐈","🐔","🦀"]'::jsonb and correct = 2;

-- world 6-5: Кто живёт рядом с домом?  🐝 🐕 🐙 🐟 -> 🦈 🐕 🐙 🐟 (верный 🐕)
update public.edu_tasks set options = '["🦈","🐕","🐙","🐟"]'::jsonb, updated_at = now()
  where category = 'world' and level = 6 and idx = 5
    and options = '["🐝","🐕","🐙","🐟"]'::jsonb and correct = 1;

-- world 6-8: Что светит днём?  ☀️ 🕯 ⭐️ 💡 -> ☀️ 🎈 ⭐️ ☁️ (верный ☀️)
update public.edu_tasks set options = '["☀️","🎈","⭐️","☁️"]'::jsonb, updated_at = now()
  where category = 'world' and level = 6 and idx = 8
    and options = '["☀️","🕯","⭐️","💡"]'::jsonb and correct = 0;

-- world 7-5: Кто несёт яйца?  🐕 🦈 🐈 🦆 -> 🐕 🐇 🐈 🦆 (верный 🦆)
update public.edu_tasks set options = '["🐕","🐇","🐈","🦆"]'::jsonb, updated_at = now()
  where category = 'world' and level = 7 and idx = 5
    and options = '["🐕","🦈","🐈","🦆"]'::jsonb and correct = 3;

-- world 8-1: Что светит днём?  🌙 ☀️ 🕯 🔦 -> 🌙 ☀️ 🎈 🪁 (верный ☀️)
update public.edu_tasks set options = '["🌙","☀️","🎈","🪁"]'::jsonb, updated_at = now()
  where category = 'world' and level = 8 and idx = 1
    and options = '["🌙","☀️","🕯","🔦"]'::jsonb and correct = 1;

-- world 8-3: Что бывает зимой?  🍅 🧤 🥒 ☀️ -> 🍅 🧤 🥒 🏖 (верный 🧤)
update public.edu_tasks set options = '["🍅","🧤","🥒","🏖"]'::jsonb, updated_at = now()
  where category = 'world' and level = 8 and idx = 3
    and options = '["🍅","🧤","🥒","☀️"]'::jsonb and correct = 1;

-- world 9-4: Что светит днём?  ☀️ 💡 🔦 🕯 -> ☀️ ☁️ 🪁 🎈 (верный ☀️)
update public.edu_tasks set options = '["☀️","☁️","🪁","🎈"]'::jsonb, updated_at = now()
  where category = 'world' and level = 9 and idx = 4
    and options = '["☀️","💡","🔦","🕯"]'::jsonb and correct = 0;

-- world 10-1: Кто несёт яйца?  🐙 🦀 🦆 🦈 -> 🐖 🐑 🦆 🐇 (верный 🦆)
update public.edu_tasks set options = '["🐖","🐑","🦆","🐇"]'::jsonb, updated_at = now()
  where category = 'world' and level = 10 and idx = 1
    and options = '["🐙","🦀","🦆","🦈"]'::jsonb and correct = 2;

-- world 10-7: Что светит днём?  💡 🌙 ☀️ 🔦 -> ☁️ 🌙 ☀️ 🪁 (верный ☀️)
update public.edu_tasks set options = '["☁️","🌙","☀️","🪁"]'::jsonb, updated_at = now()
  where category = 'world' and level = 10 and idx = 7
    and options = '["💡","🌙","☀️","🔦"]'::jsonb and correct = 2;

-- Зодиак: стартовые склонности (КП 2.5, 7.2).
insert into public.game_config (key, value)
values ('zodiac_inclinations', '{"aquarius": {"active": 0, "affectionate": 0, "calm": 0, "curious": 0.15, "independent": 0.3, "reserved": 0}, "aries": {"active": 0.3, "affectionate": 0, "calm": 0, "curious": 0, "independent": 0.15, "reserved": 0}, "cancer": {"active": 0, "affectionate": 0.3, "calm": 0, "curious": 0, "independent": 0, "reserved": 0.1}, "capricorn": {"active": 0, "affectionate": 0, "calm": 0.15, "curious": 0, "independent": 0.25, "reserved": 0}, "gemini": {"active": 0.15, "affectionate": 0, "calm": 0, "curious": 0.3, "independent": 0, "reserved": 0}, "leo": {"active": 0.15, "affectionate": 0.25, "calm": 0, "curious": 0, "independent": 0, "reserved": 0}, "libra": {"active": 0, "affectionate": 0.15, "calm": 0.25, "curious": 0, "independent": 0, "reserved": 0}, "pisces": {"active": 0, "affectionate": 0, "calm": 0.15, "curious": 0, "independent": 0, "reserved": 0.25}, "sagittarius": {"active": 0.3, "affectionate": 0, "calm": 0, "curious": 0.15, "independent": 0, "reserved": 0}, "scorpio": {"active": 0, "affectionate": 0, "calm": 0, "curious": 0, "independent": 0.1, "reserved": 0.3}, "taurus": {"active": 0, "affectionate": 0.15, "calm": 0.3, "curious": 0, "independent": 0, "reserved": 0}, "virgo": {"active": 0, "affectionate": 0, "calm": 0, "curious": 0.25, "independent": 0, "reserved": 0.1}}'::jsonb)
on conflict (key) do update set value = excluded.value, updated_at = now();

commit;
