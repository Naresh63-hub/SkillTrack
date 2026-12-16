import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/utils/validators.dart';
import '../../../core/utils/file_utils.dart';
import '../../../models/certificate.dart';
import '../../../services/cloud_storage_service.dart';

class AddEditCertificateDialog extends StatefulWidget {
  final Certificate? certificate;

  const AddEditCertificateDialog({super.key, this.certificate});

  @override
  State<AddEditCertificateDialog> createState() =>
      _AddEditCertificateDialogState();
}

class _AddEditCertificateDialogState extends State<AddEditCertificateDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _orgController;
  late TextEditingController _credIdController;
  late TextEditingController _urlController;
  late TextEditingController _descController;
  late String _category;
  DateTime _completionDate = DateTime.now();
  DateTime? _expirationDate;
  String? _localFilePath;
  String? _pickedFileName;
  bool _isPickingFile = false;

  @override
  void initState() {
    super.initState();
    final c = widget.certificate;
    _nameController = TextEditingController(text: c?.name ?? '');
    _orgController = TextEditingController(text: c?.issuingOrganization ?? '');
    _credIdController = TextEditingController(text: c?.credentialId ?? '');
    _urlController = TextEditingController(text: c?.verificationUrl ?? '');
    _descController = TextEditingController(text: c?.description ?? '');
    final initialCat = c?.category ?? AppStrings.certificateCategories.first;
    _category = AppStrings.certificateCategories.contains(initialCat)
        ? initialCat
        : AppStrings.certificateCategories.first;
    _localFilePath = c?.localFilePath;

    if (c?.completionDate != null && c!.completionDate.isNotEmpty) {
      try {
        _completionDate = DateTime.parse(c.completionDate);
      } catch (_) {}
    }
    if (c?.expirationDate != null && c!.expirationDate!.isNotEmpty) {
      try {
        _expirationDate = DateTime.parse(c.expirationDate!);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _orgController.dispose();
    _credIdController.dispose();
    _urlController.dispose();
    _descController.dispose();
    super.dispose();
  }

  String _getFileName() {
    if (_pickedFileName != null) return _pickedFileName!;
    if (_localFilePath == null) return '';
    if (_localFilePath!.startsWith('data:')) {
      final match = RegExp(r'name=([^;]+);').firstMatch(_localFilePath!);
      if (match != null) {
        return Uri.decodeComponent(match.group(1)!);
      }
      return 'Document';
    }
    return _localFilePath!.split(RegExp(r'[/\\]')).last;
  }

  Future<void> _pickCertificateFile() async {
    setState(() => _isPickingFile = true);
    try {
      FilePickerResult? result;
      try {
        result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
          withData: true,
        );
      } catch (pickerErr) {
        debugPrint('Custom file picker failed, falling back to any: $pickerErr');
        result = await FilePicker.platform.pickFiles(
          type: FileType.any,
          withData: true,
        );
      }

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.single;
        final name = file.name;
        final ext = (file.extension ??
                (name.contains('.') ? name.split('.').last : 'pdf'))
            .toLowerCase();

        if (kIsWeb) {
          final fileBytes = file.bytes;
          if (fileBytes != null && fileBytes.isNotEmpty) {
            // Try uploading to Supabase Storage first for cross-device sync
            final remoteUrl = await CloudStorageService.instance.uploadBytes(
              bytes: fileBytes,
              fileName: name,
              folder: 'certificates',
            );
            final mime = ext == 'pdf'
                ? 'application/pdf'
                : (ext == 'png'
                    ? 'image/png'
                    : (ext == 'webp' ? 'image/webp' : 'image/jpeg'));
            final base64Content = base64Encode(fileBytes);
            final dataUri =
                'data:$mime;name=${Uri.encodeComponent(name)};base64,$base64Content';
            setState(() {
              _localFilePath = remoteUrl ?? dataUri;
              _pickedFileName = name;
            });
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Attached "$name" successfully'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.success,
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          }
        } else {
          // Native platforms (Android, iOS, Desktop)
          String? remoteUrl;
          if (file.bytes != null && file.bytes!.isNotEmpty) {
            remoteUrl = await CloudStorageService.instance.uploadBytes(
              bytes: file.bytes!,
              fileName: name,
              folder: 'certificates',
            );
          }

          String? persistentPath;
          if (file.path != null) {
            persistentPath = await FileUtils.copyFileToAppStorage(file.path!);
            persistentPath ??= file.path;
          } else if (file.bytes != null && file.bytes!.isNotEmpty) {
            persistentPath = await FileUtils.saveBytesToAppStorage(
              file.bytes!,
              name,
            );
          }

          final resolvedPath = remoteUrl ?? persistentPath;
          if (resolvedPath != null) {
            setState(() {
              _localFilePath = resolvedPath;
              _pickedFileName = name;
            });
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Attached "$name" successfully'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.success,
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          } else {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Could not access selected file. Please try another file.'),
                  backgroundColor: AppColors.error,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not pick file: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingFile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.certificate != null;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 480),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isEditing
                          ? 'Edit Achievement / Credential'
                          : 'Add Achievement & Credential',
                      style: const TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: AppColors.mutedText),
                      onPressed: () => Navigator.of(context).pop(),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Certificate Name
                TextFormField(
                  controller: _nameController,
                  validator: (v) => Validators.requiredField(
                      v, 'Certificate or document name'),
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Title / Role *',
                    hintText: 'e.g. Flutter Developer Intern — Offer Letter',
                    prefixIcon:
                        Icon(Icons.badge, size: 20, color: AppColors.mutedText),
                  ),
                ),
                const SizedBox(height: 12),

                // Issuing Organization
                TextFormField(
                  controller: _orgController,
                  validator: (v) =>
                      Validators.requiredField(v, 'Company or organization'),
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Company / Organization *',
                    hintText: 'e.g. Google, Microsoft, Infosys, Tech Startup',
                    prefixIcon: Icon(Icons.business,
                        size: 20, color: AppColors.mutedText),
                  ),
                ),
                const SizedBox(height: 12),

                // Category
                DropdownButtonFormField<String>(
                  value: _category,
                  dropdownColor: AppColors.secondaryBackground,
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Achievement Type *',
                    prefixIcon: Icon(Icons.workspace_premium_rounded,
                        size: 20, color: AppColors.primaryPurple),
                  ),
                  items: AppStrings.certificateCategories.map((cat) {
                    IconData catIcon;
                    if (cat.contains('Offer Letter')) {
                      catIcon = Icons.mark_email_read_rounded;
                    } else if (cat.contains('Completion Certificate')) {
                      catIcon = Icons.military_tech_rounded;
                    } else if (cat.contains('Hackathon')) {
                      catIcon = Icons.emoji_events_rounded;
                    } else if (cat.contains('Recommendation')) {
                      catIcon = Icons.description_rounded;
                    } else if (cat.contains('Academic')) {
                      catIcon = Icons.school_rounded;
                    } else {
                      catIcon = Icons.verified_rounded;
                    }
                    return DropdownMenuItem(
                      value: cat,
                      child: Row(
                        children: [
                          Icon(catIcon,
                              size: 16, color: AppColors.primaryPurple),
                          const SizedBox(width: 8),
                          Text(cat, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
                const SizedBox(height: 12),

                // Dates
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today, size: 15),
                        label: Text(
                          'Issued: ${_completionDate.day}/${_completionDate.month}/${_completionDate.year}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _completionDate,
                            firstDate: DateTime(2015),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null)
                            setState(() => _completionDate = picked);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.event_busy, size: 15),
                        label: Text(
                          _expirationDate == null
                              ? 'No Expiration'
                              : 'Expires: ${_expirationDate!.day}/${_expirationDate!.month}/${_expirationDate!.year}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _expirationDate ??
                                DateTime.now()
                                    .add(const Duration(days: 365 * 3)),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2040),
                          );
                          if (picked != null)
                            setState(() => _expirationDate = picked);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Credential ID
                TextFormField(
                  controller: _credIdController,
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Credential ID (Optional)',
                    hintText: 'e.g. AWS-CCP-9482914',
                    prefixIcon: Icon(Icons.fingerprint,
                        size: 20, color: AppColors.mutedText),
                  ),
                ),
                const SizedBox(height: 12),

                // Verification URL
                TextFormField(
                  controller: _urlController,
                  validator: Validators.optionalUrl,
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Verification URL (Optional)',
                    hintText: 'https://verify.certificate.com/id',
                    prefixIcon: Icon(Icons.verified,
                        size: 20, color: AppColors.mutedText),
                  ),
                ),
                const SizedBox(height: 12),

                // File Attachment (PDF / Image)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _localFilePath != null
                            ? Icons.attach_file
                            : Icons.upload_file,
                        color: _localFilePath != null
                            ? AppColors.brightAccent
                            : AppColors.mutedText,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _localFilePath != null
                              ? 'File attached (${_getFileName()})'
                              : 'No document attached (PDF or Image)',
                          style: TextStyle(
                            color: _localFilePath != null
                                ? AppColors.primaryText
                                : AppColors.mutedText,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: _isPickingFile ? null : _pickCertificateFile,
                        child: Text(
                            _localFilePath != null ? 'Change' : 'Pick File'),
                      ),
                      if (_localFilePath != null)
                        IconButton(
                          icon: const Icon(Icons.clear,
                              size: 18, color: AppColors.error),
                          onPressed: () => setState(() {
                            _localFilePath = null;
                            _pickedFileName = null;
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Description
                TextFormField(
                  controller: _descController,
                  maxLines: 2,
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Description / Topics Covered',
                    hintText: 'Summary of concepts evaluated...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 18),

                // Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: _saveCertificate,
                      child:
                          Text(isEditing ? 'Save Changes' : 'Save Certificate'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _saveCertificate() {
    if (!_formKey.currentState!.validate()) return;

    final cert = Certificate(
      id: widget.certificate?.id,
      name: _nameController.text.trim(),
      issuingOrganization: _orgController.text.trim(),
      category: _category,
      completionDate: _completionDate.toIso8601String().split('T').first,
      expirationDate: _expirationDate?.toIso8601String().split('T').first,
      credentialId: _credIdController.text.trim().isEmpty
          ? null
          : _credIdController.text.trim(),
      verificationUrl: _urlController.text.trim().isEmpty
          ? null
          : _urlController.text.trim(),
      description: _descController.text.trim().isEmpty
          ? null
          : _descController.text.trim(),
      localFilePath: _localFilePath,
      createdAt: widget.certificate?.createdAt,
    );

    Navigator.of(context).pop(cert);
  }
}
