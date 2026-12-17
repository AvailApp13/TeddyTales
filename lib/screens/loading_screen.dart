import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/tablet_scale.dart';
import 'sign_in_layout.dart';

/// Приложение на время загрузки: показывается первым кадром, до движка
/// мишки и сервера. Язык — телефона: сохранённый выбор живёт в кеше,
/// который ещё не прочитан (это пара секунд).
class LoadingApp extends StatelessWidget {
  const LoadingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TeddyTales',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => TabletScale(child: child!),
      home: const LoadingScreen(),
    );
  }
}

/// Экран загрузки (КП 1.1): пока приложение поднимает движок мишки и
/// стучится к серверу (при плохой сети — до ~3 с со своим мишкой в кеше,
/// до ~9 с без кеша; план 12.12), а также пока идёт вход после
/// «Пропустить» или «Повторить» (поверх страницы — `TeddyTalesApp.loading`),
/// человек видит не пустой
/// экран, а ту же сцену с мишками и логотипом, что на стартовой странице,
/// и «Загружаем мишку…» вместо кнопок. Кадр считается теми же правилами
/// ([SignInFrame], [SignInMetrics]), поэтому переход на стартовую страницу —
/// без скачка: меняется только нижняя половина.
///
/// Слои повторяют фон `SignInScreen` (полоса ковра, верхняя кромка, сцена,
/// подзаголовок): саму стартовую страницу, утверждённую 24.09, не трогаем.
///
/// [onRetry] — первый запуск без связи с сервером (тест 06.12, U-16): на
/// месте колеса — «Для рождения малыша нужен интернет» и «Повторить».
/// Раньше новичок без сети получал чужого «подросшего» мишку из показа
/// для работы без сервера. Пока идёт повтор — снова колесо.
class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key, this.onRetry});

  final Future<void> Function()? onRetry;

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> {
  static const Color _sceneEdge = Color(signInEdgeColor);

  bool _retrying = false;

  Future<void> _retry() async {
    final retry = widget.onRetry;
    if (retry == null || _retrying) return;
    setState(() => _retrying = true);
    try {
      await retry();
    } finally {
      // Удалось — экран уже сменился; нет — снова сообщение и кнопка.
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final offline = widget.onRetry != null && !_retrying;
    return Scaffold(
      backgroundColor: _sceneEdge,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final scene = Size(constraints.maxWidth, constraints.maxHeight);
          final bottom = MediaQuery.paddingOf(context).bottom + 8;
          final fitted = SignInFrame.of(
            scene,
            panelHeight: SignInMetrics.tight.height,
            bottomInset: bottom,
          );
          final metrics = SignInMetrics.of(
            scene.height - fitted.bearsBottomY - bottom,
          );
          final (:frame, :panelTop) = fitted.settle(
            scene: scene,
            panelHeight: metrics.height,
            bottomInset: bottom,
          );
          final side = (scene.width * 0.09).clamp(20.0, 44.0);

          return Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: frame.rect.bottom - 90,
                bottom: 0,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00ECC9BC), _sceneEdge, _sceneEdge],
                      stops: [0, 0.62, 1],
                    ),
                  ),
                ),
              ),
              if (frame.rect.top > 0)
                Positioned(
                  left: frame.rect.left,
                  width: frame.rect.width,
                  top: 0,
                  height: frame.rect.top + 1,
                  child: const Image(
                    image: AssetImage('assets/ui/signin_top_edge.png'),
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              Positioned.fromRect(
                rect: frame.rect,
                child: const Image(
                  image: AssetImage('assets/ui/signin_scene.jpg'),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              Positioned(
                left: side,
                right: side,
                top: frame.taglineCenterY - frame.taglineBand / 2,
                height: frame.taglineBand,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      l10n.signInTagline,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              // Там, где на стартовой странице кнопки, — колесо и подпись.
              Positioned(
                left: side,
                right: side,
                top: panelTop,
                bottom: bottom,
                child: Center(
                  child: offline
                      ? Column(
                          key: const ValueKey('birth-offline'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.wifi_off_rounded,
                              size: 32,
                              color: AppColors.sageDark,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              l10n.birthNeedsInternet,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              key: const ValueKey('birth-retry'),
                              onPressed: _retry,
                              icon: const Icon(Icons.refresh_rounded),
                              label: Text(l10n.birthRetry),
                            ),
                          ],
                        )
                      : Column(
                          key: const ValueKey('loading'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 34,
                              height: 34,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: AppColors.sageDark,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              l10n.loadingBear,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
