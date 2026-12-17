import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../services/app_install_service.dart';

class InstallAppDialog extends StatefulWidget {
  final AppUpdateInfo? initialUpdateInfo;
  final bool autoCheckUpdate;

  const InstallAppDialog({
    super.key,
    this.initialUpdateInfo,
    this.autoCheckUpdate = true,
  });

  static Future<void> show(
    BuildContext context, {
    AppUpdateInfo? initialUpdateInfo,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) =>
          InstallAppDialog(initialUpdateInfo: initialUpdateInfo),
    );
  }

  @override
  State<InstallAppDialog> createState() => _InstallAppDialogState();
}

class _InstallAppDialogState extends State<InstallAppDialog>
    with WidgetsBindingObserver {
  final AppInstallService _installService = AppInstallService.instance;

  bool _isDownloading = false;
  bool _isCheckingUpdate = false;
  bool _awaitingInstallPermission = false;
  String _installedVersion = AppInstallService.currentAppVersion;
  AppUpdateInfo? _updateInfo;
  ApkDownloadEvent? _downloadEvent;
  StreamSubscription<ApkDownloadEvent>? _downloadSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _updateInfo = widget.initialUpdateInfo;
    if (widget.autoCheckUpdate && widget.initialUpdateInfo == null) {
      _loadReleaseInfo();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _downloadSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingInstallPermission) {
      _tryResumePendingInstall();
    }
  }

  Future<void> _tryResumePendingInstall() async {
    final resumed = await _installService.installPendingApk();
    if (!mounted) return;
    if (resumed) {
      setState(() {
        _awaitingInstallPermission = false;
        _isDownloading = false;
        _downloadEvent = const ApkDownloadEvent(
          status: ApkDownloadStatus.complete,
          progress: 100,
        );
      });
    }
  }

  Future<void> _loadReleaseInfo() async {
    if (mounted) setState(() => _isCheckingUpdate = true);
    try {
      final version = await _installService.getCurrentAppVersion();
      final info = _updateInfo ??
          await _installService.checkForAppUpdate(ignoreDismissed: true);
      if (mounted) {
        setState(() {
          _installedVersion = version;
          _updateInfo = info;
          _isCheckingUpdate = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  Future<void> _handlePwaInstall() async {
    final prompted = _installService.triggerInstall();
    if (prompted) {
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Follow the browser prompt to complete installation.'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.primaryPurple,
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Installation prompt not directly triggerable. Please follow the step-by-step guide below for your browser!',
            ),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.secondaryCard,
          ),
        );
      }
    }
  }

  Future<void> _handleDownloadApk() async {
    final targetUrl = _updateInfo?.apkUrl ?? AppInstallService.directApkUrl;
    final targetVersion = _updateInfo?.version ?? 'latest';
    final targetFileName = _updateInfo?.fileName ?? 'SkillTrack-latest.apk';

    // Native Android in-app downloader + PackageInstaller via UpdateBridge
    if (_installService.isNativeAndroid) {
      await _downloadSub?.cancel();
      setState(() {
        _isDownloading = true;
        _awaitingInstallPermission = false;
        _downloadEvent = const ApkDownloadEvent(
          status: ApkDownloadStatus.downloading,
          progress: 0,
        );
      });

      _downloadSub = _installService
          .startNativeApkDownload(
        apkUrl: targetUrl,
        versionName: targetVersion,
      )
          .listen((event) {
        if (!mounted) return;
        setState(() {
          _downloadEvent = event;
          if (event.status == ApkDownloadStatus.permissionNeeded) {
            _awaitingInstallPermission = true;
            _isDownloading = false;
          } else if (event.status == ApkDownloadStatus.complete ||
              event.status == ApkDownloadStatus.error) {
            _isDownloading = false;
          }
        });

        if (event.status == ApkDownloadStatus.complete) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('APK ready — launching Android installer...'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.success,
            ),
          );
        } else if (event.status == ApkDownloadStatus.error) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(event.message ?? 'APK download failed.'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.error,
            ),
          );
        }
      });
      return;
    }

    // Web / Desktop browser download
    setState(() => _isDownloading = true);
    final success = await _installService.downloadAndroidApk(
      customUrl: targetUrl,
      fileName: targetFileName,
    );
    if (mounted) {
      setState(() => _isDownloading = false);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloading $targetFileName...'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Could not initiate direct download. Opening GitHub Releases page...'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        await _installService.openGitHubReleases();
      }
    }
  }

  void _copyShareLink() {
    Clipboard.setData(const ClipboardData(text: AppInstallService.liveWebUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('SkillTrack web link copied to clipboard!'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primaryPurple,
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.cardBackground,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.border, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color:
                                AppColors.primaryPurple.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.primaryPurple
                                  .withValues(alpha: 0.4),
                              width: 1,
                            ),
                          ),
                          child: const Icon(
                            Icons.install_mobile_rounded,
                            color: AppColors.lightPurple,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Install & Download App',
                                style: TextStyle(
                                  color: AppColors.primaryText,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Offline-ready on Android, iOS & Desktop',
                                style: TextStyle(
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
                  IconButton(
                    icon: const Icon(Icons.close,
                        color: AppColors.mutedText, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Release Status Banner (when resolved)
              if (_updateInfo != null) ...[
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: _updateInfo!.isUpdateAvailable
                        ? AppColors.primaryPurple.withValues(alpha: 0.12)
                        : AppColors.secondaryCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _updateInfo!.isUpdateAvailable
                          ? AppColors.primaryPurple.withValues(alpha: 0.4)
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _updateInfo!.isUpdateAvailable
                            ? Icons.system_update_rounded
                            : Icons.verified_rounded,
                        size: 16,
                        color: _updateInfo!.isUpdateAvailable
                            ? AppColors.primaryPurple
                            : AppColors.success,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _updateInfo!.isUpdateAvailable
                              ? 'Update Available: ${_updateInfo!.tagName}${_updateInfo!.formattedSize.isNotEmpty ? " (${_updateInfo!.formattedSize})" : ""} • Installed v$_installedVersion'
                              : 'Latest APK: ${_updateInfo!.tagName}${_updateInfo!.formattedSize.isNotEmpty ? " (${_updateInfo!.formattedSize})" : ""}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (_isCheckingUpdate) ...[
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_sync_outlined,
                        size: 14,
                        color: AppColors.primaryPurple,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Checking latest release...',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Native Android Download Progress / Permission Prompt
              if (_downloadEvent != null &&
                  _downloadEvent!.status == ApkDownloadStatus.downloading) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Downloading Android APK...',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryText,
                            ),
                          ),
                          Text(
                            _downloadEvent!.totalBytes > 0
                                ? '${_downloadEvent!.progress}% • ${_formatBytes(_downloadEvent!.downloadedBytes)} / ${_formatBytes(_downloadEvent!.totalBytes)}'
                                : _formatBytes(_downloadEvent!.downloadedBytes),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.primaryPurple,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: _downloadEvent!.totalBytes > 0
                              ? (_downloadEvent!.progress / 100.0).clamp(0.0, 1.0)
                              : null,
                          minHeight: 7,
                          backgroundColor: AppColors.progressTrack,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.primaryPurple),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (_downloadEvent != null &&
                  _downloadEvent!.status ==
                      ApkDownloadStatus.permissionNeeded) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCD34D)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.security_update_warning_rounded,
                              size: 16, color: AppColors.warning),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Permission Needed to Install APK',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Enable "Allow from this source" in Android Settings. Installation resumes automatically when you return.',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () =>
                                _installService.openUnknownSourcesSettings(),
                            icon: const Icon(Icons.settings_rounded, size: 15),
                            label: const Text('Open Settings',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                          TextButton.icon(
                            onPressed: _tryResumePendingInstall,
                            icon: const Icon(Icons.play_arrow_rounded, size: 15),
                            label: const Text('Install Now',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],

              // Main CTA Action Buttons
              Row(
                children: [
                  // Install / Add to Home screen
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryPurple,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.add_to_home_screen_rounded,
                          size: 18),
                      label: const Text(
                        'Install App',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      onPressed: _handlePwaInstall,
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Download APK
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryPurple,
                        side: const BorderSide(color: AppColors.primaryPurple),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isDownloading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primaryPurple,
                              ),
                            )
                          : const Icon(Icons.android_rounded, size: 18),
                      label: Text(
                        _updateInfo?.isUpdateAvailable == true &&
                                _installService.isNativeAndroid
                            ? 'Update APK'
                            : 'Download APK',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      onPressed: _isDownloading ? null : _handleDownloadApk,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              const Divider(color: AppColors.border, height: 16),

              // Footer: Copy Link & Releases
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.secondaryText,
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.link_rounded, size: 16),
                    label: const Text('Copy Web Link',
                        style: TextStyle(fontSize: 12)),
                    onPressed: _copyShareLink,
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryPurple,
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: const Text('GitHub Releases',
                        style: TextStyle(fontSize: 12)),
                    onPressed: () => _installService.openGitHubReleases(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
