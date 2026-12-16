import 'dart:convert';
import '../constants/app_strings.dart';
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

  /// Generates a ready-to-copy form prompt with every field on `AddEditProjectScreen`
  /// so the student can send it to any AI agent to fill out project details.
  static String buildProjectFormPrompt({
    String name = '',
    String shortDescription = '',
    String category = '',
    String status = 'In Progress',
    List<String> technologies = const [],
    String? startDate,
    String? completionDate,
    String githubUrl = '',
    String vercelUrl = '',
    String renderUrl = '',
    String liveDemoUrl = '',
    String detailedDescription = '',
    String keyFeatures = '',
    String problemsSolved = '',
    String whatLearned = '',
  }) {
    final template = {
      'name': name,
      'shortDescription': shortDescription,
      'category': category.isNotEmpty ? category : AppStrings.skillCategories.first,
      'status': status,
      'technologies': technologies,
      'startDate': startDate ?? '',
      'completionDate': completionDate ?? '',
      'githubUrl': githubUrl,
      'vercelUrl': vercelUrl,
      'renderUrl': renderUrl,
      'liveDemoUrl': liveDemoUrl,
      'detailedDescription': detailedDescription,
      'keyFeatures': keyFeatures,
      'problemsSolved': problemsSolved,
      'whatLearned': whatLearned,
    };

    const encoder = JsonEncoder.withIndent('  ');
    return '''
Fill in this SkillTrack Portfolio Project form for my project and return ONLY valid JSON with these exact keys.

Allowed "category" values: ${AppStrings.skillCategories.join(' | ')}
Allowed "status" values: ${AppStrings.projectStatuses.join(' | ')}
Date format: YYYY-MM-DD (or empty string if unknown)
"keyFeatures": string with 1 feature per line

```json
${encoder.convert(template)}
```''';
  }

  /// Parses an AI response (JSON object, Markdown-fenced JSON, or Key: Value lines)
  /// back into normalized project form fields for auto-filling `AddEditProjectScreen`.
  static Map<String, dynamic>? parseProjectFormImport(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    Map<String, dynamic>? rawMap = _tryParseJsonObject(trimmed);
    rawMap ??= _tryParseKeyValueLines(trimmed);
    if (rawMap == null || rawMap.isEmpty) return null;

    final normalized = <String, dynamic>{};
    final lowerKeys = <String, dynamic>{};
    for (final entry in rawMap.entries) {
      lowerKeys[entry.key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')] =
          entry.value;
    }

    String? pickString(List<String> keys) {
      for (final k in keys) {
        final val = lowerKeys[k];
        if (val != null && val.toString().trim().isNotEmpty) {
          return val.toString().trim();
        }
      }
      return null;
    }

    final name = pickString(['name', 'projectname', 'title']);
    if (name != null) normalized['name'] = name;

    final shortDesc = pickString([
      'shortdescription',
      'shorttagline',
      'shorttaglinesummary',
      'summary',
      'tagline',
      'description',
    ]);
    if (shortDesc != null) normalized['shortDescription'] = shortDesc;

    final rawCategory = pickString(['category', 'domain', 'type']);
    if (rawCategory != null) {
      final matchedCat = _matchClosestOption(
        rawCategory,
        AppStrings.skillCategories,
      );
      if (matchedCat != null) normalized['category'] = matchedCat;
    }

    final rawStatus = pickString(['status', 'projectstatus']);
    if (rawStatus != null) {
      final matchedStatus = _matchClosestOption(
        rawStatus,
        AppStrings.projectStatuses,
      );
      if (matchedStatus != null) normalized['status'] = matchedStatus;
    }

    final techVal = lowerKeys['technologies'] ??
        lowerKeys['technologiesused'] ??
        lowerKeys['techstack'] ??
        lowerKeys['stack'];
    if (techVal is List) {
      normalized['technologies'] = techVal
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } else if (techVal is String && techVal.trim().isNotEmpty) {
      normalized['technologies'] = techVal
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final startDate = pickString(['startdate']);
    if (startDate != null) normalized['startDate'] = startDate;

    final completionDate = pickString(['completiondate', 'enddate']);
    if (completionDate != null) normalized['completionDate'] = completionDate;

    final github = pickString(['githuburl', 'githubrepositoryurl', 'github', 'repo']);
    if (github != null) normalized['githubUrl'] = github;

    final vercel = pickString(['vercelurl', 'verceldeploymenturl', 'vercel']);
    if (vercel != null) normalized['vercelUrl'] = vercel;

    final render = pickString(['renderurl', 'renderdeploymenturl', 'render']);
    if (render != null) normalized['renderUrl'] = render;

    final demo = pickString(['livedemourl', 'livedemo', 'demourl', 'url']);
    if (demo != null) normalized['liveDemoUrl'] = demo;

    final detailed = pickString([
      'detaileddescription',
      'detailedarchitectureoverview',
      'architecture',
      'details',
      'overview',
    ]);
    if (detailed != null) normalized['detailedDescription'] = detailed;

    final featuresVal = lowerKeys['keyfeatures'] ?? lowerKeys['features'];
    if (featuresVal is List) {
      normalized['keyFeatures'] =
          featuresVal.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).join('\n');
    } else if (featuresVal is String && featuresVal.trim().isNotEmpty) {
      normalized['keyFeatures'] = featuresVal.trim();
    }

    final problems = pickString(['problemssolved', 'problem', 'challenges']);
    if (problems != null) normalized['problemsSolved'] = problems;

    final learned = pickString(['whatlearned', 'whatyoulearned', 'learnings']);
    if (learned != null) normalized['whatLearned'] = learned;

    return normalized.isEmpty ? null : normalized;
  }

  static Map<String, dynamic>? _tryParseJsonObject(String input) {
    var candidate = input.trim();
    final fenceMatch = RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false)
        .firstMatch(candidate);
    if (fenceMatch != null) {
      candidate = fenceMatch.group(1)!.trim();
    }
    final firstBrace = candidate.indexOf('{');
    final lastBrace = candidate.lastIndexOf('}');
    if (firstBrace != -1 && lastBrace > firstBrace) {
      candidate = candidate.substring(firstBrace, lastBrace + 1);
      try {
        final decoded = jsonDecode(candidate);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    return null;
  }

  static Map<String, dynamic>? _tryParseKeyValueLines(String input) {
    final map = <String, dynamic>{};
    String? currentKey;
    final currentBuffer = StringBuffer();

    void flush() {
      final key = currentKey;
      if (key != null) {
        final value = currentBuffer.toString().trim();
        if (value.isNotEmpty) {
          map[key] = value;
        }
      }
      currentBuffer.clear();
    }

    for (final rawLine in input.split('\n')) {
      final line = rawLine.trim();
      final kvMatch = RegExp(r'^(?:[-*]\s*)?(?:\*\*)?([A-Za-z0-9 /&_-]{2,40})(?:\*\*)?\s*:\s*(.*)$')
          .firstMatch(line);
      if (kvMatch != null && !line.startsWith('http')) {
        flush();
        currentKey = kvMatch.group(1)!.trim();
        final val = kvMatch.group(2)!.trim();
        if (val.isNotEmpty) currentBuffer.writeln(val);
      } else if (currentKey != null && line.isNotEmpty) {
        currentBuffer.writeln(line);
      }
    }
    flush();
    return map.isEmpty ? null : map;
  }

  static String? _matchClosestOption(String value, List<String> options) {
    final target = value.trim().toLowerCase();
    for (final opt in options) {
      if (opt.toLowerCase() == target) return opt;
    }
    for (final opt in options) {
      if (opt.toLowerCase().contains(target) ||
          target.contains(opt.toLowerCase())) {
        return opt;
      }
    }
    return null;
  }
}
