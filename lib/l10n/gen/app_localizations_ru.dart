// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String ageDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дней',
      few: '$count дня',
      one: '$count день',
    );
    return '$_temp0';
  }

  @override
  String ageMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count месяцев',
      few: '$count месяца',
      one: '$count месяц',
    );
    return '$_temp0';
  }

  @override
  String ageMonthsDays(int months, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      months,
      locale: localeName,
      other: '$months месяцев',
      few: '$months месяца',
      one: '$months месяц',
    );
    String _temp1 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days дней',
      few: '$days дня',
      one: '$days день',
    );
    return '$_temp0 $_temp1';
  }

  @override
  String ageDaysShort(int count) {
    return '$count дн.';
  }

  @override
  String ageMonthsShort(int count) {
    return '$count мес.';
  }

  @override
  String ageMonthsDaysShort(int months, int days) {
    return '$months мес. $days дн.';
  }

  @override
  String ageYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count лет',
      few: '$count года',
      one: '$count год',
    );
    return '$_temp0';
  }

  @override
  String get appTitle => 'TeddyTales';

  @override
  String get bathActionWash => 'Искупаться';

  @override
  String get nurseryActionPlay => 'Поиграть';

  @override
  String get bedroomActionSleep => 'Уложить спать';

  @override
  String get bedroomWakeTogether => 'Давайте проснёмся вместе';

  @override
  String get bedroomAlarmQuestion => 'В какое время поставить будильник?';

  @override
  String bedroomAlarmSet(String time) {
    return 'Будильник на $time';
  }

  @override
  String get bedroomAlarmHelp => 'Когда просыпаемся?';

  @override
  String get bedroomActionWake => 'Разбудить';

  @override
  String get bedroomAlarmDone => 'Готово';

  @override
  String get bathWashSoon =>
      'Малыша пока не купаем — искупаем, когда подрастёт';

  @override
  String get birthCueAwakening => 'Малыш открывает глаза и осматривается.';

  @override
  String get birthCueFinale => 'Он успокоился. Здравствуй, малыш.';

  @override
  String get birthCueFirstBreath => 'Первый вдох…';

  @override
  String get birthCueFirstCry => 'Первый плач — он зовёт вас.';

  @override
  String get birthCueFirstCryGirl => 'Первый плач — она зовёт вас.';

  @override
  String get birthCueFinaleGirl => 'Она успокоилась. Здравствуй, малышка.';

  @override
  String get birthCueMoon => 'Ночь. Месяц качается, как колыбелька…';

  @override
  String get birthCueStarFall =>
      'Звёздочки собираются вокруг — одна падает прямо в месяц!';

  @override
  String get birthCueHome => 'Месяц несёт малыша домой, в колыбельку…';

  @override
  String get birthCueHomeGirl => 'Месяц несёт малышку домой, в колыбельку…';

  @override
  String get birthCueWelcome => 'Добро пожаловать домой!';

  @override
  String get birthSceneNotReady => 'Сцена рождения ещё не собрана';

  @override
  String get birthSkip => 'Пропустить';

  @override
  String get careFeedSubtitle => 'Вкусная еда для малыша';

  @override
  String get careFeedTitle => 'Покормить';

  @override
  String get careFootnote =>
      'Погладить мишку можно прямо на главной — просто коснитесь его.';

  @override
  String careLockedUntilStage(int stage) {
    return 'Откроется на стадии $stage';
  }

  @override
  String get carePlaySubtitle => 'Весёлые игры вместе';

  @override
  String get carePlayTitle => 'Играть';

  @override
  String get careSleepSubtitle => 'Спокойной ночи, малыш';

  @override
  String get careSleepTitle => 'Уложить спать';

  @override
  String get careTitle => 'Что будем делать?';

  @override
  String get careWashSubtitle => 'Пора в ванну!';

  @override
  String get careWashTitle => 'Купать';

  @override
  String get catalogBuyOnSite => 'Купить на сайте TeddyTales';

  @override
  String get catalogComingSoon => 'Скоро здесь появятся мишки TeddyTales';

  @override
  String get catalogEmpty => 'Каталог загрузится, когда появится интернет';

  @override
  String get catalogGrownSubtitle => 'и готов отправиться к вам домой';

  @override
  String get catalogGrownTitle => 'Ваш малыш вырос';

  @override
  String get catalogOpenFailed => 'Не получилось открыть сайт TeddyTales';

  @override
  String get catalogOpenSite => 'Открыть сайт TeddyTales';

  @override
  String catalogPriceFrom(String price) {
    return 'от $price';
  }

  @override
  String get catalogSiteNote =>
      'Оформление, оплата и доставка — на сайте TeddyTales. Цены — в долларах США, как на сайте.';

  @override
  String catalogSizeLabel(String size) {
    return '$size см';
  }

  @override
  String get catalogSoldOut => 'Нет в наличии';

  @override
  String get catalogTabBears => 'Мишки';

  @override
  String get catalogTabClothes => 'Одежда';

  @override
  String get catalogTabFriends => 'Друзья';

  @override
  String get catalogTitle => 'Мишки TeddyTales';

  @override
  String get catalogVariant => 'Вариант';

  @override
  String get catalogViewOnSite => 'Посмотреть на сайте';

  @override
  String get categoryAccessory => 'Аксессуары';

  @override
  String get categoryBottom => 'Низ';

  @override
  String get categoryDecor => 'Декор';

  @override
  String get categoryFloor => 'Пол';

  @override
  String get categoryFurniture => 'Мебель';

  @override
  String get categoryHeadwear => 'Головные уборы';

  @override
  String get categoryOutfit => 'Наряды';

  @override
  String get categoryShoes => 'Обувь';

  @override
  String get categoryTop => 'Верх';

  @override
  String get categoryToy => 'Игрушки';

  @override
  String get categoryWallpaper => 'Обои';

  @override
  String get commonBack => 'Назад';

  @override
  String get commonCancel => 'Отмена';

  @override
  String commonCoins(int count) {
    return '$count монет';
  }

  @override
  String get diaryEventFavoriteToy => 'Любимая игрушка';

  @override
  String get diaryEventFirstBath => 'Первое купание';

  @override
  String get diaryEventFirstCrawl => 'Научился ползать';

  @override
  String get diaryEventFirstTooth => 'Первый зубик';

  @override
  String get diaryTitle => 'Дневник';

  @override
  String get dishCookie => 'Печенье';

  @override
  String get dishFruit => 'Фрукты';

  @override
  String get dishOmelette => 'Омлет';

  @override
  String get dishPasta => 'Паста';

  @override
  String get dishPie => 'Пирог';

  @override
  String get dishPorridge => 'Каша';

  @override
  String get dishSalad => 'Салат';

  @override
  String get dishSandwich => 'Сэндвич';

  @override
  String get dishSoup => 'Суп';

  @override
  String get dishYogurt => 'Йогурт';

  @override
  String get dishesClose => 'Убрать блюда со стола';

  @override
  String get dishesAllEaten =>
      'Всё съедено! Блюда вернутся, когда мишка проголодается.';

  @override
  String cookSteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count продуктов',
      few: '$count продукта',
      one: '$count продукт',
    );
    return '$_temp0';
  }

  @override
  String get cookClose => 'Не готовить';

  @override
  String cookIngredient(String ingredient) {
    return 'Положить: $ingredient';
  }

  @override
  String get dishDescPorridge => 'с ягодами и мёдом';

  @override
  String get dishDescSoup => 'с морковкой и горошком';

  @override
  String get dishDescSandwich => 'с сыром и ветчиной';

  @override
  String get dishDescFruit => 'клубника, банан, виноград';

  @override
  String get dishDescYogurt => 'с гранолой и ягодами';

  @override
  String get dishDescCookie => 'шоколадное и мишки';

  @override
  String get dishDescSalad => 'огурец, помидоры, кукуруза';

  @override
  String get dishDescPasta => 'с томатным соусом';

  @override
  String get dishDescOmelette => 'с зелёным луком';

  @override
  String get dishDescPie => 'с малиной и черникой';

  @override
  String get feedCookHint =>
      'Добавляйте продукты по порядку. Ошибётесь — просто попробуем ещё раз.';

  @override
  String feedCookResult(String recipe, int reward, int gain) {
    String _temp0 = intl.Intl.pluralLogic(
      reward,
      locale: localeName,
      other: '$reward монет',
      few: '$reward монеты',
      one: '$reward монета',
    );
    return 'Готово! $recipe · +$_temp0, еда +$gain';
  }

  @override
  String feedEatResult(String dish, int gain, int price) {
    String _temp0 = intl.Intl.pluralLogic(
      price,
      locale: localeName,
      other: '$price монет',
      few: '$price монеты',
      one: '$price монета',
    );
    return '$dish · еда +$gain, −$_temp0';
  }

  @override
  String get feedFavourite => 'Любимое';

  @override
  String feedFoodGain(int gain) {
    return 'еда +$gain';
  }

  @override
  String get feedNotEnoughCoins => 'Не хватает монет';

  @override
  String feedRecipeSteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count шагов',
      few: '$count шага',
      one: '$count шаг',
    );
    return '$_temp0';
  }

  @override
  String feedStepProgress(int step, int total, int reward, int gain) {
    String _temp0 = intl.Intl.pluralLogic(
      reward,
      locale: localeName,
      other: '$reward монет',
      few: '$reward монеты',
      one: '$reward монета',
    );
    return 'Шаг $step из $total. Награда: $_temp0 и еда +$gain.';
  }

  @override
  String get feedTabCook => 'Приготовить';

  @override
  String get feedTabReady => 'Готовые блюда';

  @override
  String get feedTitle => 'Чем покормим?';

  @override
  String feedWrongStep(String ingredient) {
    return 'Не то. Сейчас нужно: $ingredient. Попробуйте ещё раз — штрафа нет.';
  }

  @override
  String game2048Hint(int target, int score) {
    return 'Свайпайте: равные плитки сливаются. Цель — $target. Счёт: $score';
  }

  @override
  String get game2048StuckHint =>
      'Ходов не осталось — начните заново кнопкой ниже.';

  @override
  String game2048Title(int level) {
    return '2048 · уровень $level';
  }

  @override
  String game2048WonHint(int target) {
    return 'Есть $target! Забирайте награду 🎉';
  }

  @override
  String gamePairsHint(int moves) {
    return 'Откройте две одинаковые карточки. Ходы: $moves';
  }

  @override
  String gamePairsSolvedHint(int moves) {
    String _temp0 = intl.Intl.pluralLogic(
      moves,
      locale: localeName,
      other: 'Все пары найдены за $moves ходов 🎉',
      few: 'Все пары найдены за $moves хода 🎉',
      one: 'Все пары найдены за $moves ход 🎉',
    );
    return '$_temp0';
  }

  @override
  String gamePairsTitle(int level) {
    return 'Память · уровень $level';
  }

  @override
  String get gamePuzzleHint => 'Двигайте плитки тапом — соберите фото.';

  @override
  String get gamePuzzleSolvedHint => 'Собрано! Забирайте награду 🎉';

  @override
  String gamePuzzleTitle(int level) {
    return 'Пазл · уровень $level';
  }

  @override
  String get gameRestart => 'Заново';

  @override
  String get growthAlreadyAdult => 'Мишка уже взрослый';

  @override
  String get growthDurationAdult => 'дальше без ограничений';

  @override
  String get growthDurationCrawling => '~2 дня';

  @override
  String get growthDurationFirstSteps => '1–2 дня';

  @override
  String get growthDurationGrowing => 'до 14-го дня';

  @override
  String get growthDurationNewborn => '1 день';

  @override
  String get growthGrowUp => 'Повзрослеть';

  @override
  String get growthMarkNow => 'сейчас';

  @override
  String get growthMarkPassed => 'пройдено';

  @override
  String growthNewStage(String stage) {
    return 'Новая стадия: $stage';
  }

  @override
  String growthSizeNow(String cm, String g, String cm0, String g0) {
    return 'Сейчас рост $cm см, вес $g г. При рождении — $cm0 см и $g0 г.';
  }

  @override
  String get growthTitle => 'Рост и развитие';

  @override
  String get homeCareButton => 'Что будем делать?';

  @override
  String homeScreenNotReady(String name) {
    return 'Экран для «$name» ещё не собран';
  }

  @override
  String get ingredientApple => 'Яблоко';

  @override
  String get ingredientBanana => 'Банан';

  @override
  String get ingredientBread => 'Хлеб';

  @override
  String get ingredientButter => 'Масло';

  @override
  String get ingredientCabbage => 'Капуста';

  @override
  String get ingredientCandy => 'Конфета';

  @override
  String get ingredientCarrot => 'Морковь';

  @override
  String get ingredientCheese => 'Сыр';

  @override
  String get ingredientChocolate => 'Шоколад';

  @override
  String get ingredientFish => 'Рыба';

  @override
  String get ingredientFlour => 'Мука';

  @override
  String get ingredientGreens => 'Зелень';

  @override
  String get ingredientHoney => 'Мёд';

  @override
  String get ingredientMeat => 'Мясо';

  @override
  String get ingredientOnion => 'Лук';

  @override
  String get ingredientOrange => 'Апельсин';

  @override
  String get ingredientPepper => 'Перец';

  @override
  String get ingredientPotato => 'Картофель';

  @override
  String get ingredientSalt => 'Соль';

  @override
  String get ingredientSpices => 'Специи';

  @override
  String get ingredientSugar => 'Сахар';

  @override
  String get ingredientTomato => 'Помидор';

  @override
  String get ingredientYogurt => 'Йогурт';

  @override
  String get itemAccBow => 'Бантик';

  @override
  String get itemArmchair => 'Кресло';

  @override
  String get itemBall => 'Мячик';

  @override
  String get itemBasket => 'Корзина';

  @override
  String get itemShelfHouse => 'Полка-домик';

  @override
  String get itemShelfMoon => 'Полка-месяц';

  @override
  String get itemArmchairSage => 'Кресло мятное';

  @override
  String get itemArmchairBean => 'Кресло-пуф';

  @override
  String get itemArmchairFlower => 'Кресло-цветок';

  @override
  String get itemArmchairWing => 'Кресло с ушками';

  @override
  String get itemSwing => 'Подвесное кресло';

  @override
  String get itemBasketStar => 'Корзина со звездой';

  @override
  String get itemRugCloud => 'Ковёр-облако';

  @override
  String get itemRugHeart => 'Ковёр с сердцем';

  @override
  String get itemPicHeart => 'Картина с сердцем';

  @override
  String get itemPlantIvy => 'Плющ на подставке';

  @override
  String get itemPlantBear => 'Цветок в кашпо-мишке';

  @override
  String get itemFlowersDaisy => 'Ромашки в банке';

  @override
  String get itemFlowersOrchid => 'Орхидея';

  @override
  String get itemFlowersEuc => 'Эвкалипт в вазе';

  @override
  String get itemTeddyCream => 'Мишка кремовый';

  @override
  String get itemBunny => 'Зайчик';

  @override
  String get itemBunnyPink => 'Зайчик розовый';

  @override
  String get itemPyramid => 'Пирамидка';

  @override
  String get itemDollhouse => 'Кукольный домик';

  @override
  String get itemHouseFelt => 'Домик из фетра';

  @override
  String get itemBed => 'Кроватка';

  @override
  String get itemBotBlue => 'Штаны синие';

  @override
  String get itemBotSkirt => 'Юбка розовая';

  @override
  String get itemBotYellow => 'Шорты жёлтые';

  @override
  String get itemCactus => 'Кактус';

  @override
  String get itemCar => 'Машинка';

  @override
  String get itemChair => 'Стул';

  @override
  String get itemClock => 'Часы';

  @override
  String get itemCubes => 'Кубики';

  @override
  String get itemDresser => 'Комод';

  @override
  String get itemDrum => 'Барабан';

  @override
  String get itemDuck => 'Уточка';

  @override
  String get itemFloorCarpet => 'Ковролин';

  @override
  String get itemFloorLight => 'Белёный дуб';

  @override
  String get itemFloorWood => 'Светлое дерево';

  @override
  String get itemGarland => 'Гирлянда';

  @override
  String get itemHatCap => 'Шапка';

  @override
  String get itemKite => 'Воздушный змей';

  @override
  String get itemLamp => 'Светильник';

  @override
  String get itemOutBear => 'Костюм мишки';

  @override
  String get itemOutBee => 'Костюм пчёлка';

  @override
  String get itemOutBerry => 'Костюм клубника';

  @override
  String get itemOutGlasses => 'Комплект очкарик';

  @override
  String get itemOutSailor => 'Комплект матрос';

  @override
  String get itemOutSport => 'Комплект спорт';

  @override
  String get itemOutWinter => 'Комплект зимний';

  @override
  String get itemOutYellow => 'Комплект жёлтый';

  @override
  String get itemPicBear => 'Картина мишка';

  @override
  String get itemPicForest => 'Картина лес';

  @override
  String get itemPicMoon => 'Картина луна';

  @override
  String get itemPillowHeart => 'Подушка сердце';

  @override
  String get itemPillowStar => 'Подушка звезда';

  @override
  String get itemPlant => 'Растение';

  @override
  String get itemPoster => 'Постер';

  @override
  String get itemPuzzle => 'Пазл';

  @override
  String get itemRocket => 'Ракета';

  @override
  String get itemRug => 'Ковёр';

  @override
  String get itemShelf => 'Книжная полка';

  @override
  String get itemTable => 'Стол';

  @override
  String get itemTeddy => 'Мишка';

  @override
  String get itemTopBlue => 'Толстовка голубая';

  @override
  String get itemTopRose => 'Свитер розовый';

  @override
  String get itemTopSage => 'Кофта зелёная';

  @override
  String get itemTrain => 'Паровозик';

  @override
  String get itemWallRose => 'Пудровая';

  @override
  String get itemWallSky => 'Небесная';

  @override
  String get itemWardrobe => 'Шкаф';

  @override
  String get learnAdultLevelsNote =>
      'Уровень пройден — монеты в кошелёк, следующий открывается. Сложность растёт с номером уровня.';

  @override
  String get learnAdultLogicSubtitle => '2048 в фирменных цветах';

  @override
  String get learnAdultLogicTitle => 'Головоломки';

  @override
  String get learnAdultMemorySubtitle => 'Найдите пары';

  @override
  String get learnAdultMemoryTitle => 'Память';

  @override
  String get learnAdultPuzzleSubtitle => 'Соберите фото мишки';

  @override
  String get learnAdultPuzzleTitle => 'Пазлы';

  @override
  String get learnAgeAdultSubtitle => 'Пазлы с мишками, 2048, память';

  @override
  String get learnAgeAdultTitle => 'Взрослый';

  @override
  String get learnAgeChildSubtitle => 'Цвета и формы, счёт, окружающий мир';

  @override
  String learnAgeChildTitle(int age) {
    return 'Ребёнок до $age';
  }

  @override
  String get learnAgeGateSubtitle =>
      'От возраста зависит набор игр. Поменять можно в любой момент.';

  @override
  String get learnAgeGateTitle => 'Кто будет играть?';

  @override
  String get learnCatColorsTitle => 'Цвета и формы';

  @override
  String get learnCatCountTitle => 'Счёт и простая логика';

  @override
  String learnCatLocked(String stage) {
    return 'Откроется на стадии «$stage»';
  }

  @override
  String get learnCatWorldTitle => 'Окружающий мир';

  @override
  String learnCorrectToast(int coins) {
    String _temp0 = intl.Intl.pluralLogic(
      coins,
      locale: localeName,
      other: 'Верно! +$coins монет',
      few: 'Верно! +$coins монеты',
      one: 'Верно! +$coins монета',
    );
    return '$_temp0';
  }

  @override
  String get learnCorrectRepeatToast =>
      'Верно! Уровень уже пройден — монеты даются за новый';

  @override
  String learnLevelDoneToast(int coins) {
    String _temp0 = intl.Intl.pluralLogic(
      coins,
      locale: localeName,
      other: 'Уровень пройден! +$coins монет',
      few: 'Уровень пройден! +$coins монеты',
      one: 'Уровень пройден! +$coins монета',
    );
    return '$_temp0';
  }

  @override
  String learnLevelsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count уровней',
      few: '$count уровня',
      one: '$count уровень',
    );
    return '$_temp0';
  }

  @override
  String learnQuizTitle(String category, int level) {
    return '$category · уровень $level';
  }

  @override
  String get learnQuizRightNote => 'Верно!';

  @override
  String get learnQuizWrongNote =>
      'Почти! Этот не подходит — выберите другой. Штрафа нет.';

  @override
  String get learnTaskColorsCircle => 'Где круг?';

  @override
  String get learnTaskColorsGreen => 'Где зелёный?';

  @override
  String get learnTaskColorsRed => 'Где красный?';

  @override
  String get learnTaskCountApples => 'Сколько яблок? 🍎🍎🍎';

  @override
  String get learnTaskCountBigger => 'Что больше?';

  @override
  String get learnTaskCountNext => 'Что дальше? 1, 2, 3…';

  @override
  String learnTaskProgress(int current, int total) {
    return 'Задание $current из $total';
  }

  @override
  String get learnTaskWorldApples => 'Где растут яблоки?';

  @override
  String get learnTaskWorldDay => 'Что светит днём?';

  @override
  String get learnTaskWorldWater => 'Кто живёт в воде?';

  @override
  String get learnTitle => 'Обучение';

  @override
  String get moodDirty => 'Чумазый';

  @override
  String get moodHappy => 'Радостный';

  @override
  String get moodHungry => 'Голодный';

  @override
  String get moodNormal => 'Спокойный';

  @override
  String get moodSad => 'Грустный';

  @override
  String get moodSleepy => 'Сонный';

  @override
  String nameChanged(String name) {
    return 'Теперь малыша зовут $name';
  }

  @override
  String get nameFirstLead =>
      'Малыш появился на свет. Как его назовёте? Имя можно будет поменять в профиле.';

  @override
  String get nameRejectedLead =>
      'Это имя не прошло проверку. Придумайте, пожалуйста, другое — пока малыша зовут «Мой малыш».';

  @override
  String get nameFirstSave => 'Назвать';

  @override
  String get nameFirstLater => 'Позже';

  @override
  String get nameDialogHint => 'Имя питомца';

  @override
  String nameDialogNote(int min, int max) {
    return 'От $min до $max знаков. Буквы, пробел и дефис.';
  }

  @override
  String get nameDialogSave => 'Сохранить';

  @override
  String get nameDialogTitle => 'Как зовут малыша?';

  @override
  String get nameErrorBlocked => 'Такое имя не подойдёт малышу';

  @override
  String get nameErrorCharacters => 'Только буквы, пробел и дефис';

  @override
  String get nameErrorEmpty => 'Впишите имя';

  @override
  String nameErrorLong(int max) {
    return 'Не длиннее $max знаков';
  }

  @override
  String get nameErrorNetwork => 'Не получилось сохранить — попробуйте ещё раз';

  @override
  String nameErrorShort(int min) {
    return 'Не короче $min знаков';
  }

  @override
  String navLockReason(String stage) {
    return 'Откроется на стадии «$stage»';
  }

  @override
  String get navSectionCatalog => 'Мишки';

  @override
  String get navSectionHome => 'Главная';

  @override
  String get navSectionLearning => 'Обучение';

  @override
  String get navSectionProfile => 'Профиль';

  @override
  String get navSectionRoom => 'Обставить';

  @override
  String get navSectionShop => 'Магазин';

  @override
  String get petDefaultName => 'Мой малыш';

  @override
  String get profileAgeLabel => 'Возраст';

  @override
  String profileBirthFur(String hero, String fur) {
    return '$hero · мех $fur';
  }

  @override
  String get profileHeightLabel => 'Рост';

  @override
  String profileHeightValue(String cm) {
    return '$cm см';
  }

  @override
  String get profileHeightStub => '15 см';

  @override
  String get profileLinkDiary => 'Дневник';

  @override
  String get profileLinkDiarySubtitle => 'события и фотоальбом';

  @override
  String get profileLinkGrowth => 'Рост и развитие';

  @override
  String get profileLinkGrowthSubtitle => 'пять стадий и переходы';

  @override
  String get profileLinkSettings => 'Настройки';

  @override
  String get profileLinkSettingsSubtitle => 'язык и уведомления';

  @override
  String get profileRename => 'Изменить имя';

  @override
  String get profileSectionBirth => 'Карточка рождения';

  @override
  String get profileSectionHistory => 'История стадий';

  @override
  String get profileSectionLinks => 'Разделы';

  @override
  String get profileSectionTrait => 'Характер';

  @override
  String get profileSexBoy => 'мальчик';

  @override
  String get profileSexGirl => 'девочка';

  @override
  String get profileSexLabel => 'Пол';

  @override
  String get profileStageNow => 'сейчас';

  @override
  String get profileStagePassed => 'пройдено';

  @override
  String get profileStubBadge => 'заглушка';

  @override
  String get profileTitle => 'Профиль';

  @override
  String get profileTraitHowLabel => 'Как считается';

  @override
  String get profileTraitHowValue => 'из действий за 3 дня';

  @override
  String get profileTraitNowLabel => 'Сейчас';

  @override
  String get profileWeightLabel => 'Вес';

  @override
  String profileWeightValue(String g) {
    return '$g г';
  }

  @override
  String get profileWeightStub => '180 г';

  @override
  String get profileZodiacLabel => 'Знак зодиака';

  @override
  String get recipeCookie => 'Печенье';

  @override
  String get recipeFruitSalad => 'Фруктовый салат';

  @override
  String get recipeMeat => 'Курица с овощами';

  @override
  String get recipeSandwich => 'Сэндвич';

  @override
  String get recipeVeggie => 'Паста с грибами';

  @override
  String roomItemBought(String name) {
    return 'Спасибо за подарок: $name!';
  }

  @override
  String roomItemPlaced(String name) {
    return '$name на месте — спасибо!';
  }

  @override
  String roomItemRemoved(String name) {
    return 'Убрали: $name';
  }

  @override
  String get roomKindBath => 'Ванная';

  @override
  String get roomKindKitchen => 'Кухня';

  @override
  String get roomKindNursery => 'Детская';

  @override
  String get roomNotEnoughCoins => 'Не хватает монет';

  @override
  String get roomOwnedLabel => 'Куплено';

  @override
  String get roomSelectedLabel => 'Выбрано';

  @override
  String get roomSheetOwned => 'уже у меня есть';

  @override
  String get roomSheetRemove => 'Убери из моей комнаты';

  @override
  String get roomSheetReplace => 'Давай поменяем на…';

  @override
  String get roomSlotEmpty => 'Тут пока пусто';

  @override
  String get roomSlotPut => 'Что поставим?';

  @override
  String get roomTitle => 'Моя комната';

  @override
  String get settingsNotifEvent => 'Событие';

  @override
  String get settingsNotifGift => 'Подарок';

  @override
  String get settingsNotifHungry => 'Голоден';

  @override
  String get settingsNotifPlay => 'Хочет играть';

  @override
  String get settingsNotifShopNews => 'Новинки магазина';

  @override
  String get settingsNotifSleep => 'Пора спать';

  @override
  String get settingsNotifStage => 'Новая стадия';

  @override
  String get settingsNotifTask => 'Задание';

  @override
  String get settingsQuietHours => 'Тихие часы 22:00 — 8:00';

  @override
  String get legalPrivacy => 'Политика конфиденциальности';

  @override
  String get legalTerms => 'Условия использования';

  @override
  String get settingsSectionAccount => 'Аккаунт';

  @override
  String get settingsSectionLanguage => 'Язык';

  @override
  String get settingsSectionSound => 'Звук';

  @override
  String get settingsSounds => 'Звуки в игре';

  @override
  String get settingsSectionLegal => 'Правовые документы';

  @override
  String get settingsSectionNotifications => 'Уведомления';

  @override
  String get settingsSignOut => 'Выйти';

  @override
  String get settingsSignOutConfirmBody =>
      'Прогресс останется на сервере и вернётся при следующем входе.';

  @override
  String get settingsSignOutGuestBody =>
      'Вы вошли без почты и Apple, поэтому малыш сохранён только на этом телефоне. После выхода вернуть его не получится. Чтобы не потерять его, сначала привяжите вход в настройках.';

  @override
  String get settingsSignOutGuestBodyTablet =>
      'Вы вошли без почты и Apple, поэтому малыш сохранён только на этом планшете. После выхода вернуть его не получится. Чтобы не потерять его, сначала привяжите вход в настройках.';

  @override
  String get settingsSignOutConfirmTitle => 'Выйти из аккаунта?';

  @override
  String get settingsSignOutHint => 'Вернёт к выбору способа входа';

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get settingsVersion => 'Версия';

  @override
  String get shopGroupLater => 'Пригодится, когда подрасту';

  @override
  String get shopGroupNow => 'Мне сейчас';

  @override
  String get shopNotEnoughCoins => 'Не хватает монет';

  @override
  String get furnishPickItem => 'Выбери, что поставить в мою комнату';

  @override
  String get furnishPickSlot => 'Теперь покажи, куда поставить';

  @override
  String get furnishDone => 'Готово';

  @override
  String get furnishBuyMore => 'Купить ещё';

  @override
  String furnishPlaced(String name) {
    return '$name на месте — спасибо!';
  }

  @override
  String furnishRemoved(String name) {
    return 'Убрали: $name';
  }

  @override
  String get furnishNoSlot => 'Для этой вещи у меня нет места';

  @override
  String get shopZoom => 'Рассмотреть';

  @override
  String get shopOwnedLabel => 'Куплено';

  @override
  String get shopTabClothes => 'Одежда';

  @override
  String get shopTabDecor => 'Декор';

  @override
  String get shopTabFurniture => 'Мебель';

  @override
  String get shopTabToys => 'Игрушки';

  @override
  String get shopTitle => 'Магазин';

  @override
  String shopBoughtInRoom(String name) {
    return 'Спасибо! $name уже у меня в комнате';
  }

  @override
  String shopCategoryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count вещей',
      few: '$count вещи',
      one: '$count вещь',
    );
    return '$_temp0';
  }

  @override
  String get signInAlipay => 'Войти через Alipay';

  @override
  String get signInApple => 'Войти через Apple';

  @override
  String get signInGoogle => 'Войти через Google';

  @override
  String get signInLegalPrefix => 'Продолжая, вы принимаете ';

  @override
  String get signInLegalTermsLink => 'условия использования';

  @override
  String get signInLegalAnd => ' и ';

  @override
  String get signInLegalPrivacyLink => 'политику конфиденциальности';

  @override
  String get signInPrompt => 'Выберите способ входа';

  @override
  String get signInQq => 'Войти через QQ';

  @override
  String get signInSkip => 'Пропустить и посмотреть приложение';

  @override
  String signInSoonBody(String method) {
    return 'Вход через $method появится позже. Пока зарегистрируйтесь или войдите по почте.';
  }

  @override
  String get signInSoonTitle => 'Данная функция ещё в разработке';

  @override
  String get signInTagline => 'Плюшевый малыш, который растёт вместе с вами';

  @override
  String get loadingBear => 'Загружаем мишку…';

  @override
  String get birthNeedsInternet => 'Для рождения малыша нужен интернет';

  @override
  String get birthRetry => 'Повторить';

  @override
  String get signInWeChat => 'Войти через WeChat';

  @override
  String get skinJoy => 'JOY';

  @override
  String get skinSlow => 'SLOW';

  @override
  String get stageAdult => 'Взрослый';

  @override
  String get stageCrawling => 'Ползающий малыш';

  @override
  String get stageFirstSteps => 'Первые шаги';

  @override
  String get stageGrowing => 'Подрастающий';

  @override
  String get stageNewborn => 'Новорождённый';

  @override
  String get statsFood => 'Еда';

  @override
  String get statsHygiene => 'Гигиена';

  @override
  String get statsLove => 'Любовь';

  @override
  String get statsShow => 'Показать уход';

  @override
  String get statsHide => 'Свернуть уход';

  @override
  String get statsPlay => 'Игра';

  @override
  String get statsSleep => 'Сон';

  @override
  String get traitActive => 'Активный';

  @override
  String get traitAffectionate => 'Ласковый';

  @override
  String get traitCalm => 'Спокойный';

  @override
  String get traitCurious => 'Любознательный';

  @override
  String get traitIndependent => 'Самостоятельный';

  @override
  String get traitReserved => 'Замкнутый';

  @override
  String get zodiacAquarius => 'Водолей';

  @override
  String get zodiacAries => 'Овен';

  @override
  String get zodiacCancer => 'Рак';

  @override
  String get zodiacCapricorn => 'Козерог';

  @override
  String get zodiacGemini => 'Близнецы';

  @override
  String get zodiacInfluenceAquarius =>
      'Выдумщик и вольнодум: удивляет и находит свои пути.';

  @override
  String get zodiacInfluenceAries =>
      'Смелый и порывистый: с первых дней норовит всё попробовать сам.';

  @override
  String get zodiacInfluenceCancer =>
      'Нежный домосед: расцветает от заботы и долгих объятий.';

  @override
  String get zodiacInfluenceCapricorn =>
      'Терпеливый и упорный: маленькими шагами добирается до большого.';

  @override
  String get zodiacInfluenceGemini =>
      'Любопытный и общительный: тянется ко всему новому обеими лапами.';

  @override
  String get zodiacInfluenceLeo =>
      'Тёплый и артистичный: обожает внимание и щедро отвечает лаской.';

  @override
  String get zodiacInfluenceLibra =>
      'Дружелюбный миротворец: ценит красоту, компанию и мягкий тон.';

  @override
  String get zodiacInfluencePisces =>
      'Мечтательный и чуткий: тонко чувствует ваше настроение.';

  @override
  String get zodiacInfluenceSagittarius =>
      'Весёлый искатель приключений: игры и прогулки — его стихия.';

  @override
  String get zodiacInfluenceScorpio =>
      'Глубокий и преданный: привязывается всерьёз и надолго.';

  @override
  String get zodiacInfluenceTaurus =>
      'Спокойный и основательный: любит уют, вкусную еду и свой распорядок.';

  @override
  String get zodiacInfluenceVirgo =>
      'Внимательный и аккуратный: замечает мелочи и любит порядок.';

  @override
  String get zodiacLeo => 'Лев';

  @override
  String get zodiacLibra => 'Весы';

  @override
  String get zodiacPisces => 'Рыбы';

  @override
  String get zodiacSagittarius => 'Стрелец';

  @override
  String get zodiacScorpio => 'Скорпион';

  @override
  String get zodiacTaurus => 'Телец';

  @override
  String get zodiacVirgo => 'Дева';

  @override
  String get shopGroupAll => 'Все';

  @override
  String get shopGroupBeds => 'Кроватки';

  @override
  String get shopGroupChairs => 'Кресла';

  @override
  String get shopGroupDressers => 'Комоды';

  @override
  String get shopGroupTables => 'Столики';

  @override
  String get shopGroupBaskets => 'Корзины для игрушек';

  @override
  String get shopGroupShelves => 'Настенные полки';

  @override
  String get shopGroupLamps => 'Светильники';

  @override
  String get shopGroupRugs => 'Ковры';

  @override
  String get shopGroupPictures => 'Картины';

  @override
  String get shopGroupPlants => 'Растения';

  @override
  String get shopGroupFlowers => 'Цветы';

  @override
  String get shopGroupPillows => 'Подушки';

  @override
  String get shopGroupWalls => 'Обои';

  @override
  String get shopGroupFloors => 'Полы';

  @override
  String get shopGroupPlush => 'Мягкие игрушки';

  @override
  String get shopGroupHouses => 'Домики';

  @override
  String get shopGroupToys => 'Игрушки';

  @override
  String get shopGroupOutfits => 'Комплекты';

  @override
  String get shopGroupTops => 'Верх';

  @override
  String get shopGroupBottoms => 'Низ';

  @override
  String get shopGroupHats => 'Головные уборы';

  @override
  String get shopGroupShoes => 'Обувь';

  @override
  String get shopGroupExtras => 'Аксессуары';

  @override
  String get shopGroupSeats => 'Стулья';

  @override
  String get shopGroupWardrobes => 'Шкафы';

  @override
  String get shopGroupClocks => 'Часы';

  @override
  String get shopGroupGarlands => 'Гирлянды';

  @override
  String wakeAlarmLabel(String name) {
    return 'Проснёмся вместе с $name';
  }

  @override
  String wakeAlarmBody(String name) {
    return '$name уже не спит и ждёт вас';
  }

  @override
  String get wakeAlarmStop => 'Проснулись';

  @override
  String wakeAlarmClock(String time) {
    return 'Будильник на $time стоит в «Часах» телефона';
  }

  @override
  String wakeAlarmClockTablet(String time) {
    return 'Будильник на $time стоит в «Часах» планшета';
  }

  @override
  String wakeAlarmClockOld(String time) {
    return 'Прежний, на $time, остался в «Часах» — выключите его там';
  }

  @override
  String get wakeAlarmOpenClock => 'Открыть часы';

  @override
  String wakeAlarmSystem(String time) {
    return 'Будильник на $time поставлен. Зазвонит и в беззвучном режиме';
  }

  @override
  String wakeAlarmNotification(String time) {
    return 'Разбудим в $time уведомлением со звуком. В беззвучном режиме будет только вибрация';
  }

  @override
  String wakeAlarmPreview(String time) {
    return 'На телефоне будильник на $time встанет в «Часы» Android или зазвонит как системный на iPhone. В этой версии для просмотра он не звонит';
  }

  @override
  String wakeAlarmPreviewTablet(String time) {
    return 'На планшете будильник на $time встанет в «Часы» Android или зазвонит как системный на iPad. В этой версии для просмотра он не звонит';
  }

  @override
  String get wakeAlarmDenied =>
      'Без разрешения будильник не поставить. Включите уведомления для Teddy Tales в настройках телефона';

  @override
  String get wakeAlarmDeniedTablet =>
      'Без разрешения будильник не поставить. Включите уведомления для Teddy Tales в настройках планшета';

  @override
  String get wakeAlarmFailed =>
      'Будильник поставить не удалось. Попробуйте ещё раз';

  @override
  String get signInEmail => 'Регистрация по почте';

  @override
  String get emailTitle => 'Почта';

  @override
  String get emailTabSignUp => 'Регистрация';

  @override
  String get emailTabSignIn => 'Вход';

  @override
  String get emailField => 'Электронная почта';

  @override
  String get emailPassword => 'Пароль';

  @override
  String emailPasswordHint(int min) {
    return 'Не короче $min знаков';
  }

  @override
  String get emailSubmitSignUp => 'Зарегистрироваться';

  @override
  String get emailSubmitSignIn => 'Войти';

  @override
  String get emailLeadSignUp =>
      'Малыш появится на свет в день регистрации — от этого дня считаются его возраст и знак зодиака.';

  @override
  String get emailLeadSignIn =>
      'Войдите — мишка, кошелёк и покупки вернутся на любом телефоне.';

  @override
  String get emailLeadSignInTablet =>
      'Войдите — мишка, кошелёк и покупки вернутся на любом планшете.';

  @override
  String get emailErrorInvalid => 'Проверьте адрес почты';

  @override
  String emailErrorPassword(int min) {
    return 'Пароль не короче $min знаков';
  }

  @override
  String get emailErrorExists => 'Эта почта уже зарегистрирована — войдите';

  @override
  String get emailErrorCredentials => 'Неверная почта или пароль';

  @override
  String get emailErrorNotConfirmed =>
      'Почта не подтверждена — введите код из письма';

  @override
  String get emailErrorDisabled => 'Регистрация по почте пока выключена';

  @override
  String get emailErrorRateLimit =>
      'Слишком много писем подряд — попробуйте позже';

  @override
  String get emailErrorNetwork => 'Нет связи с сервером — попробуйте ещё раз';

  @override
  String get emailErrorUnknown => 'Не получилось — попробуйте ещё раз';

  @override
  String get profileBirthdayLabel => 'День рождения';

  @override
  String get profileSectionAccount => 'Личный кабинет';

  @override
  String get profileAccountLogin => 'Вход';

  @override
  String get profileAccountGuest => 'Без регистрации';

  @override
  String profileAccountUnconfirmed(String email) {
    return '$email · не подтверждена';
  }

  @override
  String get profileAccountRegistered => 'Зарегистрирован';

  @override
  String get profileAccountWallet => 'Кошелёк';

  @override
  String get emailCodeTitle => 'Введите код из письма';

  @override
  String emailCodeBody(String email, int length) {
    return 'Мы отправили код из $length цифр на $email. Если письма нет, загляните в «Спам».';
  }

  @override
  String get emailCodeField => 'Код';

  @override
  String get emailCodeSubmit => 'Подтвердить';

  @override
  String get emailCodeResend => 'Отправить код ещё раз';

  @override
  String emailCodeResendIn(int seconds) {
    return 'Отправить ещё раз через $seconds с';
  }

  @override
  String get emailCodeSent => 'Новый код отправлен';

  @override
  String get emailCodeChangeEmail => 'Изменить почту';

  @override
  String get emailEnterCode => 'Ввести код из письма';

  @override
  String get emailErrorCode => 'Код неверный или устарел — запросите новый';

  @override
  String get buyConfirmTitle => 'Купишь мне это?';

  @override
  String buyConfirmBalance(int coins, int left) {
    return 'У тебя $coins · останется $left';
  }

  @override
  String get buyConfirmAction => 'Купить';

  @override
  String get buyConfirmCancel => 'Отмена';

  @override
  String get buyNotEnoughTitle => 'Не хватает монеток';

  @override
  String buyNotEnough(int missing) {
    String _temp0 = intl.Intl.pluralLogic(
      missing,
      locale: localeName,
      other: 'Не хватает $missing монеток',
      one: 'Не хватает $missing монетки',
    );
    return '$_temp0';
  }

  @override
  String get buyNotEnoughOk => 'Хорошо';

  @override
  String welcomeBackGrandma(String name) {
    return 'Я гостил у бабушки, пока тебя не было: сыт, умыт и очень соскучился! Бабушка передала тебе монетки в подарок!';
  }

  @override
  String get dailyTitle => 'Сегодня';

  @override
  String get dailyGiftClaimed => 'Подарок твой! Завтра будет следующий';

  @override
  String get dailyGiftFailed =>
      'Не получилось забрать подарок. Проверь интернет';

  @override
  String get dailyTasksTitle => 'Задания дня';

  @override
  String get dailyWeeklyDone => 'Задание недели выполнено!';

  @override
  String get dailyOffline =>
      'Подарки и задания появятся, когда будет связь с сервером';

  @override
  String get dailyTaskPet => 'Погладь меня';

  @override
  String get dailyTaskPlay => 'Поиграй со мной';

  @override
  String get dailyTaskWash => 'Искупай меня';

  @override
  String get dailyTaskFeed => 'Накорми меня готовым блюдом';

  @override
  String get dailyTaskCook => 'Приготовь мне что-нибудь вкусное';

  @override
  String get dailyTaskLearn => 'Позанимайся со мной';

  @override
  String get dailyTaskMealOnTime =>
      'Покорми меня вовремя: завтрак, обед или ужин';

  @override
  String get dailyTaskBedtime => 'Уложи меня спать вовремя (20:00–23:00)';

  @override
  String get profileLinkDaily => 'Подарок и задания дня';

  @override
  String get profileLinkDailySubtitle => 'календарь на 7 дней и задания';

  @override
  String dailyGiftDay(int n) {
    return 'День $n';
  }

  @override
  String dailyGiftClaim(int coins) {
    return 'Забрать +$coins';
  }

  @override
  String dailyWeekly(int target, int done, int coins) {
    return 'Задание недели: все задания дня в $target днях — $done из $target, +$coins';
  }

  @override
  String stageUpCelebrate(String name, String stage) {
    return 'Я подрос! Новая стадия — «$stage». Подарок тебе — монетки';
  }

  @override
  String get giftEnvelopeTap => 'Нажми на конверт, чтобы открыть';

  @override
  String get giftBoxTap => 'Нажми на коробку — там сюрприз!';

  @override
  String get giftBoxDay7 => 'ДЕНЬ 7 · БОЛЬШОЙ ПОДАРОК';

  @override
  String get giftCollect => 'Забрать';

  @override
  String giftCoinsCaption(int coins) {
    return '+$coins монет!';
  }

  @override
  String get shareAction => 'Поделиться';

  @override
  String get shareClose => 'Закрыть';

  @override
  String shareMeet(String name) {
    return 'Знакомьтесь: $name';
  }

  @override
  String shareGrown(String name) {
    return '$name подрос!';
  }

  @override
  String shareBirthday(String date) {
    return 'День рождения $date';
  }

  @override
  String shareText(String name) {
    return 'Мой мишка $name в TeddyTales';
  }

  @override
  String get shareFailed => 'Не получилось поделиться. Попробуйте ещё раз.';

  @override
  String inviteLead(int coins) {
    return 'Друг ставит TeddyTales и вводит ваш код — вам обоим по $coins монет.';
  }

  @override
  String get inviteYourCode => 'Ваш код';

  @override
  String get inviteCopied => 'Код скопирован';

  @override
  String inviteShareText(String code, int coins, String link) {
    return 'Заведите мишку в TeddyTales! Введите мой код $code в окне «Поделиться» — нам обоим по $coins монет. $link';
  }

  @override
  String get inviteHaveCode => 'Есть код друга?';

  @override
  String get inviteRedeem => 'Ввести';

  @override
  String inviteDone(int coins) {
    return '+$coins монет — вам и другу!';
  }

  @override
  String get inviteNotFound => 'Такого кода нет. Проверьте буквы.';

  @override
  String get inviteOwn => 'Это ваш собственный код.';

  @override
  String get inviteUsed => 'Код друга уже введён.';

  @override
  String get inviteLate => 'Код друга вводят в первую неделю.';

  @override
  String get inviteFull => 'У друга закончились приглашения.';

  @override
  String get inviteOffline => 'Нет связи с сервером. Попробуйте позже.';

  @override
  String get dailyStreakBroken => 'Вчера мы не виделись — серия прервалась.';

  @override
  String dailyStreakRestore(int price) {
    return 'Вернуть за $price';
  }

  @override
  String get dailyStreakRestored => 'Серия вернулась!';

  @override
  String get dailyStreakNoCoins => 'Не хватает монет';

  @override
  String get sleepCountdownLabel => 'Засыпает';

  @override
  String get inviteStatsFriends => 'друзей пришло';

  @override
  String get inviteStatsEarned => 'монет получено';

  @override
  String inviteNextBonus(int left, int bonus) {
    return 'Ещё $left — и бонус +$bonus';
  }

  @override
  String get inviteLadderDone => 'Все бонусы за друзей получены!';

  @override
  String get friendCodeTitle => 'Вас пригласил друг?';

  @override
  String friendCodeFound(String code, int coins) {
    return 'Нашли код друга $code. Вам обоим — по $coins монет.';
  }

  @override
  String friendCodeAsk(int coins) {
    return 'Введите код друга — вам обоим по $coins монет.';
  }

  @override
  String friendCodeClaim(int coins) {
    return 'Получить +$coins';
  }

  @override
  String get friendCodeSkip => 'Пропустить';

  @override
  String get rewardFromFriend => 'Подарок от друга — и другу тоже!';

  @override
  String get rewardInviter => 'Друг пришёл по твоему коду!';

  @override
  String get sleepAwayTitle => 'Мишка спит';

  @override
  String get sleepAwayLead => 'Сладко посапывает в спальне.';

  @override
  String get sleepAwayWakeBreakfast => 'Разбудить и позвать завтракать';

  @override
  String get sleepAwayWakeLunch => 'Разбудить и позвать обедать';

  @override
  String get sleepAwayWakeDinner => 'Разбудить и позвать ужинать';

  @override
  String get sleepAwayWakeSnack => 'Разбудить и позвать перекусить';

  @override
  String get sleepAwayWakePlay => 'Разбудить и позвать играть';

  @override
  String get sleepAwayWakeBath => 'Разбудить и позвать купаться';

  @override
  String get sleepAwayLetSleep => 'Пусть спит';

  @override
  String get sleepAwayNight => 'Сейчас ночь — мишке лучше поспать.';

  @override
  String sleepAwayTired(int pct) {
    return 'Ещё не выспался — Сон $pct %';
  }

  @override
  String get birthIntroTitle => 'Родился малыш!';

  @override
  String get birthIntroVideo => 'Видео рождения';

  @override
  String get birthIntroVideoSoon => 'скоро здесь';

  @override
  String get birthIntroSex => 'Пол';

  @override
  String get birthIntroTrait => 'Первая черта';

  @override
  String get birthIntroName => 'Дать имя';

  @override
  String get notifyDenied =>
      'Телефон не разрешил уведомления. Включи их в настройках телефона → TeddyTales.';

  @override
  String get notifyDeniedTablet =>
      'Планшет не разрешил уведомления. Включи их в настройках планшета → TeddyTales.';

  @override
  String get notifyAskTitle => 'Можно я буду тебе напоминать о себе?';

  @override
  String notifyAskLead(String name) {
    return 'Я дам знать, когда проголодаюсь, захочу играть или пора спать. Не чаще нужного и не в тихие часы.';
  }

  @override
  String get notifyAskYes => 'Да, напоминать';

  @override
  String get notifyAskLater => 'Не сейчас';

  @override
  String get notifyAskLaterHint => 'Включить можно в настройках → Уведомления.';

  @override
  String get notifyChannelCare => 'Напоминания об уходе';

  @override
  String get notifyChannelCareHint =>
      'Малыш проголодался, хочет играть или спать';

  @override
  String get notifyChannelWake => 'Будильник';

  @override
  String get notifyChannelWakeHint => 'Проснёмся вместе с мишкой';

  @override
  String get deleteAccount => 'Удалить аккаунт';

  @override
  String get deleteAccountHint => 'Мишка, монеты и прогресс удалятся навсегда';

  @override
  String get deleteAccountTitle => 'Удалить аккаунт?';

  @override
  String deleteAccountLead(String name) {
    return '$name, монеты, вещи и весь прогресс удалятся с сервера навсегда. Вернуть их будет нельзя.';
  }

  @override
  String get deleteAccountConfirm => 'Удалить навсегда';

  @override
  String get deleteAccountCancel => 'Оставить';

  @override
  String get deleteAccountFailed =>
      'Не получилось удалить аккаунт. Проверьте интернет и попробуйте ещё раз.';

  @override
  String get signInAppleFailed =>
      'Не получилось войти через Apple. Проверьте интернет и попробуйте ещё раз.';

  @override
  String get linkApple => 'Сохранить мишку через Apple';

  @override
  String get linkAppleHint => 'Вход с любого iPhone, мишка не потеряется';

  @override
  String get linkAppleHintTablet => 'Вход с любого iPad, мишка не потеряется';

  @override
  String get linkAppleDone => 'Готово: мишка сохранён в вашем Apple ID.';

  @override
  String get linkEmail => 'Сохранить мишку через почту';

  @override
  String get linkEmailTitle => 'Сохранить мишку';

  @override
  String get signOutSaveEmail => 'Сохранить через почту';

  @override
  String get linkEmailHint =>
      'Мишка, монеты и вещи останутся, а войти можно будет и с другого телефона';

  @override
  String get linkEmailHintTablet =>
      'Мишка, монеты и вещи останутся, а войти можно будет и с другого планшета';

  @override
  String get linkEmailDone => 'Готово: почта привязана, мишка сохранён.';

  @override
  String get emailLeadLink =>
      'Укажите почту и придумайте пароль. Мишка останется тем же — с ним монеты, вещи и всё, чего вы добились. Потом по этой почте можно войти и с другого телефона.';

  @override
  String get emailLeadLinkTablet =>
      'Укажите почту и придумайте пароль. Мишка останется тем же — с ним монеты, вещи и всё, чего вы добились. Потом по этой почте можно войти и с другого планшета.';

  @override
  String get emailErrorLinkExists =>
      'Эта почта уже занята другим аккаунтом. Чтобы сохранить этого мишку, укажите другую почту.';

  @override
  String emailLinkCheckMail(String email) {
    return 'Мы отправили письмо на $email. Откройте его и подтвердите почту — тогда мишка сохранится.';
  }

  @override
  String get restorePurchases => 'Восстановить покупки';

  @override
  String get restorePurchasesHint =>
      'Вернуть купленное в App Store или Google Play';

  @override
  String get restorePurchasesStarted => 'Проверяем покупки…';

  @override
  String get kitchenBottle => 'Бутылочка';

  @override
  String get kitchenFullDish => 'Спасибо, я сыт!';

  @override
  String get kitchenFullDishGirl => 'Спасибо, я сыта!';

  @override
  String get kitchenFullCook => 'Я уже наелся. Давайте попозже?';

  @override
  String get kitchenFullCookGirl => 'Я уже наелась. Давайте попозже?';

  @override
  String get bathActionDiaper => 'Подгузник';

  @override
  String get dishFish => 'Рыба';

  @override
  String get dishChicken => 'Курица';

  @override
  String get dishDescFish => 'запечённая с лимоном и овощами';

  @override
  String get dishDescChicken => 'с картофелем и брокколи';

  @override
  String get ingredientEgg => 'Яйцо';

  @override
  String get ingredientChicken => 'Курица';

  @override
  String get ingredientBroccoli => 'Брокколи';

  @override
  String get ingredientSauce => 'Соус';

  @override
  String get ingredientPasta => 'Паста';

  @override
  String get ingredientMushrooms => 'Грибы';

  @override
  String get ingredientSourCream => 'Сметана';

  @override
  String get ingredientMix => 'Перемешать';

  @override
  String get cravingActivePasta =>
      'Сегодня столько бегали — хочу большую тарелку пасты!';

  @override
  String get cravingActiveChicken =>
      'Курица с картошкой — вот что вернёт мне силы!';

  @override
  String get cravingActiveOmelette => 'Омлет! Быстро съем — и снова играть.';

  @override
  String get cravingCuriousFish =>
      'Интересно, какая на вкус рыба с лимоном? Давайте попробуем!';

  @override
  String get cravingCuriousSalad =>
      'Ой, в салате кукуруза! Хрустящий огурчик, сладкая кукуруза — давайте возьмём?';

  @override
  String get cravingCuriousOmelette =>
      'Пышный омлет с зелёным луком! Давайте возьмём, пока горячий.';

  @override
  String get cravingAffectionateCookie =>
      'Шоколадное печенье в форме мишек! Возьмём — одно мне, одно вам?';

  @override
  String get cravingAffectionateFruit =>
      'Давайте фрукты пополам: вам клубничку, мне клубничку.';

  @override
  String get cravingAffectionatePorridge =>
      'Тёплая каша, как дома… Посидите со мной, пока я ем?';

  @override
  String get cravingCalmSoup =>
      'Горячий суп с морковкой и горошком — вот бы сейчас тарелочку!';

  @override
  String get cravingCalmPorridge =>
      'Каша на завтрак — и день начинается без спешки.';

  @override
  String get cravingCalmFish =>
      'Рыба, запечённая с лимоном, — пахнет на всю кухню! Давайте её?';

  @override
  String get cravingIndependentSandwich =>
      'Я выбираю сэндвич с сыром и ветчиной! Берём?';

  @override
  String get cravingIndependentChicken => 'Сегодня хочу курицу. Как взрослые.';

  @override
  String get cravingIndependentPasta =>
      'Сегодня хочу пасту с томатным соусом. Решено — берём!';

  @override
  String get cravingReservedFruit =>
      'А можно фрукты? Клубника, банан, виноград… очень хочется.';

  @override
  String get cravingReservedCookie =>
      'Можно шоколадное печенье? Хотя бы одно… ну, два.';

  @override
  String get cravingReservedSoup =>
      'Можно мне супчик с горошком? Он такой вкусный.';

  @override
  String get ingredientHam => 'Ветчина';

  @override
  String get ingredientLettuce => 'Салатный лист';

  @override
  String get ingredientStrawberry => 'Клубника';

  @override
  String get ingredientGrapes => 'Виноград';

  @override
  String get ingredientBlueberries => 'Голубика';

  @override
  String get itemWallCream => 'Сливочная';

  @override
  String get itemWallMint => 'Мятная';

  @override
  String get itemWallDots => 'Горошек';

  @override
  String get itemWallForest => 'Лесные звери';

  @override
  String get itemWallClouds => 'Облака и радуги';

  @override
  String get itemWallSprigs => 'Веточки';

  @override
  String get itemWallBunnies => 'Зайцы и бантики';

  @override
  String get itemWallLavender => 'Лавандовая';

  @override
  String get itemFloorHoney => 'Медовое дерево';

  @override
  String get itemFloorGreige => 'Серо-бежевый дуб';

  @override
  String get itemFloorLaminate => 'Ламинат';

  @override
  String get itemFloorDarkOak => 'Тёмный дуб';

  @override
  String get itemFloorChecker => 'Шахматка';

  @override
  String get itemFloorPuzzle => 'Пол-пазл';

  @override
  String get itemFloorPowder => 'Пудровый';

  @override
  String get furnishTabItems => 'Интерьер';

  @override
  String get furnishTabWalls => 'Стены';

  @override
  String get furnishTabFloor => 'Пол';

  @override
  String get furnishPickWall => 'Выбери мне стены';

  @override
  String get furnishPickFloor => 'Выбери мне пол';

  @override
  String get furnishFree => 'Бесплатно';

  @override
  String get furnishCurrent => 'Сейчас';

  @override
  String get furnishTabCurtains => 'Тюль';

  @override
  String get furnishTabCeiling => 'Потолок';

  @override
  String get furnishSoon => 'скоро';

  @override
  String furnishSoonToast(String what) {
    return '$what — скоро будет!';
  }

  @override
  String get growthCardKicker => 'Новая стадия';

  @override
  String growthCardTitleBoy(String name) {
    return '$name подрос!';
  }

  @override
  String growthCardTitleGirl(String name) {
    return '$name подросла!';
  }

  @override
  String get growthCardOpened => 'Что открылось';

  @override
  String growthCardHeight(String cm) {
    return 'Рост: $cm см';
  }

  @override
  String growthCardCoins(int coins) {
    String _temp0 = intl.Intl.pluralLogic(
      coins,
      locale: localeName,
      other: '$coins монеты',
      many: '$coins монет',
      few: '$coins монеты',
      one: '$coins монета',
    );
    return 'Подарок: $_temp0';
  }

  @override
  String get growthCardHooray => 'Ура!';

  @override
  String get growthUnlockSleep => 'Сон';

  @override
  String get growthUnlockBottle => 'Кормление из бутылочки';

  @override
  String get growthUnlockDiaper => 'Смена подгузника';

  @override
  String get growthUnlockToys => 'Первые игрушки';

  @override
  String get growthUnlockSimple => 'Простые действия';

  @override
  String get growthUnlockBabyClothes => 'Одежда для малыша';

  @override
  String get growthUnlockWalking => 'Ходьба';

  @override
  String get growthUnlockRoom => 'Взаимодействие с комнатой';

  @override
  String get growthUnlockTrait => 'Проявляется характер';

  @override
  String get growthUnlockAll => 'Открываются все механики';

  @override
  String get growthUnlockForever => 'Игра продолжается без ограничений';

  @override
  String get stageNewbornGirl => 'Новорождённая';

  @override
  String get stageCrawlingGirl => 'Ползающая малышка';

  @override
  String get stageGrowingGirl => 'Подрастающая';

  @override
  String get stageAdultGirl => 'Взрослая';

  @override
  String stageUpCelebrateGirl(String name, String stage) {
    return 'Я подросла! Новая стадия — «$stage». Подарок тебе — монетки';
  }

  @override
  String shareGrownGirl(String name) {
    return '$name подросла!';
  }

  @override
  String sleepAwayTiredGirl(int pct) {
    return 'Ещё не выспалась — Сон $pct %';
  }

  @override
  String welcomeBackGrandmaGirl(String name) {
    return 'Я гостила у бабушки, пока тебя не было: сыта, умыта и очень соскучилась! Бабушка передала тебе монетки в подарок!';
  }

  @override
  String get traitActiveGirl => 'Активная';

  @override
  String get traitCuriousGirl => 'Любознательная';

  @override
  String get traitAffectionateGirl => 'Ласковая';

  @override
  String get traitCalmGirl => 'Спокойная';

  @override
  String get traitIndependentGirl => 'Самостоятельная';

  @override
  String get traitReservedGirl => 'Замкнутая';

  @override
  String bonusTaskDone(int coins) {
    return 'Задание дня выполнено +$coins';
  }

  @override
  String bonusWeekDone(int coins) {
    return 'Задание недели выполнено +$coins';
  }

  @override
  String bonusBreakfast(int coins) {
    return 'Завтрак вовремя +$coins';
  }

  @override
  String bonusLunch(int coins) {
    return 'Обед вовремя +$coins';
  }

  @override
  String bonusDinner(int coins) {
    return 'Ужин вовремя +$coins';
  }

  @override
  String bonusBedtime(int coins) {
    return 'Сон вовремя +$coins';
  }

  @override
  String get testStageTileBaby => 'Малыш';

  @override
  String get testStageTileChild => 'Ребёнок';

  @override
  String get testStageTileGirlLater => 'малыш —\nпозже';

  @override
  String get testStageTileShowNewborn => 'показать\nноворождённого';

  @override
  String get testStageTileShowBaby => 'показать\nмалыша';

  @override
  String get testStageTileShowFirstSteps => 'показать\nпервые шаги';

  @override
  String get testStageTileShowGrowing => 'показать\nподрастающего';

  @override
  String get testStageTileShowAdult => 'показать\nвзрослого';

  @override
  String get photoFrameTitle => 'Поставь своё фото в мою рамку!';

  @override
  String get photoFrameCamera => 'Сфотографируй';

  @override
  String get photoFrameGallery => 'Выбери из галереи';

  @override
  String get photoFrameReset => 'Верни мою картинку';

  @override
  String get photoFrameResetDone => 'В рамке снова моя картинка';

  @override
  String get photoFrameHint => 'Двигай и увеличивай фото пальцами';

  @override
  String get photoFrameHintSub => 'В рамку попадёт то, что внутри сетки';

  @override
  String get photoFrameRetake => 'Переснять';

  @override
  String get photoFrameDone => 'Готово';

  @override
  String get photoFrameSaved => 'Какое фото! Теперь оно у меня в рамке';

  @override
  String get photoFrameError =>
      'Не получилось открыть камеру или фото. Попробуй ещё раз';

  @override
  String get bathActionPotty => 'Горшок';

  @override
  String get bathActionToilet => 'В туалет';

  @override
  String cravingAny(String dish) {
    return 'Моё любимое — $dish! Можно?';
  }
}
