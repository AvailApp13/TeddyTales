// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String ageDays(int count) {
    return '$count天';
  }

  @override
  String ageMonths(int count) {
    return '$count个月';
  }

  @override
  String ageMonthsDays(int months, int days) {
    return '$months个月$days天';
  }

  @override
  String ageDaysShort(int count) {
    return '$count天';
  }

  @override
  String ageMonthsShort(int count) {
    return '$count个月';
  }

  @override
  String ageMonthsDaysShort(int months, int days) {
    return '$months个月$days天';
  }

  @override
  String ageYears(int count) {
    return '$count岁';
  }

  @override
  String get appTitle => 'TeddyTales';

  @override
  String get bathActionWash => '洗澡';

  @override
  String get nurseryActionPlay => '一起玩';

  @override
  String get bedroomActionSleep => '哄睡';

  @override
  String get bedroomWakeTogether => '我们一起醒来吧';

  @override
  String get bedroomAlarmQuestion => '闹钟定在几点？';

  @override
  String bedroomAlarmSet(String time) {
    return '闹钟：$time';
  }

  @override
  String get bedroomAlarmHelp => '几点起床？';

  @override
  String get bedroomActionWake => '叫醒';

  @override
  String get bedroomAlarmDone => '完成';

  @override
  String get bathWashSoon => '宝宝还太小，暂时不洗澡——长大一点就可以啦';

  @override
  String get birthCueAwakening => '小家伙睁开眼睛，四处张望。';

  @override
  String get birthCueFinale => '他安静下来了。你好呀，小家伙。';

  @override
  String get birthCueFirstBreath => '第一次呼吸……';

  @override
  String get birthCueFirstCry => '第一声啼哭——他在呼唤你。';

  @override
  String get birthCueFirstCryGirl => '第一声啼哭——她在呼唤你。';

  @override
  String get birthCueFinaleGirl => '她安静下来了。你好呀，小家伙。';

  @override
  String get birthCueMoon => '夜深了，月亮像摇篮一样轻轻摇晃……';

  @override
  String get birthCueStarFall => '小星星围拢过来——有一颗落进了月亮里！';

  @override
  String get birthCueHome => '月亮把小家伙送回家，送进小摇篮……';

  @override
  String get birthCueHomeGirl => '月亮把小家伙送回家，送进小摇篮……';

  @override
  String get birthCueWelcome => '欢迎回家！';

  @override
  String get birthSceneNotReady => '出生场景尚未完成';

  @override
  String get birthSkip => '跳过';

  @override
  String get careFeedSubtitle => '给小家伙的美味';

  @override
  String get careFeedTitle => '喂饭';

  @override
  String get careFootnote => '想抚摸小熊，在主界面点击即可。';

  @override
  String careLockedUntilStage(int stage) {
    return '将在第$stage阶段解锁';
  }

  @override
  String get carePlaySubtitle => '一起开心玩游戏';

  @override
  String get carePlayTitle => '玩耍';

  @override
  String get careSleepSubtitle => '晚安，小家伙';

  @override
  String get careSleepTitle => '哄睡';

  @override
  String get careTitle => '我们做点什么？';

  @override
  String get careWashSubtitle => '该进浴缸啦！';

  @override
  String get careWashTitle => '洗澡';

  @override
  String get catalogBuyOnSite => '前往 TeddyTales 官网购买';

  @override
  String get catalogComingSoon => 'TeddyTales 小熊即将在这里上架';

  @override
  String get catalogEmpty => '联网后即可加载商品目录';

  @override
  String get catalogGrownSubtitle => '准备好去你家啦';

  @override
  String get catalogGrownTitle => '你的小家伙长大了';

  @override
  String get catalogOpenFailed => '无法打开 TeddyTales 官网';

  @override
  String get catalogOpenSite => '打开 TeddyTales 官网';

  @override
  String catalogPriceFrom(String price) {
    return '$price起';
  }

  @override
  String get catalogSiteNote => '下单、付款和配送均在 TeddyTales 官网完成。价格以美元计，与官网一致。';

  @override
  String catalogSizeLabel(String size) {
    return '$size厘米';
  }

  @override
  String get catalogSoldOut => '已售罄';

  @override
  String get catalogTabBears => '小熊';

  @override
  String get catalogTabClothes => '服装';

  @override
  String get catalogTabFriends => '朋友们';

  @override
  String get catalogTitle => 'TeddyTales 小熊';

  @override
  String get catalogVariant => '款式';

  @override
  String get catalogViewOnSite => '在官网查看';

  @override
  String get categoryAccessory => '配饰';

  @override
  String get categoryBottom => '下装';

  @override
  String get categoryDecor => '装饰';

  @override
  String get categoryFloor => '地板';

  @override
  String get categoryFurniture => '家具';

  @override
  String get categoryHeadwear => '帽子';

  @override
  String get categoryOutfit => '套装';

  @override
  String get categoryShoes => '鞋子';

  @override
  String get categoryTop => '上装';

  @override
  String get categoryToy => '玩具';

  @override
  String get categoryWallpaper => '墙纸';

  @override
  String get commonBack => '返回';

  @override
  String get commonCancel => '取消';

  @override
  String commonCoins(int count) {
    return '$count金币';
  }

  @override
  String get diaryEventFavoriteToy => '心爱的玩具';

  @override
  String get diaryEventFirstBath => '第一次洗澡';

  @override
  String get diaryEventFirstCrawl => '学会了爬';

  @override
  String get diaryEventFirstTooth => '第一颗小牙';

  @override
  String get diaryTitle => '日记';

  @override
  String get dishCookie => '饼干';

  @override
  String get dishFruit => '水果';

  @override
  String get dishOmelette => '煎蛋卷';

  @override
  String get dishPasta => '意面';

  @override
  String get dishPie => '派';

  @override
  String get dishPorridge => '麦片粥';

  @override
  String get dishSalad => '沙拉';

  @override
  String get dishSandwich => '三明治';

  @override
  String get dishSoup => '汤';

  @override
  String get dishYogurt => '酸奶';

  @override
  String get dishesClose => '收起菜品';

  @override
  String get dishesAllEaten => '全都吃完啦！小熊饿了，菜就会回来。';

  @override
  String cookSteps(int count) {
    return '$count种食材';
  }

  @override
  String get cookClose => '不做了';

  @override
  String cookIngredient(String ingredient) {
    return '放入：$ingredient';
  }

  @override
  String get dishDescPorridge => '配莓果和蜂蜜';

  @override
  String get dishDescSoup => '配胡萝卜和豌豆';

  @override
  String get dishDescSandwich => '配奶酪和火腿';

  @override
  String get dishDescFruit => '草莓、香蕉、葡萄';

  @override
  String get dishDescYogurt => '配燕麦脆和莓果';

  @override
  String get dishDescCookie => '巧克力曲奇和小熊饼干';

  @override
  String get dishDescSalad => '黄瓜、番茄、玉米';

  @override
  String get dishDescPasta => '配番茄酱';

  @override
  String get dishDescOmelette => '配小葱';

  @override
  String get dishDescPie => '配覆盆子和蓝莓';

  @override
  String get feedCookHint => '按顺序加入食材。放错了也没关系，再试一次就好。';

  @override
  String feedCookResult(String recipe, int reward, int gain) {
    return '做好啦！$recipe · +$reward金币，食物 +$gain';
  }

  @override
  String feedEatResult(String dish, int gain, int price) {
    return '$dish · 食物 +$gain，−$price金币';
  }

  @override
  String get feedFavourite => '最爱';

  @override
  String feedFoodGain(int gain) {
    return '食物 +$gain';
  }

  @override
  String get feedNotEnoughCoins => '金币不足';

  @override
  String feedRecipeSteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count步',
    );
    return '$_temp0';
  }

  @override
  String feedStepProgress(int step, int total, int reward, int gain) {
    return '第$step步，共$total步。奖励：$reward金币，食物 +$gain。';
  }

  @override
  String get feedTabCook => '动手做';

  @override
  String get feedTabReady => '现成美食';

  @override
  String get feedTitle => '吃点什么好呢？';

  @override
  String feedWrongStep(String ingredient) {
    return '不对哦。现在需要：$ingredient。再试一次，没有惩罚。';
  }

  @override
  String game2048Hint(int target, int score) {
    return '滑动屏幕，相同的方块会合并。目标：$target。得分：$score';
  }

  @override
  String get game2048StuckHint => '没有可走的步了——点击下方按钮重新开始。';

  @override
  String game2048Title(int level) {
    return '2048 · 第$level关';
  }

  @override
  String game2048WonHint(int target) {
    return '达到$target了！领取奖励吧 🎉';
  }

  @override
  String gamePairsHint(int moves) {
    return '翻开两张相同的卡片。步数：$moves';
  }

  @override
  String gamePairsSolvedHint(int moves) {
    String _temp0 = intl.Intl.pluralLogic(
      moves,
      locale: localeName,
      other: '用$moves步找齐所有配对 🎉',
    );
    return '$_temp0';
  }

  @override
  String gamePairsTitle(int level) {
    return '记忆翻牌 · 第$level关';
  }

  @override
  String get gamePuzzleHint => '点击滑动拼块，拼出完整照片。';

  @override
  String get gamePuzzleSolvedHint => '拼好了！领取奖励吧 🎉';

  @override
  String gamePuzzleTitle(int level) {
    return '拼图 · 第$level关';
  }

  @override
  String get gameRestart => '重新开始';

  @override
  String get growthAlreadyAdult => '小熊已经长大了';

  @override
  String get growthDurationAdult => '之后不再受限';

  @override
  String get growthDurationCrawling => '约2天';

  @override
  String get growthDurationFirstSteps => '1–2天';

  @override
  String get growthDurationGrowing => '到第14天';

  @override
  String get growthDurationNewborn => '1天';

  @override
  String get growthGrowUp => '长大一步';

  @override
  String get growthMarkNow => '当前';

  @override
  String get growthMarkPassed => '已完成';

  @override
  String growthNewStage(String stage) {
    return '新阶段：$stage';
  }

  @override
  String growthSizeNow(String cm, String g, String cm0, String g0) {
    return '现在身高$cm厘米，体重$g克。出生时$cm0厘米、$g0克。';
  }

  @override
  String get growthTitle => '成长与发育';

  @override
  String get homeCareButton => '我们做点什么呢？';

  @override
  String homeScreenNotReady(String name) {
    return '“$name”页面还没准备好';
  }

  @override
  String get ingredientApple => '苹果';

  @override
  String get ingredientBanana => '香蕉';

  @override
  String get ingredientBread => '面包';

  @override
  String get ingredientButter => '黄油';

  @override
  String get ingredientCabbage => '卷心菜';

  @override
  String get ingredientCandy => '糖果';

  @override
  String get ingredientCarrot => '胡萝卜';

  @override
  String get ingredientCheese => '奶酪';

  @override
  String get ingredientChocolate => '巧克力';

  @override
  String get ingredientFish => '鱼';

  @override
  String get ingredientFlour => '面粉';

  @override
  String get ingredientGreens => '香草';

  @override
  String get ingredientHoney => '蜂蜜';

  @override
  String get ingredientMeat => '肉';

  @override
  String get ingredientOnion => '洋葱';

  @override
  String get ingredientOrange => '橙子';

  @override
  String get ingredientPepper => '辣椒';

  @override
  String get ingredientPotato => '土豆';

  @override
  String get ingredientSalt => '盐';

  @override
  String get ingredientSpices => '香料';

  @override
  String get ingredientSugar => '糖';

  @override
  String get ingredientTomato => '番茄';

  @override
  String get ingredientYogurt => '酸奶';

  @override
  String get itemAccBow => '蝴蝶结';

  @override
  String get itemArmchair => '扶手椅';

  @override
  String get itemBall => '小皮球';

  @override
  String get itemBasket => '篮子';

  @override
  String get itemShelfHouse => '小屋置物架';

  @override
  String get itemShelfMoon => '月亮置物架';

  @override
  String get itemArmchairSage => '薄荷绿扶手椅';

  @override
  String get itemArmchairBean => '豆袋椅';

  @override
  String get itemArmchairFlower => '花朵扶手椅';

  @override
  String get itemArmchairWing => '高背扶手椅';

  @override
  String get itemSwing => '吊椅';

  @override
  String get itemBasketStar => '星星收纳篮';

  @override
  String get itemRugCloud => '云朵地毯';

  @override
  String get itemRugHeart => '爱心地毯';

  @override
  String get itemPicHeart => '爱心画';

  @override
  String get itemPlantIvy => '常春藤';

  @override
  String get itemPlantBear => '小熊花盆';

  @override
  String get itemFlowersDaisy => '雏菊花瓶';

  @override
  String get itemFlowersOrchid => '兰花';

  @override
  String get itemFlowersEuc => '尤加利';

  @override
  String get itemTeddyCream => '奶油色小熊';

  @override
  String get itemBunny => '小兔子';

  @override
  String get itemBunnyPink => '粉色小兔';

  @override
  String get itemPyramid => '套圈玩具';

  @override
  String get itemDollhouse => '娃娃屋';

  @override
  String get itemHouseFelt => '毛毡小屋';

  @override
  String get itemBed => '小床';

  @override
  String get itemBotBlue => '蓝色长裤';

  @override
  String get itemBotSkirt => '粉色短裙';

  @override
  String get itemBotYellow => '黄色短裤';

  @override
  String get itemCactus => '仙人掌';

  @override
  String get itemCar => '小汽车';

  @override
  String get itemChair => '椅子';

  @override
  String get itemClock => '挂钟';

  @override
  String get itemCubes => '积木';

  @override
  String get itemDresser => '抽屉柜';

  @override
  String get itemDrum => '小鼓';

  @override
  String get itemDuck => '小鸭子';

  @override
  String get itemFloorCarpet => '柔软地毯';

  @override
  String get itemFloorLight => '白橡木';

  @override
  String get itemFloorWood => '浅色木地板';

  @override
  String get itemGarland => '彩灯串';

  @override
  String get itemHatCap => '帽子';

  @override
  String get itemKite => '风筝';

  @override
  String get itemLamp => '台灯';

  @override
  String get itemOutBear => '小熊装';

  @override
  String get itemOutBee => '蜜蜂装';

  @override
  String get itemOutBerry => '草莓装';

  @override
  String get itemOutGlasses => '眼镜套装';

  @override
  String get itemOutSailor => '水手套装';

  @override
  String get itemOutSport => '运动套装';

  @override
  String get itemOutWinter => '冬日套装';

  @override
  String get itemOutYellow => '黄色套装';

  @override
  String get itemPicBear => '小熊挂画';

  @override
  String get itemPicForest => '森林挂画';

  @override
  String get itemPicMoon => '月亮挂画';

  @override
  String get itemPillowHeart => '爱心抱枕';

  @override
  String get itemPillowStar => '星星抱枕';

  @override
  String get itemPlant => '绿植';

  @override
  String get itemPoster => '海报';

  @override
  String get itemPuzzle => '拼图';

  @override
  String get itemRocket => '火箭';

  @override
  String get itemRug => '地毯';

  @override
  String get itemShelf => '书架';

  @override
  String get itemTable => '桌子';

  @override
  String get itemTeddy => '泰迪熊';

  @override
  String get itemTopBlue => '蓝色连帽衫';

  @override
  String get itemTopRose => '粉色毛衣';

  @override
  String get itemTopSage => '绿色开衫';

  @override
  String get itemTrain => '小火车';

  @override
  String get itemWallRose => '粉色';

  @override
  String get itemWallSky => '天蓝色';

  @override
  String get itemWardrobe => '衣柜';

  @override
  String get learnAdultLevelsNote => '通关即得金币，并解锁下一关。关卡越高，难度越大。';

  @override
  String get learnAdultLogicSubtitle => '品牌配色的2048';

  @override
  String get learnAdultLogicTitle => '益智游戏';

  @override
  String get learnAdultMemorySubtitle => '找出相同的一对';

  @override
  String get learnAdultMemoryTitle => '记忆翻牌';

  @override
  String get learnAdultPuzzleSubtitle => '拼出小熊的照片';

  @override
  String get learnAdultPuzzleTitle => '拼图';

  @override
  String get learnAgeAdultSubtitle => '小熊拼图、2048、记忆翻牌';

  @override
  String get learnAgeAdultTitle => '成人';

  @override
  String get learnAgeChildSubtitle => '颜色与形状、数数、认识世界';

  @override
  String learnAgeChildTitle(int age) {
    return '$age岁以下儿童';
  }

  @override
  String get learnAgeGateSubtitle => '游戏内容因年龄而异，随时可以更改。';

  @override
  String get learnAgeGateTitle => '谁来玩？';

  @override
  String get learnCatColorsTitle => '颜色与形状';

  @override
  String get learnCatCountTitle => '数数与简单逻辑';

  @override
  String learnCatLocked(String stage) {
    return '到“$stage”阶段解锁';
  }

  @override
  String get learnCatWorldTitle => '认识世界';

  @override
  String learnCorrectToast(int coins) {
    String _temp0 = intl.Intl.pluralLogic(
      coins,
      locale: localeName,
      other: '答对了！+$coins金币',
    );
    return '$_temp0';
  }

  @override
  String get learnCorrectRepeatToast => '答对了！此关已通过，新关卡才有金币。';

  @override
  String learnLevelDoneToast(int coins) {
    String _temp0 = intl.Intl.pluralLogic(
      coins,
      locale: localeName,
      other: '通关啦！+$coins金币',
    );
    return '$_temp0';
  }

  @override
  String learnLevelsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count个关卡',
    );
    return '$_temp0';
  }

  @override
  String learnQuizTitle(String category, int level) {
    return '$category · 第$level关';
  }

  @override
  String get learnQuizRightNote => '答对了！';

  @override
  String get learnQuizWrongNote => '差一点！这个不对，换一个试试吧。不扣分。';

  @override
  String get learnTaskColorsCircle => '圆形在哪里？';

  @override
  String get learnTaskColorsGreen => '绿色在哪里？';

  @override
  String get learnTaskColorsRed => '红色在哪里？';

  @override
  String get learnTaskCountApples => '有几个苹果？🍎🍎🍎';

  @override
  String get learnTaskCountBigger => '哪个更大？';

  @override
  String get learnTaskCountNext => '接下来是什么？1、2、3……';

  @override
  String learnTaskProgress(int current, int total) {
    return '第$current题，共$total题';
  }

  @override
  String get learnTaskWorldApples => '苹果长在哪里？';

  @override
  String get learnTaskWorldDay => '白天什么在发光？';

  @override
  String get learnTaskWorldWater => '谁住在水里？';

  @override
  String get learnTitle => '学习';

  @override
  String get moodDirty => '脏兮兮';

  @override
  String get moodHappy => '开心';

  @override
  String get moodHungry => '饿了';

  @override
  String get moodNormal => '平静';

  @override
  String get moodSad => '难过';

  @override
  String get moodSleepy => '困了';

  @override
  String nameChanged(String name) {
    return '宝宝现在叫$name';
  }

  @override
  String get nameFirstLead => '小宝宝出生了。给宝宝起个名字吧？之后可以在“我的”里修改。';

  @override
  String get nameRejectedLead => '这个名字没有通过审核。请另起一个名字——现在宝宝暂时叫“我的宝贝”。';

  @override
  String get nameFirstSave => '起名';

  @override
  String get nameFirstLater => '稍后';

  @override
  String get nameDialogHint => '宠物名字';

  @override
  String nameDialogNote(int min, int max) {
    return '$min到$max个字符，仅限字母、空格和连字符。';
  }

  @override
  String get nameDialogSave => '保存';

  @override
  String get nameDialogTitle => '宝宝叫什么名字？';

  @override
  String get nameErrorBlocked => '这个名字不适合宝宝';

  @override
  String get nameErrorCharacters => '只能使用字母、空格和连字符';

  @override
  String get nameErrorEmpty => '请输入名字';

  @override
  String nameErrorLong(int max) {
    return '最多$max个字符';
  }

  @override
  String get nameErrorNetwork => '保存失败，请重试';

  @override
  String nameErrorShort(int min) {
    return '至少$min个字符';
  }

  @override
  String navLockReason(String stage) {
    return '到“$stage”阶段解锁';
  }

  @override
  String get navSectionCatalog => '小熊';

  @override
  String get navSectionHome => '首页';

  @override
  String get navSectionLearning => '学习';

  @override
  String get navSectionProfile => '我的';

  @override
  String get navSectionRoom => '布置';

  @override
  String get navSectionShop => '商店';

  @override
  String get petDefaultName => '我的宝贝';

  @override
  String get profileAgeLabel => '年龄';

  @override
  String profileBirthFur(String hero, String fur) {
    return '$hero · 毛色 $fur';
  }

  @override
  String get profileHeightLabel => '身高';

  @override
  String profileHeightValue(String cm) {
    return '$cm厘米';
  }

  @override
  String get profileHeightStub => '15厘米';

  @override
  String get profileLinkDiary => '日记';

  @override
  String get profileLinkDiarySubtitle => '大事记与相册';

  @override
  String get profileLinkGrowth => '成长与发育';

  @override
  String get profileLinkGrowthSubtitle => '五个阶段及其变化';

  @override
  String get profileLinkSettings => '设置';

  @override
  String get profileLinkSettingsSubtitle => '语言与通知';

  @override
  String get profileRename => '修改名字';

  @override
  String get profileSectionBirth => '出生卡';

  @override
  String get profileSectionHistory => '成长阶段记录';

  @override
  String get profileSectionLinks => '更多';

  @override
  String get profileSectionTrait => '性格';

  @override
  String get profileSexBoy => '男孩';

  @override
  String get profileSexGirl => '女孩';

  @override
  String get profileSexLabel => '性别';

  @override
  String get profileStageNow => '当前';

  @override
  String get profileStagePassed => '已完成';

  @override
  String get profileStubBadge => '占位';

  @override
  String get profileTitle => '档案';

  @override
  String get profileTraitHowLabel => '计算方式';

  @override
  String get profileTraitHowValue => '根据最近3天的互动';

  @override
  String get profileTraitNowLabel => '当前';

  @override
  String get profileWeightLabel => '体重';

  @override
  String profileWeightValue(String g) {
    return '$g克';
  }

  @override
  String get profileWeightStub => '180克';

  @override
  String get profileZodiacLabel => '星座';

  @override
  String get recipeCookie => '饼干';

  @override
  String get recipeFruitSalad => '水果沙拉';

  @override
  String get recipeMeat => '鸡肉配蔬菜';

  @override
  String get recipeSandwich => '三明治';

  @override
  String get recipeVeggie => '蘑菇意面';

  @override
  String roomItemBought(String name) {
    return '谢谢你的礼物：“$name”！';
  }

  @override
  String roomItemPlaced(String name) {
    return '“$name”放好啦，谢谢你！';
  }

  @override
  String roomItemRemoved(String name) {
    return '收起来了：“$name”';
  }

  @override
  String get roomKindBath => '浴室';

  @override
  String get roomKindKitchen => '厨房';

  @override
  String get roomKindNursery => '儿童房';

  @override
  String get roomNotEnoughCoins => '金币不足';

  @override
  String get roomOwnedLabel => '已拥有';

  @override
  String get roomSelectedLabel => '已选择';

  @override
  String get roomSheetOwned => '我已经有了';

  @override
  String get roomSheetRemove => '从我的房间拿走';

  @override
  String get roomSheetReplace => '我们换成……';

  @override
  String get roomSlotEmpty => '这里还空着';

  @override
  String get roomSlotPut => '放点什么呢？';

  @override
  String get roomTitle => '我的房间';

  @override
  String get settingsNotifEvent => '活动';

  @override
  String get settingsNotifGift => '礼物';

  @override
  String get settingsNotifHungry => '饿了';

  @override
  String get settingsNotifPlay => '想玩耍';

  @override
  String get settingsNotifShopNews => '商店上新';

  @override
  String get settingsNotifSleep => '该睡觉了';

  @override
  String get settingsNotifStage => '新阶段';

  @override
  String get settingsNotifTask => '任务';

  @override
  String get settingsQuietHours => '免打扰时段：22:00–8:00';

  @override
  String get legalPrivacy => '隐私政策';

  @override
  String get legalTerms => '使用条款';

  @override
  String get settingsSectionAccount => '账号';

  @override
  String get settingsSectionLanguage => '语言';

  @override
  String get settingsSectionSound => '声音';

  @override
  String get settingsSounds => '游戏音效';

  @override
  String get settingsSectionLegal => '法律文件';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSignOut => '退出登录';

  @override
  String get settingsSignOutConfirmBody => '进度保存在服务器，下次登录会恢复。';

  @override
  String get settingsSignOutGuestBody =>
      '你没有用邮箱或 Apple 登录，宝宝只保存在这部手机上。退出后将无法恢复。请先在设置中绑定登录方式。';

  @override
  String get settingsSignOutGuestBodyTablet =>
      '你没有用邮箱或 Apple 登录，宝宝只保存在这台平板上。退出后将无法恢复。请先在设置中绑定登录方式。';

  @override
  String get settingsSignOutConfirmTitle => '确定退出登录？';

  @override
  String get settingsSignOutHint => '返回登录方式选择';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsVersion => '版本';

  @override
  String get shopGroupLater => '等我长大会用到';

  @override
  String get shopGroupNow => '我现在用得上';

  @override
  String get shopNotEnoughCoins => '金币不足';

  @override
  String get furnishPickItem => '选一件放进我的房间吧';

  @override
  String get furnishPickSlot => '现在告诉我放在哪儿';

  @override
  String get furnishDone => '完成';

  @override
  String get furnishBuyMore => '再买一些';

  @override
  String furnishPlaced(String name) {
    return '$name放好啦，谢谢你！';
  }

  @override
  String furnishRemoved(String name) {
    return '收起来了：$name';
  }

  @override
  String get furnishNoSlot => '我这里放不下这件';

  @override
  String get shopZoom => '放大查看';

  @override
  String get shopOwnedLabel => '已拥有';

  @override
  String get shopTabClothes => '服装';

  @override
  String get shopTabDecor => '装饰';

  @override
  String get shopTabFurniture => '家具';

  @override
  String get shopTabToys => '玩具';

  @override
  String get shopTitle => '商店';

  @override
  String shopBoughtInRoom(String name) {
    return '谢谢你！“$name”已经在我的房间里了';
  }

  @override
  String shopCategoryCount(int count) {
    return '$count件';
  }

  @override
  String get signInAlipay => '通过支付宝登录';

  @override
  String get signInApple => '通过 Apple 登录';

  @override
  String get signInGoogle => '通过 Google 登录';

  @override
  String get signInLegalPrefix => '继续即表示你接受';

  @override
  String get signInLegalTermsLink => '《使用条款》';

  @override
  String get signInLegalAnd => '和';

  @override
  String get signInLegalPrivacyLink => '《隐私政策》';

  @override
  String get signInPrompt => '请选择登录方式';

  @override
  String get signInQq => '通过 QQ 登录';

  @override
  String get signInSkip => '跳过，先看看应用';

  @override
  String signInSoonBody(String method) {
    return '$method 登录稍后开放。目前请使用邮箱注册或登录。';
  }

  @override
  String get signInSoonTitle => '该功能仍在开发中';

  @override
  String get signInTagline => '陪你一起长大的毛绒宝宝';

  @override
  String get loadingBear => '正在加载小熊……';

  @override
  String get birthNeedsInternet => '小宝宝出生需要连接网络';

  @override
  String get birthRetry => '重试';

  @override
  String get signInWeChat => '通过微信登录';

  @override
  String get skinJoy => 'JOY';

  @override
  String get skinSlow => 'SLOW';

  @override
  String get stageAdult => '成年';

  @override
  String get stageCrawling => '爬行宝宝';

  @override
  String get stageFirstSteps => '蹒跚学步';

  @override
  String get stageGrowing => '成长期';

  @override
  String get stageNewborn => '新生';

  @override
  String get statsFood => '食物';

  @override
  String get statsHygiene => '卫生';

  @override
  String get statsLove => '关爱';

  @override
  String get statsShow => '显示照顾';

  @override
  String get statsHide => '收起照顾';

  @override
  String get statsPlay => '玩耍';

  @override
  String get statsSleep => '睡眠';

  @override
  String get traitActive => '活泼';

  @override
  String get traitAffectionate => '亲昵';

  @override
  String get traitCalm => '文静';

  @override
  String get traitCurious => '好奇';

  @override
  String get traitIndependent => '独立';

  @override
  String get traitReserved => '内敛';

  @override
  String get zodiacAquarius => '水瓶座';

  @override
  String get zodiacAries => '白羊座';

  @override
  String get zodiacCancer => '巨蟹座';

  @override
  String get zodiacCapricorn => '摩羯座';

  @override
  String get zodiacGemini => '双子座';

  @override
  String get zodiacInfluenceAquarius => '爱奇思妙想的小自由派：总能带来惊喜，走自己的路。';

  @override
  String get zodiacInfluenceAries => '勇敢又急性子：从第一天起就什么都想自己试试。';

  @override
  String get zodiacInfluenceCancer => '温柔的小宅熊：在关爱和长长的拥抱里最快乐。';

  @override
  String get zodiacInfluenceCapricorn => '耐心又执着：一小步一小步走向大目标。';

  @override
  String get zodiacInfluenceGemini => '好奇又爱交流：对新鲜事物两只爪子一起扑上去。';

  @override
  String get zodiacInfluenceLeo => '热情又有表演欲：喜欢被关注，也会加倍撒娇回应你。';

  @override
  String get zodiacInfluenceLibra => '友善的小和事佬：喜欢美好的事物、陪伴和温柔的语气。';

  @override
  String get zodiacInfluencePisces => '爱做梦又敏感：能悄悄读懂你的心情。';

  @override
  String get zodiacInfluenceSagittarius => '快乐的小冒险家：最爱游戏和出门撒欢。';

  @override
  String get zodiacInfluenceScorpio => '深情又专一：一旦认定你，就是认真而长久的感情。';

  @override
  String get zodiacInfluenceTaurus => '沉稳踏实：喜欢舒适、美食和自己的小节奏。';

  @override
  String get zodiacInfluenceVirgo => '细心又爱整洁：留意小细节，喜欢一切井井有条。';

  @override
  String get zodiacLeo => '狮子座';

  @override
  String get zodiacLibra => '天秤座';

  @override
  String get zodiacPisces => '双鱼座';

  @override
  String get zodiacSagittarius => '射手座';

  @override
  String get zodiacScorpio => '天蝎座';

  @override
  String get zodiacTaurus => '金牛座';

  @override
  String get zodiacVirgo => '处女座';

  @override
  String get shopGroupAll => '全部';

  @override
  String get shopGroupBeds => '婴儿床';

  @override
  String get shopGroupChairs => '扶手椅';

  @override
  String get shopGroupDressers => '抽屉柜';

  @override
  String get shopGroupTables => '小桌';

  @override
  String get shopGroupBaskets => '玩具收纳篮';

  @override
  String get shopGroupShelves => '壁挂架';

  @override
  String get shopGroupLamps => '灯具';

  @override
  String get shopGroupRugs => '地毯';

  @override
  String get shopGroupPictures => '挂画';

  @override
  String get shopGroupPlants => '植物';

  @override
  String get shopGroupFlowers => '鲜花';

  @override
  String get shopGroupPillows => '抱枕';

  @override
  String get shopGroupWalls => '墙纸';

  @override
  String get shopGroupFloors => '地板';

  @override
  String get shopGroupPlush => '毛绒玩具';

  @override
  String get shopGroupHouses => '小屋';

  @override
  String get shopGroupToys => '玩具';

  @override
  String get shopGroupOutfits => '套装';

  @override
  String get shopGroupTops => '上装';

  @override
  String get shopGroupBottoms => '下装';

  @override
  String get shopGroupHats => '帽子';

  @override
  String get shopGroupShoes => '鞋子';

  @override
  String get shopGroupExtras => '配饰';

  @override
  String get shopGroupSeats => '椅子';

  @override
  String get shopGroupWardrobes => '衣柜';

  @override
  String get shopGroupClocks => '挂钟';

  @override
  String get shopGroupGarlands => '彩灯';

  @override
  String wakeAlarmLabel(String name) {
    return '和$name一起醒来';
  }

  @override
  String wakeAlarmBody(String name) {
    return '$name已经醒了，在等你';
  }

  @override
  String get wakeAlarmStop => '起床了';

  @override
  String wakeAlarmClock(String time) {
    return '已在手机“时钟”中设置$time的闹钟';
  }

  @override
  String wakeAlarmClockTablet(String time) {
    return '已在平板“时钟”中设置$time的闹钟';
  }

  @override
  String wakeAlarmClockOld(String time) {
    return '之前$time的闹钟仍在“时钟”里，请在那里关闭';
  }

  @override
  String get wakeAlarmOpenClock => '打开时钟';

  @override
  String wakeAlarmSystem(String time) {
    return '已设置$time的闹钟，静音模式下也会响';
  }

  @override
  String wakeAlarmNotification(String time) {
    return '将在$time用有声通知叫醒你。静音模式下只会振动。';
  }

  @override
  String wakeAlarmPreview(String time) {
    return '在手机上，$time的闹钟会加入安卓“时钟”，或在 iPhone 上作为系统闹钟响起。此预览版不会响铃。';
  }

  @override
  String wakeAlarmPreviewTablet(String time) {
    return '在平板上，$time的闹钟会加入安卓“时钟”，或在 iPad 上作为系统闹钟响起。此预览版不会响铃。';
  }

  @override
  String get wakeAlarmDenied => '需要权限才能设置闹钟。请在手机设置中为 TeddyTales 开启通知。';

  @override
  String get wakeAlarmDeniedTablet => '需要权限才能设置闹钟。请在平板设置中为 TeddyTales 开启通知。';

  @override
  String get wakeAlarmFailed => '无法设置闹钟，请重试';

  @override
  String get signInEmail => '邮箱注册';

  @override
  String get emailTitle => '邮箱';

  @override
  String get emailTabSignUp => '注册';

  @override
  String get emailTabSignIn => '登录';

  @override
  String get emailField => '电子邮箱';

  @override
  String get emailPassword => '密码';

  @override
  String emailPasswordHint(int min) {
    return '至少$min个字符';
  }

  @override
  String get emailSubmitSignUp => '注册';

  @override
  String get emailSubmitSignIn => '登录';

  @override
  String get emailLeadSignUp => '宝宝在你注册的那天出生——年龄和星座从这一天开始计算。';

  @override
  String get emailLeadSignIn => '登录后，小熊、金币和购买记录会在任何手机上恢复。';

  @override
  String get emailLeadSignInTablet => '登录后，小熊、金币和购买记录会在任何平板上恢复。';

  @override
  String get emailErrorInvalid => '请检查邮箱地址';

  @override
  String emailErrorPassword(int min) {
    return '密码至少$min个字符';
  }

  @override
  String get emailErrorExists => '该邮箱已注册，请登录';

  @override
  String get emailErrorCredentials => '邮箱或密码错误';

  @override
  String get emailErrorNotConfirmed => '邮箱尚未确认，请输入邮件中的验证码';

  @override
  String get emailErrorDisabled => '邮箱注册暂未开放';

  @override
  String get emailErrorRateLimit => '邮件发送过于频繁，请稍后再试';

  @override
  String get emailErrorNetwork => '无法连接服务器，请重试';

  @override
  String get emailErrorUnknown => '出错了，请重试';

  @override
  String get profileBirthdayLabel => '生日';

  @override
  String get profileSectionAccount => '账号';

  @override
  String get profileAccountLogin => '登录方式';

  @override
  String get profileAccountGuest => '未注册';

  @override
  String profileAccountUnconfirmed(String email) {
    return '$email · 未确认';
  }

  @override
  String get profileAccountRegistered => '注册日期';

  @override
  String get profileAccountWallet => '钱包';

  @override
  String get emailCodeTitle => '输入邮件中的验证码';

  @override
  String emailCodeBody(String email, int length) {
    return '我们已向 $email 发送了$length位验证码。如果没有收到，请查看垃圾邮件。';
  }

  @override
  String get emailCodeField => '验证码';

  @override
  String get emailCodeSubmit => '确认';

  @override
  String get emailCodeResend => '重新发送验证码';

  @override
  String emailCodeResendIn(int seconds) {
    return '$seconds秒后可重新发送';
  }

  @override
  String get emailCodeSent => '新的验证码已发送';

  @override
  String get emailCodeChangeEmail => '更换邮箱';

  @override
  String get emailEnterCode => '输入邮件中的验证码';

  @override
  String get emailErrorCode => '验证码错误或已过期，请重新获取';

  @override
  String get buyConfirmTitle => '给我买这个好吗？';

  @override
  String buyConfirmBalance(int coins, int left) {
    return '你有$coins · 买后剩$left';
  }

  @override
  String get buyConfirmAction => '购买';

  @override
  String get buyConfirmCancel => '取消';

  @override
  String get buyNotEnoughTitle => '金币不够啦';

  @override
  String buyNotEnough(int missing) {
    return '还差$missing金币';
  }

  @override
  String get buyNotEnoughOk => '好的';

  @override
  String welcomeBackGrandma(String name) {
    return '你不在的时候，我去奶奶家住了：吃饱了、洗干净了，好想你！奶奶还给你送来了金币！';
  }

  @override
  String get dailyTitle => '今天';

  @override
  String get dailyGiftClaimed => '礼物是你的啦！明天还有新礼物';

  @override
  String get dailyGiftFailed => '礼物没领到，检查一下网络吧';

  @override
  String get dailyTasksTitle => '今日任务';

  @override
  String get dailyWeeklyDone => '本周任务已完成！';

  @override
  String get dailyOffline => '连接服务器后将显示礼物和任务';

  @override
  String get dailyTaskPet => '摸摸我';

  @override
  String get dailyTaskPlay => '陪我玩';

  @override
  String get dailyTaskWash => '给我洗个澡';

  @override
  String get dailyTaskFeed => '喂我吃一份现成的菜';

  @override
  String get dailyTaskCook => '给我做点好吃的';

  @override
  String get dailyTaskLearn => '陪我上一节课';

  @override
  String get dailyTaskMealOnTime => '按时喂我吃饭：早餐、午餐或晚餐';

  @override
  String get dailyTaskBedtime => '按时哄我睡觉（20:00–23:00）';

  @override
  String get profileLinkDaily => '每日礼物和任务';

  @override
  String get profileLinkDailySubtitle => '7天日历和任务';

  @override
  String dailyGiftDay(int n) {
    return '第$n天';
  }

  @override
  String dailyGiftClaim(int coins) {
    return '领取 +$coins';
  }

  @override
  String dailyWeekly(int target, int done, int coins) {
    return '本周任务：$target天完成全部每日任务——已完成$done/$target，+$coins';
  }

  @override
  String stageUpCelebrate(String name, String stage) {
    return '我长大了！新阶段：“$stage”。送你金币。';
  }

  @override
  String get giftEnvelopeTap => '点击红包打开';

  @override
  String get giftBoxTap => '点击礼盒——里面有惊喜！';

  @override
  String get giftBoxDay7 => '第7天 · 大礼包';

  @override
  String get giftCollect => '收下';

  @override
  String giftCoinsCaption(int coins) {
    return '+$coins金币！';
  }

  @override
  String get shareAction => '分享';

  @override
  String get shareClose => '关闭';

  @override
  String shareMeet(String name) {
    return '认识一下：$name';
  }

  @override
  String shareGrown(String name) {
    return '$name长大了！';
  }

  @override
  String shareBirthday(String date) {
    return '生日：$date';
  }

  @override
  String shareText(String name) {
    return '我在 TeddyTales 的小熊$name';
  }

  @override
  String get shareFailed => '分享失败，请重试。';

  @override
  String inviteLead(int coins) {
    return '好友安装 TeddyTales 并输入你的邀请码——你们各得$coins金币。';
  }

  @override
  String get inviteYourCode => '你的邀请码';

  @override
  String get inviteCopied => '邀请码已复制';

  @override
  String inviteShareText(String code, int coins, String link) {
    return '来 TeddyTales 养一只小熊吧！在“分享”窗口里输入我的邀请码 $code，我们各得$coins金币。$link';
  }

  @override
  String get inviteHaveCode => '有好友的邀请码？';

  @override
  String get inviteRedeem => '使用';

  @override
  String inviteDone(int coins) {
    return '你和好友各得 +$coins金币！';
  }

  @override
  String get inviteNotFound => '没有这个邀请码，请检查。';

  @override
  String get inviteOwn => '这是你自己的邀请码。';

  @override
  String get inviteUsed => '已使用过好友的邀请码。';

  @override
  String get inviteLate => '好友邀请码只能在第一周内使用。';

  @override
  String get inviteFull => '好友的邀请次数已用完。';

  @override
  String get inviteOffline => '无法连接服务器，请稍后再试。';

  @override
  String get dailyStreakBroken => '昨天我们没见面，连续签到中断了。';

  @override
  String dailyStreakRestore(int price) {
    return '花$price恢复';
  }

  @override
  String get dailyStreakRestored => '连续签到已恢复！';

  @override
  String get dailyStreakNoCoins => '金币不足';

  @override
  String get sleepCountdownLabel => '快睡着了';

  @override
  String get inviteStatsFriends => '位好友已加入';

  @override
  String get inviteStatsEarned => '金币已获得';

  @override
  String inviteNextBonus(int left, int bonus) {
    return '再邀请$left位，额外奖励 +$bonus';
  }

  @override
  String get inviteLadderDone => '好友奖励已全部获得！';

  @override
  String get friendCodeTitle => '是好友邀请你的吗？';

  @override
  String friendCodeFound(String code, int coins) {
    return '找到了好友的邀请码 $code。你们各得$coins金币。';
  }

  @override
  String friendCodeAsk(int coins) {
    return '输入好友的邀请码，你们各得$coins金币。';
  }

  @override
  String friendCodeClaim(int coins) {
    return '领取 +$coins';
  }

  @override
  String get friendCodeSkip => '跳过';

  @override
  String get rewardFromFriend => '好友送的礼物——好友也有一份！';

  @override
  String get rewardInviter => '好友用你的邀请码加入了！';

  @override
  String get sleepAwayTitle => '小熊在睡觉';

  @override
  String get sleepAwayLead => '正在卧室里香甜地睡着。';

  @override
  String get sleepAwayWakeBreakfast => '叫醒小熊吃早饭';

  @override
  String get sleepAwayWakeLunch => '叫醒小熊吃午饭';

  @override
  String get sleepAwayWakeDinner => '叫醒小熊吃晚饭';

  @override
  String get sleepAwayWakeSnack => '叫醒小熊吃点东西';

  @override
  String get sleepAwayWakePlay => '叫醒小熊一起玩';

  @override
  String get sleepAwayWakeBath => '叫醒小熊洗澡';

  @override
  String get sleepAwayLetSleep => '让小熊继续睡';

  @override
  String get sleepAwayNight => '现在是夜里，最好让小熊睡觉。';

  @override
  String sleepAwayTired(int pct) {
    return '还没睡够——睡眠：$pct%';
  }

  @override
  String get birthIntroTitle => '小宝宝出生了！';

  @override
  String get birthIntroVideo => '出生视频';

  @override
  String get birthIntroVideoSoon => '即将上线';

  @override
  String get birthIntroSex => '性别';

  @override
  String get birthIntroTrait => '第一个性格';

  @override
  String get birthIntroName => '起名字';

  @override
  String get notifyDenied => '手机未允许通知。请在手机设置 → TeddyTales 中开启。';

  @override
  String get notifyDeniedTablet => '平板未允许通知。请在平板设置 → TeddyTales 中开启。';

  @override
  String get notifyAskTitle => '我可以提醒你来看我吗？';

  @override
  String notifyAskLead(String name) {
    return '我饿了、想玩或该睡觉时会告诉你。只在需要时提醒，免打扰时段内不提醒。';
  }

  @override
  String get notifyAskYes => '好的，提醒我';

  @override
  String get notifyAskLater => '以后再说';

  @override
  String get notifyAskLaterHint => '可在设置 → 通知中开启。';

  @override
  String get notifyChannelCare => '照顾提醒';

  @override
  String get notifyChannelCareHint => '宝宝饿了、想玩或该睡觉了';

  @override
  String get notifyChannelWake => '闹钟';

  @override
  String get notifyChannelWakeHint => '和小熊一起醒来';

  @override
  String get deleteAccount => '删除账号';

  @override
  String get deleteAccountHint => '小熊、金币和进度将被永久删除';

  @override
  String get deleteAccountTitle => '删除账号？';

  @override
  String deleteAccountLead(String name) {
    return '$name、金币、物品和全部进度将从服务器永久删除，无法恢复。';
  }

  @override
  String get deleteAccountConfirm => '永久删除';

  @override
  String get deleteAccountCancel => '保留';

  @override
  String get deleteAccountFailed => '无法删除账号。请检查网络后重试。';

  @override
  String get signInAppleFailed => '无法通过 Apple 登录。请检查网络后重试。';

  @override
  String get linkApple => '用 Apple 保存小熊';

  @override
  String get linkAppleHint => '在任何 iPhone 上登录，小熊不会丢失';

  @override
  String get linkAppleHintTablet => '在任何 iPad 上登录，小熊不会丢失';

  @override
  String get linkAppleDone => '完成：小熊已保存到你的 Apple ID。';

  @override
  String get linkEmail => '用邮箱保存小熊';

  @override
  String get linkEmailTitle => '保存小熊';

  @override
  String get signOutSaveEmail => '用邮箱保存';

  @override
  String get linkEmailHint => '保留小熊、金币和物品，还能在其他手机上登录';

  @override
  String get linkEmailHintTablet => '保留小熊、金币和物品，还能在其他平板上登录';

  @override
  String get linkEmailDone => '完成：邮箱已绑定，小熊已保存。';

  @override
  String get emailLeadLink =>
      '请输入邮箱并设置密码。小熊不会改变——金币、物品和你取得的一切都会保留。之后可以用这个邮箱在其他手机上登录。';

  @override
  String get emailLeadLinkTablet =>
      '请输入邮箱并设置密码。小熊不会改变——金币、物品和你取得的一切都会保留。之后可以用这个邮箱在其他平板上登录。';

  @override
  String get emailErrorLinkExists => '该邮箱已被其他账号使用。要保留这只小熊，请换一个邮箱。';

  @override
  String emailLinkCheckMail(String email) {
    return '我们已向 $email 发送邮件。打开邮件并确认邮箱，小熊就会被保存。';
  }

  @override
  String get restorePurchases => '恢复购买';

  @override
  String get restorePurchasesHint => '找回在 App Store 或 Google Play 购买的物品';

  @override
  String get restorePurchasesStarted => '正在检查购买记录……';

  @override
  String get kitchenBottle => '奶瓶';

  @override
  String get kitchenFullDish => '谢谢，我吃饱了！';

  @override
  String get kitchenFullDishGirl => '谢谢，我吃饱了！';

  @override
  String get kitchenFullCook => '我已经吃饱啦，等一会儿再吃吧？';

  @override
  String get kitchenFullCookGirl => '我已经吃饱啦，等一会儿再吃吧？';

  @override
  String get bathActionDiaper => '尿布';

  @override
  String get dishFish => '鱼';

  @override
  String get dishChicken => '鸡肉';

  @override
  String get dishDescFish => '柠檬蔬菜烤鱼';

  @override
  String get dishDescChicken => '配土豆和西兰花';

  @override
  String get ingredientEgg => '鸡蛋';

  @override
  String get ingredientChicken => '鸡肉';

  @override
  String get ingredientBroccoli => '西兰花';

  @override
  String get ingredientSauce => '酱汁';

  @override
  String get ingredientPasta => '意面';

  @override
  String get ingredientMushrooms => '蘑菇';

  @override
  String get ingredientSourCream => '酸奶油';

  @override
  String get ingredientMix => '搅拌';

  @override
  String get cravingActivePasta => '今天跑了好多路——我想吃一大盘意面！';

  @override
  String get cravingActiveChicken => '鸡肉配土豆——这才能让我恢复力气！';

  @override
  String get cravingActiveOmelette => '煎蛋卷！我快快吃完——然后接着玩。';

  @override
  String get cravingCuriousFish => '柠檬烤鱼是什么味道呢？我们尝尝吧！';

  @override
  String get cravingCuriousSalad => '哇，沙拉里有玉米！脆脆的黄瓜，甜甜的玉米——我们要这个好吗？';

  @override
  String get cravingCuriousOmelette => '蓬松的葱花煎蛋卷！趁热拿吧。';

  @override
  String get cravingAffectionateCookie => '小熊形状的巧克力饼干！我们拿吧——一块给我，一块给你？';

  @override
  String get cravingAffectionateFruit => '水果我们一人一半：你一颗草莓，我一颗草莓。';

  @override
  String get cravingAffectionatePorridge => '暖暖的粥，像在家里一样……我吃的时候你陪我坐一会儿好吗？';

  @override
  String get cravingCalmSoup => '热乎乎的胡萝卜豌豆汤——真想现在来一碗！';

  @override
  String get cravingCalmPorridge => '早餐喝粥——一天就从容地开始了。';

  @override
  String get cravingCalmFish => '柠檬烤鱼——整个厨房都是香味！我们吃它好吗？';

  @override
  String get cravingIndependentSandwich => '我选火腿奶酪三明治！就要它？';

  @override
  String get cravingIndependentChicken => '今天我想吃鸡肉。像大人一样。';

  @override
  String get cravingIndependentPasta => '今天我想吃番茄酱意面。决定了——就要它！';

  @override
  String get cravingReservedFruit => '可以吃点水果吗？草莓、香蕉、葡萄……好想吃。';

  @override
  String get cravingReservedCookie => '可以吃块巧克力饼干吗？就一块……好吧，两块。';

  @override
  String get cravingReservedSoup => '可以给我一碗豌豆汤吗？它好好吃。';

  @override
  String get ingredientHam => '火腿';

  @override
  String get ingredientLettuce => '生菜';

  @override
  String get ingredientStrawberry => '草莓';

  @override
  String get ingredientGrapes => '葡萄';

  @override
  String get ingredientBlueberries => '蓝莓';

  @override
  String get itemWallCream => '奶油色';

  @override
  String get itemWallMint => '薄荷绿';

  @override
  String get itemWallDots => '波点';

  @override
  String get itemWallForest => '森林动物';

  @override
  String get itemWallClouds => '云朵彩虹';

  @override
  String get itemWallSprigs => '枝叶';

  @override
  String get itemWallBunnies => '兔子蝴蝶结';

  @override
  String get itemWallLavender => '薰衣草紫';

  @override
  String get itemFloorHoney => '蜂蜜色木地板';

  @override
  String get itemFloorGreige => '灰米色橡木';

  @override
  String get itemFloorLaminate => '宽板地板';

  @override
  String get itemFloorDarkOak => '深色橡木';

  @override
  String get itemFloorChecker => '棋盘格地砖';

  @override
  String get itemFloorPuzzle => '拼图地垫';

  @override
  String get itemFloorPowder => '粉色地板';

  @override
  String get furnishTabItems => '家居';

  @override
  String get furnishTabWalls => '墙面';

  @override
  String get furnishTabFloor => '地板';

  @override
  String get furnishPickWall => '帮我选墙面吧';

  @override
  String get furnishPickFloor => '帮我选地板吧';

  @override
  String get furnishFree => '免费';

  @override
  String get furnishCurrent => '当前';

  @override
  String get furnishTabCurtains => '纱帘';

  @override
  String get furnishTabCeiling => '天花板';

  @override
  String get furnishSoon => '即将';

  @override
  String furnishSoonToast(String what) {
    return '$what很快就有啦！';
  }

  @override
  String get growthCardKicker => '新阶段';

  @override
  String growthCardTitleBoy(String name) {
    return '$name长大了！';
  }

  @override
  String growthCardTitleGirl(String name) {
    return '$name长大了！';
  }

  @override
  String get growthCardOpened => '解锁内容';

  @override
  String growthCardHeight(String cm) {
    return '身高：$cm厘米';
  }

  @override
  String growthCardCoins(int coins) {
    return '礼物：$coins金币';
  }

  @override
  String get growthCardHooray => '太棒了！';

  @override
  String get growthUnlockSleep => '睡觉';

  @override
  String get growthUnlockBottle => '奶瓶喂养';

  @override
  String get growthUnlockDiaper => '换尿布';

  @override
  String get growthUnlockToys => '第一批玩具';

  @override
  String get growthUnlockSimple => '简单的动作';

  @override
  String get growthUnlockBabyClothes => '婴儿服装';

  @override
  String get growthUnlockWalking => '学走路';

  @override
  String get growthUnlockRoom => '与房间互动';

  @override
  String get growthUnlockTrait => '性格开始显现';

  @override
  String get growthUnlockAll => '解锁全部玩法';

  @override
  String get growthUnlockForever => '游戏无限制继续';

  @override
  String get stageNewbornGirl => '新生';

  @override
  String get stageCrawlingGirl => '爬行宝宝';

  @override
  String get stageGrowingGirl => '成长期';

  @override
  String get stageAdultGirl => '成年';

  @override
  String stageUpCelebrateGirl(String name, String stage) {
    return '我长大了！新阶段：“$stage”。送你金币。';
  }

  @override
  String shareGrownGirl(String name) {
    return '$name长大了！';
  }

  @override
  String sleepAwayTiredGirl(int pct) {
    return '还没睡够——睡眠：$pct%';
  }

  @override
  String welcomeBackGrandmaGirl(String name) {
    return '你不在的时候，我去奶奶家住了：吃饱了、洗干净了，好想你！奶奶还给你送来了金币！';
  }

  @override
  String get traitActiveGirl => '活泼';

  @override
  String get traitCuriousGirl => '好奇';

  @override
  String get traitAffectionateGirl => '亲昵';

  @override
  String get traitCalmGirl => '文静';

  @override
  String get traitIndependentGirl => '独立';

  @override
  String get traitReservedGirl => '内敛';

  @override
  String bonusTaskDone(int coins) {
    return '今日任务已完成 +$coins';
  }

  @override
  String bonusWeekDone(int coins) {
    return '本周任务已完成 +$coins';
  }

  @override
  String bonusBreakfast(int coins) {
    return '按时吃早餐 +$coins';
  }

  @override
  String bonusLunch(int coins) {
    return '按时吃午餐 +$coins';
  }

  @override
  String bonusDinner(int coins) {
    return '按时吃晚餐 +$coins';
  }

  @override
  String bonusBedtime(int coins) {
    return '按时睡觉 +$coins';
  }

  @override
  String get testStageTileBaby => '宝宝';

  @override
  String get testStageTileChild => '孩子';

  @override
  String get testStageTileGirlLater => '宝宝\n稍后';

  @override
  String get testStageTileShowNewborn => '显示\n新生';

  @override
  String get testStageTileShowBaby => '显示\n宝宝';

  @override
  String get testStageTileShowFirstSteps => '显示\n蹒跚学步';

  @override
  String get testStageTileShowGrowing => '显示\n成长期';

  @override
  String get testStageTileShowAdult => '显示\n成年';

  @override
  String get photoFrameTitle => '把你的照片放进我的相框吧！';

  @override
  String get photoFrameCamera => '拍张照片';

  @override
  String get photoFrameGallery => '从相册里选';

  @override
  String get photoFrameReset => '换回我的画';

  @override
  String get photoFrameResetDone => '相框里又是我的画啦';

  @override
  String get photoFrameHint => '用手指拖动和放大照片';

  @override
  String get photoFrameHintSub => '网格内的部分会放进相框';

  @override
  String get photoFrameRetake => '重拍';

  @override
  String get photoFrameDone => '完成';

  @override
  String get photoFrameSaved => '好棒的照片！现在它在我的相框里啦';

  @override
  String get photoFrameError => '没能打开相机或照片，再试一次吧';

  @override
  String get bathActionPotty => '小马桶';

  @override
  String get bathActionToilet => '上厕所';

  @override
  String cravingAny(String dish) {
    return '我最爱的是$dish！可以吃吗？';
  }
}
