import 'package:shared_preferences/shared_preferences.dart';
import '../core/database/database_helper.dart';
import '../models/student_profile.dart';
import '../models/education.dart';
import '../models/achievement.dart';

class ProfileRepository {
  final DatabaseHelper _dbHelper;
  static const String _hasValidProfileKey = 'has_valid_profile';

  ProfileRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<void> _cacheValidProfileFlag(bool isValid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_hasValidProfileKey, isValid);
    } catch (_) {}
  }

  Future<StudentProfile> getProfile() async {
    final db = await _dbHelper.database;
    final results = await db.query('student_profile', limit: 1);
    if (results.isNotEmpty) {
      final profile = StudentProfile.fromMap(results.first);
      _cacheValidProfileFlag(profile.name.trim().isNotEmpty);
      return profile;
    }
    _cacheValidProfileFlag(false);
    // Clean initial profile
    return StudentProfile(
      name: '',
      email: '',
      targetJobRole: '',
      college: '',
      branch: '',
      currentSemester: '',
      graduationYear: '',
      githubUrl: '',
      linkedinUrl: '',
    );
  }

  Future<int> saveProfile(StudentProfile profile) async {
    final db = await _dbHelper.database;
    final results = await db.query('student_profile', limit: 1);
    final isValid = profile.name.trim().isNotEmpty;
    if (results.isEmpty) {
      final id = await db.insert('student_profile', profile.toMap());
      await _dbHelper.recordRowChanged('student_profile', id);
      await _cacheValidProfileFlag(isValid);
      return id;
    } else {
      final existingId = results.first['id'] as int;
      final res = await db.update(
        'student_profile',
        profile.toMap(),
        where: 'id = ?',
        whereArgs: [existingId],
      );
      await _dbHelper.recordRowChanged('student_profile', existingId);
      await _cacheValidProfileFlag(isValid);
      return res;
    }
  }

  // Education CRUD
  Future<List<Education>> getEducationList() async {
    final db = await _dbHelper.database;
    final results = await db.query('education', orderBy: 'start_year DESC');
    return results.map((e) => Education.fromMap(e)).toList();
  }

  Future<int> addEducation(Education education) async {
    final db = await _dbHelper.database;
    final id = await db.insert('education', education.toMap());
    await _dbHelper.recordRowChanged('education', id);
    return id;
  }

  Future<int> deleteEducation(int id) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'education',
      where: 'id = ?',
      whereArgs: [id],
    );
    return await db.delete('education', where: 'id = ?', whereArgs: [id]);
  }

  // Achievements CRUD
  Future<List<Achievement>> getAchievements() async {
    final db = await _dbHelper.database;
    final results = await db.query('achievements', orderBy: 'created_at DESC');
    return results.map((e) => Achievement.fromMap(e)).toList();
  }

  Future<int> addAchievement(Achievement achievement) async {
    final db = await _dbHelper.database;
    final id = await db.insert('achievements', achievement.toMap());
    await _dbHelper.recordRowChanged('achievements', id);
    return id;
  }

  Future<int> deleteAchievement(int id) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'achievements',
      where: 'id = ?',
      whereArgs: [id],
    );
    return await db.delete('achievements', where: 'id = ?', whereArgs: [id]);
  }
}
