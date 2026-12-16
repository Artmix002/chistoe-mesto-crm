import 'dart:convert';
import 'dart:io';

import 'package:crm/access_control.dart';
import 'package:crm/main.dart';
import 'package:crm/widgets/accounting_page.dart';
import 'package:crm/widgets/dashboard_background.dart';
import 'package:crm/widgets/overview_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('dashboard period and booking form retain the right context', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('crm-work-photos-');
    final photo = File('${directory.path}/work.png');
    photo.writeAsBytesSync(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aA1cAAAAASUVORK5CYII=',
      ),
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const files = MethodChannel('plugins.flutter.io/file_selector');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(files, (_) async => [photo.path]);
    messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(files, null);
      messenger.setMockMethodCallHandler(paths, null);
      directory.deleteSync(recursive: true);
    });
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({
      'crm_secrets_v1': jsonEncode({'crm_session_token': 'fixture'}),
    });
    SharedPreferences.setMockInitialValues({
      'crm_server_url': 'https://crm.example.test',
      'onboarding_completed': true,
      'crm_user_profiles': jsonEncode([
        {
          'id': 'owner',
          'name': 'Тестовый владелец',
          'role': 'Владелец',
          'permissions': defaultPermissionsForRole('Владелец'),
        },
        {'id': 'worker', 'name': 'Мастер смены', 'role': 'Мастер'},
      ]),
      'crm_clients': jsonEncode([
        {
          'id': 'existing',
          'name': 'Постоянный клиент',
          'lastContact': '2020-09-10',
          'phone': '+7 (999) 555-23-40',
          'car': 'Volvo XC60',
          'cars': ['Volvo XC60', 'Kia Rio'],
          'note': 'Исходная заметка в карточке',
        },
      ]),
      'service_catalog': jsonEncode([
        {
          'id': 'wash',
          'name': 'Проверочная мойка',
          'durationHours': 1,
          'category': 'Мойка',
        },
        {
          'id': 'polish',
          'name': 'Полировка кузова',
          'durationHours': 2,
          'category': 'Основные услуги',
        },
      ]),
      'crm_stock': jsonEncode([
        {'id': 'cloth', 'name': 'Тестовая салфетка', 'category': 'Расходники'},
        {
          'id': 'cleaner',
          'name': 'Тестовый очиститель',
          'category': 'Автохимия',
        },
      ]),
      'dashboard_period': 'Диапазон',
      'dashboard_period_from': '2020-09-01',
      'dashboard_period_to': '2020-09-30',
      'dashboard_revenue_plans': jsonEncode([
        {
          'id': 'sep',
          'title': 'Цель на сентябрь',
          'target': 100000,
          'from': '2020-09-01',
          'to': '2020-09-30',
        },
      ]),
    });
    await tester.pumpWidget(const CleanPlaceApp());
    await tester.pumpAndSettle();
    expect(find.text('Цель на сентябрь'), findsNothing);
    expect(find.text('Текущий месяц'), findsOneWidget);
    expect(find.text('На выбранный период план не задан.'), findsOneWidget);
    expect(find.text('Быстрые действия'), findsNothing);
    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.metaLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
      expect(find.text('Действие'), findsNWidgets(2));
      await tester.enterText(find.byType(TextField).last, 'Volvo');
      await tester.pumpAndSettle();
      expect(find.text('Постоянный клиент'), findsOneWidget);
      await tester.tap(find.text('Закрыть'));
      await tester.pumpAndSettle();
    }
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ещё'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Фон дашборда'));
    await tester.pumpAndSettle();
    expect(find.text('Призма'), findsWidgets);
    await tester.tap(find.text('Ночной залив'));
    await tester.pumpAndSettle();
    expect(
      (await SharedPreferences.getInstance()).getString(
        DashboardBackground.preferenceKey,
      ),
      DashboardBackground.midnight.name,
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<DashboardAmbientBackdrop>(
            find.byType(DashboardAmbientBackdrop),
          )
          .any(
            (backdrop) => backdrop.background == DashboardBackground.midnight,
          ),
      isTrue,
    );
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CRM').first);
    await tester.pumpAndSettle();
    expect(find.text('Текущий месяц'), findsOneWidget);
    expect(find.text('Нет клиентов по выбранным фильтрам'), findsOneWidget);
    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();
    expect(find.text('Постоянный клиент'), findsOneWidget);
    await tester.tap(find.text('Сделки').first);
    await tester.pumpAndSettle();
    expect(find.text('Нет доступных сделок'), findsOneWidget);
    expect(find.text('Текущий месяц'), findsOneWidget);
    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();
    expect(find.text('Все данные'), findsOneWidget);
    await tester.tap(find.text('Воронка'));
    await tester.pumpAndSettle();
    expect(find.text('Новый лид'), findsWidgets);
    await tester.tap(find.text('Таблица'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Дополнительные действия'));
    await tester.pumpAndSettle();
    expect(find.text('Экспорт Excel'), findsOneWidget);
    Navigator.of(tester.element(find.text('Экспорт Excel'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Бухгалтерия').first);
    await tester.pumpAndSettle();
    expect(find.byType(AccountingPage), findsOneWidget);
    expect(find.text('Маржа —'), findsOneWidget);
    await tester.tap(find.text('Текущий месяц'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Другой период'));
    await tester.pumpAndSettle();
    final today = DateTime.now();
    final picker = tester.widget<DateRangePickerDialog>(
      find.byType(DateRangePickerDialog),
    );
    expect(picker.initialDateRange?.start, DateTime(today.year, today.month));
    expect(
      picker.initialDateRange?.end,
      DateTime(today.year, today.month + 1, 0),
    );
    final pickerContext = tester.element(find.byType(DateRangePickerDialog));
    expect(Localizations.localeOf(pickerContext).languageCode, 'ru');
    Navigator.pop(pickerContext);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записи').first);
    await tester.pumpAndSettle();
    expect(find.text('Месяц'), findsOneWidget);
    await tester.tap(find.text('Дашборд').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Новая запись'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextField, 'Имя клиента');
    final phone = find.widgetWithText(TextField, 'Телефон');
    await tester.enterText(phone, '55523');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Постоянный клиент'));
    await tester.pumpAndSettle();
    expect(find.text('+7 (999) 555-23-40'), findsOneWidget);
    expect(find.text('Постоянный клиент'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Kia Rio'));
    await tester.pumpAndSettle();
    final time = find.widgetWithText(TextField, 'Время');
    await tester.enterText(time, '10:15');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Время'), findsOneWidget);
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Исполнители'), findsNothing);
    expect(find.text('Выберите позицию из справочника'), findsOneWidget);
    final catalogButton = find.text('Выбрать услугу');
    final addItem = find.text('Добавить позицию');
    Future<void> chooseService(String service) async {
      await tester.ensureVisible(catalogButton.last);
      await tester.tap(catalogButton.last);
      await tester.pumpAndSettle();
      expect(find.text('Подбор услуг'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Поиск по названию или категории'),
        service,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, service));
      await tester.pumpAndSettle();
    }

    await chooseService('Проверочная мойка');
    final price = find.widgetWithText(TextField, 'Цена, ₽');
    await tester.ensureVisible(price);
    await tester.enterText(price, '500');
    await tester.pumpAndSettle();
    expect(find.text('Итого  500 ₽', findRichText: true), findsOneWidget);
    await tester.ensureVisible(find.text('Добавить позицию'));
    await tester.tap(find.text('Добавить позицию'));
    await tester.pumpAndSettle();
    expect(price, findsNWidgets(2));
    final remove = find.byTooltip('Убрать позицию').last;
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(price, findsOneWidget);
    await tester.ensureVisible(addItem);
    await tester.tap(addItem);
    await tester.pumpAndSettle();
    await chooseService('Полировка кузова');
    await tester.ensureVisible(price.last);
    await tester.enterText(price.last, '300');
    await tester.ensureVisible(price.first);
    await tester.tap(price.first);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final created =
        jsonDecode(prefs.getString('calendar_events_cache')!) as List;
    expect(created, hasLength(1));
    expect(created.single['start']['dateTime'], contains('T10:15:00'));
    final details = created.single['extendedProperties']['private'] as Map;
    expect(details['clientId'], 'existing');
    expect(details['car'], 'Kia Rio');
    expect(details['performer'], isEmpty);
    expect(
      (jsonDecode(details['items'] as String) as List).map(
        (item) => item['type'],
      ),
      ['Услуга', 'Услуга'],
    );
    final savedClients = jsonDecode(prefs.getString('crm_clients')!) as List;
    expect(savedClients.single['note'], 'Исходная заметка в карточке');

    expect(find.text('Сводка'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            (widget.message ?? '').startsWith('Выбрать период'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Записи').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Новая запись'));
    await tester.pumpAndSettle();
    await tester.enterText(name, 'Вторая запись');
    await chooseService('Проверочная мойка');
    await tester.ensureVisible(price);
    await tester.enterText(price, '600');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Занято:'), findsOneWidget);
    expect(find.text('Вторая запись'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Поиск по записям'), findsOneWidget);
    expect(
      jsonDecode(prefs.getString('calendar_events_cache')!) as List,
      hasLength(1),
    );
    await tester.tap(find.byTooltip('Изменить'));
    await tester.pumpAndSettle();
    expect(find.text('Изменить запись'), findsOneWidget);
    await tester.ensureVisible(price.first);
    await tester.enterText(price.first, '750');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    final events =
        jsonDecode(prefs.getString('calendar_events_cache')!) as List;
    expect(events, hasLength(1));
    expect(events.single['extendedProperties']['private']['cost'], '1050');
    await tester.tap(find.byTooltip('Открыть карточку'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Закрыть запись'));
    await tester.pumpAndSettle();
    final close = find.text('Завершить запись');
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.text('Укажите исполнителей для каждой работы'), findsOneWidget);
    final owner = find.widgetWithText(FilterChip, 'Тестовый владелец').first;
    final worker = find.widgetWithText(FilterChip, 'Мастер смены').last;
    await tester.ensureVisible(owner);
    await tester.tap(owner);
    await tester.ensureVisible(worker);
    await tester.tap(worker);
    final payoutToggle = find.widgetWithText(TextButton, 'Выплаты').at(1);
    await tester.ensureVisible(payoutToggle);
    await tester.tap(payoutToggle);
    await tester.pumpAndSettle();
    final closingPayout = find.widgetWithText(TextField, 'Работнику, ₽');
    await tester.ensureVisible(closingPayout);
    await tester.enterText(closingPayout, '100');
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(
      find.text('Добавьте хотя бы одно фото выполненной работы'),
      findsOneWidget,
    );
    final addPhoto = find.text('Добавить фото');
    await tester.ensureVisible(addPhoto);
    await tester.runAsync(() async {
      await tester.tap(addPhoto);
      for (
        var attempt = 0;
        attempt < 30 &&
            !Directory('${directory.path}/content-photos').existsSync();
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
    await tester.pumpAndSettle();
    expect(find.byTooltip('Убрать фото'), findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();
    final savedDrafts =
        jsonDecode(prefs.getString('crm_content_drafts')!) as List;
    expect(savedDrafts, hasLength(1));
    expect(savedDrafts.single['title'], contains('Kia Rio'));
    expect(savedDrafts.single['photos'], hasLength(1));
    final deals = jsonDecode(prefs.getString('manual_deal_rows')!) as List;
    expect(deals.map((row) => row[4]), ['Тестовый владелец', 'Мастер смены']);
    expect(deals.map((row) => row[3]), [
      'Проверочная мойка',
      'Полировка кузова',
    ]);
    expect(
      jsonDecode(prefs.getString('calendar_events_cache')!) as List,
      isEmpty,
    );
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    expect(find.text('Поиск по записям'), findsOneWidget);
    await tester.tap(find.text('Новая запись'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(FilledButton, 'Сохранить').hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Дашборд').first);
    await tester.pumpAndSettle();
    expect(find.text('Сводка'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            (widget.message ?? '').startsWith('Выбрать период'),
      ),
      findsOneWidget,
    );
    expect(find.text('Динамика показателей'), findsOneWidget);
    expect(find.text('Быстрые действия'), findsNothing);
    final serviceRevenue = tester.widget<OverviewServiceRevenue>(
      find.byType(OverviewServiceRevenue),
    );
    expect(serviceRevenue.services.first.key, 'Проверочная мойка');
    expect(serviceRevenue.services.first.value.revenue, 750);
    final bookingAction = find.widgetWithText(FilledButton, 'Новая запись');
    final dealAction = find.widgetWithText(FilledButton, 'Новая сделка');
    final period = find.byWidgetPredicate(
      (widget) =>
          widget is Tooltip &&
          (widget.message ?? '').startsWith('Выбрать период'),
    );
    expect(
      tester.getCenter(period).dy,
      lessThan(tester.getTopLeft(bookingAction).dy),
    );
    await tester.tap(period);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Все время'));
    await tester.pumpAndSettle();
    expect(find.text('Все время'), findsOneWidget);
    await tester.tap(period);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Текущий месяц'));
    await tester.pumpAndSettle();
    expect(bookingAction.hitTestable(), findsOneWidget);
    expect(dealAction.hitTestable(), findsOneWidget);
    await tester.tap(bookingAction);
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(FilledButton, 'Сохранить').hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    await tester.tap(dealAction);
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(FilledButton, 'Добавить сделку').hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Сводка'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            (widget.message ?? '').startsWith('Выбрать период'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Зарплаты').first);
    await tester.pumpAndSettle();
    expect(find.text('Зарплаты и доли владельцев'), findsOneWidget);
    expect(find.text('Мастер смены'), findsOneWidget);
    expect(find.text('Доли владельцев'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();
    final payrollSeries = find.widgetWithText(FilterChip, 'Зарплаты');
    await Scrollable.ensureVisible(
      tester.element(payrollSeries),
      alignment: .35,
    );
    await tester.tap(payrollSeries);
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(payrollSeries).selected, isTrue);
    expect(prefs.getStringList('dashboard_chart_series'), contains('payroll'));
    final plot = find.byKey(const ValueKey('dashboard-chart-plot'));
    final dateLabels = MaterialLocalizations.of(tester.element(plot));
    expect(
      find.text(
        dateLabels.formatShortMonthDay(DateTime(today.year, today.month)),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        dateLabels.formatShortMonthDay(
          DateTime(today.year, today.month + 1, 0),
        ),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(plot);
    await tester.pumpAndSettle();
    final plotBounds = tester.getRect(plot);
    final monthDays = DateTime(today.year, today.month + 1, 0).day;
    await tester.tapAt(
      Offset(
        plotBounds.left + plotBounds.width * (today.day - 1) / (monthDays - 1),
        plotBounds.center.dy,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Выручка · 1 050 ₽'), findsOneWidget);
    expect(find.text('Зарплаты · 100 ₽'), findsOneWidget);
    final revenueSeries = find.widgetWithText(FilterChip, 'Выручка');
    await Scrollable.ensureVisible(
      tester.element(revenueSeries),
      alignment: .35,
    );
    await tester.tap(revenueSeries);
    await tester.pumpAndSettle();
    expect(find.text('Выручка · 1 050 ₽'), findsNothing);
    expect(find.text('Зарплаты · 100 ₽'), findsOneWidget);
    if (today.day > 1) {
      await Scrollable.ensureVisible(tester.element(plot), alignment: .45);
      await tester.pumpAndSettle();
      final chart = tester.getRect(plot);
      await tester.dragFrom(chart.center, Offset(-chart.width / 2 + 2, 0));
      await tester.pumpAndSettle();
      expect(find.text('Зарплаты · 0 ₽'), findsOneWidget);
    }
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Контент').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Проверочная мойка, Полировка кузова'),
      findsOneWidget,
    );
    await tester.tap(find.text('Каналы'));
    await tester.pumpAndSettle();
    expect(find.text('Яндекс Карты'), findsOneWidget);
    expect(find.text('Заглушка до запуска сайта'), findsOneWidget);
    await tester.tap(find.text('Сделки').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Новая сделка'));
    await tester.pumpAndSettle();
    final dealClient = find.widgetWithText(TextField, 'Клиент');
    await tester.enterText(dealClient, 'Постоя');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Постоянный клиент'));
    await tester.pumpAndSettle();
    expect(find.text('+7 (999) 555-23-40'), findsOneWidget);
    expect(find.text('Kia Rio'), findsWidgets);
    final dealStatus = find
        .ancestor(
          of: find.text('Статус сделки'),
          matching: find.byType(InkWell),
        )
        .last;
    await tester.ensureVisible(dealStatus);
    await tester.tap(dealStatus);
    await tester.pumpAndSettle();
    await tester.tap(find.text('В работе').last);
    await tester.pumpAndSettle();
    expect(find.text('Фото для закрытия'), findsNothing);
    final serviceLink = find.text('Выбрать услугу');
    await tester.ensureVisible(serviceLink);
    await tester.tap(serviceLink);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Поиск по названию или категории'),
      'мойка',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Проверочная мойка'));
    await tester.pumpAndSettle();
    await tester.enterText(price, '1250');
    await tester.pumpAndSettle();
    expect(find.text('Итого  1 250 ₽'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Мастер смены'));
    await tester.tap(find.widgetWithText(FilterChip, 'Мастер смены'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Работнику, ₽'), findsNothing);
    await tester.tap(find.text('Выплаты'));
    await tester.pumpAndSettle();
    final payout = find.widgetWithText(TextField, 'Работнику, ₽');
    await tester.ensureVisible(payout);
    await tester.enterText(payout, '200');
    await tester.ensureVisible(find.text('Выплаты'));
    await tester.tap(find.text('Выплаты'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    final saveDeal = find.widgetWithText(FilledButton, 'Добавить сделку');
    expect(saveDeal.hitTestable(), findsOneWidget);
    expect(find.text('Итого  1 250 ₽').hitTestable(), findsOneWidget);
    await tester.tap(saveDeal);
    await tester.pumpAndSettle();
    final savedDeal =
        (jsonDecode(prefs.getString('manual_deal_rows')!) as List).last;
    expect(savedDeal[1], 'Kia Rio');
    expect(savedDeal[3], 'Проверочная мойка');
    expect(savedDeal[9], '200');
    expect(savedDeal[16], 'В работе');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
