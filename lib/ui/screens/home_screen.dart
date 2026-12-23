import 'package:stelinda/services/premium_avatar_guide.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:stelinda/dev_tools.dart';
import 'package:flutter/material.dart';
import 'package:stelinda/models/ArticlePractice.dart';
import 'package:stelinda/models/karty_path.dart';
import 'package:stelinda/models/karty_session.dart';
import 'package:stelinda/models/responses/KartyPathResponse.dart';
import 'package:stelinda/models/responses/ProfileLearningStatsResponse.dart';
import 'package:stelinda/providers/ArticlePracticeProvider.dart';
import 'package:stelinda/providers/KartyPathProvider.dart';
import 'package:stelinda/providers/KartyProvider.dart';
import 'package:stelinda/providers/ProfileLearningStatsProvider.dart';
import 'package:stelinda/providers/QuestsProvider.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/services/KartyService.dart';
import 'package:stelinda/services/DailyReminders.dart';
import 'package:stelinda/services/GameFeedbackService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/services/app_review.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/flows/league_promotion_flow.dart';
import 'package:stelinda/ui/flows/ticketed_game_flow.dart';
import 'package:stelinda/ui/screens/karty_path_screen.dart';
import 'package:stelinda/ui/screens/karty_unit_unlock_screen.dart';
import 'package:stelinda/ui/screens/premium_screen.dart';
import 'package:stelinda/ui/widgets/Buttons/app_button_style.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/NavbarWidget.dart';
import 'package:stelinda/ui/widgets/home_top_bar.dart';
import 'package:stelinda/ui/widgets/karty_unit_header.dart';
import 'package:stelinda/ui/widgets/loading_skeleton.dart';
import 'package:stelinda/ui/widgets/practice_station_marks.dart';
import 'package:stelinda/ui/widgets/step_intro_sheet.dart';
import 'package:stelinda/ui/widgets/streak_sheet.dart';
import 'package:stelinda/ui/widgets/ticket_spend_scene.dart';
import 'package:provider/provider.dart';

