# Android: APK для проверки и бета в Google Play (КП 17.2)

Сценарии Codemagic (`codemagic.yaml`):

| Сценарий | Что делает | Что нужно |
|---|---|---|
| «Android → APK» (`android-apk`) | тесты → APK, подписанный ключом `teddytales_upload` → письмо со ссылкой | ключ в Codemagic (ниже) |
| «Android → APK для показа (без ключа)» (`android-apk-preview`) | то же, подпись отладочная, с предупреждением в журнале | ничего; следующая сборка встанет только после удаления прежней |
| «Android → Google Play (внутренний)» (`android-play-internal`) | тесты → AAB → внутренний канал Google Play, черновиком | ключ, консоль Google Play, сервисный аккаунт (ниже) |

## Подпись (12.12)

Ключ подписи берётся только из Codemagic: `android_signing:
teddytales_upload` кладёт файл ключа на машину сборки и отдаёт его через
`CM_KEYSTORE_PATH`, `CM_KEYSTORE_PASSWORD`, `CM_KEY_ALIAS`,
`CM_KEY_PASSWORD` (`android/app/build.gradle.kts`). В репозиторий ключ не
кладётся (`android/.gitignore`: `*.jks`, `*.keystore`), в чат и почту — тоже.

Без ключа (выбрано как безопаснее):

- **AAB не собирается** — сборка падает со словами «AAB для Google Play без
  ключа подписи не собирается»: Google всё равно не примет отладочную
  подпись, а так видно сразу;
- **APK подписывается отладочным ключом** — в журнале
  «⚠ TeddyTales: ключа подписи нет»: на телефон ставится, но отладочный
  ключ у каждой машины свой, и следующая сборка встанет только после
  удаления прежней (гость без привязки потеряет мишку);
- **ключ подключён не полностью** (нет пароля, псевдонима или файла) —
  сборка падает и называет, чего нет: молча подменять ключ нельзя.

С ключом в журнале шага сборки — «TeddyTales: релиз подписан ключом
Codemagic».

### Ключ — один раз (делает заказчик)

1. Создать на своём компьютере (нужна Java, например Temurin):

   ```
   keytool -genkeypair -v -keystore teddytales_upload.jks -keyalg RSA \
     -keysize 2048 -validity 10000 -alias upload
   ```

   Пароль придумать самому; «Имя и фамилия» — `TeddyTales`, остальное —
   Enter; «Верно?» — `yes`.
2. Файл `.jks` и пароль сохранить в надёжном месте (лучше в двух).
   Потерять ключ — значит для Google Play просить Google сбросить ключ
   загрузки, а вне Google Play выпускать новое приложение.
3. Codemagic → Teams → codemagic.yaml settings → Code signing identities →
   Android keystores → Add keystore: файл, Keystore password, Key alias
   `upload`, Key password (тот же), **Reference name `teddytales_upload`**.

Этот же ключ — ключ загрузки в Google Play (подписью для игроков Google
управляет сам, Play App Signing). Вход через Google (КП 1.3) привязывается
к отпечатку ключа, поэтому ключ создаётся до входа Google.

### APK на телефон

Ссылка из письма Codemagic или Codemagic → сборка → Artifacts →
`app-release.apk` → скачать → разрешить «Установку из этого источника».
Стоит версия «для показа» — один раз удалить её и поставить сборку с
ключом, дальше обновления встают поверх.

## Иконка (12.12)

`python3 tool/android_icon.py` — из иконки App Store
(`ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png`),
без генераций, макет «вариант 1» (вся картинка, как в App Store):

- адаптивная иконка Android 8+ (`mipmap-anydpi-v26`): фон — та же картинка
  размытая, передний план — картинка 76 dp по центру слоя 108 dp,
  мордочка и ушки — в «безопасном» круге 66 dp; все пять плотностей;
- монохромный слой для тематических значков Android 13+ — знак «голова
  мишки» (`drawable/ic_launcher_monochrome.xml`);
- Android 7: `ic_launcher.png` (скруглённый квадрат) и
  `ic_launcher_round.png`;
- значок строки уведомлений — белый знак «голова мишки»
  (`drawable/ic_stat_teddy.xml`, `NotificationService.statusIcon`). Фото
  там было бы белым квадратом. Релиз выбрасывает картинки без ссылок из
  кода Android, поэтому значок держит `res/raw/keep.xml`;
- иконка страницы Google Play 512 × 512 — `docs/release/google-play-icon-512.png`.

Имя под иконкой — `res/values*/strings.xml` (en, ru, zh): «Teddy Tales».
⚠ ждёт согласования: китайское название — вопрос Ирине
(`docs/release/README.md`, вопрос 8), вставить его — одна строка в
`values-zh/strings.xml`.

Заставка Android 12+ (система показывает иконку сама) — на цвете ковра,
как сцена загрузки: `values-v31/styles.xml`, `values-night-v31/styles.xml`.

## Китай

Обязательных зависимостей от Google нет (проверка 12.12): ни Firebase, ни
Google Sign-In, ни Google Play Services. Кнопка Google — уведомление «в
разработке»; покупки без Google Play не показываются, и запуск их не ждёт;
push на Android не запрашивается — напоминания телефон считает сам.
Новые Huawei на HarmonyOS 5 APK не ставят; Huawei на HarmonyOS 2–4 —
с выключенным «Чистым режимом» (纯净模式). Китайские магазины, HarmonyOS и
подсказка про «Автозапуск» — сверх КП (`docs/irina-wishes.md`, 36–38).

## Google Play — один раз

> **⚠ Ждёт аккаунт Google Play на компанию** (D-U-N-S). Компания
> освобождена от обязательного закрытого теста «12 тестировщиков, 14 дней».

1. **Google Play Console** (аккаунт разработчика, $25):
   - создать приложение, пакет `com.teddytales.app`;
   - заполнить «Контент приложения»: политика конфиденциальности (ссылка),
     возрастной рейтинг, целевая аудитория, безопасность данных
     (черновики — `docs/release/`);
   - «Тестирование → Внутреннее тестирование» — список почт тестировщиков.
2. **Ключ** — раздел «Подпись» выше.
3. **Первый AAB — вручную** (так требует Google для нового приложения):
   запустить сценарий один раз, скачать `.aab` из Artifacts и загрузить в
   «Внутреннее тестирование». Консоль заодно проверит «страницы памяти
   16 КБ» (требование для Android 15+). Дальше Codemagic публикует сам.
4. **Сервисный аккаунт** для публикации: Google Cloud → IAM → Service
   accounts → ключ JSON. В Play Console → Пользователи и разрешения —
   пригласить его почту с правом «Выпуски». В Codemagic — группа
   переменных `google_play`, переменная `GCLOUD_SERVICE_ACCOUNT_CREDENTIALS`
   = содержимое JSON (секретная).

## Каждая сборка Google Play

Codemagic → «Android → Google Play (внутренний)» → Start. Тесты →
номер сборки = последний в Google Play + 1 → AAB → внутренний канал,
черновиком (`submit_as_draft: true`; после первой проверки Google можно
поставить `false` — выпуск сразу тестировщикам).

Тот же сервисный аккаунт пригодится для проверки покупок
(`docs/store-purchases.md`, секрет `GOOGLE_SERVICE_ACCOUNT`).
