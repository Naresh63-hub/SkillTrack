import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../models/mock_interview.dart';
import '../../../models/task_model.dart';
import '../../../repositories/mock_interview_repository.dart';
import '../../../repositories/profile_repository.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../services/mock_interview_service.dart';
import 'mock_interview_session_screen.dart';
import 'mock_interview_report_screen.dart';

class MockInterviewSetupScreen extends StatefulWidget {
  const MockInterviewSetupScreen({super.key});

  @override
  State<MockInterviewSetupScreen> createState() =>
      _MockInterviewSetupScreenState();
}

class _MockInterviewSetupScreenState extends State<MockInterviewSetupScreen> {
  final MockInterviewService _service = MockInterviewService();
  final MockInterviewRepository _repository = MockInterviewRepository();
  final ProfileRepository _profileRepo = ProfileRepository();

  String _selectedRole = 'Software Engineer';
  String _selectedMode = 'Technical';
  String _selectedCategory = 'Data Structures and Algorithms';
  String _selectedDifficulty = 'Intermediate';
  bool _isLoading = true;
  bool _isStarting = false;
  List<MockInterview> _pastInterviews = [];

  final List<String> _roles = [
    'Software Engineer',
    'Flutter Developer',
    'Python Developer',
    'Java Developer',
    'Full Stack Developer',
    'AI/ML Engineer',
    'Data Analyst',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final profile = await _profileRepo.getProfile();
    if (profile.targetJobRole.trim().isNotEmpty) {
      _selectedRole = profile.targetJobRole.trim();
    }
    final history = await _repository.getAllInterviews();

    if (mounted) {
      setState(() {
        _pastInterviews = history;
        _isLoading = false;
      });
    }
  }

