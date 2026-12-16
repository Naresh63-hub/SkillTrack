import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skilltrack_logo.dart';
import '../../../core/widgets/sync_status_badge.dart';
import '../../../core/utils/progress_calculator.dart';
import '../../../models/student_profile.dart';
import '../../../models/skill.dart';
import '../../../models/project.dart';
import '../../../models/task_model.dart';
import '../../../models/certificate.dart';
import '../../../repositories/profile_repository.dart';
import '../../../repositories/skills_repository.dart';
import '../../../repositories/projects_repository.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../repositories/certificates_repository.dart';
import '../../../repositories/placement_repository.dart';
import '../widgets/overall_progress_card.dart';
import '../widgets/metric_summary_grid.dart';
import '../widgets/recent_projects_list.dart';
import '../widgets/weekly_activity_card.dart';
import '../widgets/continue_learning_section.dart';
import '../widgets/bento_profile_header.dart';
import '../widgets/daily_focus_checklist.dart';
import 'weekly_plans_screen.dart';
import '../widgets/placement_prep_modules_section.dart';
import '../widgets/recent_certificates_list.dart';
import '../widgets/interview_prep_progress_card.dart';
import '../../placement/screens/interview_prep_screen.dart';

import '../../skills/screens/skill_detail_screen.dart';
import '../../certificates/screens/add_edit_certificate_dialog.dart';
import '../../certificates/screens/certificates_screen.dart';
import '../../projects/screens/project_detail_screen.dart';
import '../../projects/screens/projects_screen.dart';
import '../../tasks/screens/add_edit_task_dialog.dart';
import '../../resume/screens/resume_screen.dart';
import '../../analytics/screens/analytics_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../../skills/screens/career_roadmaps_screen.dart';
import '../../../core/utils/streak_calculator.dart';
import '../../../core/widgets/celebration_dialog.dart';
import '../../../services/task_reminder_service.dart';
import '../../../models/job_application.dart';
import '../../../models/ai_roadmap.dart';
import '../../../models/github_models.dart';
import '../../../models/mock_interview.dart';
import '../../../repositories/ai_roadmap_repository.dart';
import '../../../repositories/github_repository.dart';
import '../../../repositories/mock_interview_repository.dart';
import '../../ai_roadmap/screens/ai_roadmap_screen.dart';
import '../../github/screens/github_dashboard_screen.dart';
import '../../mock_interview/screens/mock_interview_setup_screen.dart';
import '../../career_assistant/screens/career_assistant_screen.dart';
import '../../notes_planner/screens/notes_planner_hub_screen.dart';
import '../../app_install/widgets/install_app_dialog.dart';
import '../../notifications/screens/notification_center_screen.dart';
import '../../planner/screens/smart_daily_planner_screen.dart';
import '../../focus/screens/pomodoro_timer_screen.dart';
import '../../calendar/screens/interactive_calendar_screen.dart';
import '../../analytics/screens/productivity_analytics_screen.dart';
import '../../habits/screens/habit_tracker_screen.dart';
import '../../../repositories/app_notification_repository.dart';

class DashboardScreen extends StatefulWidget {
  final Function(int tabIndex)? onNavigateTab;

  const DashboardScreen({super.key, this.onNavigateTab});

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  final ProfileRepository _profileRepo = ProfileRepository();
  final SkillsRepository _skillsRepo = SkillsRepository();
  final ProjectsRepository _projectsRepo = ProjectsRepository();
  final TasksRepository _tasksRepo = TasksRepository();
  final CertificatesRepository _certsRepo = CertificatesRepository();
  final PlacementRepository _placementRepo = PlacementRepository();

  StudentProfile? _profile;
  ProgressMetrics _metrics = const ProgressMetrics();
  List<Skill> _allSkills = [];
  List<Project> _allProjects = [];
  List<TaskModel> _allTasks = [];
  int _skillsCount = 0;
  int _certsCount = 0;
  int _projectsCount = 0;
  int _completedSkillsCount = 0;
  int _completedProjectsCount = 0;
  int _pendingTasksCount = 0;
  int _completedTasksCount = 0;
  int _activeStreak = 0;
  Set<DateTime> _savedActiveDates = {};
  JobApplication? _upcomingInterview;
  AiRoadmap? _activeAiRoadmap;
  GithubProfile? _githubProfile;
  MockInterview? _lastMockInterview;
  List<TaskModel> _upcomingDeadlines = [];
  List<Project> _recentProjects = [];
  List<Certificate> _recentCertificates = [];
  int _mockInterviewsCount = 0;
  int _unreadNotifications = 0;
  bool _showDeepMetrics = false;

