import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/constants/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/skilltrack_logo.dart';
import 'core/widgets/sync_status_badge.dart';
import 'services/cloud_sync_service.dart';
import 'services/sync_event_bus.dart';
import 'features/dashboard/screens/dashboard_screen.dart';
import 'features/skills/screens/skills_screen.dart';
import 'features/projects/screens/projects_screen.dart';
import 'features/tasks/screens/tasks_screen.dart';
import 'features/placement/screens/placement_screen.dart';
import 'features/intro/screens/splash_screen.dart';
import 'features/notes_planner/screens/notes_planner_hub_screen.dart';
import 'features/skills/screens/career_roadmaps_screen.dart';
import 'features/resume/screens/resume_screen.dart';
import 'features/portfolio/screens/public_portfolio_screen.dart';
import 'services/navigation_state_service.dart';
import 'services/task_reminder_service.dart';
import 'services/web_alarm.dart';

class SkillTrackApp extends StatelessWidget {
  final Widget? initialHome;
  const SkillTrackApp({super.key, this.initialHome});

  /// Extracts a public portfolio handle from Uri, supporting both
  /// hash routing (/#/p/username) and path routing (/p/username).
  static String? extractPublicHandle(Uri uri) {
    // 1. Check hash/fragment routing: e.g. #/p/priya-sharma
    final fragment = uri.fragment;
    if (fragment.isNotEmpty) {
      final clean = fragment.startsWith('/') ? fragment : '/$fragment';
      final fragUri = Uri.tryParse(clean);
      if (fragUri != null && fragUri.pathSegments.isNotEmpty) {
        if (fragUri.pathSegments.first == 'p' && fragUri.pathSegments.length >= 2) {
          return fragUri.pathSegments[1];
        }
      }
    }

    // 2. Check path routing: e.g. /p/priya-sharma
    if (uri.pathSegments.isNotEmpty &&
        uri.pathSegments.first == 'p' &&
        uri.pathSegments.length >= 2) {
      return uri.pathSegments[1];
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final publicHandle = extractPublicHandle(Uri.base);
    final homeWidget = initialHome ??
        (publicHandle != null
            ? PublicPortfolioScreen(handle: publicHandle)
            : const SplashScreen());

    return MaterialApp(
      title: 'SkillTrack',
      restorationScopeId: 'skilltrack_app',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.light,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: isDark
                ? const Color(0xFF1C1722)
                : AppColors.cardBackground,
            systemNavigationBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            systemNavigationBarDividerColor: Colors.transparent,
          ),
          child: SelectionArea(
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: homeWidget,
      onGenerateRoute: (settings) {
        if (settings.name != null && settings.name!.startsWith('/p/')) {
          final handle = settings.name!.replaceFirst('/p/', '').split('?').first;
          return MaterialPageRoute(
            builder: (_) => PublicPortfolioScreen(handle: handle),
            settings: settings,
          );
        }
        return null;
      },
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  final int initialIndex;
  final String? initialRoute;

  const MainNavigationShell({
    super.key,
    this.initialIndex = 0,
    this.initialRoute,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell>
    with WidgetsBindingObserver {
  late int _currentIndex;
  final GlobalKey<DashboardScreenState> _dashboardKey =
      GlobalKey<DashboardScreenState>();
  final GlobalKey<SkillsScreenState> _skillsKey =
      GlobalKey<SkillsScreenState>();
  final GlobalKey<TasksScreenState> _tasksKey =
      GlobalKey<TasksScreenState>();
  final GlobalKey<PlacementScreenState> _placementKey =
      GlobalKey<PlacementScreenState>();

  StreamSubscription<Set<String>>? _syncSub;
  StreamSubscription<RealtimeAlarmEvent>? _alarmSub;
  Timer? _syncDebounce;
  final Set<String> _pendingChangedTables = {};
  final Set<int> _activatedTabs = {};
  int? _activeAlarmReminderId;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 3);
    _activatedTabs.add(_currentIndex);
    WidgetsBinding.instance.addObserver(this);
    _checkRestoreState();
    _syncSub = SyncEventBus.instance.onTablesChanged.listen((tables) {
      _pendingChangedTables.addAll(tables);
      _syncDebounce?.cancel();
      _syncDebounce = Timer(const Duration(milliseconds: 220), _applyLiveUiRefresh);
    });
    _alarmSub = TaskReminderService().alarmStream.listen(_showRealtimeAlarmDialog);
  }

  void _applyLiveUiRefresh() {
    if (!mounted || _pendingChangedTables.isEmpty) return;
    final tables = Set<String>.from(_pendingChangedTables);
    _pendingChangedTables.clear();

    // Dashboard aggregates multiple tables
    _dashboardKey.currentState?.reload(silent: true);

    if (tables.any((t) => t == 'skills' || t == 'ai_roadmaps' || t == 'ai_roadmap_nodes')) {
      _skillsKey.currentState?.reload(silent: true);
    }
    if (tables.any((t) =>
        t == 'tasks' ||
        t == 'learning_goals' ||
        t == 'recurring_tasks' ||
        t == 'task_reminders' ||
        t == 'notifications')) {
      _tasksKey.currentState?.reload(silent: true);
    }
    if (tables.any((t) =>
        t == 'placement_topics' ||
        t == 'interview_questions' ||
        t == 'job_applications')) {
      _placementKey.currentState?.reload(silent: true);
    }
  }

  Future<void> _checkRestoreState() async {
    if (widget.initialIndex == 0) {
      final savedTab = await NavigationStateService.instance.getActiveTab();
      final clamped = savedTab.clamp(0, 3);
      if (mounted && clamped != _currentIndex) {
        setState(() {
          _currentIndex = clamped;
          _activatedTabs.add(clamped);
        });
      }
    }

    final route = widget.initialRoute ??
        await NavigationStateService.instance.getActiveRoute();
    if (route != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _resumeSubRoute(route);
      });
    }
  }

  void _resumeSubRoute(String route) {
    NavigationStateService.instance.saveActiveRoute(null);
    Widget? targetScreen;
    if (route == 'notes_planner') {
      targetScreen = const NotesPlannerHubScreen();
    } else if (route == 'career_roadmaps') {
      targetScreen = const CareerRoadmapsScreen();
    } else if (route == 'resume_builder') {
      targetScreen = const ResumeScreen();
    } else if (route == 'portfolio' || route == 'projects') {
      targetScreen = const ProjectsScreen();
    }

    if (targetScreen != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => targetScreen!),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      NavigationStateService.instance.saveActiveTab(_currentIndex);
      NavigationStateService.instance.recordAppBackgrounded();
    } else if (state == AppLifecycleState.resumed) {
      CloudSyncService.instance.syncIfStale();
      TaskReminderService().processTriggeredReminders();
    }
  }

  Future<void> _showRealtimeAlarmDialog(RealtimeAlarmEvent alarm) async {
    if (!mounted || _activeAlarmReminderId == alarm.reminderId) return;
    _activeAlarmReminderId = alarm.reminderId;

    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
    triggerWebAlarm(
      '⏰ ${alarm.title}',
      alarm.description?.isNotEmpty == true
          ? alarm.description!
          : 'Your SkillTrack alarm is ringing!',
    );

    final timeStr =
        '${alarm.scheduledAt.hour.toString().padLeft(2, '0')}:${alarm.scheduledAt.minute.toString().padLeft(2, '0')}';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.primaryPurple, width: 1.5),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primaryPurple.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.alarm_on_rounded,
                color: AppColors.primaryPurple,
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    alarm.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.primaryText,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Scheduled for $timeStr',
                    style: const TextStyle(
                      color: AppColors.primaryPurple,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Text(
          alarm.description?.isNotEmpty == true
              ? alarm.description!
              : 'Your real-time SkillTrack alarm reminder is ringing.',
          style: const TextStyle(color: AppColors.secondaryText, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              if (alarm.reminderId > 0) {
                await TaskReminderService().snoozeReminder(
                  taskId: alarm.taskId,
                  reminderId: alarm.reminderId,
                  minutes: 10,
                );
              } else {
                await TaskReminderService().snoozeTaskAlarm(
                  alarm.taskId,
                  minutes: 10,
                );
              }
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Snoozed for 10 minutes')),
                );
              }
            },
            child: const Text('Snooze 10m'),
          ),
          if (alarm.taskId > 0)
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await TaskReminderService().completeTaskFromAlarm(alarm.taskId);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Task marked as completed!')),
                  );
                }
              },
              child: const Text(
                'Mark Done',
                style: TextStyle(color: AppColors.success),
              ),
            ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryPurple,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Dismiss'),
          ),
        ],
      ),
    );

    _activeAlarmReminderId = null;
  }

  @override
  void dispose() {
    _syncDebounce?.cancel();
    _syncSub?.cancel();
    _alarmSub?.cancel();
    TaskReminderService().stopRealtimeMonitor();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onTabSelected(int index) {
    HapticFeedback.selectionClick();
    final clamped = index.clamp(0, 3);
    final wasAlreadyActivated = _activatedTabs.contains(clamped);
    setState(() {
      _currentIndex = clamped;
      _activatedTabs.add(clamped);
    });
    NavigationStateService.instance.saveActiveTab(clamped);
    if (!wasAlreadyActivated) {
      // First activation triggers initState() cleanly without double-reloading.
      return;
    }
    if (clamped == 0) {
      _dashboardKey.currentState?.reload(silent: true);
    } else if (clamped == 1) {
      _skillsKey.currentState?.reload(silent: true);
    } else if (clamped == 2) {
      _tasksKey.currentState?.reload(silent: true);
    } else if (clamped == 3) {
      _placementKey.currentState?.reload(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final destinations = [
      _activatedTabs.contains(0)
          ? DashboardScreen(
              key: _dashboardKey,
              onNavigateTab: (index) {
                if (index == 4) {
                  _onTabSelected(3); // Legacy Placement index
                } else {
                  _onTabSelected(index);
                }
              },
            )
          : const SizedBox.shrink(),
      _activatedTabs.contains(1)
          ? SkillsScreen(key: _skillsKey)
          : const SizedBox.shrink(),
      _activatedTabs.contains(2)
          ? TasksScreen(key: _tasksKey)
          : const SizedBox.shrink(),
      _activatedTabs.contains(3)
          ? PlacementScreen(key: _placementKey)
          : const SizedBox.shrink(),
    ];

    final isWide = MediaQuery.of(context).size.width >= 840;
    final bodyContent = IndexedStack(
      index: _currentIndex,
      children: destinations,
    );

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _currentIndex,
              onDestinationSelected: _onTabSelected,
              backgroundColor: AppColors.cardBackground,
              indicatorColor: const Color(0xFFEDE9FE),
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Column(
                  children: [
                    SkillTrackLogo(size: 32),
                    SizedBox(height: 6),
                    Text(
                      'SkillTrack',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ],
                ),
              ),
              trailing: const Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: SyncStatusBadge(compact: true),
                  ),
                ),
              ),
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded, color: AppColors.primaryPurple),
                  label: Text('Home'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.code_outlined),
                  selectedIcon: Icon(Icons.code_rounded, color: AppColors.primaryPurple),
                  label: Text('Skills'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.checklist_rtl_outlined),
                  selectedIcon: Icon(Icons.checklist_rtl_rounded, color: AppColors.primaryPurple),
                  label: Text('Tasks'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.school_outlined),
                  selectedIcon: Icon(Icons.school_rounded, color: AppColors.primaryPurple),
                  label: Text('Placement'),
                ),
              ],
            ),
            const VerticalDivider(width: 1, thickness: 1, color: AppColors.border),
            Expanded(child: bodyContent),
          ],
        ),
      );
    }

    return Scaffold(
      body: bodyContent,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.cardBackground,
          border: Border(
            top: BorderSide(color: AppColors.border, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: _onTabSelected,
          elevation: 0,
          backgroundColor: AppColors.cardBackground,
          indicatorColor: const Color(0xFFEDE9FE),
          height: 64,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: AppColors.primaryPurple),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.code_outlined),
              selectedIcon: Icon(Icons.code_rounded, color: AppColors.primaryPurple),
              label: 'Skills',
            ),
            NavigationDestination(
              icon: Icon(Icons.checklist_rtl_outlined),
              selectedIcon: Icon(Icons.checklist_rtl_rounded, color: AppColors.primaryPurple),
              label: 'Tasks',
            ),
            NavigationDestination(
              icon: Icon(Icons.school_outlined),
              selectedIcon: Icon(Icons.school_rounded, color: AppColors.primaryPurple),
              label: 'Placement',
            ),
          ],
        ),
      ),
    );
  }
}
