# App Store Connect: «Конфиденциальность приложения» и манифест iOS

> Черновик 05.12.2026. Ответы — по тому, что приложение делает сейчас
> (dee59ac): код, сервер, `Info.plist`, плагины из `pubspec.lock`. Названия
> пунктов — как в App Store Connect (английский интерфейс). Заполняется в
> App Store Connect → приложение → App Privacy. Ответы меняются в любой
> момент без новой сборки.

## 1. Ссылки

| Поле | Значение |
|---|---|
| Privacy Policy URL (обязательно) | `[URL ПОЛИТИКИ]` — текст `privacy-policy.*.md`, открытая страница (вопрос Ирине, README п. 2) |
| User Privacy Choices URL | не нужно |

## 2. Главный вопрос

**Do you or your third-party partners collect data from this app?** → **Yes.**

## 3. Типы данных

Для каждого отмеченного типа дальше три вопроса: цели, связь с человеком
(Linked to the user) и отслеживание (Used for tracking). Отслеживания нет
нигде.

| Тип в App Store Connect | Отмечаем | Что это у нас | Purposes | Linked | Tracking |
|---|---|---|---|---|---|
| Contact Info → **Email Address** | Да | e-mail при регистрации по почте или от Apple (необязательно: можно играть гостем) | App Functionality | Yes | No |
| Identifiers → **User ID** | Да | номер аккаунта на сервере, идентификатор Apple | App Functionality | Yes | No |
| User Content → **Gameplay Content** | Да | имя мишки, прогресс, комната, монеты, задания | App Functionality | Yes | No |
| Usage Data → **Product Interaction** | Да | журнал действий ухода со временем (из него — характер и рост); общие числа в панели (игроки, активные за сутки) | App Functionality, Analytics | Yes | No |
| Purchases → **Purchase History** | Да, **когда включим покупки за деньги** | товар, транзакция, ответ магазина | App Functionality | Yes | No |

Не отмечаем (не собираем):

- **Location** — нет. Часовой пояс телефона (смещение от UTC) — не
  местоположение.
- **Contacts, Photos or Videos, Audio, Health & Fitness, Financial Info,
  Browsing / Search History, Sensitive Info, Messages** — нет.
- **Diagnostics** (Crash Data, Performance Data) — нет: в приложении нет
  сбора сбоев и аналитики.
- **Name, Phone Number, Physical Address** — нет. Имя у Apple не
  запрашиваем (`sign_in_with_apple` — только e-mail).
- **Advertising Data** — нет: рекламы нет.
- **Other Data Types** — нет. Язык и часовой пояс — настройки игры, не
  сведения о человеке.

Отдельно:

- **Identifiers → Device ID.** Адрес push от Apple (APNs-токен) — адрес
  доставки, а не идентификатор устройства в смысле Apple (рекламный
  идентификатор и т. п.). Рекомендую **не отмечать**. Если Ирина или юрист
  хотят осторожнее — отметить: App Functionality, Linked, без отслеживания.
  На рейтинг и показ в магазине это не влияет.
- **Возрастная группа** («Взрослый / Ребёнок до 12») на сервер не уходит —
  не отмечаем. Начнём хранить — добавить.
- **Буфер обмена** читается на телефоне один раз при первом запуске; на
  сервер уходит только код друга после нажатия — он часть игрового
  прогресса (Gameplay Content).
- IP-адрес и user agent в сессии входа — служебные данные хостинга для
  работы и защиты, отдельного типа в анкете для них нет.

Что увидят в магазине: «Data Linked to You» — Contact Info, Identifiers,
User Content, Usage Data (и Purchases, когда включим). «Data Used to Track
You» — пусто.

## 4. Отслеживание (App Tracking Transparency)

Отслеживания нет: нет рекламы, рекламного идентификатора IDFA, сторонней
аналитики. Окно «Разрешить отслеживание» не нужно, ключа
`NSUserTrackingUsageDescription` в `Info.plist` нет и не надо.

## 5. Для проверяющих Apple

- **Удаление аккаунта** в приложении (правило 5.1.1(v)): Профиль →
  Настройки → Аккаунт → «Удалить аккаунт». Удаляет всё на сервере сразу
  (`delete_my_account`, каскадом).
- **Вход через Apple** есть (правило 4.8) — в сборке TestFlight включён
  (`--dart-define=APPLE_SIGN_IN=true` в `codemagic.yaml`).
- **Вход без регистрации** — «Пропустить и посмотреть приложение»: учётные
  данные для проверки не нужны.
- **Шифрование:** `ITSAppUsesNonExemptEncryption = false` уже стоит в
  `Info.plist`.

## 6. Манифест конфиденциальности iOS (`PrivacyInfo.xcprivacy`)

**Сейчас его нет** в `ios/Runner` (dee59ac). Apple требует указывать
«API с обязательной причиной» в манифесте; без него после загрузки сборки
приходит письмо `ITMS-91053: Missing API declaration`. Файл — в плане
05.12, раздел «К выпуску»; добавляется отдельной правкой по вашей команде
(в проект Xcode, цель Runner, Copy Bundle Resources). На экране ничего не
меняет.

### Что нашлось

**Своё приложение** (`ios/Runner/AppDelegate.swift`): `UserDefaults` —
хранит номер будильника AlarmKit. Причина **CA92.1** (данные только этого
приложения). Других API из списка (время создания файлов, время с
загрузки системы, свободное место, клавиатуры) код приложения не вызывает.

