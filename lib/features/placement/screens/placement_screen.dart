import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/utils/progress_calculator.dart';
import '../../../models/interview_question.dart';
import '../../../models/job_application.dart';
import '../../../models/placement_topic.dart';
import '../../../repositories/placement_repository.dart';
import 'coding_prep_screen.dart';
import 'core_cs_screen.dart';
import 'aptitude_prep_screen.dart';
import 'interview_prep_screen.dart';
import 'job_applications_screen.dart';
import '../../mock_interview/screens/mock_interview_setup_screen.dart';
import '../../career_assistant/screens/career_assistant_screen.dart';
import '../../profile/screens/profile_screen.dart';

class PlacementScreen extends StatefulWidget {
  final int initialTabIndex;

  const PlacementScreen({super.key, this.initialTabIndex = 0});

  @override
  State<PlacementScreen> createState() => PlacementScreenState();
}

class PlacementScreenState extends State<PlacementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final PlacementRepository _repository = PlacementRepository();

  double _codingPct = 0.0;
  double _aptitudePct = 0.0;
  double _overallPlacementPct = 0.0;

  int _codingCompleted = 0;
  int _codingTotal = 0;
  int _aptitudeCompleted = 0;
  int _aptitudeTotal = 0;
  JobApplication? _upcomingInterview;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 4),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        HapticFeedback.selectionClick();
      }
    });
    _loadMetrics();
  }

  void reload({bool silent = false}) {
    _loadMetrics();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadMetrics() async {
    final results = await Future.wait([
      _repository.getTopicsByTrack('Coding'),
      _repository.getTopicsByTrack('CoreCS'),
      _repository.getTopicsByTrack('Aptitude'),
      _repository.getInterviewQuestions(),
      _repository.getJobApplications(),
    ]);
    final codingTopics = results[0] as List<PlacementTopic>;
    final coreCsTopics = results[1] as List<PlacementTopic>;
    final aptitudeTopics = results[2] as List<PlacementTopic>;
    final interviewQuestions = results[3] as List<InterviewQuestion>;
    final applications = results[4] as List<JobApplication>;

    final cScore = ProgressCalculator.calculateTopicTrackProgress(codingTopics);
    final csScore =
        ProgressCalculator.calculateTopicTrackProgress(coreCsTopics);
    final aScore =
        ProgressCalculator.calculateTopicTrackProgress(aptitudeTopics);
    final iScore =
        ProgressCalculator.calculateInterviewProgress(interviewQuestions);

    final overall = (cScore + csScore + aScore + iScore) / 4.0;

    final codingDone = codingTopics.where((t) => t.isCompleted).length;
    final aptitudeDone = aptitudeTopics.where((t) => t.isCompleted).length;

    JobApplication? nextInterview;
    for (final app in applications) {
      if (app.status == 'Interview' || app.hasUpcomingInterview) {
        nextInterview = app;
        break;
      }
    }

    if (mounted) {
      setState(() {
        _codingPct = cScore;
        _aptitudePct = aScore;
        _overallPlacementPct = overall;

        _codingCompleted = codingDone;
        _codingTotal = codingTopics.length;
        _aptitudeCompleted = aptitudeDone;
        _aptitudeTotal = aptitudeTopics.length;
        _upcomingInterview = nextInterview;

        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabBar = TabBar(
      controller: _tabController,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      indicatorColor: AppColors.primaryPurple,
      labelColor: AppColors.primaryPurple,
      unselectedLabelColor: AppColors.mutedText,
      labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      tabs: const [
        Tab(icon: Icon(Icons.code, size: 18), text: 'Coding DSA'),
        Tab(icon: Icon(Icons.memory, size: 18), text: 'Core CS'),
        Tab(icon: Icon(Icons.calculate, size: 18), text: 'Aptitude'),
        Tab(icon: Icon(Icons.question_answer, size: 18), text: 'Interview'),
        Tab(icon: Icon(Icons.business_center, size: 18), text: 'Applications'),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Placement Preparation'),
        actions: [
          IconButton(
            icon: const Icon(Icons.psychology_outlined, size: 21),
            tooltip: 'AI Mock Interview',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (ctx) => const MockInterviewSetupScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.smart_toy_outlined, size: 21),
            tooltip: 'AI Career Assistant',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (ctx) => const CareerAssistantScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined, size: 22),
            tooltip: 'Profile & Settings',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (ctx) => const ProfileScreen()),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          if (!_isLoading)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Column(
                  children: [
                    CustomCard(
                      margin: EdgeInsets.zero,
                      padding: const EdgeInsets.all(14),
                      backgroundColor: AppColors.secondaryBackground,
                      child: Row(
                        children: [
                          // Circular Progress Gauge
                          SizedBox(
                            width: 78,
                            height: 78,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                CircularProgressIndicator(
                                  value: 1.0,
                                  strokeWidth: 7.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColors.primaryPurple
                                        .withValues(alpha: 0.14),
                                  ),
                                ),
                                CircularProgressIndicator(
                                  value: (_overallPlacementPct / 100.0)
                                      .clamp(0.0, 1.0),
                                  strokeWidth: 7.5,
                                  strokeCap: StrokeCap.round,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                    AppColors.primaryPurple,
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${_overallPlacementPct.toStringAsFixed(0)}%',
                                      style: const TextStyle(
                                        color: AppColors.primaryText,
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const Text(
                                      'Overall',
                                      style: TextStyle(
                                        color: AppColors.mutedText,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          // Mini Track Breakdown (Coding DSA & Aptitude Practice)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildMiniTrackRow(
                                  title: 'Coding DSA',
                                  completed: _codingCompleted,
                                  total: _codingTotal,
                                  pct: _codingPct,
                                  icon: Icons.code,
                                ),
                                const SizedBox(height: 10),
                                _buildMiniTrackRow(
                                  title: 'Aptitude Practice',
                                  completed: _aptitudeCompleted,
                                  total: _aptitudeTotal,
                                  pct: _aptitudePct,
                                  icon: Icons.calculate,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Upcoming Interview Card
                    if (_upcomingInterview != null) ...[
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () {
                          _tabController.animateTo(4);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.cardBackground,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.primaryPurple
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryPurple
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.event_available,
                                    color: AppColors.primaryPurple, size: 18),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Upcoming Interview: ${_upcomingInterview!.companyName}',
                                            style: const TextStyle(
                                              color: AppColors.primaryText,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF10B981)
                                                .withValues(alpha: 0.16),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: const Color(0xFF10B981)
                                                  .withValues(alpha: 0.45),
                                            ),
                                          ),
                                          child: const Text(
                                            'Scheduled',
                                            style: TextStyle(
                                              color: Color(0xFF059669),
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${_upcomingInterview!.role} • ${_upcomingInterview!.interviewDate ?? "May 30, 2026"}',
                                      style: const TextStyle(
                                        color: AppColors.secondaryText,
                                        fontSize: 11,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _PlacementTabBarDelegate(tabBar),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            CodingPrepScreen(onTopicsChanged: _loadMetrics),
            CoreCsScreen(onTopicsChanged: _loadMetrics),
            AptitudePrepScreen(onTopicsChanged: _loadMetrics),
            const InterviewPrepScreen(),
            const JobApplicationsScreen(),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniTrackRow({
    required String title,
    required int completed,
    required int total,
    required double pct,
    required IconData icon,
  }) {
    final progress = total > 0 ? (completed / total).clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(icon, size: 13, color: AppColors.primaryPurple),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$completed / $total (${pct.toStringAsFixed(0)}%)',
              style: const TextStyle(
                color: AppColors.secondaryText,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            backgroundColor: AppColors.primaryPurple.withValues(alpha: 0.14),
            valueColor:
                const AlwaysStoppedAnimation<Color>(AppColors.primaryPurple),
            minHeight: 5,
          ),
        ),
      ],
    );
  }
}

class _PlacementTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  const _PlacementTabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.mainBackground,
        border: Border(
          bottom: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _PlacementTabBarDelegate oldDelegate) {
    return oldDelegate.tabBar != tabBar;
  }
}
