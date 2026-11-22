import 'package:flutter_test/flutter_test.dart';
import 'package:skilltrack/core/constants/app_strings.dart';
import 'package:skilltrack/models/achievement.dart';
import 'package:skilltrack/models/career_roadmap.dart';
import 'package:skilltrack/models/certificate.dart';
import 'package:skilltrack/models/education.dart';
import 'package:skilltrack/models/project.dart';
import 'package:skilltrack/models/skill.dart';
import 'package:skilltrack/models/student_profile.dart';
import 'package:skilltrack/services/mock_interview_service.dart';
import 'package:skilltrack/services/resume_service.dart';
import 'package:skilltrack/services/roadmap_service.dart';

void main() {
  group('Resume Service Template & Internships Unit Tests', () {
    late ResumeData sampleData;

    setUp(() {
      sampleData = ResumeData(
        profile: StudentProfile(
          name: 'Naresh Kumar',
          email: 'naresh@example.com',
          phone: '+91 9876543210',
          city: 'Hyderabad, India',
          targetJobRole: 'Flutter Developer',
          githubUrl: 'https://github.com/Naresh63-hub',
          linkedinUrl: 'https://linkedin.com/in/naresh',
          bio: 'Enthusiastic mobile software engineer passionate about clean code.',
        ),
        education: [
          Education(
            institution: 'Indian Institute of Technology',
            degree: 'B.Tech',
            fieldOfStudy: 'Computer Science',
            startYear: '2022',
            endYear: '2026',
            gradeOrCgpa: '8.8 CGPA',
          ),
        ],
        skills: [
          Skill(name: 'Dart', category: 'Programming Languages', proficiencyLevel: 'Advanced', progressPercentage: 90),
          Skill(name: 'Flutter', category: 'Mobile Development', proficiencyLevel: 'Advanced', progressPercentage: 95),
          Skill(name: 'SQLite', category: 'Databases', proficiencyLevel: 'Intermediate', progressPercentage: 80),
        ],
        projects: [
          Project(
            name: 'SkillTrack Platform',
            category: 'Mobile Apps',
            shortDescription: 'Student skill progress and portfolio platform.',
            technologies: ['Flutter', 'Dart', 'SQLite'],
            githubUrl: 'https://github.com/Naresh63-hub/SkillTrack',
            liveDemoUrl: 'https://skill-track-ashy.vercel.app',
            status: 'Completed',
          ),
        ],
        certificates: [
          Certificate(
            name: 'Flutter Summer Internship',
            issuingOrganization: 'TechCorp Solutions',
            category: 'Internship',
            completionDate: '2026-08-15',
            description: 'Engineered cross-platform mobile UI and state management modules.',
          ),
          Certificate(
            name: 'Google Associate Android Developer',
            issuingOrganization: 'Google',
            category: 'Certification',
            completionDate: '2026-09-01',
          ),
        ],
        achievements: [
          Achievement(
            title: '1st Place Hackathon Winner',
            description: 'Won university-wide innovation hackathon with real-time app.',
            dateAchieved: '2026-05-10',
          ),
        ],
      );
    });

    test('generates Modern Lavender resume PDF bytes without error', () async {
      final bytes = await ResumeService.generateResumePdf(
        sampleData,
        template: ResumeTemplate.modernLavender,
      );
      expect(bytes, isNotNull);
      expect(bytes.isNotEmpty, isTrue);
    });

    test('generates Classic ATS Monochrome resume PDF bytes without error', () async {
      final bytes = await ResumeService.generateResumePdf(
        sampleData,
        template: ResumeTemplate.classicAtsMonochrome,
      );
      expect(bytes, isNotNull);
      expect(bytes.isNotEmpty, isTrue);
    });

    test('generates Compact One-Page resume PDF bytes without error', () async {
      final bytes = await ResumeService.generateResumePdf(
        sampleData,
        template: ResumeTemplate.compactOnePage,
      );
      expect(bytes, isNotNull);
      expect(bytes.isNotEmpty, isTrue);
    });
  });

  group('Career Roadmaps & Stages Unit Tests', () {
    test('all 6 target career roadmaps are registered and non-empty', () {
      final roadmaps = RoadmapService.getAvailableRoadmaps();
      expect(roadmaps.length, 6);

      final roleNames = roadmaps.map((r) => r.roleName).toSet();
      expect(roleNames.contains('Flutter Developer'), isTrue);
      expect(roleNames.contains('Python Developer'), isTrue);
      expect(roleNames.contains('Full Stack Developer'), isTrue);
      expect(roleNames.contains('Data Analyst'), isTrue);
      expect(roleNames.contains('AI/ML Engineer'), isTrue);
      expect(roleNames.contains('Java Developer'), isTrue);
    });

    test('every roadmap contains Beginner, Intermediate, and Advanced stages with estimated hours', () {
      final roadmaps = RoadmapService.getAvailableRoadmaps();

      for (final r in roadmaps) {
        expect(r.skills.length, 8, reason: '${r.roleName} should have 8 milestones');

        final stages = r.skills.map((s) => s.stage).toSet();
        expect(stages.contains('Beginner'), isTrue, reason: '${r.roleName} missing Beginner stage');
        expect(stages.contains('Intermediate'), isTrue, reason: '${r.roleName} missing Intermediate stage');
        expect(stages.contains('Advanced'), isTrue, reason: '${r.roleName} missing Advanced stage');

        for (final skill in r.skills) {
          expect(skill.estimatedHours, greaterThan(0));
          expect(skill.description.isNotEmpty, isTrue);
          expect(skill.learningResourceUrl.startsWith('http'), isTrue);
        }
      }
    });

    test('RoadmapSkillItem toSkill serializes objectives and exercises into notes', () {
      const item = RoadmapSkillItem(
        order: 1,
        name: 'Dart Programming',
        category: 'Programming Languages',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 15,
        description: 'Core syntax and OOP.',
        learningResourceUrl: 'https://dart.dev',
        learningObjectives: ['Learn null safety', 'Master Futures'],
        practicalExercises: ['Build CLI tool'],
        capstoneProjects: ['Banking Simulator'],
      );

      final skill = item.toSkill();
      expect(skill.name, 'Dart Programming');
      expect(skill.category, 'Programming Languages');
      expect(skill.notes, contains('Objectives:'));
      expect(skill.notes, contains('Learn null safety'));
      expect(skill.notes, contains('Exercises:'));
      expect(skill.notes, contains('Build CLI tool'));
      expect(skill.notes, contains('Projects:'));
      expect(skill.notes, contains('Banking Simulator'));
    });
  });

  group('Mock Interview & Placement Pipeline Standards', () {
    test('MockInterviewService defines distinct Technical and HR categories', () {
      expect(MockInterviewService.technicalCategories.length, greaterThanOrEqualTo(5));
      expect(MockInterviewService.technicalCategories.contains('Data Structures and Algorithms'), isTrue);
      expect(MockInterviewService.technicalCategories.contains('Python'), isTrue);

      expect(MockInterviewService.hrCategories.length, greaterThanOrEqualTo(4));
      expect(MockInterviewService.hrCategories.contains('HR & Behavioral'), isTrue);
      expect(MockInterviewService.hrCategories.contains('STAR Behavioral'), isTrue);
    });

    test('applicationStatuses contains all 6 required pipeline stages', () {
      final statuses = AppStrings.applicationStatuses;
      expect(statuses.contains('Applied'), isTrue);
      expect(statuses.contains('Online Assessment'), isTrue);
      expect(statuses.contains('Technical Interview'), isTrue);
      expect(statuses.contains('HR Interview'), isTrue);
      expect(statuses.contains('Selected'), isTrue);
      expect(statuses.contains('Rejected'), isTrue);
    });
  });
}
