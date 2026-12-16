import '../../features/portfolio/models/portfolio_data.dart';
import '../../models/project.dart';

/// Formats projects and public portfolios into clean, structured Markdown
/// ready to copy and paste into AI assistants or recruiter messages.
class PortfolioContextFormatter {
  static String formatProject(Project project) {
    final buf = StringBuffer()
      ..writeln('## ${project.name}')
      ..writeln('- **Category:** ${project.category}')
      ..writeln('- **Status:** ${project.status}');

    if (project.technologies.isNotEmpty) {
      buf.writeln('- **Tech Stack:** ${project.technologies.join(', ')}');
    }

    if (project.startDate != null && project.startDate!.isNotEmpty) {
      final end = (project.completionDate != null &&
              project.completionDate!.isNotEmpty)
          ? project.completionDate
          : 'Ongoing';
      buf.writeln('- **Timeline:** ${project.startDate} → $end');
    }

    if (project.shortDescription.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Summary:** ${project.shortDescription.trim()}');
    }

    if (project.detailedDescription != null &&
        project.detailedDescription!.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Details:** ${project.detailedDescription!.trim()}');
    }

    if (project.keyFeatures != null && project.keyFeatures!.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Key Features:**')
        ..writeln(project.keyFeatures!.trim());
    }

    if (project.problemsSolved != null &&
        project.problemsSolved!.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Problems Solved:** ${project.problemsSolved!.trim()}');
    }

    if (project.whatLearned != null && project.whatLearned!.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Learnings:** ${project.whatLearned!.trim()}');
    }

    if (project.notes != null && project.notes!.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Notes:** ${project.notes!.trim()}');
    }

    final links = project.deploymentLinks;
    if (links.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Links:**');
      for (final l in links) {
        buf.writeln('- ${l.label}: ${l.url}');
      }
    }

    return buf.toString().trim();
  }

  static String formatProjectsList(List<Project> projects) {
    if (projects.isEmpty) return 'No projects recorded yet.';
    final buf = StringBuffer()..writeln('# Project Portfolio (${projects.length})');
    for (final p in projects) {
      buf
        ..writeln()
        ..writeln(formatProject(p));
    }
    return buf.toString().trim();
  }

  static String formatPortfolio(PortfolioData data) {
    final p = data.profile;
    final buf = StringBuffer()
      ..writeln('# ${p.name.isNotEmpty ? p.name : 'Student Portfolio'}')
      ..writeln(
          '- **Target Role:** ${p.targetJobRole.isNotEmpty ? p.targetJobRole : 'Software Engineer'}');

    if (p.college.isNotEmpty) {
      buf.writeln(
          '- **Education:** ${p.degree} ${p.branch} • ${p.college} (${p.graduationYear})');
    }
    if (p.bio.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Bio:** ${p.bio.trim()}');
    }

    if (p.githubUrl.isNotEmpty ||
        p.linkedinUrl.isNotEmpty ||
        p.portfolioUrl.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('**Profiles:**');
      if (p.githubUrl.isNotEmpty) buf.writeln('- GitHub: ${p.githubUrl}');
      if (p.linkedinUrl.isNotEmpty) buf.writeln('- LinkedIn: ${p.linkedinUrl}');
      if (p.portfolioUrl.isNotEmpty) buf.writeln('- Website: ${p.portfolioUrl}');
    }

    if (data.skills.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Technical Skills');
      for (final s in data.skills) {
        buf.writeln(
            '- ${s.name} (${s.proficiencyLevel}, ${s.progressPercentage.toStringAsFixed(0)}%)');
      }
    }

    if (data.projects.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(formatProjectsList(data.projects));
    }

    if (data.certificates.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Certificates');
      for (final c in data.certificates) {
        buf.writeln('- ${c.name} — ${c.issuingOrganization} (${c.completionDate})');
      }
    }

    return buf.toString().trim();
  }
}
