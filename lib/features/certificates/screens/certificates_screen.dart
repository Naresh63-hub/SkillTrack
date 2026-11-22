import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/search_filter_bar.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/document_action_helper.dart';
import '../../../models/certificate.dart';
import '../../../models/task_model.dart';
import '../../../repositories/certificates_repository.dart';
import '../../../repositories/tasks_repository.dart';
import 'add_edit_certificate_dialog.dart';
import 'certificate_viewer_screen.dart';

class CertificatesScreen extends StatefulWidget {
  const CertificatesScreen({super.key});

  @override
  State<CertificatesScreen> createState() => _CertificatesScreenState();
}

class _CertificatesScreenState extends State<CertificatesScreen> {
  final CertificatesRepository _repository = CertificatesRepository();
  final TextEditingController _searchController = TextEditingController();

  List<Certificate> _certificates = [];
  bool _isLoading = true;
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _loadCertificates();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCertificates() async {
    setState(() => _isLoading = true);
    final results = await _repository.getAllCertificates(
      category: _selectedCategory,
      searchQuery: _searchController.text,
    );
    setState(() {
      _certificates = results;
      _isLoading = false;
    });
  }

  Future<void> _addCertificate() async {
    final newCert = await showDialog<Certificate>(
      context: context,
      builder: (context) => const AddEditCertificateDialog(),
    );

    if (newCert != null) {
      await _repository.addCertificate(newCert);
      await _syncCertToPlanner(newCert);
      _loadCertificates();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Certificate added successfully')),
        );
      }
    }
  }

  Future<void> _editCertificate(Certificate certificate) async {
    final updated = await showDialog<Certificate>(
      context: context,
      builder: (context) => AddEditCertificateDialog(certificate: certificate),
    );

    if (updated != null) {
      await _repository.updateCertificate(updated);
      await _syncCertToPlanner(updated);
      _loadCertificates();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Certificate updated successfully')),
        );
      }
    }
  }

  Future<void> _syncCertToPlanner(Certificate cert) async {
    if (cert.expirationDate == null || cert.expirationDate!.trim().isEmpty) {
      return;
    }
    final expStr = cert.expirationDate!.split('T').first;
    final expDate = DateTime.tryParse(expStr);
    if (expDate != null && expDate.isAfter(DateTime.now())) {
      final task = TaskModel(
        title: 'Renew Certificate: ${cert.name}',
        description:
            'Certification from ${cert.issuingOrganization} expires on $expStr. Complete renewal requirements before expiry date.',
        category: 'Personal',
        priority: 'Medium',
        dueDate: expStr,
        dueTime: '09:00',
        status: 'Not Started',
      );
      await TasksRepository().addTask(task);
    }
  }

  Future<void> _deleteCertificate(Certificate certificate) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Delete Certificate',
      content: 'Are you sure you want to delete "${certificate.name}"?',
    );

    if (confirmed) {
      await _repository.deleteCertificate(certificate.id!);
      _loadCertificates();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Certificate deleted')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Certifications'),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.brightAccent,
        foregroundColor: Colors.white,
        onPressed: _addCertificate,
        tooltip: 'Add Certificate',
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SearchFilterBar(
              controller: _searchController,
              hintText: 'Search certificates or organizations...',
              onChanged: (_) => _loadCertificates(),
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _buildCategoryChip('All'),
                ...AppStrings.certificateCategories
                    .map((c) => _buildCategoryChip(c)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                        color: AppColors.brightAccent))
                : _certificates.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.workspace_premium_outlined,
                        title: _searchController.text.isNotEmpty ||
                                _selectedCategory != 'All'
                            ? 'No Matching Documents'
                            : 'No Achievements Recorded',
                        description: _searchController.text.isNotEmpty ||
                                _selectedCategory != 'All'
                            ? 'Try different search keywords or category filters.'
                            : 'Upload and organize your internship offer letters, completion certificates, and credentials with verification links and document files.',
                        actionLabel: 'Add Achievement / Document',
                        onAction: _addCertificate,
                      )
                    : RefreshIndicator(
                        color: AppColors.brightAccent,
                        backgroundColor: AppColors.cardBackground,
                        onRefresh: _loadCertificates,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                          itemCount: _certificates.length,
                          itemBuilder: (context, index) {
                            final cert = _certificates[index];
                            return _buildCertificateCard(cert);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(String category) {
    final isSelected = _selectedCategory == category;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        selected: isSelected,
        label: Text(category),
        selectedColor: AppColors.elevatedSurface,
        backgroundColor: AppColors.surfaceVariant,
        labelStyle: TextStyle(
          color: isSelected ? AppColors.brightAccent : AppColors.secondaryText,
          fontSize: 11.5,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
        side: BorderSide(
          color: isSelected ? AppColors.brightAccent : AppColors.border,
          width: isSelected ? 1.2 : 0.8,
        ),
        onSelected: (selected) {
          setState(() {
            _selectedCategory = category;
          });
          _loadCertificates();
        },
      ),
    );
  }

  Widget _buildCertificateCard(Certificate cert) {
    IconData cardIcon;
    Color accentColor;
    String badgeLabel;

    if (cert.category.contains('Offer Letter')) {
      cardIcon = Icons.mark_email_read_rounded;
      accentColor = const Color(0xFF2563EB); // Royal Blue
      badgeLabel = 'Offer Letter';
    } else if (cert.category.contains('Completion Certificate')) {
      cardIcon = Icons.military_tech_rounded;
      accentColor = const Color(0xFF059669); // Emerald Green
      badgeLabel = 'Internship';
    } else if (cert.category.contains('Hackathon')) {
      cardIcon = Icons.emoji_events_rounded;
      accentColor = const Color(0xFFD97706); // Amber
      badgeLabel = 'Hackathon';
    } else if (cert.category.contains('Recommendation')) {
      cardIcon = Icons.description_rounded;
      accentColor = const Color(0xFF7C3AED); // Purple
      badgeLabel = 'LOR';
    } else if (cert.category.contains('Academic')) {
      cardIcon = Icons.school_rounded;
      accentColor = const Color(0xFFDB2777); // Pink/Rose
      badgeLabel = 'Award';
    } else {
      cardIcon = Icons.verified_rounded;
      accentColor = AppColors.primaryPurple;
      badgeLabel = cert.category;
    }

    return CustomCard(
      onTap: () {
        Navigator.of(context)
            .push(
              MaterialPageRoute(
                builder: (context) =>
                    CertificateViewerScreen(certificate: cert),
              ),
            )
            .then((_) => _loadCertificates());
      },
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accentColor.withValues(alpha: 0.3)),
                ),
                child: Icon(cardIcon, color: accentColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cert.name,
                      style: const TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            cert.issuingOrganization,
                            style: const TextStyle(
                              color: AppColors.secondaryAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                                color: accentColor.withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              color: accentColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert,
                    size: 18, color: AppColors.mutedText),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                color: AppColors.secondaryBackground,
                onSelected: (action) {
                  if (action == 'view') {
                    DocumentActionHelper.viewDocument(context, cert);
                  } else if (action == 'download') {
                    DocumentActionHelper.downloadDocument(context, cert);
                  } else if (action == 'share') {
                    DocumentActionHelper.showShareDialog(context, cert);
                  } else if (action == 'verify') {
                    if (cert.hasVerificationUrl) {
                      final uri = Uri.tryParse(cert.verificationUrl!);
                      if (uri != null) {
                        launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    }
                  } else if (action == 'edit') {
                    _editCertificate(cert);
                  } else if (action == 'delete') {
                    _deleteCertificate(cert);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'view',
                    child: Row(
                      children: [
                        Icon(Icons.visibility_outlined,
                            size: 16, color: AppColors.brightAccent),
                        SizedBox(width: 8),
                        Text('View Document',
                            style: TextStyle(
                                color: AppColors.primaryText, fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'download',
                    child: Row(
                      children: [
                        Icon(Icons.download_rounded,
                            size: 16, color: AppColors.secondaryAccent),
                        SizedBox(width: 8),
                        Text('Download Document',
                            style: TextStyle(
                                color: AppColors.primaryText, fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'share',
                    child: Row(
                      children: [
                        Icon(Icons.share_rounded,
                            size: 16, color: AppColors.primaryPurple),
                        SizedBox(width: 8),
                        Text('Share Certificate',
                            style: TextStyle(
                                color: AppColors.primaryText, fontSize: 13)),
                      ],
                    ),
                  ),
                  if (cert.hasVerificationUrl)
                    const PopupMenuItem(
                      value: 'verify',
                      child: Row(
                        children: [
                          Icon(Icons.open_in_new_rounded,
                              size: 16, color: AppColors.brightAccent),
                          SizedBox(width: 8),
                          Text('Verify Online',
                              style: TextStyle(
                                  color: AppColors.primaryText, fontSize: 13)),
                        ],
                      ),
                    ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit,
                            size: 16, color: AppColors.secondaryText),
                        SizedBox(width: 8),
                        Text('Edit',
                            style: TextStyle(
                                color: AppColors.primaryText, fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, size: 16, color: AppColors.error),
                        SizedBox(width: 8),
                        Text('Delete',
                            style: TextStyle(
                                color: AppColors.error, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Issued: ${DateFormatter.format(cert.completionDate)}',
                style:
                    const TextStyle(color: AppColors.mutedText, fontSize: 11),
              ),
              Row(
                children: [
                  if (cert.hasFile)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.attachment,
                              size: 12, color: AppColors.secondaryAccent),
                          SizedBox(width: 2),
                          Text('Doc',
                              style: TextStyle(
                                  color: AppColors.secondaryAccent,
                                  fontSize: 10)),
                        ],
                      ),
                    ),
                  if (cert.hasVerificationUrl)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.link,
                              size: 12, color: AppColors.brightAccent),
                          SizedBox(width: 2),
                          Text('Link',
                              style: TextStyle(
                                  color: AppColors.brightAccent, fontSize: 10)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 0.8, color: AppColors.border),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(
                      color: AppColors.brightAccent.withValues(alpha: 0.35),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.visibility_outlined,
                      size: 14, color: AppColors.brightAccent),
                  label: const Text(
                    'View',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.brightAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () =>
                      DocumentActionHelper.viewDocument(context, cert),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(
                      color: AppColors.secondaryAccent.withValues(alpha: 0.5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.download_rounded,
                      size: 14, color: AppColors.brightAccent),
                  label: const Text(
                    'Download',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.brightAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () =>
                      DocumentActionHelper.downloadDocument(context, cert),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(
                      color: AppColors.primaryPurple.withValues(alpha: 0.35),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.share_outlined,
                      size: 14, color: AppColors.primaryPurple),
                  label: const Text(
                    'Share',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.primaryPurple,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () =>
                      DocumentActionHelper.showShareDialog(context, cert),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
