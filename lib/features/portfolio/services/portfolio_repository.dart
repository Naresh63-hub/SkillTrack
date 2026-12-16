import '../../../models/skill.dart';
import '../../../models/project.dart';
import '../../../models/certificate.dart';
import '../../../models/github_models.dart';
import '../../../models/achievement.dart';
import '../../../models/education.dart';
import '../../../models/student_profile.dart';
import '../../../repositories/profile_repository.dart';
import '../../../repositories/projects_repository.dart';
import '../../../repositories/certificates_repository.dart';
import '../../../repositories/skills_repository.dart';
import '../../../repositories/github_repository.dart';
import '../../../services/cloud_sync_service.dart';
import '../models/portfolio_data.dart';

class PortfolioRepository {
  final ProfileRepository _profileRepo;
  final ProjectsRepository _projectsRepo;
  final CertificatesRepository _certificatesRepo;
  final SkillsRepository _skillsRepo;
  final GithubRepository _githubRepo;

  PortfolioRepository({
    ProfileRepository? profileRepo,
    ProjectsRepository? projectsRepo,
    CertificatesRepository? certificatesRepo,
    SkillsRepository? skillsRepo,
    GithubRepository? githubRepo,
  })  : _profileRepo = profileRepo ?? ProfileRepository(),
        _projectsRepo = projectsRepo ?? ProjectsRepository(),
        _certificatesRepo = certificatesRepo ?? CertificatesRepository(),
        _skillsRepo = skillsRepo ?? SkillsRepository(),
        _githubRepo = githubRepo ?? GithubRepository();

  /// Loads portfolio data for the given handle or active user.
  /// Checks Supabase `public_portfolios` when opened via a public handle
  /// without local records, then falls back to showcase data.
  Future<PortfolioData> loadPortfolio({String? handle}) async {
    try {
      final profile = await _profileRepo.getProfile();

      // Check if local profile exists and is populated
      final hasLocalData = profile.name.trim().isNotEmpty;

      if (handle != null &&
          handle.trim().isNotEmpty &&
          (!hasLocalData ||
              handle.trim().toLowerCase() !=
                  profile.publicHandle.toLowerCase())) {
        final cloudPayload =
            await CloudSyncService.instance.fetchPublicPortfolio(handle);
        if (cloudPayload != null && cloudPayload['profile'] is Map) {
          final cloudProfile = StudentProfile.fromMap(
            Map<String, dynamic>.from(cloudPayload['profile'] as Map),
          );
          final cloudSkills = ((cloudPayload['skills'] as List?) ?? [])
              .map((e) => Skill.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList();
          final cloudProjects = ((cloudPayload['projects'] as List?) ?? [])
              .map((e) => Project.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList();
          final cloudCerts = ((cloudPayload['certificates'] as List?) ?? [])
              .map((e) =>
                  Certificate.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList();
          final cloudEdu = ((cloudPayload['education'] as List?) ?? [])
              .map(
                  (e) => Education.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList();
          final cloudAch = ((cloudPayload['achievements'] as List?) ?? [])
              .map((e) =>
                  Achievement.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList();
          return PortfolioData(
            profile: cloudProfile,
            skills: cloudSkills,
            projects: cloudProjects,
            certificates: cloudCerts,
            githubRepos: const [],
            achievements: cloudAch,
            education: cloudEdu,
            handle: handle.trim(),
          );
        }
      }

      if (!hasLocalData) {
        return PortfolioData.showcase(handle: handle);
      }

      // If handle is provided and differs from local user, but user is on local DB,
      // local profile will still be used unless database is totally empty.
      final results = await Future.wait([
        _projectsRepo.getAllProjects().catchError((_) => <Project>[]),
        _certificatesRepo.getAllCertificates().catchError((_) => <Certificate>[]),
        _skillsRepo.getAllSkills().catchError((_) => <Skill>[]),
        _githubRepo.getRepositories().catchError((_) => <GithubRepositoryModel>[]),
        _profileRepo.getEducationList().catchError((_) => <Education>[]),
        _profileRepo.getAchievements().catchError((_) => <Achievement>[]),
      ]);

      final projects = results[0] as List<Project>;
      final certificates = results[1] as List<Certificate>;
      final skills = results[2] as List<Skill>;
      final githubRepos = results[3] as List<GithubRepositoryModel>;
      final education = results[4] as List<Education>;
      final achievements = results[5] as List<Achievement>;

      final activeHandle = (handle != null && handle.trim().isNotEmpty)
          ? handle.trim()
          : profile.publicHandle;

      return PortfolioData(
        profile: profile,
        skills: skills.isNotEmpty ? skills : PortfolioData.showcase(handle: activeHandle).skills,
        projects: projects.isNotEmpty ? projects : PortfolioData.showcase(handle: activeHandle).projects,
        certificates: certificates.isNotEmpty
            ? certificates
            : PortfolioData.showcase(handle: activeHandle).certificates,
        githubRepos: githubRepos,
        achievements: achievements,
        education: education,
        handle: activeHandle,
      );
    } catch (_) {
      return PortfolioData.showcase(handle: handle);
    }
  }
}
