import 'package:local_notifier/local_notifier.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, rootBundle;
import 'updater/release_info.dart';
import 'updater/update_service.dart';
import 'product_operations.dart';
import 'product_cost_allocation.dart';
import 'avito_import_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'models.dart';
import 'product_sku.dart';
import 'product_sale_logic.dart';
import 'avito_product_expenses.dart';
import 'widgets/product_sale_dialog.dart';
import 'widgets/product_import_review.dart';
import 'widgets/avito_inventory_dialog.dart';
import 'app_constants.dart';
import 'avito_cache.dart';
import 'config.dart';
import 'repositories.dart';
import 'api_client.dart';
import 'schema.dart';
import 'xlsx_export.dart';
import 'permissions.dart';
import 'navigation.dart';
import 'layout.dart';
import 'finance.dart';
import 'calendar_logic.dart';
import 'crm_sync_events.dart';
import 'sync_queue.dart';
import 'sync_payload.dart';
import 'sync_status.dart';
import 'app_notification.dart';
import 'deal_logic.dart';
import 'performer_assignment.dart';
import 'client_logic.dart';
import 'widgets/unified_inbox.dart';
import 'secure_store.dart';
import 'logger.dart';
import 'stock_logic.dart';
import 'onboarding_logic.dart';
import 'reconciliation.dart';
import 'message_queue.dart';
import 'workspace_models.dart';
import 'migration_check.dart';
import 'ai_service.dart';
import 'widgets/app_sidebar.dart';
import 'widgets/calendar_components.dart';
import 'widgets/calendar_workspace.dart';
import 'widgets/calendar_visuals.dart';
import 'widgets/finance_reports.dart';
import 'oauth_pkce.dart';
import 'access_control.dart';
import 'avito_catalog.dart';
import 'auth_service.dart';
import 'widgets/offline_status_banner.dart';
import 'widgets/messenger_connection_card.dart';
import 'widgets/dashboard_shell.dart';
import 'widgets/update_notice.dart';
import 'widgets/dashboard_glass.dart';
import 'widgets/dashboard_dialog.dart';
import 'widgets/pin_change_dialog.dart';
import 'widgets/booking_form_motion.dart';
import 'widgets/dashboard_background.dart';
import 'content_draft.dart';
import 'content_publish.dart';
import 'widgets/content_workspace.dart';
import 'widgets/overview_dashboard.dart';
import 'widgets/overview_charts.dart';
import 'widgets/notification_center_dialog.dart';
import 'widgets/client_detail_dialog.dart';
import 'widgets/settings_page.dart';
import 'widgets/quick_replies_dialog.dart';
import 'widgets/accounting_page.dart';
import 'widgets/finance_intelligence_dashboard.dart';
import 'widgets/accounting_table.dart';
import 'widgets/accounting_categories_dialog.dart';
import 'widgets/local_operations_list.dart';
import 'widgets/stock_page.dart';
import 'widgets/stock_dialogs.dart';
import 'widgets/products_page.dart';
import 'widgets/product_editor_screen.dart';
import 'products_excel.dart';
import 'avito_sync_script.dart';
import 'avito_import.dart';
import 'widgets/orders_view.dart';
import 'order_labels.dart';
import 'widgets/deals_kanban_board.dart';
import 'widgets/deals_grouped_table.dart';
import 'widgets/deals_design.dart';
import 'widgets/glass_popup.dart';
import 'widgets/client_results_list.dart';
import 'widgets/telegram_inbox.dart';
import 'widgets/messaging_panels.dart';
import 'widgets/integration_diagnostics_dialog.dart';
import 'widgets/avito_connection_card.dart';
import 'widgets/calendar_connection_panel.dart';
import 'widgets/calendar_appointment_dialog.dart';
import 'widgets/booking_catalog_dialog.dart';
import 'widgets/instagram_inbox.dart';
import 'widgets/vk_inbox.dart';
import 'widgets/messages_page.dart';
import 'widgets/dashboard_workspace.dart';
import 'widgets/dashboard_insights.dart';
import 'widgets/crm_search_dialog.dart';
import 'widgets/bot_test_workspace.dart';
import 'widgets/login_screen.dart';

part 'dashboard_auth.dart';
part 'dashboard_preferences.dart';
part 'dashboard_onboarding.dart';
part 'dashboard_sync_queue.dart';
part 'dashboard_notes_bot.dart';
part 'dashboard_conflicts.dart';
part 'dashboard_local_storage.dart';
part 'dashboard_services.dart';
part 'dashboard_cloud.dart';
part 'dashboard_avito_catalog.dart';
part 'dashboard_accounts.dart';
part 'dashboard_calendar_sync.dart';
part 'dashboard_products.dart';
part 'dashboard_calendar.dart';
part 'dashboard_messenger_setup.dart';
part 'dashboard_avito_messaging.dart';
part 'dashboard_social_messaging.dart';
part 'dashboard_messaging_ui.dart';
part 'dashboard_settings.dart';
part 'dashboard_clients.dart';
part 'dashboard_stock.dart';
part 'dashboard_deals.dart';
part 'dashboard_content.dart';
part 'dashboard_accounting.dart';
part 'dashboard_orders.dart';
part 'dashboard_avito_products.dart';
part 'dashboard_product_inventory.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isMacOS || Platform.isWindows) await loadInstalledVersion();
  FlutterError.onError = (details) {
    CrmLogger.error(
      'Необработанная ошибка Flutter',
      error: details.exception,
      name: 'crm.flutter',
    );
    FlutterError.presentError(details);
  };
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    CrmLogger.error(
      'Необработанная ошибка платформы',
      error: error,
      name: 'crm.platform',
    );
    return false;
  };
  runApp(const CleanPlaceApp(liveBackground: true));
}

class _AvitoListingImport {
  const _AvitoListingImport({
    required this.itemId,
    required this.itemUrl,
    required this.title,
    required this.price,
    required this.description,
    required this.category,
    required this.categoryPath,
    required this.attributes,
    required this.article,
    required this.photos,
  });

  final String itemId;
  final String itemUrl;
  final String title;
  final double price;
  final String description;
  final String category;
  final List<String> categoryPath;
  final Map<String, String> attributes;
  final String article;
  final List<String> photos;

  factory _AvitoListingImport.fromJson(Map<String, dynamic> json) {
    final rawAttributes = json['attributes'];
    return _AvitoListingImport(
      itemId: '${json['itemId'] ?? ''}',
      itemUrl: '${json['itemUrl'] ?? ''}',
      title: '${json['title'] ?? ''}',
      price: double.tryParse('${json['price'] ?? ''}') ?? 0,
      description: '${json['description'] ?? ''}',
      category: '${json['category'] ?? ''}',
      categoryPath: (json['categoryPath'] as List? ?? const [])
          .map((value) => '$value'.trim())
          .where((value) => value.isNotEmpty)
          .toList(growable: false),
      attributes: rawAttributes is Map
          ? rawAttributes.map((key, value) => MapEntry('$key', '$value'))
          : const {},
      article: '${json['article'] ?? ''}',
      photos: (json['photos'] as List? ?? const [])
          .map((value) => value.toString())
          .where((value) => value.startsWith('http'))
          .take(10)
          .toList(),
    );
  }
}

class CleanPlaceApp extends StatefulWidget {
  const CleanPlaceApp({super.key, this.liveBackground = false});
  final bool liveBackground;

  @override
  State<CleanPlaceApp> createState() => _CleanPlaceAppState();
}

class _CleanPlaceAppState extends State<CleanPlaceApp> {
  bool darkMode = false;

