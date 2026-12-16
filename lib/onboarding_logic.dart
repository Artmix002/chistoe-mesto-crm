class OnboardingProgress {
  const OnboardingProgress({
    required this.sheetConfigured,
    required this.calendarConfigured,
    required this.channelConfigured,
  });

  final bool sheetConfigured;
  final bool calendarConfigured;
  final bool channelConfigured;

  /// Каналы сообщений необязательны: CRM можно использовать без них.
  bool get isReadyToFinish => calendarConfigured;

  /// Индексы экранов определены в navigation.dart.
  int get nextPageIndex {
    if (!calendarConfigured) return 3;
    return 7;
  }

  String get nextStep {
    if (!calendarConfigured) return 'Подключить календарь';
    return 'Настроить каналы сообщений';
  }
}
