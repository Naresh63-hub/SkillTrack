import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'supabase_auth_service.dart';

/// Cross-device asset uploader backed by Supabase Storage (`student-assets`).
/// Enables certificate documents and project images picked on Mobile or Web
/// to be viewable seamlessly on all synced devices.
class CloudStorageService {
  static final CloudStorageService instance = CloudStorageService._internal();
  CloudStorageService._internal();

  static const String _bucketName = 'student-assets';
  static const Uuid _uuid = Uuid();

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Uploads raw [bytes] into `<userId>/<folder>/<uuid>_<sanitizedFileName>`
  /// and returns the public HTTPS URL, or `null` if offline / unauthenticated.
  Future<String?> uploadBytes({
    required Uint8List bytes,
    required String fileName,
    String folder = 'certificates',
  }) async {
    final client = _client;
    final user = SupabaseAuthService.instance.currentUser;
    if (client == null || user == null) return null;

    try {
      final cleanName = fileName
          .split(RegExp(r'[/\\]'))
          .last
          .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final storagePath = '${user.id}/$folder/${_uuid.v4()}_$cleanName';

      await client.storage.from(_bucketName).uploadBinary(
            storagePath,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );

      return client.storage.from(_bucketName).getPublicUrl(storagePath);
    } catch (e) {
      debugPrint('CloudStorageService.uploadBytes notice: $e');
      return null;
    }
  }
}