  @override
  Widget build(BuildContext context) {
    final accent = darkMode ? const Color(0xFFFFB579) : const Color(0xFF974604);
    final onAccent = darkMode ? const Color(0xFF271507) : Colors.white;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) => ValueListenableBuilder<CrmMotion>(
        valueListenable: CrmMotion.current,
        child: child,
        builder: (context, level, child) {
          final media = MediaQuery.of(context);
          return MotionScope(
            live: widget.liveBackground,
            level: level,
            child: MediaQuery(
              data: media.copyWith(
                disableAnimations:
                    media.disableAnimations || level == CrmMotion.minimal,
              ),
              child: child!,
            ),
          );
        },
      ),
      title: AppConstants.appName,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      themeAnimationDuration: const Duration(milliseconds: 180),
      themeAnimationCurve: Curves.easeInOutCubic,
      theme: ThemeData(
        scaffoldBackgroundColor: darkMode
            ? const Color(0xFF000000)
            : const Color(0xFFF2F2F7),
        colorScheme:
            ColorScheme.fromSeed(
              seedColor: accent,
              brightness: darkMode ? Brightness.dark : Brightness.light,
            ).copyWith(
              primary: accent,
              onPrimary: onAccent,
              surface: darkMode ? const Color(0xFF1C1C1E) : Colors.white,
            ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
        inputDecorationTheme: InputDecorationTheme(
          isDense: true,
          filled: true,
          fillColor: darkMode ? const Color(0xFF1C1C1E) : Colors.white,
          floatingLabelBehavior: FloatingLabelBehavior.auto,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: darkMode
                  ? const Color(0xFF38383A)
                  : const Color(0xFFC6C6C8),
              width: 0.6,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: darkMode
                  ? const Color(0xFF38383A)
                  : const Color(0xFFC6C6C8),
              width: 0.6,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: accent, width: 1.4),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
          floatingLabelStyle: TextStyle(color: accent),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: onAccent,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: accent,
            side: BorderSide(
              color: darkMode
                  ? const Color(0xFF3A3A3C)
                  : const Color(0xFFD1D1D6),
              width: 0.8,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: darkMode
                ? const Color(0xFFE5E5EA)
                : const Color(0xFF3A3A3C),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: darkMode ? const Color(0xFF1C1C1E) : Colors.white,
          elevation: 14,
          shadowColor: Colors.black26,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: TextStyle(
            color: darkMode ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E),
            fontSize: 14,
          ),
        ),
        dropdownMenuTheme: DropdownMenuThemeData(
          menuStyle: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(
              darkMode ? const Color(0xFF1C1C1E) : Colors.white,
            ),
            elevation: const WidgetStatePropertyAll(12),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(vertical: 6),
            ),
          ),
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        datePickerTheme: DatePickerThemeData(
          backgroundColor: darkMode ? const Color(0xFF252932) : Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        timePickerTheme: TimePickerThemeData(
          backgroundColor: darkMode ? const Color(0xFF252932) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: darkMode ? const Color(0xFF1C1C1E) : Colors.white,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.black26,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          titleTextStyle: TextStyle(
            color: darkMode ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E),
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: darkMode
              ? const Color(0xFF2C2C2E)
              : const Color(0xFFF2F2F7),
          side: BorderSide(
            color: darkMode ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5EA),
            width: 0.6,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          labelStyle: const TextStyle(fontSize: 12),
        ),
        cardTheme: CardThemeData(
          color: darkMode ? const Color(0xFF1C1C1E) : Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          margin: EdgeInsets.zero,
        ),
        dividerTheme: DividerThemeData(
          color: darkMode ? const Color(0xFF38383A) : const Color(0xFFE5E5EA),
          thickness: 0.6,
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: darkMode
              ? const Color(0xFF2C2C2E)
              : const Color(0xFF1C1C1E),
          contentTextStyle: const TextStyle(color: Colors.white),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        listTileTheme: ListTileThemeData(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 4,
          ),
        ),
      ),
      home: Dashboard(
        darkMode: darkMode,
        onThemeChanged: (value) => setState(() => darkMode = value),
      ),
    );
  }
}

