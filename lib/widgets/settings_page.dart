import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../navigation.dart';
import '../sync_status.dart';
import 'dashboard_background.dart';
import 'dashboard_glass.dart';
import 'dashboard_dialog.dart';

/// Настройки подключения и локального рабочего пространства.
///
/// Экран не владеет данными: сохранение, права и синхронизация остаются в
/// dashboard, чтобы у настроек не появлялся второй источник состояния.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.currentUserId,
    required this.userProfiles,
    required this.onSelectUser,
    required this.canManageIntegrations,
    required this.canBackup,
    required this.canRestore,
    required this.canEditMessages,
    required this.isOwner,
    required this.onManageServices,
    required this.onBackup,
    required this.onRestore,
    required this.onManageQuickReplies,
    required this.onSetupSync,
    required this.onManageUsers,
    required this.onMigrateConfiguration,
    required this.onFullSync,
    required this.onSwitchUser,
    required this.onLogout,
    this.onChangePin,
    required this.hasSyncCredentials,
    required this.pendingChangesCount,
    required this.pendingChangesSyncing,
    required this.pendingChangesSyncError,
    required this.lastPendingChangesSync,
    required this.syncStatus,
    required this.integrationHealth,
    required this.onRefreshEverything,
    required this.onUpdateApplication,
    this.updateStatus,
    this.onCheckUpdate,
    required this.onSyncPendingChanges,
    required this.onExportPendingChanges,
    required this.auditEntries,
    this.onRetryConflicts,
    this.onSyncHistory,
    this.conflictsCount = 0,
    this.onSetupAi,
    this.aiConfigured = false,
    this.dashboardBackground = DashboardBackground.prism,
    this.onDashboardBackgroundChanged,
    this.onMotionChanged,
    this.hiddenSidebarPages = const {},
    this.canViewSidebarPage,
    this.onSidebarPageVisibleChanged,
  });

  final String currentUserId;
  final List<UserProfile> userProfiles;
  final ValueChanged<String> onSelectUser;
  final bool canManageIntegrations;
  final bool canBackup;
  final bool canRestore;
  final bool canEditMessages;
  final bool isOwner;
  final Future<void> Function() onManageServices;
  final Future<void> Function() onBackup;
  final Future<void> Function() onRestore;
  final Future<void> Function() onManageQuickReplies;
  final Future<void> Function() onSetupSync;
  final Future<void> Function() onManageUsers;
  final Future<void> Function() onMigrateConfiguration;
  final Future<void> Function() onFullSync;
  final Future<void> Function() onSwitchUser;
  final Future<void> Function() onLogout;
  final Future<void> Function()? onChangePin;
  final bool hasSyncCredentials;
  final int pendingChangesCount;
  final bool pendingChangesSyncing;
  final String? pendingChangesSyncError;
  final DateTime? lastPendingChangesSync;
  final CrmSyncStatus syncStatus;
  final List<IntegrationHealth> integrationHealth;
  final Future<void> Function() onRefreshEverything;
  final Future<void> Function() onUpdateApplication;
  final String? updateStatus;
  final Future<void> Function()? onCheckUpdate;
  final Future<void> Function() onSyncPendingChanges;
  final Future<void> Function() onExportPendingChanges;
  final List<AuditEntry> auditEntries;
  final Future<void> Function()? onRetryConflicts;
  final Future<void> Function()? onSyncHistory;
  final int conflictsCount;
  final Future<void> Function()? onSetupAi;
  final bool aiConfigured;
  final DashboardBackground dashboardBackground;
  final ValueChanged<CrmMotion>? onMotionChanged;
  final ValueChanged<DashboardBackground>? onDashboardBackgroundChanged;
  final Set<int> hiddenSidebarPages;
  final bool Function(int)? canViewSidebarPage;
  final void Function(int, bool)? onSidebarPageVisibleChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final muted = theme.colorScheme.onSurfaceVariant;
    final profiles = userProfiles.where((profile) => profile.active).toList();
    Widget rowAction(
      String label,
      IconData icon,
      bool enabled,
      Future<void> Function() action,
    ) => _SettingsAction(
      label: label,
      icon: icon,
      enabled: enabled,
      action: action,
    );
    final groups = [
      _panel(context, 'Рабочие настройки', [
        rowAction(
          'Список доступных услуг',
          Icons.home_repair_service_outlined,
          canManageIntegrations,
          onManageServices,
        ),
        rowAction(
          'Шаблоны быстрых ответов',
          Icons.flash_on_outlined,
          canEditMessages,
          onManageQuickReplies,
        ),
        rowAction(
          'Профили пользователей',
          Icons.manage_accounts_outlined,
          isOwner,
          onManageUsers,
        ),
        rowAction(
          aiConfigured
              ? 'Настроить AI и тест-бот'
              : 'Подключить AI для тест-бота',
          Icons.smart_toy_outlined,
          canManageIntegrations && onSetupAi != null,
          onSetupAi ?? () async {},
        ),
      ]),
      _panel(context, 'Сервер и данные', [
        rowAction(
          hasSyncCredentials
              ? 'Изменить защищённую синхронизацию'
              : 'Настроить защищённую синхронизацию',
          Icons.sync_lock,
          canManageIntegrations,
          onSetupSync,
        ),
        rowAction(
          'Перенести ключи в общий CRM-сервер',
          Icons.security_outlined,
          canManageIntegrations,
          onMigrateConfiguration,
        ),
        rowAction(
          'Выгрузить все данные CRM',
          Icons.cloud_upload_outlined,
          isOwner && hasSyncCredentials,
          onFullSync,
        ),
        rowAction(
          'Создать резервную копию',
          Icons.backup_outlined,
          canBackup,
          onBackup,
        ),
        rowAction(
          'Восстановить последнюю копию',
          Icons.restore,
          canRestore,
          onRestore,
        ),
      ]),
      _panel(context, 'Приложение', [
        if (updateStatus != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              updateStatus!,
              style: text.bodyMedium?.copyWith(color: muted),
            ),
          ),
          rowAction(
            'Проверить версию',
            Icons.refresh,
            isOwner && onCheckUpdate != null,
            onCheckUpdate ?? () async {},
          ),
        ],
        rowAction(
          'Обновить CRM',
          Icons.system_update_outlined,
          isOwner,
          onUpdateApplication,
        ),
      ]),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardReveal(
          distance: 8,
          child: _panel(context, 'Профиль и оформление', [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () => unawaited(onSwitchUser()),
                  icon: const Icon(Icons.account_circle_outlined),
                  label: Text(
                    profiles
                            .where((p) => p.id == currentUserId)
                            .firstOrNull
                            ?.name ??
                        'Профиль',
                  ),
                ),
                if (onChangePin != null)
                  OutlinedButton.icon(
                    onPressed: () => unawaited(onChangePin!()),
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('Изменить PIN'),
                  ),
                TextButton.icon(
                  onPressed: () => unawaited(onLogout()),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Выйти'),
                ),
              ],
            ),
            if (onMotionChanged != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Интенсивность анимаций'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final level in CrmMotion.values)
                          ChoiceChip(
                            label: Text(level.label),
                            selected: CrmMotion.of(context) == level,
                            onSelected: (_) => onMotionChanged!(level),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            if (onDashboardBackgroundChanged != null) ...[
              const SizedBox(height: 12),
              _SettingsAction(
                label: 'Фон дашборда',
                subtitle: dashboardBackground.label,
                icon: Icons.palette_outlined,
                enabled: true,
                action: () async {
                  final chosen = await showDialog<DashboardBackground>(
                    context: context,
                    animationStyle: dashboardDialogMotion(context),
                    builder: (_) => _DashboardBackgroundPicker(
                      selected: dashboardBackground,
                    ),
                  );
                  if (context.mounted &&
                      chosen != null &&
                      chosen != dashboardBackground) {
                    onDashboardBackgroundChanged!(chosen);
                  }
                },
              ),
            ],
          ]),
        ),
        if (onSidebarPageVisibleChanged != null) ...[
          const SizedBox(height: 16),
          DashboardReveal(
            delay: .04,
            distance: 8,
            child: _panel(context, 'Левое меню', [
              Text(
                'Выберите разделы, которые будут видны в меню. Настройка сохраняется для вашего профиля на этом устройстве.',
                style: text.bodyMedium?.copyWith(color: muted),
              ),
              const SizedBox(height: 8),
              for (final (index, page) in crmPages.indexed)
                if (canViewSidebarPage?.call(index) ?? true)
                  _SidebarVisibilityTile(
                    key: ValueKey(index),
                    title: page.title,
                    icon: crmPageIcons[index],
                    visible: !hiddenSidebarPages.contains(index),
                    locked: index == 7,
                    onChanged: (value) =>
                        onSidebarPageVisibleChanged!(index, value),
                  ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: hiddenSidebarPages.isEmpty
                      ? null
                      : () {
                          for (final index in hiddenSidebarPages.toList()) {
                            onSidebarPageVisibleChanged!(index, true);
                          }
                        },
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Показать все'),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        _healthCenter(context, muted),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 980
                ? 3
                : constraints.maxWidth >= 680
                ? 2
                : 1;
            const gap = 16.0;
            final width =
                (constraints.maxWidth - (columns - 1) * gap) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (index, group) in groups.indexed)
                  SizedBox(
                    width: width,
                    child: DashboardReveal(
                      delay: index * .05,
                      distance: 8,
                      child: group,
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        _panel(context, 'Журнал действий', [
          _syncStatus(context, muted),
          if (auditEntries.isEmpty)
            Text('Действий пока нет', style: TextStyle(color: muted)),
          for (final entry in auditEntries.reversed.take(20))
            ListTile(
              dense: true,
              leading: const Icon(Icons.history, size: 18),
              title: Text('${entry.action}: ${entry.entity}'),
              subtitle: Text(
                '${entry.details} • ${entry.date} • ${entry.actor.isEmpty ? 'Система' : entry.actor}',
              ),
            ),
        ]),
      ],
    );
  }

  Widget _panel(BuildContext context, String title, List<Widget> children) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: double.infinity,
      child: DashboardGlass(
        surface: colors.surface,
        border: colors.outlineVariant,
        padding: const EdgeInsets.all(18),
        animateHighlights: false,
        child: Material(
          color: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _healthCenter(BuildContext context, Color muted) {
    final scheme = Theme.of(context).colorScheme;
    final state = syncStatus.state;
    final stateText = switch (state) {
      CrmHealthState.connected => 'Данные синхронизированы',
      CrmHealthState.pending => 'Есть изменения для синхронизации',
      CrmHealthState.offline => 'Офлайн: используется кэш',
      CrmHealthState.error => 'Требуется действие',
      CrmHealthState.notConfigured => 'Сервер не настроен',
    };
    final overview = IntegrationHealth(name: '', state: state, detail: '');
    return _panel(context, 'Синхронизация', [
      Row(
        children: [
          Icon(overview.icon, size: 18, color: overview.color(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              stateText,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          IconButton(
            tooltip: 'Обновить всё',
            onPressed: () => unawaited(onRefreshEverything()),
            icon: const Icon(Icons.refresh, size: 18),
          ),
        ],
      ),
      if (syncStatus.lastSuccessfulSync != null)
        Text(
          'Последнее обновление: ${_formatDateTime(syncStatus.lastSuccessfulSync!)}',
          style: TextStyle(color: muted, fontSize: 12),
        ),
      if (syncStatus.error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            syncStatus.error!,
            style: TextStyle(color: scheme.error, fontSize: 12),
          ),
        ),
      const Divider(height: 24),
      for (final integration in integrationHealth)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                integration.icon,
                size: 17,
                color: integration.color(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(color: muted, fontSize: 13),
                    children: [
                      TextSpan(
                        text: integration.name,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(text: ' · ${integration.detail}'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    ]);
  }

  Widget _syncStatus(BuildContext context, Color muted) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pendingChangesCount > 0)
            Text(
              'В очереди синхронизации: $pendingChangesCount',
              style: TextStyle(color: scheme.primary),
            ),
          if (pendingChangesSyncError != null)
            Text(
              'Последняя ошибка: $pendingChangesSyncError',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.error, fontSize: 12),
            )
          else if (lastPendingChangesSync != null)
            Text(
              'Последняя синхронизация: ${_formatDateTime(lastPendingChangesSync!)}',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          if (conflictsCount > 0)
            Text(
              'Конфликтов ожидает проверки: $conflictsCount',
              style: TextStyle(color: scheme.error),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: pendingChangesSyncing
                    ? null
                    : () => unawaited(onSyncPendingChanges()),
                icon: pendingChangesSyncing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync, size: 18),
                label: Text(
                  pendingChangesSyncing ? 'Синхронизация…' : 'Синхронизировать',
                ),
              ),
              TextButton.icon(
                onPressed: () => unawaited(onExportPendingChanges()),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Экспорт очереди'),
              ),
              if (onSyncHistory != null)
                TextButton.icon(
                  onPressed: () => unawaited(onSyncHistory!()),
                  icon: const Icon(Icons.history, size: 18),
                  label: const Text('История версий'),
                ),
              if (conflictsCount > 0)
                TextButton.icon(
                  onPressed: onRetryConflicts == null || pendingChangesSyncing
                      ? null
                      : () => unawaited(onRetryConflicts!()),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Разобрать конфликты'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsAction extends StatelessWidget {
  const _SettingsAction({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.action,
    this.subtitle,
  });
  final String label;
  final String? subtitle;
  final IconData icon;
  final bool enabled;
  final Future<void> Function() action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      enabled: enabled,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.onSurface.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(
          icon,
          size: 20,
          color: enabled ? colors.primary : colors.onSurfaceVariant,
        ),
      ),
      title: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: enabled
          ? Icon(
              Icons.chevron_right_rounded,
              color: colors.onSurfaceVariant,
              size: 19,
            )
          : null,
      onTap: enabled ? () => unawaited(action()) : null,
    );
  }
}

class _SidebarVisibilityTile extends StatelessWidget {
  const _SidebarVisibilityTile({
    super.key,
    required this.title,
    required this.icon,
    required this.visible,
    required this.locked,
    required this.onChanged,
  });
  final String title;
  final IconData icon;
  final bool visible, locked;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final duration = dashboardReduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    return Semantics(
      toggled: visible,
      enabled: !locked,
      onTap: locked ? null : () => onChanged(!visible),
      label: title,
      child: ExcludeSemantics(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: locked ? null : () => onChanged(!visible),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: visible ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      if (locked)
                        Text(
                          'Всегда доступно',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  width: 46,
                  height: 27,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: visible
                        ? colors.primary.withValues(alpha: .72)
                        : colors.onSurface.withValues(alpha: .12),
                    border: Border.all(
                      color: visible ? colors.primary : colors.outlineVariant,
                    ),
                  ),
                  child: AnimatedAlign(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    alignment: visible
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: visible
                            ? colors.onPrimary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  final date =
      '${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')}.${local.year}';
  final time =
      '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  return '$date, $time';
}

class _DashboardBackgroundPicker extends StatelessWidget {
  const _DashboardBackgroundPicker({required this.selected});

  final DashboardBackground selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DashboardDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SizedBox(
        width: 560,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Фон дашборда',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Закрыть',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Flexible(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final scale =
                        MediaQuery.textScalerOf(context).scale(14) / 14;
                    final columns = constraints.maxWidth >= 450 * scale
                        ? 3
                        : constraints.maxWidth >= 220 * scale
                        ? 2
                        : 1;
                    return GridView.builder(
                      shrinkWrap: true,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        mainAxisExtent: 68 + 35 * scale,
                      ),
                      itemCount: DashboardBackground.values.length,
                      itemBuilder: (context, index) {
                        final background = DashboardBackground.values[index];
                        final active = selected == background;
                        final radius = BorderRadius.circular(14);
                        return Semantics(
                          selected: active,
                          button: true,
                          child: Material(
                            color: colors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: radius,
                              side: BorderSide(
                                color: active
                                    ? colors.primary
                                    : colors.outlineVariant,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: radius,
                              onTap: () => Navigator.pop(context, background),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: 5,
                                  children: [
                                    Expanded(
                                      child: _BackgroundPreview(
                                        background: background,
                                        selected: active,
                                      ),
                                    ),
                                    Text(
                                      background.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackgroundPreview extends StatelessWidget {
  const _BackgroundPreview({required this.background, this.selected = false});

  final DashboardBackground background;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Stack(
        fit: StackFit.expand,
        children: [
          TickerMode(
            enabled: false,
            child: DashboardAmbientBackdrop(background: background),
          ),
          if (selected)
            PositionedDirectional(
              top: 5,
              end: 5,
              child: CircleAvatar(
                radius: 11,
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                child: const Icon(Icons.check, size: 15),
              ),
            ),
        ],
      ),
    );
  }
}
