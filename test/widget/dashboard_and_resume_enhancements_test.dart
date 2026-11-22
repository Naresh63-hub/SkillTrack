import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skilltrack/core/theme/app_theme.dart';
import 'package:skilltrack/features/dashboard/widgets/interview_prep_progress_card.dart';
import 'package:skilltrack/features/dashboard/widgets/recent_certificates_list.dart';
import 'package:skilltrack/features/skills/screens/roadmap_detail_screen.dart';
import 'package:skilltrack/models/certificate.dart';
import 'package:skilltrack/models/mock_interview.dart';
import 'package:skilltrack/services/roadmap_service.dart';

void main() {
  testWidgets('RecentCertificatesList renders empty state with call to action',
      (WidgetTester tester) async {
    bool addTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: RecentCertificatesList(
            certificates: const [],
            onAddTap: () => addTapped = true,
          ),
        ),
      ),
    );

    expect(find.text('No certificates added yet'), findsOneWidget);
    expect(find.text('Add Certificate'), findsOneWidget);

    await tester.tap(find.text('Add Certificate'));
    await tester.pump();

    expect(addTapped, isTrue);
  });

  testWidgets('RecentCertificatesList renders verified certificates correctly',
      (WidgetTester tester) async {
    final certs = [
      Certificate(
        id: 1,
        name: 'AWS Certified Cloud Practitioner',
        issuingOrganization: 'Amazon Web Services',
        category: 'Cloud',
        completionDate: '2026-11-10',
        verificationUrl: 'https://aws.amazon.com/verify/12345',
      ),
    ];

    Certificate? tappedCert;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: RecentCertificatesList(
            certificates: certs,
            onCertificateTap: (c) => tappedCert = c,
          ),
        ),
      ),
    );

    expect(find.text('AWS Certified Cloud Practitioner'), findsOneWidget);
    expect(find.text('Amazon Web Services'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);

    await tester.tap(find.text('AWS Certified Cloud Practitioner'));
    await tester.pump();

    expect(tappedCert?.id, 1);
  });

  testWidgets('InterviewPrepProgressCard renders session stats and triggers actions',
      (WidgetTester tester) async {
    bool startTapped = false;
    bool browseTapped = false;

    const interview = MockInterview(
      id: 1,
      jobRole: 'Flutter Developer',
      category: 'Data Structures and Algorithms',
      difficulty: 'Intermediate',
      totalQuestions: 5,
      completedQuestions: 5,
      overallScore: 84.0,
      status: 'Completed',
      isAiEvaluated: true,
      createdAt: '2026-11-20T10:00:00',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: InterviewPrepProgressCard(
            lastInterview: interview,
            totalSessions: 3,
            onStartMockInterview: () => startTapped = true,
            onBrowseQuestions: () => browseTapped = true,
          ),
        ),
      ),
    );

    expect(find.text('AI Verbal Mock Interview'), findsOneWidget);
    expect(find.text('3 sessions completed'), findsOneWidget);
    expect(find.text('84%'), findsOneWidget);
    expect(find.text('Start New Round'), findsOneWidget);
    expect(find.text('Q&A Bank'), findsOneWidget);

    await tester.tap(find.text('Start New Round'));
    await tester.pump();
    expect(startTapped, isTrue);

    await tester.tap(find.text('Q&A Bank'));
    await tester.pump();
    expect(browseTapped, isTrue);
  });

  testWidgets('RoadmapDetailScreen displays stages and filters milestones cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final roadmap = RoadmapService.getRoadmapById('flutter_developer')!;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: RoadmapDetailScreen(
          roadmap: roadmap,
          initialExistingSkills: const {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify roadmap title and stage chips
    expect(find.text('Flutter Developer'), findsWidgets);
    expect(find.text('All (8)'), findsOneWidget);
    expect(find.text('Beginner (3)'), findsOneWidget);
    expect(find.text('Intermediate (3)'), findsOneWidget);
    expect(find.text('Advanced (2)'), findsOneWidget);

    // Tap Beginner filter
    await tester.tap(find.text('Beginner (3)'));
    await tester.pumpAndSettle();

    // Beginner skills should be present
    expect(find.text('Dart Programming'), findsOneWidget);
    expect(find.text('Flutter Fundamentals'), findsOneWidget);

    // Advanced skill shouldn't be in the filtered list
    expect(find.text('Testing and App Deployment'), findsNothing);
  });
}