  Future<void> _startInterview() async {
    setState(() => _isStarting = true);
    try {
      final interview = await _service.startNewInterview(
        role: _selectedRole,
        category: _selectedCategory,
        difficulty: _selectedDifficulty,
      );

      if (mounted) {
        setState(() => _isStarting = false);
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (ctx) =>
                MockInterviewSessionScreen(initialInterview: interview),
          ),
        );
        _loadData();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isStarting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start interview: $e')),
        );
      }
    }
  }

  Future<void> _scheduleMockInterviewInPlanner() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 17, minute: 0),
    );
    if (pickedTime == null || !mounted) return;

    final dateStr = DateFormat('yyyy-MM-dd').format(pickedDate);
    final timeStr =
        '${pickedTime.hour.toString().padLeft(2, '0')}:${pickedTime.minute.toString().padLeft(2, '0')}';

    final task = TaskModel(
      title: 'Mock Interview: $_selectedRole ($_selectedMode)',
      description:
          'Practice verbal answers using STAR method. Target role: $_selectedRole. Mode: $_selectedMode.',
      category: 'Placement Preparation',
      priority: 'High',
      dueDate: dateStr,
      dueTime: timeStr,
      status: 'Not Started',
      earlyReminderMinutes: 15,
    );

    final taskId = await TasksRepository().addTask(task);
    if (taskId > 0) {
      final scheduledDt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
      if (scheduledDt.isAfter(DateTime.now())) {
        try {
          await NotificationService.instance.scheduleTaskReminder(
            id: taskId,
            title: 'Mock Interview Starting Soon: $_selectedRole',
            description:
                'Get ready for your $_selectedMode mock interview session!',
            dueDateTime: scheduledDt,
            earlyMinutes: 15,
            category: 'Placement Preparation',
          );
        } catch (_) {}
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Scheduled Mock Interview session for ${DateFormat('MMM d, h:mm a').format(DateTime(pickedDate.year, pickedDate.month, pickedDate.day, pickedTime.hour, pickedTime.minute))} in your Planner!',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<void> _viewReport(int interviewId) async {
    final interview = await _repository.getInterviewById(interviewId);
    if (interview != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => MockInterviewReportScreen(interview: interview),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.mainBackground,
      appBar: AppBar(
        title: const Text('AI Mock Interview Hub'),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primaryPurple))
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_pastInterviews.isNotEmpty) ...[
                    _buildPerformanceSummaryCard(),
                    const SizedBox(height: 18),
                  ],

                  // Hero Configuration Card
                  _buildSetupCard(),
                  const SizedBox(height: 24),

                  // Previous Interview History
                  _buildHistorySection(),
                ],
              ),
            ),
    );
  }

  Widget _buildPerformanceSummaryCard() {
    final total = _pastInterviews.length;
    final totalScore = _pastInterviews.fold<double>(
        0.0, (acc, item) => acc + item.overallScore);
    final avgScore = (totalScore / total).round();
    final bestScore = _pastInterviews
        .map((e) => e.overallScore.round())
        .reduce((a, b) => a > b ? a : b);

    return CustomCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.analytics_outlined,
                  size: 18, color: AppColors.primaryPurple),
              SizedBox(width: 8),
              Text(
                'Interview Analytics Summary',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  label: 'Completed',
                  value: '$total',
                  subtext: 'Rounds',
                  color: AppColors.primaryPurple,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  label: 'Average Score',
                  value: '$avgScore%',
                  subtext: 'Verbal Rubrics',
                  color: avgScore >= 75
                      ? AppColors.success
                      : AppColors.gradientHighlight,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  label: 'High Score',
                  value: '$bestScore%',
                  subtext: 'Personal Best',
                  color: AppColors.success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required String label,
    required String value,
    required String subtext,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.secondaryCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.mutedText,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtext,
            style: const TextStyle(
              fontSize: 9.5,
              color: AppColors.secondaryText,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildSetupCard() {
    final activeCategories = _selectedMode == 'Technical'
        ? MockInterviewService.technicalCategories
        : MockInterviewService.hrCategories;

    return CustomCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryPurple.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.record_voice_over_rounded,
                    color: AppColors.primaryPurple, size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Configure Interview Round',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryText,
                      ),
                    ),
                    Text(
                      'Timed verbal practice with STAR structured rubrics',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Round Mode Toggle (Technical vs HR)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.secondaryCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedMode = 'Technical';
                        if (!MockInterviewService.technicalCategories
                            .contains(_selectedCategory)) {
                          _selectedCategory =
                              MockInterviewService.technicalCategories.first;
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _selectedMode == 'Technical'
                            ? AppColors.primaryPurple
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.code_rounded,
                            size: 15,
                            color: _selectedMode == 'Technical'
                                ? Colors.white
                                : AppColors.secondaryText,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Technical Round',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _selectedMode == 'Technical'
                                  ? Colors.white
                                  : AppColors.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedMode = 'HR & Behavioral';
                        if (!MockInterviewService.hrCategories
                            .contains(_selectedCategory)) {
                          _selectedCategory =
                              MockInterviewService.hrCategories.first;
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _selectedMode == 'HR & Behavioral'
                            ? AppColors.primaryPurple
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.groups_rounded,
                            size: 15,
                            color: _selectedMode == 'HR & Behavioral'
                                ? Colors.white
                                : AppColors.secondaryText,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'HR & Behavioral',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _selectedMode == 'HR & Behavioral'
                                  ? Colors.white
                                  : AppColors.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 1. Target Role Dropdown
          const Text(
            'Target Job Role',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            value:
                _roles.contains(_selectedRole) ? _selectedRole : _roles.first,
            decoration: InputDecoration(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            items: _roles
                .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedRole = val);
            },
          ),
          const SizedBox(height: 14),

          // 2. Category Chips
          Text(
            _selectedMode == 'Technical'
                ? 'Technical Domain Category'
                : 'HR & Behavioral Topic',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: activeCategories.map((cat) {
              final isSelected = _selectedCategory == cat;
              return ChoiceChip(
                label: Text(cat),
                selected: isSelected,
                selectedColor: AppColors.primaryPurple,
                backgroundColor: AppColors.cardBackground,
                labelStyle: TextStyle(
                  color: isSelected ? Colors.white : AppColors.secondaryText,
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
                side: BorderSide(
                  color:
                      isSelected ? AppColors.primaryPurple : AppColors.border,
                ),
                onSelected: (val) {
                  if (val) setState(() => _selectedCategory = cat);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),

          // 3. Difficulty Level
          const Text(
            'Difficulty Level',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: MockInterviewService.difficulties.map((diff) {
              final isSelected = _selectedDifficulty == diff;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    onTap: () => setState(() => _selectedDifficulty = diff),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primaryPurple
                            : AppColors.secondaryCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primaryPurple
                              : AppColors.border,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        diff,
                        style: TextStyle(
                          color:
                              isSelected ? Colors.white : AppColors.primaryText,
                          fontSize: 11.5,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // Start Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isStarting ? null : _startInterview,
              icon: _isStarting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text(_isStarting
                  ? 'Preparing Questions...'
                  : 'Start AI Mock Interview (5 Questions)'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryPurple,
                side: const BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _scheduleMockInterviewInPlanner,
              icon: const Icon(Icons.alarm_add_rounded, size: 18),
              label: const Text('Schedule Practice Session in Planner'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Interview History & Performance',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryText,
              ),
            ),
            Text(
              '${_pastInterviews.length} sessions',
              style: const TextStyle(fontSize: 11, color: AppColors.mutedText),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_pastInterviews.isEmpty)
          CustomCard(
            padding: const EdgeInsets.all(20),
            child: const Center(
              child: Text(
                'No interviews taken yet. Start your first session above to test placement readiness!',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.mutedText, fontSize: 12.5),
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _pastInterviews.length,
            itemBuilder: (context, index) {
              final item = _pastInterviews[index];
              final dateStr = item.createdAt.split('T').first;
              final score = item.overallScore.clamp(0.0, 100.0);
              final isHigh = score >= 75;

              return CustomCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                onTap: () => _viewReport(item.id!),
                child: Row(
                  children: [
                    // Score Circle
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: item.status == 'Completed'
                            ? (isHigh
                                ? const Color(0xFF059669)
                                    .withValues(alpha: 0.15)
                                : const Color(0xFFD97706)
                                    .withValues(alpha: 0.15))
                            : AppColors.secondaryCard,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: item.status == 'Completed'
                              ? (isHigh
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFD97706))
                              : AppColors.border,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          item.status == 'Completed'
                              ? '${score.toInt()}%'
                              : '...',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: item.status == 'Completed'
                                ? (isHigh
                                    ? const Color(0xFF059669)
                                    : const Color(0xFFD97706))
                                : AppColors.mutedText,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.jobRole} (${item.category})',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.difficulty} • $dateStr • ${item.status}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded,
                        size: 14, color: AppColors.mutedText),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
