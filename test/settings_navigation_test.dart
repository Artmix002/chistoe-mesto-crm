import 'package:crm/models.dart';
import 'package:crm/sync_status.dart';
import 'package:crm/widgets/dashboard_background.dart';
import 'package:crm/widgets/dashboard_shell.dart';
import 'package:crm/widgets/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('settings controls sidebar visibility without hiding settings', (
    tester,
  ) async {
    final hidden = <int>{};
    final sheet = TextEditingController();
    addTearDown(sheet.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, update) => SettingsPage(
                currentUserId: 'owner',
                userProfiles: [
                  UserProfile(id: 'owner', name: 'Владелец', role: 'Владелец'),
                ],
                onSelectUser: (_) {},
                canManageIntegrations: true,
                canBackup: true,
                canRestore: true,
                canEditMessages: true,
                isOwner: true,
                onManageServices: () async {},
                onBackup: () async {},
                onRestore: () async {},
                onManageQuickReplies: () async {},
                onSetupSync: () async {},
                onManageUsers: () async {},
                onMigrateConfiguration: () async {},
                onFullSync: () async {},
                onSwitchUser: () async {},
                onLogout: () async {},
                hasSyncCredentials: true,
                pendingChangesCount: 0,
                pendingChangesSyncing: false,
                pendingChangesSyncError: null,
                lastPendingChangesSync: null,
                syncStatus: CrmSyncStatus(
                  serverConnected: true,
                  sheetsOffline: false,
                  syncing: false,
                  pendingChanges: 0,
                  lastSuccessfulSync: null,
                ),
                integrationHealth: const [],
                onRefreshEverything: () async {},
                onUpdateApplication: () async {},
                onSyncPendingChanges: () async {},
                onExportPendingChanges: () async {},
                auditEntries: const [],
                hiddenSidebarPages: hidden,
                canViewSidebarPage: (index) => index != 8,
                onSidebarPageVisibleChanged: (index, visible) => update(() {
                  if (visible) {
                    hidden.remove(index);
                  } else {
                    hidden.add(index);
                  }
                }),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final stock = find.byKey(const ValueKey(6));
    await tester.ensureVisible(stock);
    await tester.tap(stock);
    await tester.pumpAndSettle();
    expect(hidden, contains(6));
    final settings = tester.widget<InkWell>(
      find.descendant(
        of: find.byKey(const ValueKey(7)),
        matching: find.byType(InkWell),
      ),
    );
    expect(settings.onTap, isNull);
    expect(find.byKey(const ValueKey(8)), findsNothing);
    await tester.ensureVisible(find.text('Показать все'));
    await tester.tap(find.text('Показать все'));
    await tester.pumpAndSettle();
    expect(hidden, isEmpty);
  });

  testWidgets('settings uses the dashboard background', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardShell(
          darkMode: false,
          sidebar: const SizedBox(),
          title: 'Настройки',
          now: DateTime(2026),
          hasUnreadNotifications: false,
          onOpenNotifications: () {},
          selectedPage: 7,
          body: const Text('Настройки'),
        ),
      ),
    );
    expect(find.byType(DashboardAmbientBackdrop), findsOneWidget);
  });
}
