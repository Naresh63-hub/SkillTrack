import '../core/database/database_helper.dart';
import '../models/github_models.dart';

class GithubRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<GithubProfile?> getProfile() async {
    final db = await _dbHelper.database;
    final maps = await db.query('github_profile', limit: 1);
    if (maps.isEmpty) return null;
    return GithubProfile.fromMap(maps.first);
  }

  Future<void> saveProfile(GithubProfile profile) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await _dbHelper.recordDeletesBeforeDelete('github_profile', executor: txn);
      await txn.delete('github_profile');
      final id =
          await txn.insert('github_profile', profile.toMap()..remove('id'));
      await _dbHelper.recordRowChanged('github_profile', id, executor: txn);
    });
  }

  Future<List<GithubRepositoryModel>> getRepositories() async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'github_repositories',
      orderBy: 'updated_at DESC',
    );
    return maps.map((m) => GithubRepositoryModel.fromMap(m)).toList();
  }

  Future<void> saveRepositories(List<GithubRepositoryModel> repos) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      // Preserve is_imported_to_portfolio flag
      final existing = await txn.query('github_repositories');
      final importedIds = <int>{};
      for (final e in existing) {
        if ((e['is_imported_to_portfolio'] as int? ?? 0) == 1) {
          importedIds.add(e['repo_id'] as int);
        }
      }

      await _dbHelper.recordDeletesBeforeDelete('github_repositories',
          executor: txn);
      await txn.delete('github_repositories');
      for (final r in repos) {
        final isImported = importedIds.contains(r.repoId);
        final map = r.copyWith(isImportedToPortfolio: isImported).toMap()
          ..remove('id');
        final id = await txn.insert('github_repositories', map);
        await _dbHelper.recordRowChanged('github_repositories', id,
            executor: txn);
      }
    });
  }

  Future<List<GithubCommit>> getRecentCommits() async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'github_commits_cache',
      orderBy: 'commit_date DESC',
      limit: 15,
    );
    return maps.map((m) => GithubCommit.fromMap(m)).toList();
  }

  Future<void> saveCommits(List<GithubCommit> commits) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await _dbHelper.recordDeletesBeforeDelete('github_commits_cache',
          executor: txn);
      await txn.delete('github_commits_cache');
      for (final c in commits) {
        final id =
            await txn.insert('github_commits_cache', c.toMap()..remove('id'));
        await _dbHelper.recordRowChanged('github_commits_cache', id,
            executor: txn);
      }
    });
  }

  Future<void> markRepoImported(int repoId, bool isImported) async {
    final db = await _dbHelper.database;
    await db.update(
      'github_repositories',
      {'is_imported_to_portfolio': isImported ? 1 : 0},
      where: 'repo_id = ?',
      whereArgs: [repoId],
    );
    await _dbHelper.recordWhereChanged(
      'github_repositories',
      where: 'repo_id = ?',
      whereArgs: [repoId],
    );
  }

  Future<void> disconnect() async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await _dbHelper.recordDeletesBeforeDelete('github_commits_cache',
          executor: txn);
      await _dbHelper.recordDeletesBeforeDelete('github_repositories',
          executor: txn);
      await _dbHelper.recordDeletesBeforeDelete('github_profile',
          executor: txn);
      await txn.delete('github_commits_cache');
      await txn.delete('github_repositories');
      await txn.delete('github_profile');
    });
  }
}
