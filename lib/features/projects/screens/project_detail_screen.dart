import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/portfolio_context_formatter.dart';
import '../../../models/project.dart';
import '../../../models/task_model.dart';
import '../../../repositories/projects_repository.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../services/task_reminder_service.dart';
import '../../tasks/screens/add_edit_task_dialog.dart';
import 'add_edit_project_screen.dart';

class ProjectDetailScreen extends StatefulWidget {
  final Project initialProject;

  const ProjectDetailScreen({super.key, required this.initialProject});

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  late Project _project;
  final ProjectsRepository _repository = ProjectsRepository();
  final TasksRepository _tasksRepo = TasksRepository();
  List<TaskModel> _projectTasks = [];

  @override
  void initState() {
    super.initState();
    _project = widget.initialProject;
    _loadProjectTasks();
  }

  Future<void> _loadProjectTasks() async {
    if (_project.id != null) {
      final tasks = await _tasksRepo.getAllTasks(relatedProjectId: _project.id);
      if (mounted) {
        setState(() => _projectTasks = tasks);
      }
    }
  }

  Future<void> _addProjectTask() async {
    final now = DateTime.now();
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final result = await showDialog<TaskModel>(
      context: context,
      builder: (_) => AddEditTaskDialog(
        task: TaskModel(
          title: '',
          category: 'Projects',
          priority: 'Medium',
          dueDate: todayStr,
          dueTime: '18:00',
          relatedProjectId: _project.id,
          status: 'Not Started',
        ),
      ),
    );
    if (result != null) {
      final id = await _tasksRepo.addTask(result);
      await TaskReminderService().syncTaskReminders(result, id);
      _loadProjectTasks();
    }
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open external link')),
      );
    }
  }

  Future<void> _editProject() async {
    final updated = await Navigator.of(context).push<Project>(
      MaterialPageRoute(
        builder: (context) => AddEditProjectScreen(project: _project),
      ),
    );

    if (updated != null) {
      await _repository.updateProject(updated);
      setState(() => _project = updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Project updated successfully')),
        );
      }
    }
  }

  Future<void> _deleteProject() async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Delete Project',
      content:
          'Are you sure you want to delete "${_project.name}" from your portfolio?',
    );

    if (confirmed && mounted) {
      await _repository.deleteProject(_project.id!);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    switch (_project.status) {
      case 'Completed':
        statusColor = AppColors.success;
        break;
      case 'In Progress':
        statusColor = AppColors.brightAccent;
        break;
      case 'On Hold':
        statusColor = AppColors.warning;
        break;
      case 'Planned':
      default:
        statusColor = AppColors.info;
        break;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_project.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.content_copy_rounded, size: 20),
            tooltip: 'Copy Project Context for AI',
            onPressed: () async {
              final ctxText = PortfolioContextFormatter.formatProject(_project);
              await Clipboard.setData(ClipboardData(text: ctxText));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${_project.name} context copied!'),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.edit, size: 20),
            tooltip: 'Edit Project',
            onPressed: _editProject,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline,
                color: AppColors.error, size: 20),
            tooltip: 'Delete Project',
            onPressed: _deleteProject,
          ),
        ],
      ),
      body: SelectionArea(
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Card
            CustomCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          _project.category,
                          style: const TextStyle(
                              color: AppColors.secondaryText, fontSize: 12),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                              color: statusColor.withValues(alpha: 0.5)),
                        ),
                        child: Text(
                          _project.status,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _project.name,
                    style: const TextStyle(
                      color: AppColors.primaryText,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _project.shortDescription,
                    style: const TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Technologies
                  if (_project.technologies.isNotEmpty) ...[
                    const Text(
                      'Tech Stack',
                      style: TextStyle(
                          color: AppColors.mutedText,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _project.technologies.map((t) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.elevatedSurface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: AppColors.primaryAccent
                                    .withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            t,
                            style: const TextStyle(
                              color: AppColors.brightAccent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Deployment & Project Links
            if (_project.hasLinks) ...[
              CustomCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.link_rounded,
                            size: 17, color: AppColors.brightAccent),
                        SizedBox(width: 6),
                        Text(
                          'Project & Deployment Links',
                          style: TextStyle(
                            color: AppColors.primaryText,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _project.deploymentLinks.map((link) {
                        IconData iconData;
                        Color btnColor;
                        switch (link.type) {
                          case 'github':
                            iconData = Icons.code;
                            btnColor = AppColors.secondaryText;
                            break;
                          case 'vercel':
                            iconData = Icons.change_history_rounded;
                            btnColor = AppColors.brightAccent;
                            break;
                          case 'render':
                            iconData = Icons.cloud_queue_rounded;
                            btnColor = const Color(0xFF10B981);
                            break;
                          case 'demo':
                          default:
                            iconData = Icons.launch_rounded;
                            btnColor = AppColors.info;
                            break;
                        }

                        return InkWell(
                          onTap: () => _launchUrl(link.url),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: btnColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: btnColor.withValues(alpha: 0.4),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(iconData, size: 16, color: btnColor),
                                const SizedBox(width: 7),
                                Text(
                                  link.label,
                                  style: TextStyle(
                                    color: btnColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(Icons.arrow_outward_rounded,
                                    size: 13, color: btnColor),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Key Features
            if (_project.keyFeatures != null &&
                _project.keyFeatures!.isNotEmpty) ...[
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Key Features',
                      style: TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._project.keyFeatures!
                        .split('\n')
                        .where((l) => l.trim().isNotEmpty)
                        .map((feat) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('• ',
                                style: TextStyle(
                                    color: AppColors.brightAccent,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold)),
                            Expanded(
                              child: Text(
                                feat,
                                style: const TextStyle(
                                    color: AppColors.secondaryText,
                                    fontSize: 13,
                                    height: 1.4),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Problems Solved
            if (_project.problemsSolved != null &&
                _project.problemsSolved!.isNotEmpty) ...[
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Problems Solved',
                      style: TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _project.problemsSolved!,
                      style: const TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // What Learned
            if (_project.whatLearned != null &&
                _project.whatLearned!.isNotEmpty) ...[
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'What I Learned',
                      style: TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _project.whatLearned!,
                      style: const TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Timeline Card
            CustomCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Project Timeline',
                    style: TextStyle(
                      color: AppColors.primaryText,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Started:',
                          style: TextStyle(
                              color: AppColors.mutedText, fontSize: 13)),
                      Text(
                        DateFormatter.format(_project.startDate),
                        style: const TextStyle(
                            color: AppColors.primaryText,
                            fontSize: 13,
                            fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Completed:',
                          style: TextStyle(
                              color: AppColors.mutedText, fontSize: 13)),
                      Text(
                        DateFormatter.format(_project.completionDate),
                        style: const TextStyle(
                            color: AppColors.primaryText,
                            fontSize: 13,
                            fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Project Tasks & Milestones Card
            CustomCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.checklist_rounded,
                              size: 18, color: AppColors.primaryPurple),
                          const SizedBox(width: 8),
                          Text(
                            'Project Tasks & Milestones (${_projectTasks.where((t) => t.isCompleted).length}/${_projectTasks.length})',
                            style: const TextStyle(
                              color: AppColors.primaryText,
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: AppColors.primaryPurple, size: 22),
                        tooltip: 'Add Task for Project',
                        onPressed: _addProjectTask,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_projectTasks.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No tasks linked yet. Break this project down into small action steps and track them here!',
                        style: TextStyle(
                          color: AppColors.mutedText,
                          fontSize: 12,
                        ),
                      ),
                    )
                  else
                    ..._projectTasks.map((task) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Checkbox(
                              value: task.isCompleted,
                              activeColor: AppColors.primaryPurple,
                              onChanged: (val) async {
                                if (task.id != null) {
                                  final newStatus = !task.isCompleted;
                                  if (newStatus) {
                                    await TaskReminderService()
                                        .cancelTaskReminders(task.id!);
                                  }
                                  await _tasksRepo.toggleTaskComplete(
                                      task.id!, task.isCompleted);
                                  if (!newStatus) {
                                    final restored = task.copyWith(
                                        isCompleted: false,
                                        status: 'In Progress');
                                    await TaskReminderService()
                                        .syncTaskReminders(restored, task.id!);
                                  }
                                  _loadProjectTasks();
                                }
                              },
                            ),
                            Expanded(
                              child: Text(
                                task.title,
                                style: TextStyle(
                                  fontSize: 13,
                                  decoration: task.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: task.isCompleted
                                      ? AppColors.mutedText
                                      : AppColors.primaryText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
