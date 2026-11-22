import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/student_profile.dart';
import '../models/education.dart';
import '../models/skill.dart';
import '../models/project.dart';
import '../models/certificate.dart';
import '../models/achievement.dart';

enum ResumeTemplate {
  modernLavender,
  classicAtsMonochrome,
  compactOnePage,
}

class ResumeData {
  final StudentProfile profile;
  final List<Education> education;
  final List<Skill> skills;
  final List<Project> projects;
  final List<Certificate> certificates;
  final List<Achievement> achievements;

  ResumeData({
    required this.profile,
    required this.education,
    required this.skills,
    required this.projects,
    required this.certificates,
    required this.achievements,
  });
}

class ResumeService {
  /// Builds a clean, ATS-compliant professional PDF resume with template support.
  static Future<Uint8List> generateResumePdf(
    ResumeData data, {
    ResumeTemplate template = ResumeTemplate.modernLavender,
  }) async {
    final pdf = pw.Document();

    final profile = data.profile;

    final PdfColor primaryColor;
    final PdfColor accentColor;
    final PdfColor textDark;
    final PdfColor textMuted;
    final double marginHorizontal;
    final double marginVertical;
    final double sectionSpacing;

    switch (template) {
      case ResumeTemplate.classicAtsMonochrome:
        primaryColor = PdfColors.black;
        accentColor = PdfColor.fromHex('#222222');
        textDark = PdfColors.black;
        textMuted = PdfColor.fromHex('#374151');
        marginHorizontal = 36;
        marginVertical = 36;
        sectionSpacing = 12;
        break;
      case ResumeTemplate.compactOnePage:
        primaryColor = PdfColor.fromHex('#1E1B4B');
        accentColor = PdfColor.fromHex('#4338CA');
        textDark = PdfColor.fromHex('#111827');
        textMuted = PdfColor.fromHex('#4B5563');
        marginHorizontal = 28;
        marginVertical = 26;
        sectionSpacing = 8;
        break;
      case ResumeTemplate.modernLavender:
        primaryColor = PdfColor.fromHex('#21133F');
        accentColor = PdfColor.fromHex('#6D28D9');
        textDark = PdfColor.fromHex('#1F2937');
        textMuted = PdfColor.fromHex('#4B5563');
        marginHorizontal = 36;
        marginVertical = 36;
        sectionSpacing = 14;
        break;
    }

    // Separate internships and credentials
    final internships = data.certificates
        .where((c) =>
            c.category.toLowerCase().contains('internship') ||
            c.name.toLowerCase().contains('intern') ||
            c.name.toLowerCase().contains('experience'))
        .toList();
    final certsList = data.certificates
        .where((c) => !internships.contains(c))
        .toList();

    // Group skills by category
    final skillsByCategory = <String, List<String>>{};
    for (final s in data.skills) {
      skillsByCategory.putIfAbsent(s.category, () => []).add(s.name);
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.symmetric(
            horizontal: marginHorizontal, vertical: marginVertical),
        build: (pw.Context context) {
          return [
            // Header
            pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 10),
              decoration: pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: accentColor, width: 2),
                ),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    profile.name.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: template == ResumeTemplate.compactOnePage ? 20 : 22,
                      fontWeight: pw.FontWeight.bold,
                      color: primaryColor,
                      letterSpacing: 1.1,
                    ),
                  ),
                  if (profile.targetJobRole.isNotEmpty) ...[
                    pw.SizedBox(height: 3),
                    pw.Text(
                      profile.targetJobRole,
                      style: pw.TextStyle(
                        fontSize: 12.5,
                        fontWeight: pw.FontWeight.bold,
                        color: accentColor,
                      ),
                    ),
                  ],
                  pw.SizedBox(height: 5),
                  pw.Wrap(
                    spacing: 12,
                    runSpacing: 3,
                    children: [
                      if (profile.email.isNotEmpty)
                        pw.Text(profile.email,
                            style: pw.TextStyle(fontSize: 9, color: textMuted)),
                      if (profile.phone.isNotEmpty)
                        pw.Text(profile.phone,
                            style: pw.TextStyle(fontSize: 9, color: textMuted)),
                      if (profile.city.isNotEmpty)
                        pw.Text(profile.city,
                            style: pw.TextStyle(fontSize: 9, color: textMuted)),
                      if (profile.githubUrl.isNotEmpty)
                        pw.Text(profile.githubUrl,
                            style: pw.TextStyle(fontSize: 9, color: textMuted)),
                      if (profile.linkedinUrl.isNotEmpty)
                        pw.Text(profile.linkedinUrl,
                            style: pw.TextStyle(fontSize: 9, color: textMuted)),
                    ],
                  ),
                ],
              ),
            ),

            // Professional Summary
            if (profile.bio.isNotEmpty) ...[
              pw.SizedBox(height: sectionSpacing),
              _buildSectionTitle('PROFESSIONAL SUMMARY', accentColor),
              pw.SizedBox(height: 4),
              pw.Text(
                profile.bio,
                style:
                    pw.TextStyle(fontSize: 9.5, color: textDark, lineSpacing: 1.8),
              ),
            ],

            // Education
            if (data.education.isNotEmpty) ...[
              pw.SizedBox(height: sectionSpacing),
              _buildSectionTitle('EDUCATION', accentColor),
              pw.SizedBox(height: 5),
              ...data.education.map((edu) {
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 5),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              edu.institution,
                              style: pw.TextStyle(
                                fontSize: 10,
                                fontWeight: pw.FontWeight.bold,
                                color: textDark,
                              ),
                            ),
                            pw.Text(
                              '${edu.degree} in ${edu.fieldOfStudy}',
                              style:
                                  pw.TextStyle(fontSize: 9, color: textMuted),
                            ),
                          ],
                        ),
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text(
                            '${edu.startYear} - ${edu.endYear}',
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: textMuted,
                            ),
                          ),
                          if (edu.gradeOrCgpa != null &&
                              edu.gradeOrCgpa!.isNotEmpty)
                            pw.Text(
                              edu.gradeOrCgpa!,
                              style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold,
                                color: accentColor,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],

            // Internships & Work Experience (if present)
            if (internships.isNotEmpty) ...[
              pw.SizedBox(height: sectionSpacing),
              _buildSectionTitle('INTERNSHIPS & EXPERIENCE', accentColor),
              pw.SizedBox(height: 5),
              ...internships.map((internship) {
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              internship.name,
                              style: pw.TextStyle(
                                fontSize: 10,
                                fontWeight: pw.FontWeight.bold,
                                color: textDark,
                              ),
                            ),
                            pw.Text(
                              internship.issuingOrganization,
                              style: pw.TextStyle(
                                fontSize: 9,
                                color: textMuted,
                                fontStyle: pw.FontStyle.italic,
                              ),
                            ),
                            if (internship.description != null &&
                                internship.description!.isNotEmpty) ...[
                              pw.SizedBox(height: 2),
                              pw.Text(
                                internship.description!,
                                style: pw.TextStyle(
                                    fontSize: 8.5, color: textDark),
                              ),
                            ],
                          ],
                        ),
                      ),
                      pw.Text(
                        internship.completionDate,
                        style: pw.TextStyle(fontSize: 8.5, color: textMuted),
                      ),
                    ],
                  ),
                );
              }),
            ],

            // Technical Skills
            if (skillsByCategory.isNotEmpty) ...[
              pw.SizedBox(height: sectionSpacing),
              _buildSectionTitle('TECHNICAL SKILLS', accentColor),
              pw.SizedBox(height: 5),
              ...skillsByCategory.entries.map((entry) {
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3.5),
                  child: pw.RichText(
                    text: pw.TextSpan(
                      children: [
                        pw.TextSpan(
                          text: '${entry.key}: ',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: textDark,
                          ),
                        ),
                        pw.TextSpan(
                          text: entry.value.join(', '),
                          style: pw.TextStyle(fontSize: 9, color: textMuted),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],

            // Projects
            if (data.projects.isNotEmpty) ...[
              pw.SizedBox(height: sectionSpacing),
              _buildSectionTitle('KEY PROJECTS', accentColor),
              pw.SizedBox(height: 5),
              ...data.projects.map((proj) {
                final links = <String>[];
                if (proj.githubUrl != null && proj.githubUrl!.isNotEmpty) {
                  links.add('GitHub: ${proj.githubUrl}');
                }
                if (proj.liveDemoUrl != null && proj.liveDemoUrl!.isNotEmpty) {
                  links.add('Demo: ${proj.liveDemoUrl}');
                }

                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            proj.name,
                            style: pw.TextStyle(
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                          if (proj.status.isNotEmpty)
                            pw.Text(
                              proj.status,
                              style:
                                  pw.TextStyle(fontSize: 8.5, color: accentColor),
                            ),
                        ],
                      ),
                      if (proj.technologies.isNotEmpty)
                        pw.Text(
                          'Tech Stack: ${proj.technologies.join(', ')}',
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontStyle: pw.FontStyle.italic,
                            color: textMuted,
                          ),
                        ),
                      if (links.isNotEmpty) ...[
                        pw.SizedBox(height: 1.5),
                        pw.Text(
                          links.join('  •  '),
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            color: template == ResumeTemplate.classicAtsMonochrome
                                ? textMuted
                                : PdfColor.fromHex('#2563EB'),
                          ),
                        ),
                      ],
                      pw.SizedBox(height: 2),
                      pw.Text(
                        proj.shortDescription,
                        style: pw.TextStyle(fontSize: 9, color: textDark),
                      ),
                    ],
                  ),
                );
              }),
            ],

            // Certifications
            if (certsList.isNotEmpty) ...[
              pw.SizedBox(height: sectionSpacing),
              _buildSectionTitle('CERTIFICATIONS & CREDENTIALS', accentColor),
              pw.SizedBox(height: 5),
              ...certsList.map((cert) {
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              cert.name,
                              style: pw.TextStyle(
                                fontSize: 9.5,
                                fontWeight: pw.FontWeight.bold,
                                color: textDark,
                              ),
                            ),
                            pw.Text(
                              cert.issuingOrganization,
                              style:
                                  pw.TextStyle(fontSize: 8.5, color: textMuted),
                            ),
                          ],
                        ),
                      ),
                      pw.Text(
                        cert.completionDate,
                        style: pw.TextStyle(fontSize: 8.5, color: textMuted),
                      ),
                    ],
                  ),
                );
              }),
            ],

            // Honors & Achievements
            if (data.achievements.isNotEmpty) ...[
              pw.SizedBox(height: sectionSpacing),
              _buildSectionTitle('HONORS & ACHIEVEMENTS', accentColor),
              pw.SizedBox(height: 5),
              ...data.achievements.map((ach) {
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3.5),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '• ${ach.title}',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                      if (ach.description != null &&
                          ach.description!.isNotEmpty)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(left: 8),
                          child: pw.Text(
                            ach.description!,
                            style:
                                pw.TextStyle(fontSize: 8, color: textMuted),
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ];
        },
      ),
    );

    return await pdf.save();
  }

  static pw.Widget _buildSectionTitle(String title, PdfColor color) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 2),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: color, width: 1),
        ),
      ),
      child: pw.Text(
        title,
        style: pw.TextStyle(
          fontSize: 11,
          fontWeight: pw.FontWeight.bold,
          color: color,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
