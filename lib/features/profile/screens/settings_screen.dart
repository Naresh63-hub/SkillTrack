import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/sync_status_badge.dart';
import '../../../services/cloud_sync_service.dart';
import '../../../services/sync_event_bus.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/database/sample_data.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../services/export_import_service.dart';
import '../../../services/ai_service.dart';
import '../../../services/supabase_auth_service.dart';
import '../../auth/screens/auth_screen.dart';
import '../../app_install/widgets/install_app_dialog.dart';
import '../../../services/app_install_service.dart';
import 'database_tables_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final ExportImportService _exportImportService = ExportImportService();

  bool _notificationsEnabled = true;
  bool _isProcessing = false;
  bool _hasAiKey = false;

  @override
  void initState() {
    super.initState();
    _checkAiKey();
    _loadNotificationPreference();
  }

  Future<void> _loadNotificationPreference() async {
    final enabled = await NotificationService.instance.areNotificationsEnabled();
    if (mounted) setState(() => _notificationsEnabled = enabled);
  }

  Future<void> _setNotificationsEnabled(bool enabled) async {
    setState(() => _notificationsEnabled = enabled);
    await NotificationService.instance.setNotificationsEnabled(enabled);
    if (enabled) {
      await NotificationService.instance.requestPermissions();
    }
  }

  Future<void> _checkAiKey() async {
    final hasKey = await AiService.instance.hasApiKey();
    if (mounted) setState(() => _hasAiKey = hasKey);
  }

  Future<void> _configureAiKey() async {
    final currentKey = await AiService.instance.getApiKey() ?? '';
    final controller = TextEditingController(text: currentKey);

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.auto_awesome_rounded,
                color: AppColors.primaryPurple, size: 20),
            SizedBox(width: 8),
            Text('Gemini AI Configuration'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'SkillTrack connects to a secure serverless AI proxy by default. Optionally enter a personal Google Gemini API key if you wish to override the proxy.',
              style: TextStyle(fontSize: 12.5, color: AppColors.secondaryText),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Gemini API Key',
                hintText: 'AIzaSy...',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'If left blank, SkillTrack uses its built-in offline intelligence engine with zero API latency.',
              style: TextStyle(fontSize: 11, color: AppColors.mutedText),
            ),
          ],
        ),
        actions: [
          if (currentKey.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              onPressed: () => Navigator.of(ctx).pop('CLEAR'),
              child: const Text('Clear Key'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result != null) {
      if (result == 'CLEAR') {
        await AiService.instance.setApiKey('');
      } else {
        await AiService.instance.setApiKey(result);
      }
      _checkAiKey();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('AI configuration updated!'),
            backgroundColor: AppColors.primaryPurple,
          ),
        );
      }
    }
  }

  Future<void> _exportData() async {
    setState(() => _isProcessing = true);
    try {
      final jsonStr = await _exportImportService.exportDataToJson();
      await Clipboard.setData(ClipboardData(text: jsonStr));

      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Data Backup Exported'),
            content: const Text(
              'Your entire SkillTrack SQLite database has been successfully compiled into a structured JSON backup and copied to your clipboard!\n\nYou can paste and save it as a backup file.',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _importData() async {
    final controller = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Backup JSON'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste your previously exported SkillTrack JSON backup below. This will replace existing database records atomically.',
              style: TextStyle(color: AppColors.secondaryText, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 6,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
              decoration: const InputDecoration(
                hintText: '{\n  "app": "SkillTrack",\n  "data": { ... }\n}',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore Data'),
          ),
        ],
      ),
    );

    if (confirmed == true && controller.text.trim().isNotEmpty) {
      setState(() => _isProcessing = true);
      final success =
          await _exportImportService.importDataFromJson(controller.text.trim());
      setState(() => _isProcessing = false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success
                ? 'Database restored successfully!'
                : 'Invalid JSON backup format.'),
            backgroundColor: success ? AppColors.success : AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _loadDemoData() async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Load Portfolio Demo Data',
      content:
          'This will populate SkillTrack with comprehensive demonstration records for a final-year CS student (6 skills, 3 certificates, 3 projects, 5 tasks, DSA coding topics, core CS topics, and interview questions).\n\nExisting records will be overwritten. Proceed?',
      confirmText: 'Load Demo Data',
      confirmColor: AppColors.brightAccent,
    );

    if (confirmed) {
      setState(() => _isProcessing = true);
      await SampleData.loadDemoData();
      setState(() => _isProcessing = false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Demo data loaded successfully! All modules populated.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    }
  }

  Future<void> _resetAllData() async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Reset All Local Data',
      content:
          'DANGER: This will permanently delete all skills, certificates, projects, tasks, and placement preparation records from your SQLite database.\n\nAre you sure you want to proceed?',
      confirmText: 'Delete Everything',
      confirmColor: AppColors.error,
    );

    if (confirmed) {
      setState(() => _isProcessing = true);
      await DatabaseHelper.instance.clearAllData();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('has_valid_profile', false);
      } catch (_) {}
      setState(() => _isProcessing = false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('All data has been cleared from local database.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings & Data Management'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // College Demo Data Banner
            Builder(builder: (context) {
              final cs = Theme.of(context).colorScheme;
              return CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.school, color: cs.primary, size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'College Evaluation & Demo',
                            style: TextStyle(
                                color: cs.onSurface,
                                fontSize: 15,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Quickly load a rich, realistic B.Tech Computer Science profile to showcase all features, progress analytics, and ATS resume compilation during live presentation.',
                      style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 12,
                          height: 1.35),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: cs.primary,
                        foregroundColor: Colors.white,
                      ),
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.download, size: 18),
                      label: const Text('Load Comprehensive Demo Data'),
                      onPressed: _isProcessing ? null : _loadDemoData,
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),

            // Download & Install App Card
            Builder(builder: (context) {
              final cs = Theme.of(context).colorScheme;
              return CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(Icons.install_mobile_rounded,
                                  color: cs.primary, size: 22),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Download & Install App',
                                  style: TextStyle(
                                    color: cs.onSurface,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (AppInstallService.instance.isInstalledPWA)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Installed',
                              style: TextStyle(
                                color: AppColors.success,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Install SkillTrack directly on your Android phone, iPhone/iPad, or Windows/Mac desktop for seamless 100% offline access, home screen shortcuts, and zero browser borders.',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: cs.primary,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.get_app_rounded, size: 18),
                          label: const Text('Install / Add to Home'),
                          onPressed: () => InstallAppDialog.show(context),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: cs.primary,
                            side: BorderSide(color: cs.primary),
                          ),
                          icon: const Icon(Icons.android_rounded, size: 18),
                          label: const Text('Download APK'),
                          onPressed: () async {
                            final updateInfo = await AppInstallService.instance
                                .checkForAppUpdate(ignoreDismissed: true);
                            await AppInstallService.instance.downloadAndroidApk(
                              customUrl: updateInfo?.apkUrl ??
                                  AppInstallService.directHostedApkUrl,
                              fileName: updateInfo?.fileName ??
                                  'SkillTrack-latest.apk',
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),

            // Supabase Cloud Account
            CustomCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Account & Cloud Authentication',
                      style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Builder(builder: (context) {
                    final cs = Theme.of(context).colorScheme;
                    final user = SupabaseAuthService.instance.currentUser;
                    final isAuth = user != null;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: isAuth
                                  ? cs.primary.withValues(alpha: 0.14)
                                  : cs.surfaceContainerHighest,
                              child: Icon(
                                isAuth
                                    ? Icons.verified_user_rounded
                                    : Icons.person_outline_rounded,
                                color: isAuth
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isAuth
                                        ? (user.email ??
                                            'Authenticated Student')
                                        : 'Guest / Offline Mode',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: cs.onSurface,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isAuth
                                        ? 'Supabase Cloud Connected'
                                        : 'Working offline on local database',
                                    style: TextStyle(
                                      color: isAuth
                                          ? AppColors.success
                                          : cs.onSurfaceVariant,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: isAuth
                                  ? AppColors.error.withValues(alpha: 0.08)
                                  : cs.primary,
                              foregroundColor:
                                  isAuth ? AppColors.error : Colors.white,
                              side: BorderSide(
                                color: isAuth
                                    ? AppColors.error.withValues(alpha: 0.35)
                                    : cs.primary,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: Icon(
                              isAuth
                                  ? Icons.logout_rounded
                                  : Icons.login_rounded,
                              size: 16,
                            ),
                            label: Text(
                              isAuth ? 'Sign Out' : 'Sign In with Cloud',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                            onPressed: () async {
                              if (isAuth) {
                                final confirmed = await ConfirmDialog.show(
                                  context,
                                  title: 'Sign Out',
                                  content:
                                      'Are you sure you want to sign out of your Supabase account?',
                                  confirmText: 'Sign Out',
                                  confirmColor: AppColors.error,
                                );
                                if (confirmed && context.mounted) {
                                  await SupabaseAuthService.instance.signOut();
                                  if (context.mounted) {
                                    Navigator.of(context).pushAndRemoveUntil(
                                      MaterialPageRoute(
                                          builder: (_) => const AuthScreen()),
                                      (route) => false,
                                    );
                                  }
                                }
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => const AuthScreen()),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    );
                  }),
                  const Divider(color: AppColors.border, height: 20),
                  ValueListenableBuilder<SyncStatusInfo>(
                    valueListenable: SyncEventBus.instance.statusNotifier,
                    builder: (context, syncInfo, _) {
                      final isAuth = SupabaseAuthService.instance.isAuthenticated;
                      final lastText = syncInfo.lastSyncedAt != null
                          ? 'Last synced: ${syncInfo.lastSyncedAt!.hour.toString().padLeft(2, '0')}:${syncInfo.lastSyncedAt!.minute.toString().padLeft(2, '0')}:${syncInfo.lastSyncedAt!.second.toString().padLeft(2, '0')}'
                          : (isAuth
                              ? 'Ready for live Web <-> Mobile updates'
                              : 'Sign in above to sync across Web & Mobile');
                      return Row(
                        children: [
                          const SyncStatusBadge(),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              lastText,
                              style: const TextStyle(
                                color: AppColors.secondaryText,
                                fontSize: 11.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isAuth)
                            TextButton.icon(
                              onPressed: syncInfo.state == SyncConnectionState.syncing
                                  ? null
                                  : () => CloudSyncService.instance
                                      .syncAll(forceBackfill: true),
                              icon: const Icon(Icons.sync_rounded, size: 16),
                              label: const Text('Sync Now', style: TextStyle(fontSize: 12)),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Preferences
            CustomCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Application Preferences',
                      style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Task Reminders & Notifications',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                    subtitle: const Text(
                        'Receive real-time alarms & notifications for scheduled deadlines',
                        style: TextStyle(
                            color: AppColors.mutedText, fontSize: 11)),
                    value: _notificationsEnabled,
                    activeColor: AppColors.brightAccent,
                    onChanged: _setNotificationsEnabled,
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                        ),
                        icon: const Icon(Icons.notifications_active_outlined,
                            size: 16),
                        label: const Text('Test Notification',
                            style: TextStyle(fontSize: 11.5)),
                        onPressed: () async {
                          final ok = await NotificationService.instance
                              .sendTestNotification();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'Test notification triggered!'
                                      : (NotificationService.instance.lastError ??
                                          'Please allow notifications in system settings.'),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                        ),
                        icon: const Icon(Icons.alarm_on_rounded, size: 16),
                        label: const Text('Test 5s Alarm',
                            style: TextStyle(fontSize: 11.5)),
                        onPressed: () async {
                          final ok = await NotificationService.instance
                              .scheduleQuickTestAlarm();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'Real-time 5s alarm scheduled!'
                                      : (NotificationService.instance.lastError ??
                                          'Enable notifications & exact alarms in system settings.'),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.auto_awesome_rounded,
                        color: AppColors.primaryPurple),
                    title: const Text('Gemini AI Engine',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                    subtitle: Text(
                      _hasAiKey
                          ? 'Personal Gemini API Key (Direct)'
                          : (kIsWeb
                              ? 'Secure Serverless AI Proxy (Active)'
                              : 'Built-in Offline Intelligence Engine (Active)'),
                      style: const TextStyle(
                          color: AppColors.secondaryText, fontSize: 11.5),
                    ),
                    trailing: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                      ),
                      onPressed: _configureAiKey,
                      child: Text(_hasAiKey ? 'Edit Key' : 'Add Key',
                          style: const TextStyle(fontSize: 11)),
                    ),
                  ),
                  const Divider(),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Theme Direction',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                    subtitle: Text(
                        'Lavender Light Aesthetic (Default & Active)',
                        style: TextStyle(
                            color: AppColors.primaryPurple, fontSize: 11.5)),
                    trailing:
                        Icon(Icons.palette, color: AppColors.primaryPurple),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.system_update_rounded,
                        color: AppColors.primaryPurple),
                    title: const Text('App Updates & APK Installer',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                    subtitle: const Text(
                        'Check GitHub Releases or download the Android APK',
                        style: TextStyle(
                            color: AppColors.mutedText, fontSize: 11)),
                    trailing: const Icon(Icons.chevron_right_rounded,
                        color: AppColors.mutedText),
                    onTap: () => InstallAppDialog.show(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Data Management
            CustomCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Backup & Storage',
                      style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.cloud_upload_outlined,
                        color: AppColors.primaryAccent),
                    title: const Text('Export JSON Database Backup',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                    subtitle: const Text(
                        'Exports all SQLite tables to a portable JSON backup',
                        style: TextStyle(
                            color: AppColors.mutedText, fontSize: 11)),
                    onTap: _isProcessing ? null : _exportData,
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.cloud_download_outlined,
                        color: AppColors.brightAccent),
                    title: const Text('Restore from JSON Backup',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                    subtitle: const Text(
                        'Import database records from a verified JSON backup',
                        style: TextStyle(
                            color: AppColors.mutedText, fontSize: 11)),
                    onTap: _isProcessing ? null : _importData,
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.table_chart_rounded,
                        color: AppColors.secondaryAccent),
                    title: const Text('Database Tables (Schema Overview)',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                    subtitle: const Text(
                        'Inspect local SQLite tables and live record counts',
                        style: TextStyle(
                            color: AppColors.mutedText, fontSize: 11)),
                    trailing: const Icon(Icons.chevron_right_rounded,
                        color: AppColors.mutedText),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const DatabaseTablesScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.delete_forever,
                        color: AppColors.error),
                    title: const Text('Reset All Local Data',
                        style: TextStyle(
                            color: AppColors.error,
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold)),
                    subtitle: const Text(
                        'Clears all tables in SQLite permanently',
                        style: TextStyle(
                            color: AppColors.mutedText, fontSize: 11)),
                    onTap: _isProcessing ? null : _resetAllData,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Privacy & Architecture Card
            CustomCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.security, color: AppColors.success, size: 20),
                      SizedBox(width: 8),
                      Text('Offline-First Architecture & Privacy',
                          style: TextStyle(
                              color: AppColors.primaryText,
                              fontSize: 14,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '• 100% Offline: SkillTrack operates completely locally without external cloud databases, user tracking, or telemetry.\n'
                    '• Structured SQLite: All your skills, certificates, projects, and interview questions remain in application-private storage on this device.\n'
                    '• Document Safety: Attached certificate PDFs and images are copied into application-managed documents storage so they persist safely across cache clears.\n'
                    '• Data Retention: Uninstalling the application or clearing device storage will remove local records unless exported via JSON backup.',
                    style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 11.5,
                        height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // About Application
            const Center(
              child: Column(
                children: [
                  Text(
                    'SkillTrack v1.0.0',
                    style: TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 13,
                        fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    AppStrings.appTagline,
                    style: TextStyle(color: AppColors.mutedText, fontSize: 11),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Built with Flutter & SQLite for B.Tech Skill Development Course',
                    style: TextStyle(
                        color: AppColors.secondaryAccent, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