  void _openPortfolioScreen() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(builder: (ctx) => const ProjectsScreen()),
        )
        .then((_) => _loadDashboardData());
  }

  Future<void> _toggleTaskComplete(TaskModel task) async {
    final updated = task.copyWith(
      isCompleted: !task.isCompleted,
      status: !task.isCompleted ? 'Completed' : 'In Progress',
    );
    await _tasksRepo.updateTask(updated);
    if (task.id != null) {
      if (updated.isCompleted) {
        await TaskReminderService().cancelTaskReminders(task.id!);
      } else {
        await TaskReminderService().syncTaskReminders(updated, task.id!);
      }
    }
    _loadDashboardData();
  }

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  void reload({bool silent = false}) {
    _loadDashboardData(silent: silent);
  }

  Future<void> _loadDashboardData({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }

    final profile = await _profileRepo.getProfile();
    final skills = await _skillsRepo.getAllSkills();
    final projects = await _projectsRepo.getAllProjects();
    final tasks = await _tasksRepo.getAllTasks();
    final certsCount = await _certsRepo.getCertificatesCount();
    final allCerts = await _certsRepo.getAllCertificates();

    final codingTopics = await _placementRepo.getTopicsByTrack('Coding');
    final coreCsTopics = await _placementRepo.getTopicsByTrack('CoreCS');
    final aptitudeTopics = await _placementRepo.getTopicsByTrack('Aptitude');
    final interviewQuestions = await _placementRepo.getInterviewQuestions();
    final applications = await _placementRepo.getJobApplications();

    final allTopics = [...codingTopics, ...coreCsTopics, ...aptitudeTopics];

    final metrics = ProgressCalculator.calculateAll(
      skills: skills,
      projects: projects,
      tasks: tasks,
      placementTopics: allTopics,
      interviewQuestions: interviewQuestions,
    );

    final taskCounts = await _tasksRepo.getTaskCounts();
    final upcomingDeadlines = await _tasksRepo.getUpcomingDeadlines(limit: 3);
    final recentProjects = await _projectsRepo.getRecentProjects(limit: 3);
    final recentCertificates = await _certsRepo.getRecentCertificates(limit: 3);

    JobApplication? nextInterview;
    for (final app in applications) {
      if (app.status == 'Interview' || app.hasUpcomingInterview) {
        nextInterview = app;
        break;
      }
    }

    await StreakCalculator.recordTodayActive();
    final savedActiveDates = await StreakCalculator.getSavedActiveDates();

    final streak = StreakCalculator.calculateStreak(
      tasks: tasks,
      skills: skills,
      projects: projects,
      certificates: allCerts,
      additionalDates: savedActiveDates,
    );

    final completedSkills =
        skills.where((s) => s.progressPercentage >= 100).length;
    final completedProjects =
        projects.where((p) => p.status == 'Completed').length;

    final activeAiRoadmap = await AiRoadmapRepository().getActiveRoadmap();
    final githubProfile = await GithubRepository().getProfile();
    final pastInterviews = await MockInterviewRepository().getAllInterviews();
    final unreadNotifs = await AppNotificationRepository().getUnreadCount();

    if (mounted) {
      setState(() {
        _profile = profile;
        _metrics = metrics;
        _allSkills = skills;
        _allProjects = projects;
        _allTasks = tasks;
        _skillsCount = skills.length;
        _certsCount = certsCount;
        _projectsCount = projects.length;
        _completedSkillsCount = completedSkills;
        _completedProjectsCount = completedProjects;
        _pendingTasksCount = taskCounts['pending'] ?? 0;
        _completedTasksCount = taskCounts['completed'] ?? 0;
        _upcomingDeadlines = upcomingDeadlines;
        _recentProjects = recentProjects;
        _recentCertificates = recentCertificates;
        _activeStreak = streak;
        _savedActiveDates = savedActiveDates;
        _upcomingInterview = nextInterview;
        _activeAiRoadmap = activeAiRoadmap;
        _githubProfile = githubProfile;
        _lastMockInterview =
            pastInterviews.isNotEmpty ? pastInterviews.first : null;
        _mockInterviewsCount = pastInterviews.length;
        _unreadNotifications = unreadNotifs;
        _isLoading = false;
      });
    }
  }

  void _openNotificationCenter() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (ctx) => const NotificationCenterScreen(),
          ),
        )
        .then((_) => _loadDashboardData());
  }

  void _openDailyPlanner() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (ctx) => const SmartDailyPlannerScreen(),
          ),
        )
        .then((_) => _loadDashboardData());
  }

  void _openFocusTimer() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (ctx) => const PomodoroTimerScreen(),
          ),
        )
        .then((_) => _loadDashboardData());
  }

  void _openHabitTracker() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (ctx) => const HabitTrackerScreen(),
          ),
        )
        .then((_) => _loadDashboardData());
  }

  void _openCalendar() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (ctx) => const InteractiveCalendarScreen(),
          ),
        )
        .then((_) => _loadDashboardData());
  }

  void _openProductivityAnalytics() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => const ProductivityAnalyticsScreen(),
      ),
    );
  }

  void _showStreakInfoDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Text('🔥', style: TextStyle(fontSize: 22)),
            const SizedBox(width: 8),
            Text('$_activeStreak Day Streak!'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _activeStreak > 0
                  ? 'Great dedication! You have an active learning streak of $_activeStreak day${_activeStreak > 1 ? "s" : ""}.'
                  : 'Start your streak today! Complete a task, build a project, or practice a skill to light the flame.',
              style: const TextStyle(
                  color: AppColors.primaryText, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            const Text(
              'How to maintain and build your streak:\n'
              '• Log in & learn with SkillTrack every day\n'
              '• Add or update technical skills\n'
              '• Build and record portfolio projects\n'
              '• Check off daily goals & tasks',
              style: TextStyle(
                  color: AppColors.secondaryText, fontSize: 12, height: 1.45),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got It!'),
          ),
        ],
      ),
    );
  }

  void _showNotificationsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.notifications_active_rounded,
                          color: AppColors.lightPurple, size: 22),
                      SizedBox(width: 10),
                      Text(
                        'Notifications & Deadlines',
                        style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.mutedText),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_upcomingDeadlines.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'No urgent deadlines pending. Keep up the great pace!',
                      style:
                          TextStyle(color: AppColors.mutedText, fontSize: 13),
                    ),
                  ),
                )
              else
                ..._upcomingDeadlines.map(
                  (task) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border, width: 1),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.alarm_rounded,
                            color: AppColors.lightPurple, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.title,
                                style: const TextStyle(
                                  color: AppColors.primaryText,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Due: ${task.dueDate}',
                                style: const TextStyle(
                                  color: AppColors.secondaryText,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    widget.onNavigateTab?.call(2); // Tasks tab
                  },
                  child: const Text('View All Tasks'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Quick Action handlers
  Future<void> _quickAddTask() async {
    final newTask = await showDialog<TaskModel>(
      context: context,
      builder: (ctx) => const AddEditTaskDialog(),
    );
    if (newTask != null) {
      final id = await _tasksRepo.addTask(newTask);
      await TaskReminderService().syncTaskReminders(newTask, id);
      _loadDashboardData();
    }
  }

  void _quickGenerateResume() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (ctx) => const ResumeScreen()),
    );
  }

  void _openCertificatesScreen() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(builder: (ctx) => const CertificatesScreen()),
        )
        .then((_) => _loadDashboardData());
  }

  Future<void> _openAddCertificateDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => const AddEditCertificateDialog(),
    );
    if (result == true) {
      _loadDashboardData();
    }
  }

  void _openRoadmaps() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(builder: (ctx) => const CareerRoadmapsScreen()),
        )
        .then((_) => _loadDashboardData());
  }

  Future<void> _showTargetRoleSelector(StudentProfile p) async {
    const availableRoles = [
      'Full Stack Developer',
      'Data Analyst',
      'Flutter Developer',
      'Python Developer',
      'AI/ML Engineer',
      'Java Developer',
    ];

    final currentSet = p.targetJobRole
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();

    final selected = Set<String>.from(currentSet);

    await showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBackground,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Target Career Roles',
                        style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close,
                            size: 20, color: AppColors.mutedText),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const Text(
                    'Select multiple career targets to personalize your skill roadmaps and interview preparation:',
                    style: TextStyle(
                        color: AppColors.secondaryText, fontSize: 12.5),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: availableRoles.map((role) {
                      final isChosen = selected.contains(role);
                      return FilterChip(
                        label: Text(role),
                        selected: isChosen,
                        selectedColor: AppColors.primaryPurple,
                        backgroundColor: AppColors.surfaceVariant,
                        checkmarkColor: Colors.white,
                        labelStyle: TextStyle(
                          color: isChosen
                              ? Colors.white
                              : AppColors.secondaryText,
                          fontSize: 12,
                          fontWeight: isChosen
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        onSelected: (val) {
                          setModalState(() {
                            if (val) {
                              selected.add(role);
                            } else {
                              selected.remove(role);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _openRoadmaps();
                          },
                          child: const Text('Explore Roadmaps'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryPurple,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            final updatedRole = selected.join(', ');
                            final updatedProfile =
                                p.copyWith(targetJobRole: updatedRole);
                            await _profileRepo.saveProfile(updatedProfile);
                            if (mounted) {
                              Navigator.of(context).pop();
                              _loadDashboardData();
                            }
                          },
                          child: const Text('Save Targets'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openNotesPlanner({int tabIndex = 0}) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (ctx) => NotesPlannerHubScreen(initialTabIndex: tabIndex),
          ),
        )
        .then((_) => _loadDashboardData());
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('SkillTrack')),
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.primaryPurple),
        ),
      );
    }

    final p = _profile!;

    final ongoingSkills =
        _allSkills.where((s) => s.progressPercentage < 100).toList();
    final ongoingProjects =
        _allProjects.where((p) => p.status == 'In Progress').toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SkillTrackLogo(size: 28),
            SizedBox(width: 8),
            Text(
              'SkillTrack',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: Center(child: SyncStatusBadge(compact: true)),
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined, size: 22),
                tooltip: 'Notification Center',
                onPressed: _openNotificationCenter,
              ),
              if (_unreadNotifications > 0)
                Positioned(
                  right: 8,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: const BoxDecoration(
                      color: AppColors.primaryPurple,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$_unreadNotifications',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.emoji_events_outlined, size: 22),
            tooltip: 'Milestones & Celebration',
            onPressed: () => CelebrationDialog.show(context),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, size: 22),
            tooltip: 'More options',
            color: AppColors.secondaryCard,
            onSelected: (value) async {
              switch (value) {
                case 'profile':
                  await Navigator.of(context).push(
                    MaterialPageRoute(builder: (ctx) => const ProfileScreen()),
                  );
                  _loadDashboardData();
                  break;
                case 'notif_center':
                  _openNotificationCenter();
                  break;
                case 'productivity_analytics':
                  _openProductivityAnalytics();
                  break;
                case 'notifications':
                  _showNotificationsSheet();
                  break;
                case 'analytics':
                  Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (ctx) => const AnalyticsScreen()),
                  );
                  break;
                case 'notes_planner':
                  _openNotesPlanner();
                  break;
                case 'install':
                  InstallAppDialog.show(context);
                  break;
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'profile',
                child: Row(
                  children: [
                    Icon(Icons.person_outline_rounded,
                        size: 18, color: AppColors.primaryPurple),
                    SizedBox(width: 10),
                    Text('Profile & Settings',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'notif_center',
                child: Row(
                  children: [
                    Icon(Icons.notifications_active_rounded,
                        size: 18, color: AppColors.primaryPurple),
                    SizedBox(width: 10),
                    Text('Notification Center',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'productivity_analytics',
                child: Row(
                  children: [
                    Icon(Icons.pie_chart_rounded,
                        size: 18, color: AppColors.brightAccent),
                    SizedBox(width: 10),
                    Text('Productivity Analytics',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'notifications',
                child: Row(
                  children: [
                    Icon(Icons.alarm_rounded,
                        size: 18, color: AppColors.lightPurple),
                    SizedBox(width: 10),
                    Text('Deadlines & Reminders',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'analytics',
                child: Row(
                  children: [
                    Icon(Icons.bar_chart_rounded,
                        size: 18, color: AppColors.brightAccent),
                    SizedBox(width: 10),
                    Text('Career Analytics',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'notes_planner',
                child: Row(
                  children: [
                    Icon(Icons.event_note_rounded,
                        size: 18, color: AppColors.secondaryAccent),
                    SizedBox(width: 10),
                    Text('Notes & Study Planner',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'install',
                child: Row(
                  children: [
                    Icon(Icons.install_mobile_rounded,
                        size: 18, color: AppColors.success),
                    SizedBox(width: 10),
                    Text('Download & Install App',
                        style: TextStyle(
                            color: AppColors.primaryText, fontSize: 13.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primaryPurple,
        backgroundColor: AppColors.cardBackground,
        onRefresh: _loadDashboardData,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // A. Bento-Grid Header with Animated Flame Pulse & Target Role
                  BentoProfileHeader(
                    profile: p,
                    streakDays: _activeStreak,
                    onAvatarTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (ctx) => const ProfileScreen()),
                      );
                      _loadDashboardData();
                    },
                    onRoleTap: () => _showTargetRoleSelector(p),
                    onStreakTap: _showStreakInfoDialog,
                  ),
                  const SizedBox(height: 14),

                  // 1. Primary Action Hero CTA (Top daily focus, next deadline or roadmap CTA)
                  _buildPrimaryActionHero(),
                  const SizedBox(height: 14),

                  // 2. Today's Due Tasks & Next Deadline Card (Direct Checkable Items)
                  _buildTodayTasksCard(),
                  const SizedBox(height: 14),

                  // 3. Today's 3 Non-Negotiables Daily Checklist & POTD
                  DailyFocusChecklist(
                    onStreakActivity: _loadDashboardData,
                  ),
                  const SizedBox(height: 12),

                  // Secondary Row: Small Metric Chips (Tasks, Streak, Focus, Placement)
                  _buildDashboardMetricChipsRow(),
                  const SizedBox(height: 16),

                  // Upcoming Placement Interview Banner (if active)
                  if (_upcomingInterview != null) ...[
                    InkWell(
                      onTap: () => widget.onNavigateTab?.call(3),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFEDE9FE), Color(0xFFFAF5FF)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color:
                                AppColors.primaryPurple.withValues(alpha: 0.35),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryPurple
                                  .withValues(alpha: 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.primaryPurple
                                    .withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.event_available_rounded,
                                color: AppColors.gradientHighlight,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Interview: ${_upcomingInterview!.companyName}',
                                        style: const TextStyle(
                                          color: AppColors.primaryText,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981)
                                              .withValues(alpha: 0.15),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'Active',
                                          style: TextStyle(
                                            color: Color(0xFF10B981),
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_upcomingInterview!.role} • ${_upcomingInterview!.interviewDate ?? "Interview Round Scheduled"}',
                                    style: const TextStyle(
                                      color: AppColors.secondaryText,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 12,
                              color: AppColors.lightPurple,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 4. Plan & Productivity Hub (8 Quick Access Modules)
                  _buildPlanAndToolsHub(),
                  const SizedBox(height: 18),

                  // 5. Progressive Disclosure Section for Deep Metrics & Roadmaps
                  _buildProgressiveDisclosureSection(ongoingSkills, ongoingProjects),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardMetricChipsRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _buildQuickMetricChip(
            icon: Icons.checklist_rtl_rounded,
            label: '$_pendingTasksCount Due',
            color: const Color(0xFF8B5CF6),
            onTap: () => widget.onNavigateTab?.call(2), // Tasks tab
          ),
          const SizedBox(width: 8),
          _buildQuickMetricChip(
            icon: Icons.local_fire_department_rounded,
            label: '$_activeStreak Day Streak',
            color: const Color(0xFFF97316),
            onTap: _showStreakInfoDialog,
          ),
          const SizedBox(width: 8),
          _buildQuickMetricChip(
            icon: Icons.timer_outlined,
            label: 'Focus Timer',
            color: const Color(0xFF6366F1),
            onTap: _openFocusTimer,
          ),
          const SizedBox(width: 8),
          _buildQuickMetricChip(
            icon: Icons.school_rounded,
            label: _upcomingInterview != null ? 'Interview Active' : 'Placement Prep',
            color: const Color(0xFF10B981),
            onTap: () => widget.onNavigateTab?.call(3), // Placement tab
          ),
          const SizedBox(width: 8),
          _buildQuickMetricChip(
            icon: Icons.code_rounded,
            label: '$_skillsCount Skills',
            color: const Color(0xFF0EA5E9),
            onTap: () => widget.onNavigateTab?.call(1), // Skills tab
          ),
        ],
      ),
    );
  }

  Widget _buildPrimaryActionHero() {
    final todayPending = _allTasks.where((t) => t.isToday && !t.isCompleted).toList();
    final overdueTasks = _allTasks.where((t) => t.isOverdue && !t.isCompleted).toList();
    final isOverdueFocus = overdueTasks.isNotEmpty;
    final topTask = isOverdueFocus
        ? overdueTasks.first
        : (todayPending.isNotEmpty ? todayPending.first : null);

    if (topTask != null) {
      final isOverdue = topTask.isOverdue;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isOverdue
                ? const [Color(0xFFFEF2F2), Color(0xFFFEE2E2)]
                : const [Color(0xFFEDE9FE), Color(0xFFF5F3FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isOverdue ? const Color(0xFFFCA5A5) : AppColors.border,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: (isOverdue ? AppColors.error : AppColors.primaryPurple)
                  .withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isOverdue ? AppColors.error : AppColors.primaryPurple)
                        .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOverdue
                            ? Icons.warning_amber_rounded
                            : Icons.bolt_rounded,
                        size: 13,
                        color: isOverdue ? AppColors.error : AppColors.primaryPurple,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isOverdue ? 'ACTION REQUIRED' : 'TOP DAILY FOCUS',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isOverdue
                              ? AppColors.error
                              : AppColors.primaryPurple,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  DateFormatter.relativeDueString(topTask.dueDate),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isOverdue ? AppColors.error : AppColors.secondaryText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                InkWell(
                  onTap: () => _toggleTaskComplete(topTask),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isOverdue
                            ? AppColors.error
                            : AppColors.primaryPurple,
                        width: 2,
                      ),
                    ),
                    child: const Icon(Icons.check,
                        size: 16, color: Colors.transparent),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        topTask.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryText,
                        ),
                      ),
                      if (topTask.description != null &&
                          topTask.description!.isNotEmpty)
                        Text(
                          topTask.description!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.secondaryText,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () => _openFocusTimer(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isOverdue
                        ? AppColors.error
                        : AppColors.primaryPurple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.timer_outlined, size: 14),
                  label: const Text('Focus', style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEDE9FE), Color(0xFFF5F3FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryPurple.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primaryPurple.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.task_alt_rounded,
              color: AppColors.primaryPurple,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'All Caught Up for Today! 🚀',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _activeAiRoadmap != null
                      ? 'Continue active roadmap: ${_activeAiRoadmap!.targetRole}'
                      : 'Practice mock interview questions or add a project.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () {
              if (_activeAiRoadmap != null) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (ctx) =>
                        AiRoadmapScreen(initialRole: _activeAiRoadmap!.targetRole),
                  ),
                );
              } else {
                widget.onNavigateTab?.call(3); // Placement
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryPurple,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              elevation: 0,
            ),
            child: const Text('Continue', style: TextStyle(fontSize: 11.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildTodayTasksCard() {
    final todayTasks = _allTasks.where((t) => t.isToday).toList();
    final pendingCount = todayTasks.where((t) => !t.isCompleted).length;

    return CustomCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.checklist_rtl_rounded,
                      color: AppColors.primaryPurple, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Today\'s Tasks ($pendingCount pending)',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryText,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => widget.onNavigateTab?.call(2), // Tasks tab
                child: const Text(
                  'View All →',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryPurple,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (todayTasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded,
                      size: 16, color: AppColors.mutedText),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'No tasks scheduled for today. Tap "+ Add Task" to plan.',
                      style: TextStyle(fontSize: 12, color: AppColors.mutedText),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _quickAddTask,
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('Add Task', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            )
          else ...[
            for (final task in todayTasks.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => _toggleTaskComplete(task),
                      child: Icon(
                        task.isCompleted
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: task.isCompleted
                            ? AppColors.success
                            : AppColors.primaryPurple,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: task.isCompleted
                              ? AppColors.mutedText
                              : AppColors.primaryText,
                          decoration: task.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    if (task.dueTime != null && task.dueTime!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          task.dueTime!,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.secondaryText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlanAndToolsHub() {
    final tools = [
      (
        'Daily Planner',
        Icons.calendar_view_day_rounded,
        const Color(0xFF6366F1),
        _openDailyPlanner,
      ),
      (
        'Calendar',
        Icons.calendar_month_rounded,
        const Color(0xFF0EA5E9),
        _openCalendar,
      ),
      (
        'Habits',
        Icons.track_changes_rounded,
        const Color(0xFF10B981),
        _openHabitTracker,
      ),
      (
        'Focus Timer',
        Icons.timer_outlined,
        const Color(0xFFF59E0B),
        _openFocusTimer,
      ),
      (
        'Portfolio',
        Icons.folder_special_rounded,
        const Color(0xFF8B5CF6),
        _openPortfolioScreen,
      ),
      (
        'ATS Resume',
        Icons.description_rounded,
        const Color(0xFFEC4899),
        _quickGenerateResume,
      ),
      (
        'Study Notes',
        Icons.edit_note_rounded,
        const Color(0xFF06B6D4),
        () => _openNotesPlanner(),
      ),
      (
        'Analytics',
        Icons.pie_chart_rounded,
        const Color(0xFF3B82F6),
        _openProductivityAnalytics,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Plan & Productivity Hub',
          style: TextStyle(
            color: AppColors.primaryText,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: tools.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.95,
          ),
          itemBuilder: (context, index) {
            final tool = tools[index];
            return InkWell(
              onTap: tool.$4,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.cardBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryPurple.withValues(alpha: 0.03),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: tool.$3.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(tool.$2, color: tool.$3, size: 20),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tool.$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildProgressiveDisclosureSection(
    List<Skill> ongoingSkills,
    List<Project> ongoingProjects,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _showDeepMetrics = !_showDeepMetrics),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border, width: 1.2),
            ),
            child: Row(
              children: [
                Icon(
                  _showDeepMetrics
                      ? Icons.insights_rounded
                      : Icons.analytics_outlined,
                  size: 20,
                  color: AppColors.primaryPurple,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _showDeepMetrics
                            ? 'Detailed Career & Placement Analytics'
                            : 'Explore Deep Metrics & Placement Tracks',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryText,
                        ),
                      ),
                      Text(
                        _showDeepMetrics
                            ? 'Tap to collapse secondary modules'
                            : 'Skills breakdown, placement modules, roadmaps & certificates (${_metrics.overallPercentage.toInt()}% ready)',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _showDeepMetrics
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: AppColors.primaryPurple,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
        if (_showDeepMetrics) ...[
          const SizedBox(height: 16),
          // Overall Progress Card
          OverallProgressCard(
            metrics: _metrics,
            skillsCompleted: _completedSkillsCount,
            projectsCompleted: _completedProjectsCount,
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (ctx) => const AnalyticsScreen()),
              );
              _loadDashboardData();
            },
          ),
          const SizedBox(height: 18),

          // Preparation Metrics Grid
          const Text(
            'Preparation Metrics',
            style: TextStyle(
              color: AppColors.primaryText,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          MetricSummaryGrid(
            skillsCount: _skillsCount,
            certsCount: _certsCount,
            projectsCount: _projectsCount,
            pendingTasksCount: _pendingTasksCount,
            completedTasksCount: _completedTasksCount,
            placementProgress: _metrics.placementPercentage,
            onNavigateTab: (tabIdx) {
              if (tabIdx == 4) {
                widget.onNavigateTab?.call(3);
              } else if (tabIdx == 3) {
                widget.onNavigateTab?.call(2);
              } else if (tabIdx == 2) {
                _openPortfolioScreen();
              } else {
                widget.onNavigateTab?.call(tabIdx);
              }
            },
            onCertificatesTap: _openCertificatesScreen,
          ),
          const SizedBox(height: 20),

          // Weekly Learning Activity
          WeeklyActivityCard(
            tasks: _allTasks,
            skills: _allSkills,
            projects: _allProjects,
            activeDates: _savedActiveDates,
            onNavigateTab: widget.onNavigateTab,
            onTap: () {
              Navigator.of(context)
                  .push(
                    MaterialPageRoute(
                      builder: (ctx) => WeeklyPlansScreen(
                        initialTasks: _allTasks,
                        initialSkills: _allSkills,
                        initialProjects: _allProjects,
                        activeDates: _savedActiveDates,
                        initialDayIndex: -1,
                        onNavigateTab: widget.onNavigateTab,
                      ),
                    ),
                  )
                  .then((_) => _loadDashboardData());
            },
            onDayTap: (dayIdx) {
              Navigator.of(context)
                  .push(
                    MaterialPageRoute(
                      builder: (ctx) => WeeklyPlansScreen(
                        initialTasks: _allTasks,
                        initialSkills: _allSkills,
                        initialProjects: _allProjects,
                        activeDates: _savedActiveDates,
                        initialDayIndex: dayIdx,
                        onNavigateTab: widget.onNavigateTab,
                      ),
                    ),
                  )
                  .then((_) => _loadDashboardData());
            },
          ),
          const SizedBox(height: 20),

          // Continue Learning Section
          ContinueLearningSection(
            ongoingSkills: ongoingSkills,
            ongoingProjects: ongoingProjects,
            onSkillTap: (skill) {
              Navigator.of(context)
                  .push(
                    MaterialPageRoute(
                      builder: (ctx) =>
                          SkillDetailScreen(initialSkill: skill),
                    ),
                  )
                  .then((_) => _loadDashboardData());
            },
            onProjectTap: (project) {
              Navigator.of(context)
                  .push(
                    MaterialPageRoute(
                      builder: (ctx) =>
                          ProjectDetailScreen(initialProject: project),
                    ),
                  )
                  .then((_) => _loadDashboardData());
            },
            onViewAll: () =>
                widget.onNavigateTab?.call(1), // Skills tab
          ),
          const SizedBox(height: 20),

          // AI Career Development Section
          _buildAiCareerDevelopmentSection(),
          const SizedBox(height: 20),

          // Placement Preparation Modules
          PlacementPrepModulesSection(
            onOpenPlacementHub: () =>
                widget.onNavigateTab?.call(3), // Placement tab
            onRefresh: _loadDashboardData,
          ),
          const SizedBox(height: 20),

          // Interview Preparation Progress Card
          InterviewPrepProgressCard(
            lastInterview: _lastMockInterview,
            totalSessions: _mockInterviewsCount,
            onStartMockInterview: () {
              Navigator.of(context)
                  .push(
                    MaterialPageRoute(
                      builder: (ctx) => const MockInterviewSetupScreen(),
                    ),
                  )
                  .then((_) => _loadDashboardData());
            },
            onBrowseQuestions: () {
              Navigator.of(context)
                  .push(
                    MaterialPageRoute(
                      builder: (ctx) => const InterviewPrepScreen(),
                    ),
                  )
                  .then((_) => _loadDashboardData());
            },
          ),
          const SizedBox(height: 20),

          // Recent Projects Showcase
          SectionHeader(
            title: 'Recent Projects',
            actionText: 'View Portfolio',
            onAction: _openPortfolioScreen,
          ),
          RecentProjectsList(
            projects: _recentProjects,
            onProjectTap: (project) {
              Navigator.of(context)
                  .push(
                    MaterialPageRoute(
                      builder: (ctx) =>
                          ProjectDetailScreen(initialProject: project),
                    ),
                  )
                  .then((_) => _loadDashboardData());
            },
          ),
          const SizedBox(height: 20),

          // Recent Verified Certificates
          SectionHeader(
            title: 'Recent Certificates',
            actionText: 'View All',
            onAction: _openCertificatesScreen,
          ),
          RecentCertificatesList(
            certificates: _recentCertificates,
            onCertificateTap: (cert) => _openCertificatesScreen(),
            onAddTap: _openAddCertificateDialog,
          ),
        ],
      ],
    );
  }

  Widget _buildQuickMetricChip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border, width: 1),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.08),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.primaryText,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAiCareerDevelopmentSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.primaryPurple.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: AppColors.primaryPurple,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'AI CAREER DEVELOPMENT',
                  style: TextStyle(
                    color: AppColors.primaryText,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.secondaryCard,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'AI Powered',
                style: TextStyle(
                  color: AppColors.primaryPurple,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 500;
            if (isWide) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: _buildAiRoadmapCard()),
                      const SizedBox(width: 12),
                      Expanded(child: _buildGithubActivityCard()),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _buildMockInterviewCard()),
                      const SizedBox(width: 12),
                      Expanded(child: _buildCareerAssistantCard()),
                    ],
                  ),
                ],
              );
            }
            return Column(
              children: [
                _buildAiRoadmapCard(),
                const SizedBox(height: 10),
                _buildGithubActivityCard(),
                const SizedBox(height: 10),
                _buildMockInterviewCard(),
                const SizedBox(height: 10),
                _buildCareerAssistantCard(),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildAiRoadmapCard() {
    final hasRoadmap = _activeAiRoadmap != null;
    final progress = _activeAiRoadmap?.overallProgress.clamp(0.0, 100.0) ?? 0.0;

    return CustomCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      onTap: () {
        Navigator.of(context)
            .push(
              MaterialPageRoute(builder: (ctx) => const AiRoadmapScreen()),
            )
            .then((_) => _loadDashboardData());
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryPurple.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.route_rounded,
                    color: AppColors.primaryPurple, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI Learning Roadmap',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryText,
                      ),
                    ),
                    Text(
                      hasRoadmap
                          ? '${_activeAiRoadmap!.targetRole} (${progress.toInt()}%)'
                          : 'Personalized 3-tier skill path',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded,
                  size: 13, color: AppColors.mutedText),
            ],
          ),
          if (hasRoadmap) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress / 100.0,
                minHeight: 5,
                backgroundColor: AppColors.progressTrack,
                valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primaryPurple),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGithubActivityCard() {
    final isConnected = _githubProfile != null;

    return CustomCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      onTap: () {
        Navigator.of(context)
            .push(
              MaterialPageRoute(
                  builder: (ctx) => const GithubDashboardScreen()),
            )
            .then((_) => _loadDashboardData());
      },
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.code_rounded,
                color: Color(0xFF2563EB), size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'GitHub Activity',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryText,
                  ),
                ),
                Text(
                  isConnected
                      ? '@${_githubProfile!.username} • ${_githubProfile!.publicRepos} Repos'
                      : 'Connect repo & contribution stream',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryText,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: isConnected
                  ? const Color(0xFF059669).withValues(alpha: 0.12)
                  : AppColors.secondaryCard,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              isConnected ? 'Connected' : 'Connect',
              style: TextStyle(
                color: isConnected
                    ? const Color(0xFF059669)
                    : AppColors.primaryPurple,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.arrow_forward_ios_rounded,
              size: 13, color: AppColors.mutedText),
        ],
      ),
    );
  }

  Widget _buildMockInterviewCard() {
    final hasPast = _lastMockInterview != null;

    return CustomCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      onTap: () {
        Navigator.of(context)
            .push(
              MaterialPageRoute(
                  builder: (ctx) => const MockInterviewSetupScreen()),
            )
            .then((_) => _loadDashboardData());
      },
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFD97706).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.record_voice_over_rounded,
                color: Color(0xFFD97706), size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AI Mock Interview',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryText,
                  ),
                ),
                Text(
                  hasPast
                      ? 'Last Score: ${_lastMockInterview!.overallScore.toInt()}% (${_lastMockInterview!.category})'
                      : 'Practice 5 dynamic interview questions',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryText,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded,
              size: 13, color: AppColors.mutedText),
        ],
      ),
    );
  }

  Widget _buildCareerAssistantCard() {
    return CustomCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      onTap: () {
        Navigator.of(context)
            .push(
              MaterialPageRoute(
                  builder: (ctx) => const CareerAssistantScreen()),
            )
            .then((_) => _loadDashboardData());
      },
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primaryPurple.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.smart_toy_rounded,
                color: AppColors.primaryPurple, size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AI Career Assistant',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryText,
                  ),
                ),
                Text(
                  'Placement advice & resume coaching',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryText,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded,
              size: 13, color: AppColors.mutedText),
        ],
      ),
    );
  }
}