class Dashboard extends StatefulWidget {
  const Dashboard({
    super.key,
    required this.darkMode,
    required this.onThemeChanged,
  });
  final bool darkMode;
  final ValueChanged<bool> onThemeChanged;
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> with WidgetsBindingObserver {
  final UpdateService _updateService = UpdateService();
  ReleaseInfo? _availableUpdate;
  String? _updateError;
  bool _checkingUpdate = false;
  double? _updateProgress;
  Timer? _updateTimer;
  final pages = crmPages;
  final Set<String> _productStatusBusy = {};

  CrmRepository get _serverRepository =>
      CrmRepository(_apiClient, Uri.tryParse(syncEndpoint), syncToken);
  final List<Client> clients = [];
  final List<StockItem> stockItems = [];
  final List<Product> products = [];
  final List<Delivery> deliveries = [];
  final List<Order> orders = [];
  int ordersAvitoSyncedAt = 0;
  // SKU товаров, которые реально попадают в фид автозагрузки Авито.
  // Значок «на Авито» в разделе «Товары» строится по этому списку.
  final Set<String> feedSkus = {};
  bool feedSkusLoaded = false;
  Map<String, dynamic>? _avitoExpenseState;
  DateTime? _avitoExpensesFetchedAt;
  bool _avitoExpensesLoading = false;
  String _avitoExpenseProfile = '';

  // Справочник категорий Авито (дерево + поля) для формы товара.
  AvitoCatalogData? avitoCatalogData;
  bool avitoCatalogLoaded = false;
  int avitoCatalogErrors = 0;
  bool _treeLoadRequested = false;
  bool preloadingTree = false;
  int preloadDone = 0;
  int preloadTotal = 0;
  String selectedDeliveryId = '';
  bool sidebarCollapsed = false;
  Set<int> hiddenSidebarPages = {};
  final Set<String> deletedProductIds = {};
  final Set<String> deletedDeliveryIds = {};
  final Set<String> deletedOrderIds = {};
  Product? productDraft;
  final List<StockMovement> stockMovements = [];
  final List<AuditEntry> auditEntries = [];
  final SyncQueue localChangeQueue = SyncQueue();
  final Map<String, int> _cloudRevisions = {};
  final SecretStore secretStore = const SecretStore();
  final RequestCancellation _lifecycleCancellation = RequestCancellation();
  HttpServer? _ordersBridge;
  String? _avitoImportRequestId;
  String? _avitoImportItemId;
  Completer<_AvitoListingImport>? _avitoImportCompleter;
  int _avitoExtensionLastSeenAt = 0;
  String _avitoExtensionLastUrl = '';
  late final ApiClient _apiClient;
  CrmAuthService? _authService;
  bool _serverConfigurationInitialized = false;
  // У CRM нет локального анонимного режима: рабочее пространство открывается
  // только после проверки серверной сессии.
  CrmSession? _session;
  List<CrmUser> _serverUsers = [];
  bool _authLoading = true;
  String? _authError;
  String currentRole = 'Владелец';
  List<UserProfile> userProfiles = [
    UserProfile(id: 'owner', name: 'Владелец', role: 'Владелец'),
  ];
  String currentUserId = 'owner';
  UserProfile? get currentUser => userProfiles.cast<UserProfile?>().firstWhere(
    (user) => user?.id == currentUserId,
    orElse: () => null,
  );
  Map<String, String> get _permissions =>
      _session?.user.permissions ?? defaultPermissionsForRole(currentRole);
  bool get canManageIntegrations => _canEdit('integrations');
  bool _canView(String area) => area == 'settings'
      ? _session != null
      : canViewPermission(_permissions, area);
  bool _canEdit(String area) => canEditPermission(_permissions, area);
  static const clientStatuses = [
    'Новый лид',
    'Написал',
    'Записан',
    'В работе',
    'Отказался',
    'Не приехал',
    'Выполнен',
  ];
  Color get _surfaceColor =>
      widget.darkMode ? const Color(0xFF202021) : Colors.white;
  Color get _cardBorderColor =>
      widget.darkMode ? const Color(0xFF353436) : const Color(0xFFE6E2DC);
  Color get _mainTextColor =>
      widget.darkMode ? const Color(0xFFF1F3F5) : const Color(0xFF20242A);
  Color get _mutedTextColor =>
      widget.darkMode ? const Color(0xFFB7BDC7) : const Color(0xFF777D87);
  int selected = 0;
  bool loading = false;
  int _dealsRequestId = 0;
  int _accountingRequestId = 0;
  int _activeSheetLoads = 0;
  RequestCancellation? _dealsCancellation;
  RequestCancellation? _accountingCancellation;
  String? sheetError;
  bool sheetsOfflineMode = false;
  DateTime? lastSheetsSync;
  DateTime? lastDealsSync;
  String? lastDealsSheet;
  bool dealsOffline = false;
  DateTime? lastAccountingSync;
  DateTime? lastExpensesSync;
  bool accountingOffline = false;
  bool expensesOffline = false;
  bool pendingChangesSyncing = false;
  String? pendingChangesSyncError;
  DateTime? lastPendingChangesSync;
  final List<CrmNotification> notifications = [];
  String syncEndpoint = AppConfig.syncEndpoint;
  String syncToken = '';
  Map<String, String> dataSources = const {
    'deals': SheetsSchema.dealsSheet,
    'accounting': SheetsSchema.accountingSheet,
    'expenses': SheetsSchema.expensesSheet,
    'appointments': 'CRM_Appointments',
  };
  String calendarClientSecret = '';

  List<List<String>> accountingRows = [];
  int accountingPage = 0;
  static const accountingPageSize = 50;
  List<Map<String, dynamic>> businessTransactions = [];
  List<String> accountingCategories = [
    'Материалы',
    'Зарплата',
    'Аренда',
    'Реклама',
    'Налоги',
    'Прочее',
  ];
  String accountingCategoryFilter = 'Все категории';
  String clientStatusFilter = 'Все статусы';
  String clientSourceFilter = 'Все источники';
  String clientResponsibleFilter = 'Все ответственные';
  String clientContactPeriod = currentMonthPeriod;
  int crmPage = 0;
  DateTimeRange? accountingCustomPeriod;
  bool accountingAllTime = false;
  bool get accountingCurrentMonth =>
      !accountingAllTime && accountingCustomPeriod == null;
  DateTime? get accountingFrom => accountingCurrentMonth
      ? calendarMonth(now).start
      : accountingCustomPeriod?.start;
  DateTime? get accountingTo => accountingCurrentMonth
      ? calendarMonth(now).end
      : accountingCustomPeriod?.end;
  Map<String, dynamic>? closedAccountingPeriod;
  final List<Map<String, dynamic>> closedAccountingPeriods = [];
  List<List<String>> dealRows = [];
  List<List<String>> syncedDealRows = [];
  List<List<String>> expenseSheetRows = [];
  List<String> dealImportErrors = [];
  String? dealImportErrorSheet;
  List<List<String>> manualDealRows = [];
  List<Deal> typedDeals = [];
  static const dealHeaders = SheetsSchema.manualDealColumns;
  static const _hiddenDealColumns = {8, 10};
  Set<int> visibleDealCols = {0, 1, 2, 4, 5, 6, 9, 11, 12, 13, 14, 15, 16};
  double dealColWidth = 120;
  List<String> blockOrder = ['metrics', 'chart', 'services', 'insights'];
  Set<String> compactBlocks = {};
  DashboardBackground dashboardBackground = DashboardBackground.prism;
  Set<OverviewSeries> dashboardChartSeries = const {
    OverviewSeries.revenue,
    OverviewSeries.profit,
  };
  late SharedPreferences prefs;
  DateTime now = DateTime.now();
  String periodFilter = currentMonthPeriod;
  bool dealsOldestFirst = false;
  bool dealsKanban = false;
  int dealsPage = 0;
  static const dealGroupsPageSize = 20;
  int stockPage = 0;
  static const stockPageSize = 50;
  String stockSearch = '';
  String stockCategoryFilter = '';
  Timer? stockSearchDebounce;
  String? dealStatusFilter;
  DateTime? customFrom, customTo;
  Timer? clock;
  Timer? pendingChangesSyncTimer;
  Timer? automaticSyncDebounce;
  final Set<String> _autoReviewedChanges = {};
  bool _autoReviewRunning = false;
  late final CrmSyncEvents syncEvents = CrmSyncEvents(
    onChanged: () => _scheduleAutomaticSync(refreshFromCloud: true),
  );
  Timer? workspaceRefreshTimer;
  Timer? appointmentReminderTimer;
  final Set<String> sentAppointmentReminderKeys = {};
  bool preferencesLoaded = false;
  // Prevent an early user action or background callback from writing empty
  // collections before the persisted CRM data has finished loading.
  bool _crmDataLoaded = false;
  bool _workspaceRefreshInProgress = false;
  bool _productCloudRefreshInProgress = false;
  bool _workspaceSaveInProgress = false;
  bool calendarConnected = false;
  String? calendarStatus;
  String? calendarAccessToken;
  String? calendarRefreshToken;
  final _messagePanelKeys = {
    for (final channel in ['instagram', 'telegram', 'avito', 'vk'])
      channel: GlobalKey(),
  };
  final Map<String, String> messengerSecrets = {};
  List<Map<String, dynamic>> calendarEvents = [];
  final Set<String> _seenAppointmentIds = {};
  bool _appointmentNotificationsReady = false;
  List<Map<String, dynamic>> archivedCalendarEvents = [];
  List<Map<String, dynamic>> availableCalendars = [];
  String calendarId = 'primary';
  String calendarName = 'Основной календарь';
  bool calendarLoading = false;
  DateTime calendarViewDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );
  DateTime selectedCalendarDay = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  String calendarViewMode = 'Месяц';
  String calendarSearch = '';
  Timer? calendarSearchDebounce;
  Map<String, bool> messengerConnected = {
    'telegram': false,
    'vk': false,
    'instagram': false,
  };
  Map<String, String> messengerStatus = {
    'telegram': 'Не подключён',
    'vk': 'Не подключён',
    'instagram': 'Не подключён',
  };
  bool avitoConnected = false;
  bool avitoLoading = false;
  String avitoStatus = 'Не подключён';
  String? avitoAccessToken;
  String? avitoUserId;
  List<Map<String, dynamic>> avitoAccounts = [];
  String? activeAvitoAccountKey;
  int? _vkSummaryMessageId;
  final Map<String, int> _vkAppointmentMessageIds = {};
  String avitoSection = 'Чаты';
  List<String> availableServices = [
    'Химчистка салона',
    'Полировка кузова',
    'Керамика',
    'Мойка автомобиля',
  ];
  Map<String, double> serviceDurations = {};
  List<ServiceCatalogItem> serviceCatalog = [
    ServiceCatalogItem(
      id: 'service-interior',
      name: 'Химчистка салона',
      category: 'Салон',
    ),
    ServiceCatalogItem(
      id: 'service-polish',
      name: 'Полировка кузова',
      category: 'Кузов',
    ),
    ServiceCatalogItem(
      id: 'service-ceramic',
      name: 'Керамика',
      category: 'Защита кузова',
    ),
    ServiceCatalogItem(
      id: 'service-wash',
      name: 'Мойка автомобиля',
      category: 'Мойка',
    ),
  ];
  final List<StickyNote> dashboardNotes = [];
  final List<ContentDraft> contentDrafts = [];
  final List<DashboardRevenuePlan> revenuePlans = [];
  String dashboardPeriod = currentMonthPeriod;
  DateTime? dashboardCustomFrom;
  DateTime? dashboardCustomTo;
  String knowledgeBase = '''# База знаний «Чистое место»

## Правило для бота
- Отвечай только подтверждёнными фактами из этой базы.
- Если подтверждённого ответа нет — не придумывай ответ и передай вопрос сотруднику.

## Услуги
- Состав, сроки и правила работ ведутся в справочнике услуг CRM.
- Стоимость сотрудник указывает вручную в конкретной записи или сделке.

## Передача сотруднику
- Если вопроса нет в базе, сообщи CRM, что нужен ответ сотрудника.
''';
  final List<KnowledgeBaseVersion> knowledgeVersions = [];
  final List<BotConversation> botConversations = [];
  String? selectedBotConversationId;
  AiSettings aiSettings = const AiSettings();
  String aiApiKey = '';
  bool botRequestInProgress = false;
  List<Map<String, dynamic>> avitoChats = [];
  List<Map<String, dynamic>> avitoCalls = [];
  List<Map<String, dynamic>> avitoChatMessages = [];
  Map<String, dynamic>? selectedAvitoChat;
  final Set<String> loadingAvitoCallIds = {};
  final AudioPlayer avitoAudioPlayer = AudioPlayer();
  StreamSubscription<Duration>? avitoAudioPositionSubscription;
  StreamSubscription<PlayerState>? avitoAudioStateSubscription;
  String? playingAvitoCallId;
  String? playingAvitoAudioPath;
  Duration avitoAudioPosition = Duration.zero;
  Duration avitoAudioDuration = Duration.zero;
  bool avitoAudioPlaying = false;
  final Map<String, String> avitoTranscriptions = {};
  final Set<String> transcribingAvitoCallIds = {};
  final Map<String, AiTranscriptAnalysis> avitoCallAnalyses = {};
  final Set<String> analyzingAvitoCallIds = {};
  final Set<String> appliedAnalysisActions = {};
  bool avitoCacheLoading = false;
  int avitoCachedAudioCount = 0;
  int avitoCachedAudioBytes = 0;
  final TextEditingController avitoReplyController = TextEditingController();
  final TextEditingController messagesSearchController =
      TextEditingController();
  final TextEditingController crmSearchController = TextEditingController();
  String messagesSearch = '';
  Timer? crmSearchDebounce;
  Timer? messagesSearchDebounce;
  final Set<String> readMessageDialogs = {};
  final List<Map<String, String>> pendingMessages = [];
  bool pendingMessagesRetrying = false;
  Timer? pendingMessageTimer;
  final Map<String, String> messageAssignees = {};
  final Map<String, List<String>> messageTags = {};
  List<String> quickReplyTemplates = [
    'Здравствуйте! Подскажите, пожалуйста, удобное время для записи.',
    'Стоимость услуги зависит от состояния автомобиля. Пришлите фото для оценки.',
    'Спасибо за обращение! Мы скоро ответим.',
  ];
  bool vkLoading = false;
  bool telegramLoading = false;
  List<Map<String, dynamic>> telegramChats = [];
  Map<String, dynamic>? selectedTelegramChat;
  final TextEditingController telegramReplyController = TextEditingController();
  bool instagramLoading = false;
  List<Map<String, dynamic>> instagramConversations = [];
  Map<String, dynamic>? selectedInstagramConversation;
  List<Map<String, dynamic>> instagramMessages = [];
  final TextEditingController instagramReplyController =
      TextEditingController();
  int _instagramRequestId = 0;
  List<Map<String, dynamic>> vkConversations = [];
  List<Map<String, dynamic>> vkMessages = [];
  Map<String, dynamic>? selectedVkConversation;
  final TextEditingController vkReplyController = TextEditingController();
  bool resizing = false;
  Map<int, double> dealColWidths = {};
  bool wrapDealText = true;
  DateTime? fromDate, toDate;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _apiClient = ApiClient(
      timeout: AppConstants.networkTimeout,
      defaultCancellation: _lifecycleCancellation,
    );
    _updateTimer = Timer.periodic(
      const Duration(hours: 6),
      (_) => unawaited(_checkAppUpdate()),
    );
    unawaited(_startOrdersBridge());
    unawaited(
      _loadPrefs().then((_) {
        if (mounted) unawaited(_checkAppUpdate());
      }),
    );
    unawaited(_refreshAvitoAudioCacheUsage());
    avitoAudioPositionSubscription = avitoAudioPlayer.positionStream.listen((
      position,
    ) {
      if (mounted) setState(() => avitoAudioPosition = position);
    });
    avitoAudioStateSubscription = avitoAudioPlayer.playerStateStream.listen((
      state,
    ) {
      if (!mounted) return;
      setState(() {
        avitoAudioPlaying = state.playing;
        if (state.processingState == ProcessingState.completed) {
          avitoAudioPlaying = false;
          avitoAudioPosition = avitoAudioDuration;
        }
      });
    });
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = DateTime.now();
      setState(() {
        if (next.month != now.month &&
            isSameCalendarDay(selectedCalendarDay, now)) {
          calendarViewDate = calendarMonth(next).start;
          selectedCalendarDay = DateUtils.dateOnly(next);
        }
        now = next;
      });
    });
    pendingMessageTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _retryPendingMessages(),
    );
    pendingChangesSyncTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _scheduleAutomaticSync();
    });
    workspaceRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      final endpoint = Uri.tryParse(syncEndpoint);
      if (_session != null &&
          endpoint != null &&
          !Platform.environment.containsKey('FLUTTER_TEST')) {
        syncEvents.start(endpoint, syncToken);
      } else {
        syncEvents.stop();
      }
      _scheduleAutomaticSync(refreshFromCloud: true);
    });
    appointmentReminderTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(_sendScheduledAppointmentReminders()),
    );
  }

  Future<void> _startOrdersBridge() async {
    try {
      final bridge = await HttpServer.bind(InternetAddress.loopbackIPv4, 47621);
      if (!mounted) {
        await bridge.close(force: true);
        return;
      }
      _ordersBridge = bridge;
      await for (final request in bridge) {
        request.response.headers
          ..set('access-control-allow-origin', '*')
          ..set('access-control-allow-headers', 'content-type')
          ..set('access-control-allow-methods', 'POST, OPTIONS');
        if (request.method == 'OPTIONS') {
          request.response.statusCode = HttpStatus.noContent;
          await request.response.close();
          continue;
        }
        if (request.method == 'GET' &&
            request.uri.path == '/avito/orders/closed') {
          // This is a snapshot taken before Chrome starts opening cards. Only
          // terminal Avito orders can be skipped safely on the current run.
          final closedNumbers = orders
              .where(
                (order) =>
                    order.source == 'avito' &&
                    (order.status == 'done' || order.status == 'canceled'),
              )
              .map((order) => '${order.number}')
              .toSet()
              .toList();
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({'closedOrderNumbers': closedNumbers}),
          );
        } else if (request.method == 'GET' &&
            request.uri.path == '/avito/import/request') {
          final url = request.uri.queryParameters['url'] ?? '';
          final itemId = _avitoIdFromUrl(url);
          final pending =
              _avitoImportCompleter != null &&
              !_avitoImportCompleter!.isCompleted &&
              itemId.isNotEmpty &&
              itemId == _avitoImportItemId;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'pending': pending,
              if (pending) 'requestId': _avitoImportRequestId,
            }),
          );
        } else if (request.method == 'POST' &&
            request.uri.path == '/avito/extension/heartbeat') {
          try {
            final body = await utf8.decoder.bind(request).join();
            final data = jsonDecode(body);
            _avitoExtensionLastSeenAt = DateTime.now().millisecondsSinceEpoch;
            _avitoExtensionLastUrl = data is Map ? '${data['url'] ?? ''}' : '';
            request.response.headers.contentType = ContentType.json;
            request.response.write(jsonEncode({'ok': true}));
          } catch (_) {
            request.response.statusCode = HttpStatus.badRequest;
          }
        } else if (request.method == 'GET' &&
            request.uri.path == '/avito/extension/status') {
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'lastSeenAt': _avitoExtensionLastSeenAt,
              'url': _avitoExtensionLastUrl,
            }),
          );
        } else if (request.method == 'POST' &&
            request.uri.path == '/avito/import/listing') {
          try {
            final body = await utf8.decoder.bind(request).join();
            final data = jsonDecode(body);
            if (data is! Map ||
                data['requestId'] != _avitoImportRequestId ||
                data['itemId'] != _avitoImportItemId ||
                _avitoImportCompleter == null ||
                _avitoImportCompleter!.isCompleted) {
              request.response.statusCode = HttpStatus.conflict;
            } else {
              _avitoImportCompleter!.complete(
                _AvitoListingImport.fromJson(Map<String, dynamic>.from(data)),
              );
              request.response.headers.contentType = ContentType.json;
              request.response.write(jsonEncode({'ok': true}));
            }
          } catch (error) {
            request.response.statusCode = HttpStatus.badRequest;
            request.response.write(
              jsonEncode({'ok': false, 'error': '$error'}),
            );
          }
        } else if (request.method == 'POST' &&
            request.uri.path == '/avito/orders') {
          try {
            final body = await utf8.decoder.bind(request).join();
            final data = jsonDecode(body);
            final rows = data is Map ? data['orders'] : null;
            final result = rows is List
                ? _applyAvitoOrderRows(rows)
                : (added: 0, updated: 0);
            if (rows is List) {
              ordersAvitoSyncedAt = DateTime.now().millisecondsSinceEpoch;
              _enqueueCloudSnapshot('Заказ', 'Заказы из Авито (Chrome)');
            }
            await _saveCrmData();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Заказы из Chrome обновлены: новых ${result.added}, '
                    'обновлено ${result.updated}',
                  ),
                ),
              );
              setState(() {});
            }
            request.response.headers.contentType = ContentType.json;
            request.response.write(
              jsonEncode({
                'ok': true,
                'added': result.added,
                'updated': result.updated,
              }),
            );
          } catch (error) {
            request.response.statusCode = HttpStatus.badRequest;
            request.response.write(
              jsonEncode({'ok': false, 'error': '$error'}),
            );
          }
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updateTimer?.cancel();
    unawaited(_ordersBridge?.close(force: true));
    _updateService.client.close();
    _lifecycleCancellation.cancel();
    _dealsCancellation?.cancel();
    _accountingCancellation?.cancel();
    clock?.cancel();
    pendingMessageTimer?.cancel();
    pendingChangesSyncTimer?.cancel();
    automaticSyncDebounce?.cancel();
    syncEvents.stop();
    workspaceRefreshTimer?.cancel();
    appointmentReminderTimer?.cancel();
    avitoAudioPositionSubscription?.cancel();
    avitoAudioStateSubscription?.cancel();
    avitoAudioPlayer.dispose();
    avitoReplyController.dispose();
    vkReplyController.dispose();
    telegramReplyController.dispose();
    instagramReplyController.dispose();
    messagesSearchController.dispose();
    crmSearchController.dispose();
    crmSearchDebounce?.cancel();
    messagesSearchDebounce?.cancel();
    stockSearchDebounce?.cancel();
    calendarSearchDebounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleAutomaticSync(refreshFromCloud: true);
      unawaited(_refreshProductsFromCloud());
      // Бейджи «на Авито» обновляем независимо от состояния очереди.
      unawaited(_refreshFeedSkus());
      unawaited(_refreshAvitoCatalog());
      if (_usesGoogleCalendar) unawaited(_loadCalendarEvents());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_session == null) {
      return LoginScreen(
        background: dashboardBackground,
        users: _serverUsers,
        loading: _authLoading,
        error: _authError,
        initialUserId: preferencesLoaded
            ? prefs.getString('crm_current_user')
            : null,
        onLogin: _login,
        onRetry: () {
          setState(() {
            _authLoading = true;
            _authError = null;
          });
          unawaited(_initializeAuth());
        },
        onConfigureServer: () => unawaited(_configureServer()),
      );
    }
    final allowed = _firstVisiblePage();
    if (!_canView(_pagePermissionArea(selected))) selected = allowed;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _openGlobalSearch,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _openGlobalSearch,
      },
      child: Focus(
        autofocus: true,
        child: DashboardShell(
          darkMode: widget.darkMode,
          sidebarCollapsed: sidebarCollapsed,
          sidebar: _sidebar(),
          title: selected == 0 ? 'Дашборд' : pages[selected].title,
          updateNotice:
              _availableUpdate != null &&
                  currentBuild > 0 &&
                  _availableUpdate!.build > currentBuild
              ? UpdateNotice(
                  version: _availableUpdate!.version,
                  busy: _updateProgress != null,
                  onUpdate: _startUpdateFromNotice,
                )
              : null,
          now: now,
          syncing: pendingChangesSyncing,
          hasUnreadNotifications: notifications.any((item) => !item.read),
          onOpenNotifications: _showNotificationCenter,
          selectedPage: selected,
          background: dashboardBackground,
          mobileDestinations: _mobileDestinations(),
          onPageSelected: _selectPage,
          headerControl: selected == 0
              ? OverviewPeriodPicker(
                  selected: dashboardPeriod,
                  dateRange: _dashboardFrom == null || _dashboardTo == null
                      ? null
                      : '${_formatCrmDate(_dashboardFrom!)} — ${_formatCrmDate(_dashboardTo!)}',
                  options: _dashboardPeriods,
                  onChanged: (value) {
                    if (value == 'Диапазон') {
                      unawaited(_selectDashboardRange());
                      return;
                    }
                    setState(() => dashboardPeriod = value);
                  },
                )
              : null,
          bodyHandlesScrolling: selected == 5 || selected == 10,
          body: _pageBody(),
        ),
      ),
    );
  }

  int _firstVisiblePage() {
    for (var index = 0; index < pages.length; index++) {
      if (_canView(_pagePermissionArea(index)) &&
          !hiddenSidebarPages.contains(index))
        return index;
    }
    return 0;
  }

  String _pagePermissionArea(int index) => switch (index) {
    0 => 'dashboard',
    1 => 'clients',
    2 => 'deals',
    3 => 'calendar',
    4 => 'finance',
    5 => 'stock',
    6 => 'stock',
    7 => 'settings',
    8 => 'messages',
    9 => 'bot',
    10 => 'deals',
    _ => 'dashboard',
  };

  Widget _sidebar() => CrmSidebar(
    collapsed: sidebarCollapsed,
    onToggleCollapsed: () {
      setState(() => sidebarCollapsed = !sidebarCollapsed);
      unawaited(prefs.setBool('crm_sidebar_collapsed', sidebarCollapsed));
    },
    darkMode: widget.darkMode,
    onThemeChanged: (next) {
      widget.onThemeChanged(next);
      unawaited(
        SharedPreferences.getInstance().then(
          (prefs) => prefs.setBool('dark_mode', next),
        ),
      );
    },
    selected: selected,
    canView: (index) =>
        _canView(_pagePermissionArea(index)) &&
        !hiddenSidebarPages.contains(index),
    syncLabel: localChangeQueue.reviewCount > 0
        ? 'Проверка · ${localChangeQueue.reviewCount}'
        : pendingChangesSyncing
        ? 'Синхронизация…'
        : pendingChangesSyncError != null
        ? 'Нет синхронизации'
        : localChangeQueue.items.isNotEmpty
        ? 'В очереди'
        : 'Синхронизировано',
    syncColor:
        localChangeQueue.reviewCount > 0 || pendingChangesSyncError != null
        ? Colors.orange
        : Colors.tealAccent.shade400,
    onSyncStatus: () {
      _selectPage(7);
      if (localChangeQueue.reviewCount > 0) unawaited(_reviewSyncConflicts());
    },
    userName: currentUser?.name ?? _session?.user.name ?? 'Профиль',
    userRole: currentRole,
    onSwitchUser: () => unawaited(_switchUser()),
    onLogout: () => unawaited(_confirmLogout()),
    onSelect: _selectPage,
  );

  List<DashboardMobileDestination> _mobileDestinations() {
    const preferred = [0, 1, 3, 8, 2, 4, 5, 6, 10, 9, 7];
    final visible = preferred
        .where(
          (index) =>
              _canView(_pagePermissionArea(index)) &&
              !hiddenSidebarPages.contains(index),
        )
        .toList();
    final destinations = visible
        .take(4)
        .map(
          (index) => DashboardMobileDestination(
            pageIndex: index,
            label: crmPages[index].title,
            icon: crmPageIcons[index],
          ),
        )
        .toList();
    if (destinations.length >= 2 && visible.length > destinations.length) {
      destinations.add(
        const DashboardMobileDestination(
          pageIndex: -1,
          label: 'Ещё',
          icon: Icons.more_horiz,
          isMore: true,
        ),
      );
    }
    return destinations;
  }

  void _selectPage(int index) {
    setState(() => selected = index);
    if (index == 4) _loadAccounting();
    if (index == 2 || index == 0) _loadDeals();
    if (index == 3 && _usesGoogleCalendar) _loadCalendarEvents();
    if (index == 8) unawaited(_refreshMessageSources());
    if (usesCompactNavigation(MediaQuery.sizeOf(context).width)) {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  Future<void> _refreshMessageSources() async {
    final requests = <Future<void>>[
      if (messengerConnected['vk'] == true) _loadVkConversations(silent: true),
      if (messengerConnected['telegram'] == true)
        _loadTelegramUpdates(silent: true),
      if (messengerConnected['instagram'] == true)
        _loadInstagramConversations(silent: true),
      if (avitoAccounts.isNotEmpty) _connectAvito(silent: true),
    ];
    await Future.wait(requests);
  }

  Widget _pageBody() {
    if (selected == 0) return _overview();
    if (selected == 1) return _crm();
    if (selected == 3) return _appointments();
    if (selected == 2) return _deals();
    if (selected == 4) return _accounting();
    if (selected == 5) return _products();
    if (selected == 6) return _stock();
    if (selected == 7) return _settings();
    if (selected == 8) return _messages();
    if (selected == 9) return _botTest();
    if (selected == 10) return _contentWorkspace();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          pages[selected].subtitle,
          style: TextStyle(color: _mutedTextColor, fontSize: 14),
        ),
        const SizedBox(height: 26),
        Container(
          height: 300,
          decoration: BoxDecoration(
            color: _surfaceColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _cardBorderColor),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  crmPageIcons[selected.clamp(0, crmPageIcons.length - 1)],
                  size: 44,
                  color: const Color(0xFFF28C28),
                ),
                const SizedBox(height: 14),
                Text(
                  'Раздел «${pages[selected].title}» готов к настройке',
                  style: TextStyle(
                    color: _mainTextColor,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Здесь появятся данные и инструменты вашего бизнеса',
                  style: TextStyle(color: _mutedTextColor, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _overview() {
    final deals = typedDeals.where(_dashboardDealMatches).toList();
    final serviceRevenue =
        summarizeDealPerformance(deals).byService.entries
            .where(
              (entry) =>
                  entry.value.revenue.isFinite && entry.value.revenue > 0,
            )
            .toList()
          ..sort((a, b) => b.value.revenue.compareTo(a.value.revenue));
    final totals = {
      for (final metric in OverviewSeries.values)
        metric: deals.fold<double>(
          0,
          (total, deal) => total + metric.value(deal),
        ),
    };
    final monthStart = DateTime(now.year, now.month);
    final previous = previousDashboardPeriod(_dashboardFrom, _dashboardTo);
    final previousDeals = previous == null
        ? <Deal>[]
        : typedDeals
              .where(
                (deal) => isDateWithinPeriod(
                  deal.date,
                  from: previous.start,
                  to: previous.end,
                ),
              )
              .toList();
    final selectedClients = deals
        .map((deal) => deal.clientId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final oldClients = typedDeals
        .where((deal) {
          final date = parseCrmDate(deal.date);
          return date != null &&
              _dashboardFrom != null &&
              date.isBefore(_dashboardFrom!);
        })
        .map((deal) => deal.clientId)
        .toSet();
    final returning = selectedClients.where(oldClients.contains).length;
    return OverviewDashboard(
      order: blockOrder,
      compact: compactBlocks,
      onLayout: (order, compact) {
        setState(() {
          blockOrder = order;
          compactBlocks = compact;
        });
        unawaited(prefs.setStringList('dashboard_blocks', order));
        unawaited(
          prefs.setStringList('dashboard_half_width', compact.toList()),
        );
      },
      onSearch: _openGlobalSearch,
      insights: DashboardInsights(
        current: deals,
        previous: previousDeals,
        newClients: selectedClients.length - returning,
        returningClients: returning,
        daysElapsed: now.day,
        daysInPeriod: DateTime(now.year, now.month + 1, 0).day,
        isCurrentMonth:
            _dashboardFrom == monthStart &&
            dashboardPeriod == currentMonthPeriod,
      ),
      onNewAppointment: _canEdit('calendar')
          ? () => unawaited(_editCalendarEvent(null, DateUtils.dateOnly(now)))
          : null,
      onNewDeal: _canEdit('deals') ? _addManualDeal : null,
      services: serviceRevenue.isEmpty
          ? null
          : OverviewServiceRevenue(
              services: serviceRevenue.take(4).toList(),
              surfaceColor: _surfaceColor,
              borderColor: _cardBorderColor,
            ),
      chart: OverviewChart(
        deals: deals,
        from: _dashboardFrom,
        to: _dashboardTo,
        today: now,
        series: dashboardChartSeries,
        onToggle: (metric) {
          final next = {...dashboardChartSeries};
          if (!next.add(metric)) next.remove(metric);
          setState(() => dashboardChartSeries = next);
          unawaited(
            prefs.setStringList(
              'dashboard_chart_series',
              next.map((series) => series.name).toList(),
            ),
          );
        },
        surfaceColor: _surfaceColor,
        borderColor: _cardBorderColor,
      ),
      metrics: [
        for (final metric in OverviewSeries.values)
          OverviewMetric(
            title: metric.label,
            value: formatRubles(totals[metric]!),
            amount: totals[metric],
            subtitle: metricChange(
              totals[metric]!,
              previousDeals.fold<double>(
                0,
                (sum, deal) => sum + metric.value(deal),
              ),
            ),
            icon: metric.icon,
            onTap: () => unawaited(
              metric == OverviewSeries.payroll
                  ? _openDashboardPayroll(totals[metric]!)
                  : _openDashboardMetric(metric, totals[metric]!, deals),
            ),
          ),
      ],
      onOpenBusinessAccount: _openBusinessAccount,
      businessBalance: _businessBalance(),
      loading: loading,
      surfaceColor: _surfaceColor,
      borderColor: _cardBorderColor,
      mainTextColor: _mainTextColor,
      mutedTextColor: _mutedTextColor,
      workspace: DashboardWorkspace(
        notes: dashboardNotes,
        canEditNotes: _canEdit('dashboard'),
        onEditNote: (note) => unawaited(_editDashboardNote(note)),
        onDeleteNote: (note) => unawaited(_deleteDashboardNote(note)),
        onAddNote: () => unawaited(_editDashboardNote()),
        plan: _activeDashboardPlan,
        actualRevenue: _activeDashboardPlan == null
            ? _dashboardRevenue
            : _revenueForRange(
                _activeDashboardPlan!.from,
                _activeDashboardPlan!.to,
              ),
        onEditPlan: () => unawaited(_editRevenuePlan()),
        surfaceColor: _surfaceColor,
        borderColor: _cardBorderColor,
        mainTextColor: _mainTextColor,
        mutedTextColor: _mutedTextColor,
      ),
    );
  }

  DateTime? get _dashboardFrom {
    if (dashboardPeriod == currentMonthPeriod) return calendarMonth(now).start;
    if (dashboardPeriod == 'Диапазон') return dashboardCustomFrom;
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(dashboardPeriod);
    return match == null
        ? null
        : DateTime(int.parse(match.group(1)!), int.parse(match.group(2)!), 1);
  }

  DateTime? get _dashboardTo {
    if (dashboardPeriod == currentMonthPeriod) return calendarMonth(now).end;
    if (dashboardPeriod == 'Диапазон') return dashboardCustomTo;
    final from = _dashboardFrom;
    return from == null ? null : DateTime(from.year, from.month + 1, 0);
  }

  Widget _botTest() => BotTestWorkspace(
    conversations: botConversations,
    selectedConversationId: selectedBotConversationId,
    knowledgeBase: knowledgeBase,
    aiConfigured: aiSettings.enabled && aiApiKey.isNotEmpty,
    busy: botRequestInProgress,
    onCreateConversation: _createBotConversation,
    onSelectConversation: (id) async {
      selectedBotConversationId = id;
      await _saveBotConversations();
      if (mounted) setState(() {});
    },
    onRenameConversation: (conversation) =>
        unawaited(_renameBotConversation(conversation)),
    onDeleteConversation: (conversation) =>
        unawaited(_deleteBotConversation(conversation)),
    onClearConversation: (conversation) =>
        unawaited(_clearBotConversation(conversation)),
    onSend: _sendBotTestMessage,
    onMarkGood: _markBotReplyGood,
    onMarkBad: _markBotReplyBad,
    onRetryReply: _retryBotReply,
    onEditKnowledgeBase: () => unawaited(_editKnowledgeBase()),
    onAnalyzeAvito: () => unawaited(_analyzeAvitoForKnowledge()),
  );

  String _money(num value) => '${value.toStringAsFixed(0)} ₽';

  Widget _reconciliationReport() {
    final report = reconcileFinanceSources(
      deals: typedDeals.where((deal) => _accountingDateMatches(deal.date)),
      accountingRows: accountingRows,
      transactions: businessTransactions,
      from: accountingFrom,
      to: accountingTo,
    );
    return FinanceReconciliationCard(
      report: report,
      surfaceColor: _surfaceColor,
      borderColor: _cardBorderColor,
      mainTextColor: _mainTextColor,
      mutedTextColor: _mutedTextColor,
    );
  }

  double _businessBalance() =>
      businessAccountBalance(typedDeals, businessTransactions);

  bool _transactionMatches(Map<String, dynamic> item) {
    if (accountingCategoryFilter != 'Все категории' &&
        item['category']?.toString() != accountingCategoryFilter) {
      return false;
    }
    return _accountingDateMatches(item['date']?.toString() ?? '');
  }

  bool _accountingDateMatches(String date) {
    final from = accountingFrom;
    final to = accountingTo;
    return from == null ||
        to == null ||
        isDateWithinPeriod(date, from: from, to: to);
  }

  DateTime? _parseRuDate(String value) {
    final match = RegExp(
      r'^(\d{1,2})[.]([0-9]{1,2})[.]([0-9]{4})',
    ).firstMatch(value.trim());
    if (match == null) return null;
    return DateTime.tryParse(
      '${match.group(3)}-${match.group(2)!.padLeft(2, '0')}-${match.group(1)!.padLeft(2, '0')}',
    );
  }

  bool _isDateLocked(String date) => closedAccountingPeriods.any(
    (period) => isDateWithinClosedPeriod(date, period),
  );

  bool _isFinancialOperationEditable(String date) =>
      isFinancialOperationEditable(date, closedAccountingPeriods);

  String _formatCrmDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';

  void _showClosedOperationWarning(String date) {
    const message = 'Нельзя менять операцию в закрытом периоде';
    _pushNotification(CrmNotificationLevel.warning, 'Период закрыт', message);
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$message: $date')));
    }
  }

  Widget _localOperations() => LocalOperationsList(
    operations: businessTransactions
        .where(_transactionMatches)
        .toList()
        .reversed
        .toList(),
  );

  Future<void> _openBusinessAccount() async {
    // Перед открытием окна всегда обновляем данные из листа «Расходы».
    await _loadAccounting();
    if (!mounted) return;
    final amount = TextEditingController();
    final note = TextEditingController();
    final operationDate = TextEditingController(
      text: _formatCrmDate(DateTime.now()),
    );
    var category = accountingCategories.first;
    Widget dateField(BuildContext dialogContext) => TextField(
      controller: operationDate,
      keyboardType: TextInputType.datetime,
      decoration: InputDecoration(
        labelText: 'Дата операции',
        hintText: 'ДД.ММ.ГГГГ',
        suffixIcon: IconButton(
          tooltip: 'Выбрать дату',
          icon: const Icon(Icons.calendar_today_outlined),
          onPressed: () async {
            final initial = parseCrmDate(operationDate.text) ?? DateTime.now();
            final selected = await showDatePicker(
              context: dialogContext,
              initialDate: initial,
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
            );
            if (selected != null) operationDate.text = _formatCrmDate(selected);
          },
        ),
      ),
    );
    List<Map<String, dynamic>> sheetTransactions() => dealRows
        .skip(1)
        .where((r) => r.length > 11 && _num(r[11]) != 0)
        .map(
          (r) => <String, dynamic>{
            'amount': _num(r[11]),
            'comment': 'Отложено с сделки: ${dealReserveLabel(r)}',
            'date': r.isNotEmpty ? r[0] : '',
            'source': 'deal',
          },
        )
        .toList();
    final allBusinessTransactions = sortBusinessTransactionsByDate([
      ...businessTransactions,
      ...sheetTransactions(),
    ]);
    await showDialog<void>(
      context: context,
      animationStyle: dashboardDialogMotion(context),
      builder: (ctx) => DashboardAlertDialog(
        width: 710,
        title: const Text('Движения по бизнес-счёту'),
        content: SizedBox(
          width: 650,
          height: 500,
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Theme.of(
                    ctx,
                  ).colorScheme.primary.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Theme.of(
                      ctx,
                    ).colorScheme.primary.withValues(alpha: .24),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Баланс за всё время',
                      style: TextStyle(color: _mutedTextColor),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatRubles(_businessBalance()),
                      style: Theme.of(ctx).textTheme.headlineMedium?.copyWith(
                        color: _mainTextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: allBusinessTransactions.isEmpty
                    ? Center(
                        child: Text(
                          'Операций пока нет',
                          style: TextStyle(color: _mutedTextColor),
                        ),
                      )
                    : ListView.builder(
                        itemCount: allBusinessTransactions.length,
                        itemBuilder: (_, i) {
                          final x = allBusinessTransactions[i];
                          final v = (x['amount'] as num).toDouble();
                          return ListTile(
                            leading: Icon(
                              v >= 0
                                  ? Icons.arrow_downward
                                  : Icons.arrow_upward,
                              color: v >= 0 ? Colors.green : Colors.red,
                            ),
                            title: Text(
                              x['comment'].toString(),
                              style: TextStyle(color: _mainTextColor),
                            ),
                            subtitle: Text(
                              '${x['date']} • ${x['source'] == 'google_sheets'
                                  ? 'Импорт из архива'
                                  : x['source'] == 'deal'
                                  ? 'Сделка'
                                  : 'Локально'}',
                              style: TextStyle(color: _mutedTextColor),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${v >= 0 ? '+' : ''}${v.toStringAsFixed(0)} ₽',
                                ),
                                if (_canEdit('finance') &&
                                    x['source'] == 'local' &&
                                    _isFinancialOperationEditable(
                                      x['date']?.toString() ?? '',
                                    ))
                                  IconButton(
                                    tooltip: 'Удалить операцию',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                    ),
                                    onPressed: () async {
                                      final confirmed = await showDialog<bool>(
                                        context: context,
                                        builder: (d) => DashboardAlertDialog(
                                          title: const Text(
                                            'Удалить операцию?',
                                          ),
                                          content: Text(
                                            x['comment']?.toString() ??
                                                'Операция',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(d, false),
                                              child: const Text('Отмена'),
                                            ),
                                            ElevatedButton(
                                              onPressed: () =>
                                                  Navigator.pop(d, true),
                                              child: const Text('Удалить'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirmed == true && mounted) {
                                        businessTransactions.remove(x);
                                        await prefs.setString(
                                          'business_transactions',
                                          jsonEncode(businessTransactions),
                                        );
                                        if (mounted) setState(() {});
                                        _audit(
                                          'Удалён',
                                          'Финансовая операция',
                                          x['comment']?.toString() ?? '',
                                        );
                                      }
                                    },
                                  ),
                                if (_canEdit('finance') &&
                                    x['source'] == 'local' &&
                                    !_isFinancialOperationEditable(
                                      x['date']?.toString() ?? '',
                                    ))
                                  const Tooltip(
                                    message:
                                        'Операция находится в закрытом периоде',
                                    child: Icon(Icons.lock_outline, size: 18),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Закрыть'),
          ),
          ElevatedButton.icon(
            onPressed: !_canEdit('finance')
                ? null
                : () async {
                    final v = await showDialog<double>(
                      context: ctx,
                      builder: (d) => DashboardAlertDialog(
                        title: const Text('Новый расход'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(
                              controller: note,
                              decoration: const InputDecoration(
                                labelText: 'Название расхода',
                              ),
                            ),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              initialValue: category,
                              items: accountingCategories
                                  .map(
                                    (c) => DropdownMenuItem(
                                      value: c,
                                      child: Text(c),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => category = v ?? category,
                              decoration: const InputDecoration(
                                labelText: 'Категория',
                              ),
                            ),
                            TextField(
                              controller: amount,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Сумма, ₽',
                              ),
                            ),
                            const SizedBox(height: 10),
                            dateField(d),
                          ],
                        ),
                        actions: [
                          ElevatedButton(
                            onPressed: () => Navigator.pop(
                              d,
                              double.tryParse(amount.text.replaceAll(',', '.')),
                            ),
                            child: const Text('Сохранить'),
                          ),
                        ],
                      ),
                    );
                    if (!mounted) return;
                    final date = operationDate.text.trim();
                    if (v != null && v > 0 && parseCrmDate(date) == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Укажите дату в формате ДД.ММ.ГГГГ'),
                        ),
                      );
                      return;
                    }
                    if (v != null &&
                        v > 0 &&
                        !_isFinancialOperationEditable(date)) {
                      _showClosedOperationWarning(date);
                      return;
                    }
                    if (v != null && v > 0) {
                      businessTransactions.add({
                        'id': 'local-${DateTime.now().microsecondsSinceEpoch}',
                        'amount': -v,
                        'comment': note.text.trim().isEmpty
                            ? 'Расход'
                            : note.text.trim(),
                        'category': category,
                        'date': date,
                        'source': 'local',
                      });
                      await prefs.setString(
                        'business_transactions',
                        jsonEncode(businessTransactions),
                      );
                      if (mounted) setState(() {});
                      _audit('Добавлен', 'Расход', note.text.trim());
                      amount.clear();
                      note.clear();
                    }
                  },
            icon: const Icon(Icons.add),
            label: const Text('Добавить расход'),
          ),
          ElevatedButton.icon(
            onPressed: !_canEdit('finance')
                ? null
                : () async {
                    final v = await showDialog<double>(
                      context: ctx,
                      builder: (d) => DashboardAlertDialog(
                        title: const Text('Новое пополнение'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(
                              controller: note,
                              decoration: const InputDecoration(
                                labelText: 'Название дохода',
                              ),
                            ),
                            TextField(
                              controller: amount,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Сумма, ₽',
                              ),
                            ),
                            const SizedBox(height: 10),
                            dateField(d),
                            DropdownButtonFormField<String>(
                              initialValue: category,
                              items: accountingCategories
                                  .map(
                                    (c) => DropdownMenuItem(
                                      value: c,
                                      child: Text(c),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => category = v ?? category,
                              decoration: const InputDecoration(
                                labelText: 'Категория',
                              ),
                            ),
                          ],
                        ),
                        actions: [
                          ElevatedButton(
                            onPressed: () => Navigator.pop(
                              d,
                              double.tryParse(amount.text.replaceAll(',', '.')),
                            ),
                            child: const Text('Сохранить'),
                          ),
                        ],
                      ),
                    );
                    if (!mounted) return;
                    final date = operationDate.text.trim();
                    if (v != null && v > 0 && parseCrmDate(date) == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Укажите дату в формате ДД.ММ.ГГГГ'),
                        ),
                      );
                      return;
                    }
                    if (v != null &&
                        v > 0 &&
                        !_isFinancialOperationEditable(date)) {
                      _showClosedOperationWarning(date);
                      return;
                    }
                    if (v != null && v > 0) {
                      businessTransactions.add({
                        'id': 'local-${DateTime.now().microsecondsSinceEpoch}',
                        'amount': v,
                        'comment': note.text.trim().isEmpty
                            ? 'Пополнение'
                            : note.text.trim(),
                        'category': category,
                        'date': date,
                        'source': 'local',
                      });
                      await prefs.setString(
                        'business_transactions',
                        jsonEncode(businessTransactions),
                      );
                      if (mounted) setState(() {});
                      _audit('Добавлен', 'Доход', note.text.trim());
                      amount.clear();
                      note.clear();
                    }
                  },
            icon: const Icon(Icons.add_circle_outline),
            label: const Text('Добавить доход'),
          ),
        ],
      ),
    );
    amount.dispose();
    note.dispose();
    operationDate.dispose();
  }
}
