// These methods operate on the shared dashboard state.
// ignore_for_file: invalid_use_of_protected_member

part of 'main.dart';

extension _DashboardAccounts on _DashboardState {
  Future<int> _restoreManualDealsFromExport() async {
    try {
      final currentDir = await getApplicationDocumentsDirectory();
      final legacyHome = Platform.environment['HOME'];
      final directories = <Directory>[
        currentDir,
        if (legacyHome != null && legacyHome.isNotEmpty)
          Directory(
            '$legacyHome/Library/Containers/com.example.crm/Data/Documents',
          ),
      ];
      final exports = <File>[];
      for (final directory in directories) {
        if (!directory.existsSync()) continue;
        exports.addAll(
          (await directory.list().toList()).whereType<File>().where(
            (file) => file.path.contains('/crm-deals-'),
          ),
        );
      }
      exports.sort(
        (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
      );
      if (exports.isEmpty) return 0;
      final rows = parseCsv(await exports.first.readAsString());
      if (rows.length <= 1 ||
          rows.first.length < _DashboardState.dealHeaders.length)
        return 0;
      final restored = rows
          .skip(1)
          .map(
            (row) => row.take(_DashboardState.dealHeaders.length + 1).toList(),
          )
          .where((row) => row.any((cell) => cell.trim().isNotEmpty))
          .toList();
      if (restored.isEmpty) return 0;
      manualDealRows = restored;
      _recalculateManualDeals();
      await _saveManualDeals();
      if (mounted) setState(_rebuildDealRows);
      return restored.length;
    } catch (error) {
      CrmLogger.error(
        'Не удалось восстановить локальные сделки из CSV-экспорта',
        error: error,
        name: 'crm.persistence',
      );
      return 0;
    }
  }

  Map<String, dynamic>? get _activeAvitoAccount {
    for (final account in avitoAccounts) {
      if (account['key'] == activeAvitoAccountKey) return account;
    }
    return avitoAccounts.isEmpty ? null : avitoAccounts.first;
  }

  void _loadAvitoAccountsFromPrefs() {
    try {
      final saved = prefs.getString('avito_accounts');
      if (saved != null) {
        avitoAccounts = (jsonDecode(saved) as List)
            .whereType<Map>()
            .map((value) => Map<String, dynamic>.from(value))
            .toList();
      }
    } catch (_) {
      avitoAccounts = [];
    }
    if (avitoAccounts.isEmpty) {
      final legacyId = prefs.getString('avito_client_id') ?? '';
      final legacySecret = prefs.getString('avito_client_secret') ?? '';
      if (legacyId.isNotEmpty && legacySecret.isNotEmpty) {
        avitoAccounts = [
          {
            'key': legacyId,
            'name': 'Avito аккаунт',
            'clientId': legacyId,
            'clientSecret': legacySecret,
            'webhook': prefs.getString('avito_webhook') ?? '',
            'userId': prefs.getString('avito_user_id') ?? '',
          },
        ];
      }
    }
    activeAvitoAccountKey =
        prefs.getString('avito_active_account') ??
        (avitoAccounts.isNotEmpty
            ? avitoAccounts.first['key']?.toString()
            : null);
    if (!avitoAccounts.any(
      (account) => account['key']?.toString() == activeAvitoAccountKey,
    )) {
      activeAvitoAccountKey = avitoAccounts.isNotEmpty
          ? avitoAccounts.first['key']?.toString()
          : null;
    }
  }

  Future<void> _saveAvitoAccounts() async {
    await secretStore.write('avito_accounts', jsonEncode(avitoAccounts));
    final publicAccounts = avitoAccounts
        .map(
          (account) =>
              Map<String, dynamic>.from(account)..remove('clientSecret'),
        )
        .toList();
    await prefs.setString('avito_accounts', jsonEncode(publicAccounts));
    if (activeAvitoAccountKey != null) {
      await prefs.setString('avito_active_account', activeAvitoAccountKey!);
    }
  }

  Future<void> _loadSecureAvitoAccounts() async {
    try {
      final raw = await secretStore.read('avito_accounts');
      if (raw == null || raw.isEmpty) {
        if (avitoAccounts.any(
          (account) => (account['clientSecret'] ?? '').toString().isNotEmpty,
        )) {
          await secretStore.write('avito_accounts', jsonEncode(avitoAccounts));
          final publicAccounts = avitoAccounts
              .map(
                (account) =>
                    Map<String, dynamic>.from(account)..remove('clientSecret'),
              )
              .toList();
          await prefs.setString('avito_accounts', jsonEncode(publicAccounts));
          await prefs.remove('avito_client_secret');
        }
        return;
      }
      final secureAccounts = (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .toList();
      for (final account in avitoAccounts) {
        final key = account['key']?.toString();
        final secure = secureAccounts.cast<Map<String, dynamic>?>().firstWhere(
          (value) => value?['key']?.toString() == key,
          orElse: () => null,
        );
        if (secure != null && secure['clientSecret'] != null) {
          account['clientSecret'] = secure['clientSecret'];
        }
      }
      final publicAccounts = avitoAccounts
          .map(
            (account) =>
                Map<String, dynamic>.from(account)..remove('clientSecret'),
          )
          .toList();
      await prefs.setString('avito_accounts', jsonEncode(publicAccounts));
    } catch (_) {
      // Older installations may not have secure storage initialized yet.
    }
  }

  void _recalculateManualDeals() {
    manualDealRows = manualDealRows.map((source) {
      final row = recalculateDealRow(source);
      if (row.length < _DashboardState.dealHeaders.length) {
        row.addAll(
          List.filled(_DashboardState.dealHeaders.length - row.length, ''),
        );
      }
      if (row[21].trim().isEmpty) {
        row[21] = 'deal-${DateTime.now().microsecondsSinceEpoch}';
      }
      return row;
    }).toList();
  }
}