**Плагины** (версии из `pubspec.lock`, проверены их файлы):

| Плагин | Свой манифест | API с причиной |
|---|---|---|
| app_links 7.2.1 | есть | нет |
| audioplayers_darwin 6.5.0 | **нет** (в пакете заготовка закомментирована) | в исходниках не нашли |
| flutter_local_notifications 22.3.1 | есть | UserDefaults, CA92.1 |
| in_app_purchase_storekit 0.4.13 | есть | нет |
| package_info_plus 10.2.2 | есть | нет |
| path_provider_foundation 2.6.0 | нет нативного кода (Dart FFI) | — |
| rive_native 0.1.11 | **нет** | в обёртке не нашли; основная часть — готовые библиотеки, чтением не проверить |
| share_plus 13.3.0 | есть | нет |
| shared_preferences_foundation 2.5.7 | есть | UserDefaults, 1C8F.1 |
| sign_in_with_apple 8.2.0 | **нет** | в исходниках не нашли |
| url_launcher_ios 6.4.2 | есть | нет |
| video_player_avfoundation 2.12.0 | есть | нет |

Манифесты плагинов попадают в сборку сами, повторять их в своём не нужно.
Движок Flutter (Flutter.framework) идёт со своим манифестом; на Linux его
не посмотреть — проверяется способами ниже.

**Как проверить по-настоящему:** после загрузки сборки в TestFlight Apple
присылает на почту аккаунта письмо, если чего-то не хватает
(`ITMS-91053`, с точным списком API). Стоит поискать такие письма по
прошлым сборкам. Второй способ — на Mac: Xcode → Archive → Generate Privacy
Report.

### Черновик файла

Типы данных — те же, что в разделе 3. «Историю покупок» вписать, когда
включим покупки за деньги.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>NSPrivacyTracking</key>
	<false/>
	<key>NSPrivacyTrackingDomains</key>
	<array/>
	<key>NSPrivacyCollectedDataTypes</key>
	<array>
		<dict>
			<key>NSPrivacyCollectedDataType</key>
			<string>NSPrivacyCollectedDataTypeEmailAddress</string>
			<key>NSPrivacyCollectedDataTypeLinked</key>
			<true/>
			<key>NSPrivacyCollectedDataTypeTracking</key>
			<false/>
			<key>NSPrivacyCollectedDataTypePurposes</key>
			<array>
				<string>NSPrivacyCollectedDataTypePurposeAppFunctionality</string>
			</array>
		</dict>
		<dict>
			<key>NSPrivacyCollectedDataType</key>
			<string>NSPrivacyCollectedDataTypeUserID</string>
			<key>NSPrivacyCollectedDataTypeLinked</key>
			<true/>
			<key>NSPrivacyCollectedDataTypeTracking</key>
			<false/>
			<key>NSPrivacyCollectedDataTypePurposes</key>
			<array>
				<string>NSPrivacyCollectedDataTypePurposeAppFunctionality</string>
			</array>
		</dict>
		<dict>
			<key>NSPrivacyCollectedDataType</key>
			<string>NSPrivacyCollectedDataTypeGameplayContent</string>
			<key>NSPrivacyCollectedDataTypeLinked</key>
			<true/>
			<key>NSPrivacyCollectedDataTypeTracking</key>
			<false/>
			<key>NSPrivacyCollectedDataTypePurposes</key>
			<array>
				<string>NSPrivacyCollectedDataTypePurposeAppFunctionality</string>
			</array>
		</dict>
		<dict>
			<key>NSPrivacyCollectedDataType</key>
			<string>NSPrivacyCollectedDataTypeProductInteraction</string>
			<key>NSPrivacyCollectedDataTypeLinked</key>
			<true/>
			<key>NSPrivacyCollectedDataTypeTracking</key>
			<false/>
			<key>NSPrivacyCollectedDataTypePurposes</key>
			<array>
				<string>NSPrivacyCollectedDataTypePurposeAppFunctionality</string>
				<string>NSPrivacyCollectedDataTypePurposeAnalytics</string>
			</array>
		</dict>
	</array>
	<key>NSPrivacyAccessedAPITypes</key>
	<array>
		<dict>
			<key>NSPrivacyAccessedAPIType</key>
			<string>NSPrivacyAccessedAPICategoryUserDefaults</string>
			<key>NSPrivacyAccessedAPITypeReasons</key>
			<array>
				<string>CA92.1</string>
			</array>
		</dict>
	</array>
</dict>
</plist>
```

Когда включим покупки — добавить в `NSPrivacyCollectedDataTypes` такой же
блок с `NSPrivacyCollectedDataTypePurchaseHistory` (App Functionality,
Linked, без отслеживания).

## 7. Когда пересмотреть ответы

- включили покупки за деньги → Purchase History (анкета и манифест);
- стали хранить возрастную группу на сервере;
- добавили сбор сбоев, аналитику или рекламу (сейчас нет — и в планах ТЗ
  нет);
- открыли раздел «Мишки» (сайт teddytales.com окном поверх игры) — данных
  приложения это не добавляет, но проверить формулировки.

Источник правил: https://developer.apple.com/app-store/app-privacy-details/
и https://developer.apple.com/documentation/bundleresources/privacy-manifest-files
