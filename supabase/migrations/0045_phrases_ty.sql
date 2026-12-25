-- 0045. Реплики мишки по-русски — на «ты», мишка говорит сам (заказчик
-- 16.12, п. 25 docs/plan-2026-12-12.md; до того с 06.12 — «вы», U-39,
-- миграции 0035 и 0036).
--
-- ⚠ ПРИМЕНЯТЬ ПОСЛЕ «СТОИТ» ЗАКАЗЧИКА — когда сборка с п. 25 установлена из
-- TestFlight. Сборка до 16.12 ставит девочке женский род («скучала»,
-- «ждала», «подросла»), только пока текст панели совпадает с её
-- собственным (на «вы»); с новым текстом девочка сказала бы «Я скучал».
-- Новая сборка и прежние тексты панели («вы») узнаёт сама
-- (BearPhrases._legacyRu) и говорит на «ты» и до этой миграции.
--
-- Только UPDATE строк содержимого (execute_sql, подтверждение не нужно).
-- Каждая строка меняется, только если в ней прежний текст: правку в панели
-- миграция не перетирает. en и zh — как в коде (lib/bear/bear_phrases.dart).

update public.phrases set ru = 'Ура, ты здесь! Я скучал.', updated_at = now()
 where id = 'greeting_1' and ru = 'Ура, вы здесь! Я скучал.';

update public.phrases set ru = 'Я тебя ждал.', updated_at = now()
 where id = 'greeting_3' and ru = 'Я вас ждал.';

update public.phrases set ru = 'С тобой весело!', updated_at = now()
 where id = 'happy_2' and ru = 'С вами весело!';

update public.phrases set ru = 'Побудь со мной, пожалуйста.', updated_at = now()
 where id = 'sad_2' and ru = 'Побудьте со мной, пожалуйста.';

update public.phrases set ru = 'Я тебя люблю.', updated_at = now()
 where id = 'after_pet_2' and ru = 'Я вас люблю.';

update public.phrases set ru = 'Научишь меня чему-нибудь?', updated_at = now()
 where id = 'invite_learn_1' and ru = 'Научите меня чему-нибудь?';

update public.phrases set ru = 'Смотри, я подрос!', updated_at = now()
 where id = 'stage_up_1' and ru = 'Смотрите, я подрос!';

update public.phrases
   set ru = 'Ты про меня помнишь?',
       en = 'Do you still remember me?',
       zh = '你还记得我吗？',
       updated_at = now()
 where id = 'forgotten_1' and ru in ('Вы про меня забыли?', 'Ты про меня забыл?');
