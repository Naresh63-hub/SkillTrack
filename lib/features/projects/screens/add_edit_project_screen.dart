import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/utils/portfolio_context_formatter.dart';
import '../../../core/utils/validators.dart';
import '../../../models/project.dart';
import '../../../services/draft_service.dart';

class AddEditProjectScreen extends StatefulWidget {
  final Project? project;

  const AddEditProjectScreen({super.key, this.project});

  @override
  State<AddEditProjectScreen> createState() => _AddEditProjectScreenState();
}

class _AddEditProjectScreenState extends State<AddEditProjectScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _shortDescController;
  late TextEditingController _detailedDescController;
  late TextEditingController _techInputController;
  late TextEditingController _githubController;
  late TextEditingController _demoController;
  late TextEditingController _vercelController;
  late TextEditingController _renderController;
  late TextEditingController _featuresController;
  late TextEditingController _problemsController;
  late TextEditingController _learnedController;
  late TextEditingController _notesController;

  late String _category;
  late String _status;
  List<String> _technologies = [];
  DateTime? _startDate;
  DateTime? _completionDate;
  bool _draftRestored = false;
  bool _showSelectableFormText = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final p = widget.project;
    _nameController = TextEditingController(text: p?.name ?? '');
    _shortDescController =
        TextEditingController(text: p?.shortDescription ?? '');
    _detailedDescController =
        TextEditingController(text: p?.detailedDescription ?? '');
    _techInputController = TextEditingController();
    _githubController = TextEditingController(text: p?.githubUrl ?? '');
    _demoController = TextEditingController(text: p?.liveDemoUrl ?? '');
    _vercelController = TextEditingController(text: p?.vercelUrl ?? '');
    _renderController = TextEditingController(text: p?.renderUrl ?? '');
    _featuresController = TextEditingController(text: p?.keyFeatures ?? '');
    _problemsController = TextEditingController(text: p?.problemsSolved ?? '');
    _learnedController = TextEditingController(text: p?.whatLearned ?? '');
    _notesController = TextEditingController(text: p?.notes ?? '');

    _category = p?.category ?? AppStrings.skillCategories.first;
    _status = p?.status ?? 'In Progress';
    _technologies = p != null ? List<String>.from(p.technologies) : [];

    if (p?.startDate != null && p!.startDate!.isNotEmpty) {
      try {
        _startDate = DateTime.parse(p.startDate!);
      } catch (_) {}
    }
    if (p?.completionDate != null && p!.completionDate!.isNotEmpty) {
      try {
        _completionDate = DateTime.parse(p.completionDate!);
      } catch (_) {}
    }

    if (widget.project == null) {
      _restoreDraft();
      _nameController.addListener(_autoSaveDraft);
      _shortDescController.addListener(_autoSaveDraft);
      _detailedDescController.addListener(_autoSaveDraft);
      _githubController.addListener(_autoSaveDraft);
      _demoController.addListener(_autoSaveDraft);
      _notesController.addListener(_autoSaveDraft);
    }
  }

  Future<void> _restoreDraft() async {
    final draft = await DraftService.instance.getDraft('add_project');
    if (draft != null && mounted) {
      setState(() {
        if (draft['name'] != null && _nameController.text.isEmpty) {
          _nameController.text = draft['name'];
        }
        if (draft['shortDesc'] != null && _shortDescController.text.isEmpty) {
          _shortDescController.text = draft['shortDesc'];
        }
        if (draft['detailedDesc'] != null &&
            _detailedDescController.text.isEmpty) {
          _detailedDescController.text = draft['detailedDesc'];
        }
        if (draft['github'] != null && _githubController.text.isEmpty) {
          _githubController.text = draft['github'];
        }
        if (draft['demo'] != null && _demoController.text.isEmpty) {
          _demoController.text = draft['demo'];
        }
        if (draft['notes'] != null && _notesController.text.isEmpty) {
          _notesController.text = draft['notes'];
        }
        if (draft['category'] != null) {
          _category = draft['category'];
        }
        if (draft['status'] != null) {
          _status = draft['status'];
        }
        if (draft['technologies'] != null && draft['technologies'] is List) {
          _technologies = List<String>.from(draft['technologies']);
        }
        if (_nameController.text.isNotEmpty ||
            _shortDescController.text.isNotEmpty) {
          _draftRestored = true;
        }
      });
    }
  }

  void _autoSaveDraft() {
    if (widget.project != null) return;
    DraftService.instance.saveDraft('add_project', {
      'name': _nameController.text,
      'shortDesc': _shortDescController.text,
      'detailedDesc': _detailedDescController.text,
      'github': _githubController.text,
      'demo': _demoController.text,
      'notes': _notesController.text,
      'category': _category,
      'status': _status,
      'technologies': _technologies,
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _autoSaveDraft();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nameController.dispose();
    _shortDescController.dispose();
    _detailedDescController.dispose();
    _techInputController.dispose();
    _githubController.dispose();
    _demoController.dispose();
    _vercelController.dispose();
    _renderController.dispose();
    _featuresController.dispose();
    _problemsController.dispose();
    _learnedController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _addTechnology(String tech) {
    final trimmed = tech.trim();
    if (trimmed.isNotEmpty && !_technologies.contains(trimmed)) {
      setState(() {
        _technologies.add(trimmed);
        _techInputController.clear();
      });
    }
  }

  void _removeTechnology(String tech) {
    setState(() => _technologies.remove(tech));
  }

  String _buildFormContextPrompt() {
    return PortfolioContextFormatter.buildProjectFormPrompt(
      name: _nameController.text.trim(),
      shortDescription: _shortDescController.text.trim(),
      category: _category,
      status: _status,
      technologies: _technologies,
      startDate: _startDate?.toIso8601String().split('T').first,
      completionDate: _completionDate?.toIso8601String().split('T').first,
      githubUrl: _githubController.text.trim(),
      vercelUrl: _vercelController.text.trim(),
      renderUrl: _renderController.text.trim(),
      liveDemoUrl: _demoController.text.trim(),
      detailedDescription: _detailedDescController.text.trim(),
      keyFeatures: _featuresController.text.trim(),
      problemsSolved: _problemsController.text.trim(),
      whatLearned: _learnedController.text.trim(),
    );
  }

  Future<void> _copyFormContextForAi() async {
    await Clipboard.setData(ClipboardData(text: _buildFormContextPrompt()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'Form template copied! Paste into any AI, then use "Paste & Auto-Fill".'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primaryPurple,
      ),
    );
  }

  Future<void> _openSmartPasteDialog() async {
    final pasteController = TextEditingController();
    // Pre-fill from clipboard if available on Web/Desktop/Mobile
    try {
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      if (clip?.text != null && clip!.text!.trim().isNotEmpty) {
        pasteController.text = clip.text!.trim();
      }
    } catch (_) {}

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.auto_awesome_rounded,
                color: AppColors.primaryPurple, size: 22),
            SizedBox(width: 8),
            Expanded(child: Text('Paste AI Project Details')),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste the JSON or "Key: Value" details returned by your AI agent to fill all fields automatically:',
                style: TextStyle(fontSize: 12.5, color: AppColors.secondaryText),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pasteController,
                maxLines: 9,
                style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                decoration: const InputDecoration(
                  hintText: '{\n  "name": "...",\n  "shortDescription": "...",\n  ...\n}',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryPurple,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final parsed = PortfolioContextFormatter.parseProjectFormImport(
                pasteController.text,
              );
              if (parsed == null) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text(
                        'Could not detect project fields. Paste JSON or Key: Value lines.'),
                    backgroundColor: AppColors.error,
                  ),
                );
                return;
              }
              _applyImportedFormFields(parsed);
              Navigator.of(ctx).pop();
            },
            icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
            label: const Text('Auto-Fill Form'),
          ),
        ],
      ),
    );
    pasteController.dispose();
  }

  void _applyImportedFormFields(Map<String, dynamic> parsed) {
    setState(() {
      if (parsed['name'] is String) _nameController.text = parsed['name'];
      if (parsed['shortDescription'] is String) {
        _shortDescController.text = parsed['shortDescription'];
      }
      if (parsed['category'] is String) _category = parsed['category'];
      if (parsed['status'] is String) _status = parsed['status'];
      if (parsed['technologies'] is List) {
        _technologies = List<String>.from(parsed['technologies']);
      }
      if (parsed['startDate'] is String) {
        final d = DateTime.tryParse(parsed['startDate']);
        if (d != null) _startDate = d;
      }
      if (parsed['completionDate'] is String) {
        final d = DateTime.tryParse(parsed['completionDate']);
        if (d != null) _completionDate = d;
      }
      if (parsed['githubUrl'] is String) {
        _githubController.text = parsed['githubUrl'];
      }
      if (parsed['vercelUrl'] is String) {
        _vercelController.text = parsed['vercelUrl'];
      }
      if (parsed['renderUrl'] is String) {
        _renderController.text = parsed['renderUrl'];
      }
      if (parsed['liveDemoUrl'] is String) {
        _demoController.text = parsed['liveDemoUrl'];
      }
      if (parsed['detailedDescription'] is String) {
        _detailedDescController.text = parsed['detailedDescription'];
      }
      if (parsed['keyFeatures'] is String) {
        _featuresController.text = parsed['keyFeatures'];
      }
      if (parsed['problemsSolved'] is String) {
        _problemsController.text = parsed['problemsSolved'];
      }
      if (parsed['whatLearned'] is String) {
        _learnedController.text = parsed['whatLearned'];
      }
    });
    _autoSaveDraft();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Form auto-filled from AI response!'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.project != null;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(isEditing ? 'Edit Project' : 'New Portfolio Project'),
            if (_draftRestored) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryPurple.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: AppColors.primaryPurple.withValues(alpha: 0.4),
                  ),
                ),
                child: const Text(
                  'Draft restored',
                  style: TextStyle(
                    color: AppColors.lightPurple,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.content_copy_rounded, size: 20),
            tooltip: 'Copy AI Form Prompt',
            onPressed: _copyFormContextForAi,
          ),
          IconButton(
            icon: const Icon(Icons.auto_awesome_rounded,
                size: 20, color: AppColors.primaryPurple),
            tooltip: 'Paste AI Response & Auto-Fill',
            onPressed: _openSmartPasteDialog,
          ),
          IconButton(
            icon: const Icon(Icons.check, color: AppColors.brightAccent),
            tooltip: 'Save',
            onPressed: _saveProject,
          ),
        ],
      ),
      body: SelectionArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // AI Form Helper Card (Selectable by mouse + 1-click Copy / Paste Auto-Fill)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryCard.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome_rounded,
                              size: 16, color: AppColors.primaryPurple),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'AI Quick-Fill: Copy this page schema for any AI, then paste the reply back.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _copyFormContextForAi,
                            icon: const Icon(Icons.content_copy_rounded, size: 15),
                            label: const Text('Copy Form Prompt',
                                style: TextStyle(fontSize: 12)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                              backgroundColor: AppColors.cardBackground,
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: _openSmartPasteDialog,
                            icon: const Icon(Icons.auto_fix_high_rounded, size: 15),
                            label: const Text('Paste & Auto-Fill',
                                style: TextStyle(fontSize: 12)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryPurple,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => setState(() =>
                                _showSelectableFormText = !_showSelectableFormText),
                            icon: Icon(
                              _showSelectableFormText
                                  ? Icons.visibility_off_outlined
                                  : Icons.text_fields_rounded,
                              size: 15,
                            ),
                            label: Text(
                              _showSelectableFormText
                                  ? 'Hide Selectable Text'
                                  : 'Select by Mouse',
                              style: const TextStyle(fontSize: 12),
                            ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 6),
                              minimumSize: Size.zero,
                            ),
                          ),
                        ],
                      ),
                      if (_showSelectableFormText) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.cardBackground,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: SelectableText(
                            _buildFormContextPrompt(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontFamily: 'monospace',
                              color: AppColors.primaryText,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Project Name
              TextFormField(
                controller: _nameController,
                validator: (v) => Validators.requiredField(v, 'Project name'),
                style: const TextStyle(
                    color: AppColors.primaryText,
                    fontSize: 15,
                    fontWeight: FontWeight.bold),
                decoration: const InputDecoration(
                  labelText: 'Project Name *',
                  hintText: 'e.g. SkillTrack, FoodAI',
                  prefixIcon: Icon(Icons.folder, color: AppColors.mutedText),
                ),
              ),
              const SizedBox(height: 14),

              // Short Description
              TextFormField(
                controller: _shortDescController,
                validator: (v) =>
                    Validators.requiredField(v, 'Short description'),
                maxLines: 2,
                style: const TextStyle(
                    color: AppColors.primaryText, fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: 'Short Tagline / Summary *',
                  hintText:
                      'Brief one or two sentence description of the project...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),

              // Category & Status (Responsive layout to ensure dropdown text never overlaps arrow on mobile)
              LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 460;

                  final categoryField = DropdownButtonFormField<String>(
                    value: _category,
                    isExpanded: true,
                    isDense: true,
                    iconSize: 20,
                    dropdownColor: AppColors.secondaryBackground,
                    style: const TextStyle(
                        color: AppColors.primaryText, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Category *',
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      prefixIcon: Icon(Icons.category,
                          size: 18, color: AppColors.mutedText),
                      prefixIconConstraints:
                          BoxConstraints(minWidth: 38, minHeight: 38),
                    ),
                    items: AppStrings.skillCategories.map((c) {
                      return DropdownMenuItem(
                          value: c,
                          child: Text(c, overflow: TextOverflow.ellipsis));
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
                    },
                  );

                  final statusField = DropdownButtonFormField<String>(
                    value: _status,
                    isExpanded: true,
                    isDense: true,
                    iconSize: 20,
                    dropdownColor: AppColors.secondaryBackground,
                    style: const TextStyle(
                        color: AppColors.primaryText, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      prefixIcon:
                          Icon(Icons.flag, size: 18, color: AppColors.mutedText),
                      prefixIconConstraints:
                          BoxConstraints(minWidth: 38, minHeight: 38),
                    ),
                    items: AppStrings.projectStatuses.map((s) {
                      return DropdownMenuItem(
                          value: s,
                          child: Text(s, overflow: TextOverflow.ellipsis));
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _status = v);
                    },
                  );

                  if (isCompact) {
                    return Column(
                      children: [
                        categoryField,
                        const SizedBox(height: 14),
                        statusField,
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(child: categoryField),
                      const SizedBox(width: 12),
                      Expanded(child: statusField),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),

              // Technologies Tag Entry
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _techInputController,
                      style: const TextStyle(
                          color: AppColors.primaryText, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Technologies Used',
                        hintText:
                            'Type tech (e.g. Flutter, SQLite) & press add',
                        prefixIcon: Icon(Icons.memory,
                            size: 20, color: AppColors.mutedText),
                      ),
                      onSubmitted: _addTechnology,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => _addTechnology(_techInputController.text),
                    child: const Text('Add'),
                  ),
                ],
              ),
              if (_technologies.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _technologies.map((tech) {
                    return Chip(
                      label: Text(tech),
                      deleteIcon: const Icon(Icons.close, size: 14),
                      onDeleted: () => _removeTechnology(tech),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 14),

              // Dates
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today, size: 15),
                      label: Text(
                        _startDate == null
                            ? 'Start Date'
                            : '${_startDate!.day}/${_startDate!.month}/${_startDate!.year}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _startDate ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) setState(() => _startDate = picked);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.task_alt, size: 15),
                      label: Text(
                        _completionDate == null
                            ? 'Completion Date'
                            : '${_completionDate!.day}/${_completionDate!.month}/${_completionDate!.year}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _completionDate ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null)
                          setState(() => _completionDate = picked);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Deployment & Project Links Section
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border, width: 0.9),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.link_rounded,
                            size: 18, color: AppColors.brightAccent),
                        SizedBox(width: 8),
                        Text(
                          'Deployment & Repository Links',
                          style: TextStyle(
                            color: AppColors.primaryText,
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Include your source repository and cloud deployment links (Vercel, Render, or Live Demo).',
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // GitHub
                    TextFormField(
                      controller: _githubController,
                      validator: Validators.optionalUrl,
                      style: const TextStyle(
                          color: AppColors.primaryText, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'GitHub Repository URL',
                        hintText: 'https://github.com/username/project',
                        prefixIcon: Icon(Icons.code,
                            size: 19, color: AppColors.mutedText),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Vercel Deployment Link
                    TextFormField(
                      controller: _vercelController,
                      validator: Validators.optionalUrl,
                      style: const TextStyle(
                          color: AppColors.primaryText, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Vercel Deployment URL',
                        hintText: 'https://your-project.vercel.app',
                        prefixIcon: Icon(Icons.change_history_rounded,
                            size: 19, color: AppColors.brightAccent),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Render Deployment Link
                    TextFormField(
                      controller: _renderController,
                      validator: Validators.optionalUrl,
                      style: const TextStyle(
                          color: AppColors.primaryText, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Render Deployment URL',
                        hintText: 'https://your-api.onrender.com',
                        prefixIcon: Icon(Icons.cloud_queue_rounded,
                            size: 19, color: Color(0xFF10B981)),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Live Demo URL
                    TextFormField(
                      controller: _demoController,
                      validator: Validators.optionalUrl,
                      style: const TextStyle(
                          color: AppColors.primaryText, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Live Demo URL (Optional)',
                        hintText: 'https://project-demo.web.app',
                        prefixIcon: Icon(Icons.launch_rounded,
                            size: 19, color: AppColors.info),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Detailed Description
              TextFormField(
                controller: _detailedDescController,
                maxLines: 4,
                style: const TextStyle(
                    color: AppColors.primaryText, fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: 'Detailed Architecture & Overview',
                  hintText:
                      'Architecture, offline storage implementation, performance considerations...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),

              // Key Features
              TextFormField(
                controller: _featuresController,
                maxLines: 3,
                style: const TextStyle(
                    color: AppColors.primaryText, fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: 'Key Features (1 per line)',
                  hintText:
                      '1. Dynamic progress tracking\n2. SQLite schema migrations\n3. ATS resume generation',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),

              // Problems Solved
              TextFormField(
                controller: _problemsController,
                maxLines: 2,
                style: const TextStyle(
                    color: AppColors.primaryText, fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: 'Problems Solved',
                  hintText:
                      'What challenge did this software address for users?',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),

              // What Learned
              TextFormField(
                controller: _learnedController,
                maxLines: 2,
                style: const TextStyle(
                    color: AppColors.primaryText, fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: 'What You Learned',
                  hintText: 'Technical skills and best practices gained...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 24),

              // Save Button
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                ),
                icon: const Icon(Icons.save),
                label: Text(isEditing ? 'Save Changes' : 'Create Project'),
                onPressed: _saveProject,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  void _saveProject() {
    if (!_formKey.currentState!.validate()) return;

    final project = Project(
      id: widget.project?.id,
      name: _nameController.text.trim(),
      shortDescription: _shortDescController.text.trim(),
      detailedDescription: _detailedDescController.text.trim().isEmpty
          ? null
          : _detailedDescController.text.trim(),
      category: _category,
      technologies: _technologies,
      status: _status,
      startDate: _startDate?.toIso8601String().split('T').first,
      completionDate: _completionDate?.toIso8601String().split('T').first,
      githubUrl: _githubController.text.trim().isEmpty
          ? null
          : _githubController.text.trim(),
      liveDemoUrl: _demoController.text.trim().isEmpty
          ? null
          : _demoController.text.trim(),
      vercelUrl: _vercelController.text.trim().isEmpty
          ? null
          : _vercelController.text.trim(),
      renderUrl: _renderController.text.trim().isEmpty
          ? null
          : _renderController.text.trim(),
      keyFeatures: _featuresController.text.trim().isEmpty
          ? null
          : _featuresController.text.trim(),
      problemsSolved: _problemsController.text.trim().isEmpty
          ? null
          : _problemsController.text.trim(),
      whatLearned: _learnedController.text.trim().isEmpty
          ? null
          : _learnedController.text.trim(),
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      createdAt: widget.project?.createdAt,
    );

    if (widget.project == null) {
      DraftService.instance.clearDraft('add_project');
    }
    Navigator.of(context).pop(project);
  }
}