/// Ana ekran Karty Yolu'nun kendisi: üstte lig · seri · bilet · koruma, altında
/// patika. Şu anki destenin iki yanında Artikel Pusulası ve Rövanş durur;
/// oyunlara buradan tek dokunuşla girilir (`docs/KARTY_PATIKA.md` §11).
///
/// Görünüş [KartyPathScreen]'de; bu ekran veriyi yükler ve tazeler, bileti
/// harcayıp oyunları açar, dönüşte sırasıyla seri penceresini, lig terfisini
/// ve ünite açılışını gösterir. Ağ hatası ekranı bozmaz; eldeki son veriyle
/// devam edilir (§3.1).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late bool _loading;
  bool _starting = false;
  bool _gameOpen = false;
  bool _isShowingLeaguePromotion = false;

  /// Bilet sahnesinin iki ucu: sayaçtan dokunulan karoya.
  final _ticketIconKey = GlobalKey();
  final _currentNodeKey = GlobalKey<TicketTargetState>();

  /// Geçmiş ünitelerin kapıları (ünite numarasıyla): pekiştirme turunda
  /// bilet dokunulan kapıya iner.
  final _gateKeys = <int, GlobalKey<TicketTargetState>>{};

  GlobalKey<TicketTargetState> _gateKey(int unit) =>
      _gateKeys.putIfAbsent(unit, () => GlobalKey<TicketTargetState>());

  /// Gelişi süren ünite; patika onu açılmamış gibi çizer.
  int? _arrivalUnit;
  bool _playArrival = false;

  /// Bu ekranda kutlaması gösterilen ünite: onay yeniden yüklenmeden önceki
  /// tazelemeler aynı kutlamayı ikinci kez açmasın.
  int? _shownUnlock;

  KartyPathResponse? _source;

  String? _sourceLocale;
  KartyPathData? _data;

  /// Debug: `SERİ` düğmesinin sıradaki sahnesi.
  int _debugScene = 0;

  static const _debugScenes = [
    'gun_100',
    'ritmi_koru',
    'harika_gidiyorsun',
    'hedefe_dogru',
    'madalyani_kazan',
    'ruzgari_yakala',
    'istikrar_guclendirir',
    'kendi_rekorun',
    'gunluk_seri',
    'serin_korundu',
    'gunluk_seri_bekliyor',
    'beyni_esnet',
    'seni_ozledik',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Sekmeler her geçişte yeniden kurulur: veri eldeyse ekran beklemeden
    // gelir, arkada tazelenir.
    _loading = context.read<KartyPathProvider>().data == null ||
        context.read<ScoreWithLivesProvider>().scoreWithLives == null ||
        context.read<ProfileLearningStatsProvider>().stats == null;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Öne gelişte başlayan, henüz bitmemiş tazeleme.
  Future<void>? _resumeRefresh;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Gece yarısı geçmiş olabilir: vadesi gelen tekrarlar ve seri değişir.
    if (state != AppLifecycleState.resumed) return;
    // iOS öne gelişi arka arkaya iki kez bildirebiliyor: canlı kayıtlarda
    // ana ekranın dört isteği aynı anda ikişer kez gitti (14 Ara 2026).
    // Süren tazeleme varsa ikincisi açılmaz. Yalnız öne gelişte: oyundan
    // dönüş kendi tazelemesini ister, oyundan önceki veriyle yetinemez.
    if (_resumeRefresh != null) return;
    final refresh = _refresh().whenComplete(() => _resumeRefresh = null);
    _resumeRefresh = refresh;
    unawaited(refresh.then((_) => _maybeShowUnlock()));
  }

  Future<void> _load() async {
    final path = context.read<KartyPathProvider>();
    final stats = context.read<ProfileLearningStatsProvider>();
    final userService = context.read<UserService>();
    // Görevler sekmesi ilk girişte de beklemesin; ana ekranı bekletmez.
    final quests = context.read<QuestsProvider>();
    if (quests.data == null) unawaited(quests.load(silent: true));
    try {
      await Future.wait([
        path.load(silent: path.data != null),
        userService.scoreWithLivesById(context),
        stats.load(context),
      ]);
    } catch (_) {
      // Üst şerit ve duraklar destek verisi; patika varsa ekran açılır.
    }
    if (!mounted) return;
    setState(() => _loading = false);
    await _maybeShowUnlock();
  }

  Future<void> _refresh() async {
    final userService = context.read<UserService>();
    final stats = context.read<ProfileLearningStatsProvider>();
    // Oyun görev ilerlemesini değiştirir, gece yarısı görevler yenilenir.
    // Beklenmez: dönüşteki pencereleri geciktirmesin.
    unawaited(context.read<QuestsProvider>().load(silent: true));
    try {
      await Future.wait([
        context.read<KartyPathProvider>().load(silent: true),
        userService.scoreWithLivesById(context),
        stats.consumePrefetchOrFetch(userService).then((fresh) {
          if (fresh != null) stats.applyFetchedStats(fresh);
        }),
      ]);
    } catch (_) {
      // Eldeki son veriyle devam.
    }
  }

  /// `Navigator.push` dönüş değeri, üst rota kapanış animasyonunu bitirmeden
  /// tamamlanabilir. Pencereler ve kutlamalar kapanan oyunun arkasında
  /// açılmasın diye ana ekranın yeniden görünmesini bekleriz.
  Future<void> _waitUntilHomeIsVisible() async {
    final animation = ModalRoute.of(context)?.secondaryAnimation;
    if (animation != null && animation.status != AnimationStatus.dismissed) {
      final completer = Completer<void>();

      void listener(AnimationStatus status) {
        if (status == AnimationStatus.dismissed && !completer.isCompleted) {
          completer.complete();
        }
      }

      animation.addStatusListener(listener);
      try {
        if (animation.status == AnimationStatus.dismissed &&
            !completer.isCompleted) {
          completer.complete();
        }
        await completer.future.timeout(const Duration(milliseconds: 800));
      } on TimeoutException {
        // Özel bir rota animasyonu durum bildirmese bile akışı kilitleme.
      } finally {
        animation.removeStatusListener(listener);
      }
    }

    if (mounted) await WidgetsBinding.instance.endOfFrame;
  }

  /// Oyunu açar; **beklenmesi şart** (§4.4): `pushNamed` route kapanınca
  /// tamamlanır, tazeleme ancak o zaman anlamlı. Tazeleme bitene kadar yeni
  /// oyun açılmaz: patikanın şu anki destesi eskimiş olabilir.
  Future<void> _openGame(
    String route, {
    Object? arguments,
    GamePortal? portal,
  }) async {
    if (_gameOpen) return;
    _gameOpen = true;
    final playedBefore =
        context.read<ScoreWithLivesProvider>().scoreWithLives?.playedToday;
    try {
      await _pushGame(route, arguments, portal);
      if (!mounted) return;
      final refreshed = _refresh();
      await _waitUntilHomeIsVisible();
      await refreshed;
    } finally {
      _gameOpen = false;
    }
    if (!mounted) return;
    await _presentAfterGame(firstGameToday: playedBefore == false);
  }

  /// İlk içerik bilet sahnesi sürerken inmeye başlar; oyun açıldığında hazır
  /// olsun, yükleniyor simgesi görünmesin.
  void _prepareGame(String route, Object? arguments) {
    if (route == '/articlepractice') {
      context.read<ArticlePracticeProvider>()
        ..configure(unit: (arguments as ArticleStepArgs?)?.unit)
        ..prepareFirstTask();
      return;
    }
    final session = arguments as KartySessionArgs?;
    context.read<KartyProvider>().prepareSession(
          context,
          unit: session?.unit.number,
          deck: session?.deck,
          reinforce: session?.reinforce ?? false,
        );
  }

  void _discardPreparedGame(String route) {
    if (route == '/articlepractice') {
      context.read<ArticlePracticeProvider>().discardPreparedTask();
    } else {
      context.read<KartyProvider>().reset();
    }
  }

  /// Bilet harcanan oyun, biletin girdiği düğümün içinden açılır.
  Future<Object?> _pushGame(
    String route,
    Object? arguments,
    GamePortal? portal,
  ) {
    final builder =
        context.findAncestorWidgetOfExactType<MaterialApp>()?.routes?[route];
    if (portal == null || builder == null) {
      // Daire açılmayacak: bilet sahnesi kaplanmayı beklemesin.
      portal?.opening.value = 1;
      return Navigator.pushNamed(context, route, arguments: arguments);
    }
    return Navigator.of(context).push<Object?>(
      GamePortalRoute<Object?>(
        settings: RouteSettings(name: route, arguments: arguments),
        builder: builder,
        portal: portal,
      ),
    );
  }

  /// Oyundan dönüşte bekleyenler, biri kapanınca sıradaki: seri penceresi,
  /// lig terfisi, ünite açılışı. Ünite en sonda çünkü kutlamasından sonra
  /// patikada gelişi oynuyor; o an üstünde başka bir şey olmamalı.
  Future<void> _presentAfterGame({required bool firstGameToday}) async {
    // An bu dönüşe ait: sorulmasa da (ekran değişti, ünite gelişi oynuyor)
    // bir sonraki oyuna kalmaz.
    final deckMoment = AppReview.instance.takeDeckMoment();
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final playedNow =
        context.read<ScoreWithLivesProvider>().scoreWithLives?.playedToday ??
            false;
    if (firstGameToday && playedNow) {
      await showStreakSheet(context);
      if (!mounted) return;
    }
    await _showPendingLeaguePromotion();
    if (!mounted) return;
    await _maybeShowUnlock();
    if (firstGameToday && playedNow) await DailyReminders.askPermissionOnce();
    if (!mounted) return;
    // Bilet penceresinden premium alındıysa avatar seçimine geçiş en sonda
    // (23 Ara 2026, kullanıcı: "oyundan çıktıktan sonra"). Ünite gelişi
    // oynuyorsa sonraki dönüşe kalır; geçiş varsa puan bu sefer istenmez.
    if (_arrivalUnit == null &&
        ModalRoute.of(context)?.isCurrent == true &&
        PremiumAvatarGuide.startDeferred()) {
      return;
    }
    if (deckMoment) await _askForReview();
  }

  /// Deste bitirip patikaya dönen kullanıcıdan, pencereler kapandıktan ve
  /// patika yerine oturduktan sonra puan istenir. Kural (ömür boyu en çok
  /// iki kez) `AppReview`'da. Ünite gelişi oynuyorsa sorulmaz.
  Future<void> _askForReview() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted || _arrivalUnit != null) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await AppReview.instance.askIfDue();
  }

  /// Giriş bedeli olan oyun: bilet harcandıysa açılır. Bilet yetmezse
  /// "bilet bitti" penceresi çıkar ve yollarından biri seçilebilir.
  Future<void> _startTicketed(
    String route, {
    Object? arguments,
    required GlobalKey<TicketTargetState> tile,
  }) async {
    if (_starting || _gameOpen) return;
    // Sahne sürerken düğüm zıplamasın.
    setState(() => _starting = true);
    TicketSpendPlayback? playback;
    try {
      final entered = await spendTicketForGame(
        context,
        playEntrance: () {
          _prepareGame(route, arguments);
          return playback =
              playTicketSpend(context, from: _ticketIconKey, to: tile);
        },
        onGoToReview: () => unawaited(_openGame('/kartyreview')),
        onGoToQuests: () =>
            NavbarWidget.requestedTab.value = NavbarWidget.questsTabIndex,
      );
      if (!mounted) return;
      if (!entered) {
        _discardPreparedGame(route);
        return;
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
    playback?.removeWhenCovered();
    await _openGame(route, arguments: arguments, portal: playback?.portal);
    // Oyun daire ekranı kaplamadan kapandıysa sahne de kalksın.
    playback?.cancel();
  }

  /// Şu anki adımın oyunu: hangi ünitenin hangi destesi (yoksa yalnız
  /// tekrar). Oyun yeni kelimeyi yalnız bu desteden ister ve bitişini sorar.
  KartySessionArgs? _session() {
    final data = _data;
    if (data == null) return null;
    for (final unit in data.units) {
      for (final step in unit.steps) {
        if (step.state != KartyStepState.current) continue;
        return KartySessionArgs(
          unit: unit,
          deck: step.deck,
          reviewCount: step.reviewCount,
          reinforce: step.reinforce,
        );
      }
    }
    return null;
  }

  Future<void> _showPendingLeaguePromotion() async {
    if (_isShowingLeaguePromotion) return;
    final promotion = context
        .read<ScoreWithLivesProvider>()
        .scoreWithLives
        ?.league
        ?.pendingPromotion;
    if (promotion == null) return;

    _isShowingLeaguePromotion = true;
    try {
      await showPendingLeaguePromotion(context);
    } finally {
      _isShowingLeaguePromotion = false;
    }
  }

  /// Bekleyen ünite açılışını gösterir: patika üniteyi açılmamış gibi
  /// çizer, kutlama ekranı açılır; DEVAM ET'ten sonra kamera üniteye kayar
  /// ve açılış patikada oynar. Ana ekran o sırada en üstte değilse (oyun
  /// açıkken tazelendiyse) dönüşte yakalanır.
  Future<void> _maybeShowUnlock({KartyUnitUnlock? simulated}) async {
    if (!mounted || _arrivalUnit != null) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final response = context.read<KartyPathProvider>().data;
    if (response == null) return;
    final unlock = simulated ?? _dataFor(response).pendingUnlock;
    if (unlock == null) return;
    if (simulated == null && _shownUnlock == unlock.unlocked.number) return;
    _shownUnlock = unlock.unlocked.number;

    setState(() => _arrivalUnit = unlock.unlocked.number);
    final kartyService = context.read<KartyService>();
    final route = MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => KartyUnitUnlockScreen(
        unlock: unlock,
        // Tasarım simülasyonu gerçek kaydı kapatmaz.
        onContinue: simulated != null
            ? () async => true
            : () async {
                final ack = await kartyService.acknowledgeUnitUnlock();
                return ack.errorCode == null;
              },
      ),
    );
    final shown = await Navigator.of(context).push(route) ?? false;
    // Kutlama ekranının çıkışı bitsin: kamera görünen patikada kaysın.
    await route.completed;
    if (!mounted) return;
    if (!shown) {
      setState(() => _arrivalUnit = null);
      return;
    }
    setState(() => _playArrival = true);
  }

  void _arrivalDone() {
    if (!mounted) return;
    setState(() {
      _arrivalUnit = null;
      _playArrival = false;
    });
  }

  /// Debug: en ileri açık ünitenin açılışını sunucuya dokunmadan oynatır
  /// (lig ekranındaki TERFİ düğmesinin karşılığı).
  void _simulateUnlock(KartyPathData data) {
    for (final unit in data.units.reversed) {
      if (unit.state == KartyUnitState.locked) continue;
      final unlock = data.unlockFor(unit.number);
      if (unlock == null) continue;
      unawaited(_maybeShowUnlock(simulated: unlock));
      return;
    }
  }

  void _debugNextScene() {
    final scene = _debugScenes[_debugScene % _debugScenes.length];
    _debugScene += 1;
    unawaited(showStreakSheet(context, sceneKey: scene));
  }

  /// Aynı yanıt her yeniden çizimde yeniden çevrilmesin: yerleşim buna bağlı.
  KartyPathData _dataFor(KartyPathResponse response) {
    final l10n = context.l10n;
    if (!identical(_source, response) || _sourceLocale != l10n.localeName) {
      _source = response;
      _sourceLocale = l10n.localeName;
      _data = KartyPathData.fromResponse(response, l10n: l10n);
    }
    return _data!;
  }

  /// Şu anki düğümün yanındaki duraklar: solda Günün tekrarı, sağda Rövanş.
  /// Artikel 24 Kas 2026'dan beri patikada kendi adımı (`KartyStep.article`).
  ///
  /// Günün tekrarı (4 Ara 2026, `docs/TEKRAR_ARASTIRMA.md`): vakti gelen
  /// tekrarlar biletsiz, 15'erli. Yeni desteyi engellemez, deste oyunu yine
  /// bir dokunuşla açılır. Vakti gelen yoksa sönük durur ve neden kapalı
  /// olduğunu söyler: bugünkü bitti ya da bugün tekrar yok. [hopDaily]:
  /// günün ilk açılışında zıplayan durak.
  KartyPathStations _stations(
    ProfileLearningStatsResponse? stats,
    KartyPathData data, {
    required bool hopDaily,
  }) {
    final l10n = context.l10n;
    final reviews = stats?.reviewPendingCount;
    final due = data.dueReviews;
    final round = math.min(due, KartySessionArgs.dailyRound);
    final done = due == 0 && data.reviewedToday;
    final unit = _currentStep()?.$1;

    return KartyPathStations(
      daily: KartyPathStation(
        title: l10n.pathDailyTitle,
        spokenName: l10n.pathDailyTitle,
        icon: (tile) => DailyReviewMark(size: tile * 0.8, done: done),
        detail: due > 0
            ? l10n.pathDailyDetail(round)
            : done
                ? l10n.pathDailyDone
                : l10n.pathDailyNone,
        onTap: due > 0 && unit != null
            ? () => unawaited(_openDaily(unit, round))
            : null,
        hop: hopDaily && due > 0,
      ),
      // Rövanş bilet harcamaz; yanlışları tekrar ederek oyuna dönüş yolu açar.
      review: KartyPathStation(
        title: l10n.introReviewTitle,
        spokenName: l10n.reviewStationSpoken,
        icon: (tile) => RevengeCardMark(size: tile * 0.76),
        detail: reviews == null
            ? ''
            : reviews > 0
                ? l10n.pathReviewStationDetail(reviews)
                : l10n.pathReviewStationEmpty,
        onTap: (reviews ?? 0) > 0 ? () => unawaited(_openReview()) : null,
      ),
    );
  }

  /// Günün tekrarı: bilet harcamadan yalnız tekrar oyunu. Kartlar her
  /// ünitenin vakti gelmiş kelimelerinden; ünite yalnız özetteki çubuk için.
  /// İlk kez açılırken ne işe yaradığını söyleyen kart çıkar.
  Future<void> _openDaily(KartyUnit unit, int count) async {
    if (_starting || _gameOpen) return;
    final go = await showStepIntroIfFirst(
      context,
      StepIntroKind.daily,
      scale: stepIntroScale(context),
    );
    if (!go || !mounted) return;
    await _openGame(
      '/kartyquiz',
      arguments: KartySessionArgs(unit: unit, reviewCount: count, daily: true),
    );
  }

  /// Rövanş: ilk kez açılırken ne işe yaradığını söyleyen kart.
  Future<void> _openReview() async {
    if (_starting || _gameOpen) return;
    final go = await showStepIntroIfFirst(
      context,
      StepIntroKind.review,
      scale: stepIntroScale(context),
    );
    if (!go || !mounted) return;
    await _openGame('/kartyreview');
  }

  /// Şu anki düğüme dokunuş: o adımın oyunu. Adımın türü ilk kez
  /// oynanacaksa önce ne işe yaradığını söyleyen kart çıkar.
  Future<void> _continueCurrent() async {
    if (_starting || _gameOpen) return;
    final current = _currentStep();
    final step = current?.$2;
    final kind = step == null
        ? null
        : step.article
            ? StepIntroKind.article
            : step.reinforce
                ? StepIntroKind.reinforce
                : step.deck != null
                    ? StepIntroKind.deck
                    : null;
    if (kind != null) {
      final unit = current!.$1;
      final go = await showStepIntroIfFirst(
        context,
        kind,
        scale: stepIntroScale(context),
        deckSize: step!.newGoal > 0 ? step.newGoal : 8,
        unlockPercent: (unit.unlockGoal * 100).round(),
      );
      if (!go || !mounted) return;
    }
    if (current != null && step!.article) {
      await _startTicketed(
        '/articlepractice',
        arguments: ArticleStepArgs(unit: current.$1.number),
        tile: _currentNodeKey,
      );
      return;
    }
    await _startTicketed(
      '/kartyquiz',
      arguments: _session(),
      tile: _currentNodeKey,
    );
  }

  /// Geçmiş ünitenin kapısına dokunuş (20 Ara 2026, kullanıcı): ünite
  /// hedefe ulaştı, patika sonraki üniteye geçti ama kelimelerin hepsi
  /// pekişmedi. Şu anki kapının turuyla aynı: bir bilet, sekiz soru, yalnız
  /// o ünitenin pekişmemiş kelimeleri. Patikadaki yer değişmez.
  Future<void> _reinforceUnit(KartyUnit unit) async {
    if (_starting || _gameOpen) return;
    final go = await showStepIntroIfFirst(
      context,
      StepIntroKind.reinforce,
      scale: stepIntroScale(context),
      unlockPercent: (unit.unlockGoal * 100).round(),
    );
    if (!go || !mounted) return;
    await _startTicketed(
      '/kartyquiz',
      arguments: KartySessionArgs(unit: unit, reinforce: true),
      tile: _gateKey(unit.number),
    );
  }

  /// Şu anki adım ve ünitesi.
  (KartyUnit, KartyStep)? _currentStep() {
    final data = _data;
    if (data == null) return null;
    for (final unit in data.units) {
      for (final step in unit.steps) {
        if (step.state == KartyStepState.current) return (unit, step);
      }
    }
    return null;
  }

  Widget _topBar(double scale) => Consumer<ScoreWithLivesProvider>(
        builder: (context, provider, _) {
          final data = provider.scoreWithLives;
          return HomeTopBar(
            scale: scale,
            streakDays: data?.streak ?? 0,
            playedToday: data?.playedToday ?? false,
            tickets: data?.lives ?? 0,
            maxTickets: data?.maxLives ?? 0,
            ticketsUnlimited: data?.isPremium ?? false,
            onStreakTap: () => unawaited(showStreakSheet(context)),
            onTicketsTap: () => unawaited(showTicketStatus(
              context,
              onGoToReview: () => unawaited(_openGame('/kartyreview')),
              onGoToQuests: () =>
                  NavbarWidget.requestedTab.value = NavbarWidget.questsTabIndex,
            )),
            ticketIconKey: _ticketIconKey,
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<KartyPathProvider>();
    final stats = context.watch<ProfileLearningStatsProvider>().stats;
    // "Buraya dokun" zıplaması yalnız bugün henüz oynanmadıysa.
    final notPlayedToday = context.select<ScoreWithLivesProvider, bool>(
      (provider) => provider.scoreWithLives?.playedToday == false,
    );
    final response = provider.data;

    if (_loading || response == null) {
      return _HomePlaceholder(
        loading: _loading || provider.status != KartyPathStatus.error,
        onRetry: () {
          setState(() => _loading = true);
          unawaited(_load());
        },
      );
    }

    final data = _dataFor(response);
    // Bekleyen açılış: kutlaması gösterilene kadar ünite açılmamış çizilir.
    // Oyundan dönüşte önce seri penceresi ve lig terfisi gelebilir; ünite
    // onların arkasında açılmış görünmesin.
    final pending = data.pendingUnlock?.unlocked.number;
    // Vakti gelen tekrar varsa günün ilk çağrısı Günün tekrarı: durak
    // zıplar, düğüm durur. Yoksa düğüm zıplar.
    final hopDaily = notPlayedToday && data.dueReviews > 0;
    final screen = KartyPathScreen(
      data: data,
      header: _topBar,
      stations: _stations(stats, data, hopDaily: hopDaily && !_starting),
      onContinue: () => unawaited(_continueCurrent()),
      currentNodeKey: _currentNodeKey,
      onReinforceUnit: (unit) => unawaited(_reinforceUnit(unit)),
      gateKeyFor: _gateKey,
      hopCurrent: notPlayedToday && !hopDaily && !_starting,
      onRefresh: () async {
        await _refresh();
        unawaited(_maybeShowUnlock());
      },
      arrivalUnit: _arrivalUnit ?? (pending != _shownUnlock ? pending : null),
      playArrival: _playArrival,
      onArrivalDone: _arrivalDone,
      onDocked: () => context.read<GameFeedbackService>().docked(),
    );
    if (!kDevTools) return screen;
    return Stack(
      children: [
        screen,
        // Solda: sağ altta "desteye dön" düğmesi beliriyor.
        Positioned(
          left: 16,
          bottom: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DebugButton(label: 'SERİ', onTap: _debugNextScene),
              const SizedBox(height: 10),
              _DebugButton(
                label: 'AÇILIŞ',
                onTap: () => _simulateUnlock(data),
              ),
              const SizedBox(height: 10),
              // Premium ekranı normalde yalnız bilet bitince açılıyor.
              _DebugButton(
                label: 'PREMİUM',
                onTap: () => PremiumScreen.open(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Debug: yayından önce kaldırılacak (CLAUDE.md §8).
class _DebugButton extends StatelessWidget {
  const _DebugButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Scaffold'un dışında; Material olmadan metin sarı çizgiyle çizilir.
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF1CB1F5),
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(color: Color(0xFF1B84B5), offset: Offset(0, 5)),
            ],
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontFamily: AppTypography.family,
              fontSize: 15,
              fontWeight: AppTypography.action,
            ),
          ),
        ),
      ),
    );
  }
}

/// İlk yükleme ve ilk yüklemede hata. Sonraki tazelemeler ekranı
/// değiştirmez, eldeki veriyle devam eder.
class _HomePlaceholder extends StatelessWidget {
  const _HomePlaceholder({required this.loading, required this.onRetry});

  final bool loading;
  final VoidCallback onRetry;

  static const _bg = Color(0xFF041227);
  static const _accent = Color(0xFF1CB1F5);
  static const _accentDepth = Color(0xFF1B84B5);
  static const _muted = Color(0xFF8FA0B5);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final scale = constraints.maxWidth / 750;
          if (loading) return _HomeSkeleton(scale: scale);
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.pathLoadFailed,
                  style: TextStyle(
                    color: _muted,
                    fontSize: 28 * scale,
                    fontWeight: AppTypography.body,
                    fontFamily: AppTypography.family,
                  ),
                ),
                SizedBox(height: 32 * scale),
                DepthPressableButton(
                  text: context.l10n.commonTryAgainCaps,
                  width: 420 * scale,
                  height: 96 * scale,
                  radius: 26 * scale,
                  shadowOffset: 10 * scale,
                  backgroundColor: _accent,
                  shadowColor: _accentDepth,
                  fontSize: 28 * scale,
                  onPressed: onRetry,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Soğuk açılışta ana ekranın kendisi, içi boş: üst şeridin iki sayacı,
/// ünite kartı ve patikanın ilk düğümleri ([KartyPathScreen] yerleşimiyle).
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton({required this.scale});

  final double scale;

  static const _face = Color(0xFF0C2244);
  static const _base = Color(0xFF07182F);

  /// İlk üç düğümün merkezi, tasarım biriminde: ünite başlığının altında,
  /// adım aralığıyla ve yolun kıvrımında (`_PathLayout`).
  static const _nodes = [Offset(360, 412), Offset(515, 596), Offset(390, 780)];
  static const _nodeWidth = 132.0;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final nodeTotal = _nodeWidth * s * 89.625 / 84.75;
    final node = AppButtonStyle.resolve(
      width: _nodeWidth * s,
      totalHeight: nodeTotal,
      legacyRadius: _nodeWidth * s * 0.29,
      legacyDepth: nodeTotal * 0.14,
      icon: true,
    );
    final headerDepth = AppButtonStyle.tileDepth(8 * s);

    Widget counter() => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SkeletonBlock(width: 62 * s, height: 62 * s, radius: 18 * s),
            SizedBox(width: 10 * s),
            SkeletonBlock(width: 40 * s, height: 34 * s, radius: 9 * s),
          ],
        );

    return SkeletonReveal(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(40 * s, 18 * s, 40 * s, 12 * s),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [counter(), counter()],
              ),
            ),
            Expanded(
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    left: 40 * s,
                    right: 40 * s,
                    top: 12 * s,
                    height: KartyUnitHeader.height * s,
                    child: _layered(
                      faceHeight: KartyUnitHeader.height * s - headerDepth,
                      depth: headerDepth,
                      radius: KartyUnitHeader.cornerRadius(s),
                    ),
                  ),
                  for (final center in _nodes)
                    Positioned(
                      left: (center.dx - _nodeWidth / 2) * s,
                      top: center.dy * s - node.faceHeight / 2,
                      width: _nodeWidth * s,
                      height: nodeTotal,
                      child: _layered(
                        faceHeight: node.faceHeight,
                        depth: node.depth,
                        radius: node.radius,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Patikanın karosu gibi: yüz ve altındaki kalınlık bandı.
  Widget _layered({
    required double faceHeight,
    required double depth,
    required double radius,
  }) {
    final corner = BorderRadius.circular(radius);
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: depth,
          height: faceHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(color: _base, borderRadius: corner),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: faceHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(color: _face, borderRadius: corner),
          ),
        ),
      ],
    );
  }
}
