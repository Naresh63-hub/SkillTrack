import 'package:flutter/material.dart';
import '../models/career_roadmap.dart';
import '../models/skill.dart';
import '../repositories/skills_repository.dart';

class RoadmapService {
  final SkillsRepository _skillsRepository;

  RoadmapService({SkillsRepository? skillsRepository})
      : _skillsRepository = skillsRepository ?? SkillsRepository();

  /// Returns all 6 curated career role roadmaps.
  static List<CareerRoadmap> getAvailableRoadmaps() {
    return [
      _flutterDeveloperRoadmap,
      _pythonDeveloperRoadmap,
      _fullStackDeveloperRoadmap,
      _dataAnalystRoadmap,
      _aiMlEngineerRoadmap,
      _javaDeveloperRoadmap,
    ];
  }

  /// Look up a roadmap by its unique ID.
  static CareerRoadmap? getRoadmapById(String id) {
    try {
      return getAvailableRoadmaps().firstWhere((r) => r.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Look up a roadmap matching or closely matching a student's target role name.
  static CareerRoadmap? getRoadmapByRoleName(String roleName) {
    final lower = roleName.trim().toLowerCase();
    if (lower.isEmpty) return null;

    final roadmaps = getAvailableRoadmaps();
    for (final roadmap in roadmaps) {
      if (roadmap.roleName.toLowerCase() == lower) {
        return roadmap;
      }
    }

    // Partial search / keywords
    if (lower.contains('flutter') ||
        lower.contains('dart') ||
        lower.contains('mobile')) {
      return _flutterDeveloperRoadmap;
    }
    if (lower.contains('full stack') ||
        lower.contains('fullstack') ||
        lower.contains('web')) {
      return _fullStackDeveloperRoadmap;
    }
    if (lower.contains('python') ||
        lower.contains('django') ||
        lower.contains('fastapi')) {
      return _pythonDeveloperRoadmap;
    }
    if (lower.contains('data') ||
        lower.contains('analyst') ||
        lower.contains('analytics') ||
        lower.contains('bi')) {
      return _dataAnalystRoadmap;
    }
    if (lower.contains('ai') ||
        lower.contains('ml') ||
        lower.contains('machine learning') ||
        lower.contains('deep learning')) {
      return _aiMlEngineerRoadmap;
    }
    if (lower.contains('java') || lower.contains('spring')) {
      return _javaDeveloperRoadmap;
    }

    return null;
  }

  /// Idempotently imports all non-duplicate skills from a roadmap into SQLite.
  ///
  /// - Initial progress for newly imported skills is 0.0%.
  /// - Skills already present in the student's database (matched case-insensitively by name)
  ///   are strictly preserved and never overwritten or reset.
  /// - Calling this multiple times will never generate duplicate entries.
  Future<RoadmapImportResult> importRoadmap(CareerRoadmap roadmap) async {
    final existingSkills = await _skillsRepository.getAllSkills();
    final existingNormalizedNames = <String>{};

    for (final s in existingSkills) {
      existingNormalizedNames.add(s.name.trim().toLowerCase());
    }

    final addedList = <String>[];
    final skippedList = <String>[];

    for (final item in roadmap.skills) {
      final normalizedName = item.name.trim().toLowerCase();
      if (existingNormalizedNames.contains(normalizedName)) {
        skippedList.add(item.name);
      } else {
        final newSkill = item.toSkill();
        await _skillsRepository.addSkill(newSkill);
        addedList.add(item.name);
        existingNormalizedNames.add(normalizedName);
      }
    }

    return RoadmapImportResult(
      roleName: roadmap.roleName,
      totalSkills: roadmap.skills.length,
      addedCount: addedList.length,
      skippedCount: skippedList.length,
      addedSkillNames: addedList,
      skippedSkillNames: skippedList,
    );
  }

  /// Returns a map of normalized skill name -> existing [Skill] to inspect current progress.
  Future<Map<String, Skill>> getExistingSkillsMap() async {
    final list = await _skillsRepository.getAllSkills();
    final map = <String, Skill>{};
    for (final s in list) {
      map[s.name.trim().toLowerCase()] = s;
    }
    return map;
  }

  // ===========================================================================
  // Curated 8-Step Career Roadmaps
  // ===========================================================================

  static const CareerRoadmap _flutterDeveloperRoadmap = CareerRoadmap(
    id: 'flutter_developer',
    roleName: 'Flutter Developer',
    tagline: 'Cross-Platform Mobile & Desktop App Engineering',
    description:
        'Master Dart and Flutter to build production-ready iOS, Android, and Web applications with smooth animations, robust state management, and offline SQLite caching.',
    icon: Icons.phone_android_rounded,
    skills: [
      RoadmapSkillItem(
        order: 1,
        name: 'Dart Programming',
        category: 'Programming Languages',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 15,
        description:
            'Core syntax, OOP, null safety, asynchronous programming (Futures & Streams), and collections in Dart.',
        learningResourceUrl: 'https://dart.dev/guides',
        learningObjectives: [
          'Master Dart null safety and sound type system',
          'Implement asynchronous streams and futures',
          'Use OOP principles, mixins, and extension methods',
        ],
        practicalExercises: [
          'Write a CLI task manager using Dart collections',
          'Implement custom stream transformers and generators',
        ],
        capstoneProjects: [
          'Command-Line Banking System Simulator',
        ],
      ),
      RoadmapSkillItem(
        order: 2,
        name: 'Flutter Fundamentals',
        category: 'Mobile Development',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 20,
        description:
            'Widget tree lifecycle, StatelessWidget vs StatefulWidget, BuildContext, themes, and Material 3 design principles.',
        learningResourceUrl: 'https://docs.flutter.dev/ui',
        learningObjectives: [
          'Understand widget tree, element tree, and render objects',
          'Implement Material 3 light/dark themes and styling',
          'Manage widget lifecycles and controller disposals',
        ],
        practicalExercises: [
          'Build a multi-screen student profile card app',
          'Construct adaptive forms with validation and focus nodes',
        ],
        capstoneProjects: [
          'Personal Portfolio & Resume App',
        ],
      ),
      RoadmapSkillItem(
        order: 3,
        name: 'UI Development',
        category: 'Mobile Development',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 25,
        description:
            'Complex responsive layouts, CustomPainter, Implicit & Explicit animations, Hero transitions, and sliver scrolling.',
        learningResourceUrl: 'https://docs.flutter.dev/ui/layout',
        learningObjectives: [
          'Build responsive layouts that adapt to phones, tablets, and web',
          'Create high-performance custom drawings with CustomPainter',
          'Orchestrate multi-step explicit animations and transitions',
        ],
        practicalExercises: [
          'Create a custom animated circular progress dashboard',
          'Build a collapsible sliver app bar with parallax effect',
        ],
        capstoneProjects: [
          'Fitness & Activity Tracker Dashboard',
        ],
      ),
      RoadmapSkillItem(
        order: 4,
        name: 'Navigation and State Management',
        category: 'Frameworks and Libraries',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 30,
        description:
            'Deep linking, Navigator 2.0 / GoRouter, Provider, Riverpod, or BLoC architectural patterns.',
        learningResourceUrl:
            'https://docs.flutter.dev/data-and-backend/state-mgmt/intro',
        learningObjectives: [
          'Architect unidirectional data flow using Provider / Riverpod / BLoC',
          'Handle browser URL hash routing and deep links',
          'Isolate business logic from UI Presentation layers',
        ],
        practicalExercises: [
          'Refactor state from setState to immutable state management',
          'Implement web deep linking for dynamic route arguments',
        ],
        capstoneProjects: [
          'E-Commerce Catalog with Shopping Cart State',
        ],
      ),
      RoadmapSkillItem(
        order: 5,
        name: 'REST APIs',
        category: 'Web Development',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 25,
        description:
            'HTTP requests, JSON serialization, interceptors, error handling, Dio package, and repository data patterns.',
        learningResourceUrl:
            'https://docs.flutter.dev/cookbook/networking/fetch-data',
        learningObjectives: [
          'Design robust repository data access layers',
          'Implement automatic token refreshing and retry interceptors',
          'Parse complex nested JSON with type safety',
        ],
        practicalExercises: [
          'Connect to GitHub REST API to list repositories and commit history',
          'Implement optimistic UI updates with offline queuing',
        ],
        capstoneProjects: [
          'Real-time News & Weather App with Offline Cache',
        ],
      ),
      RoadmapSkillItem(
        order: 6,
        name: 'SQLite and Local Storage',
        category: 'Databases',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 25,
        description:
            'Offline-first architecture, SharedPreferences, sqflite schema migrations, transactions, and secure key-value storage.',
        learningResourceUrl:
            'https://docs.flutter.dev/cookbook/persistence/sqlite',
        learningObjectives: [
          'Design relational tables with foreign keys and indexes',
          'Execute atomic database migrations across app versions',
          'Support complete offline CRUD operations with zero latency',
        ],
        practicalExercises: [
          'Build a full SQLite database helper with version migrations',
          'Implement an offline JSON backup and restore service',
        ],
        capstoneProjects: [
          'Offline-First Student Notes & Planner Hub',
        ],
      ),
      RoadmapSkillItem(
        order: 7,
        name: 'Git and GitHub',
        category: 'Developer Tools',
        proficiencyLevel: 'Beginner',
        stage: 'Advanced',
        estimatedHours: 15,
        description:
            'Branching strategies, pull requests, resolving merge conflicts, semantic commits, and GitHub collaborative workflows.',
        learningResourceUrl: 'https://docs.github.com/en/get-started',
        learningObjectives: [
          'Master Git branching, rebasing, and interactive staging',
          'Configure GitHub Actions for automated linting and tests',
          'Manage open source contributions with pull request reviews',
        ],
        practicalExercises: [
          'Set up a CI workflow that runs flutter test and flutter analyze',
          'Resolve complex three-way merge conflicts in terminal',
        ],
        capstoneProjects: [
          'Open-Source Flutter Widget Package on GitHub',
        ],
      ),
      RoadmapSkillItem(
        order: 8,
        name: 'Testing and App Deployment',
        category: 'Developer Tools',
        proficiencyLevel: 'Advanced',
        stage: 'Advanced',
        estimatedHours: 35,
        description:
            'Unit, widget, and integration testing with flutter_test, Play Store / App Store release building, CI/CD with GitHub Actions.',
        learningResourceUrl: 'https://docs.flutter.dev/testing',
        learningObjectives: [
          'Achieve 90%+ test coverage with unit, widget, and golden tests',
          'Configure code signing, keystores, and obfuscated release APKs',
          'Deploy web application to Vercel/Firebase with automated hosting',
        ],
        practicalExercises: [
          'Write widget test suites with mocked repository dependencies',
          'Generate release AAB bundle and optimize asset tree',
        ],
        capstoneProjects: [
          'Production Release Candidate of SkillTrack App',
        ],
      ),
    ],
  );

  static const CareerRoadmap _pythonDeveloperRoadmap = CareerRoadmap(
    id: 'python_developer',
    roleName: 'Python Developer',
    tagline: 'Backend Systems, APIs & Automation Engineering',
    description:
        'Become proficient in Python backend development, relational database integration, asynchronous request processing, and deploying scalable web services.',
    icon: Icons.terminal_rounded,
    skills: [
      RoadmapSkillItem(
        order: 1,
        name: 'Python Fundamentals & OOP',
        category: 'Programming Languages',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 20,
        description:
            'Data types, control structures, list comprehensions, object-oriented design, decorators, generators, and clean code practices.',
        learningResourceUrl: 'https://docs.python.org/3/tutorial/',
        learningObjectives: [
          'Write idiomatic Python using PEP 8 guidelines',
          'Implement custom decorators, context managers, and generators',
          'Model domain logic using classes, dataclasses, and inheritance',
        ],
        practicalExercises: [
          'Build a custom caching decorator with execution time profiling',
          'Implement an automated file organizer and batch renamer',
        ],
        capstoneProjects: [
          'Command-Line Expense Tracker with Data Analytics',
        ],
      ),
      RoadmapSkillItem(
        order: 2,
        name: 'Data Structures & Algorithms in Python',
        category: 'Data Structures and Algorithms',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 30,
        description:
            'Hash tables, trees, heaps, graph traversals, dynamic programming, and Big-O algorithmic complexity analysis.',
        learningResourceUrl: 'https://realpython.com/python-data-structures/',
        learningObjectives: [
          'Implement foundational data structures from scratch in Python',
          'Analyze space and time complexity using Big-O notation',
          'Solve top LeetCode coding interview patterns',
        ],
        practicalExercises: [
          'Implement Dijkstra shortest path algorithm on weighted graphs',
          'Solve 25+ classic DSA interview problems in Python',
        ],
        capstoneProjects: [
          'Network Topology Routing & Shortest Path Simulator',
        ],
      ),
      RoadmapSkillItem(
        order: 3,
        name: 'Virtual Environments & Packaging',
        category: 'Developer Tools',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 10,
        description:
            'Managing dependencies with venv, pip, Poetry, pyproject.toml, and modular package organization.',
        learningResourceUrl: 'https://packaging.python.org/en/latest/',
        learningObjectives: [
          'Isolate development environments using Poetry and venv',
          'Package Python modules with pyproject.toml for PyPI distribution',
        ],
        practicalExercises: [
          'Create a published reusable Python utility library',
        ],
        capstoneProjects: [
          'Open-Source Python CLI Utilities Suite',
        ],
      ),
      RoadmapSkillItem(
        order: 4,
        name: 'Relational Databases & SQL',
        category: 'Databases',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 25,
        description:
            'PostgreSQL / SQLite schemas, indexing, complex JOIN queries, ACID properties, and query optimization.',
        learningResourceUrl: 'https://sqlbolt.com/',
        learningObjectives: [
          'Design normalized 3NF relational schemas',
          'Write window functions, CTEs, and indexed lookups',
          'Optimize slow queries using EXPLAIN ANALYZE',
        ],
        practicalExercises: [
          'Design an e-commerce schema with inventory transactions',
        ],
        capstoneProjects: [
          'Multi-Tenant SaaS Relational Database Schema',
        ],
      ),
      RoadmapSkillItem(
        order: 5,
        name: 'Django & FastAPI Frameworks',
        category: 'Frameworks and Libraries',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 35,
        description:
            'Building web servers, Pydantic data validation, async route handlers, dependency injection, and ORM abstractions.',
        learningResourceUrl: 'https://fastapi.tiangolo.com/',
        learningObjectives: [
          'Build high-performance asynchronous APIs with FastAPI',
          'Implement robust data validation with Pydantic v2',
          'Integrate SQLAlchemy 2.0 ORM with asynchronous sessions',
        ],
        practicalExercises: [
          'Build an async CRUD service with FastAPI, Pydantic, and SQLite',
        ],
        capstoneProjects: [
          'Full-Featured Job Portal API with Role-Based Access Control',
        ],
      ),
      RoadmapSkillItem(
        order: 6,
        name: 'REST APIs & Serialization',
        category: 'Web Development',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 20,
        description:
            'HTTP status codes, REST conventions, JWT authentication, rate limiting, and OpenAPI/Swagger documentation.',
        learningResourceUrl: 'https://restfulapi.net/',
        learningObjectives: [
          'Implement JWT authentication, refresh tokens, and password hashing',
          'Enforce API rate-limiting and CORS security headers',
          'Generate automated OpenAPI documentation and contracts',
        ],
        practicalExercises: [
          'Implement token-based auth with argon2/bcrypt password hashing',
        ],
        capstoneProjects: [
          'Secure Authentication & User Management Microservice',
        ],
      ),
      RoadmapSkillItem(
        order: 7,
        name: 'Git & Version Control',
        category: 'Developer Tools',
        proficiencyLevel: 'Beginner',
        stage: 'Advanced',
        estimatedHours: 12,
        description:
            'Git commands, rebasing, cherry-picking, code reviews, and remote branch management on GitHub or GitLab.',
        learningResourceUrl: 'https://git-scm.com/doc',
        learningObjectives: [
          'Standardize trunk-based development and pull request reviews',
          'Automate code formatting with Black, Ruff, and pre-commit hooks',
        ],
        practicalExercises: [
          'Configure pre-commit hooks with Ruff, Black, and Mypy',
        ],
        capstoneProjects: [
          'Production Repository Template with Automated Linting',
        ],
      ),
      RoadmapSkillItem(
        order: 8,
        name: 'Testing, Docker & Deployment',
        category: 'Cloud and DevOps',
        proficiencyLevel: 'Advanced',
        stage: 'Advanced',
        estimatedHours: 30,
        description:
            'Pytest unit & integration test suites, mocking, multi-stage Docker containerization, and production cloud deployment.',
        learningResourceUrl: 'https://docs.pytest.org/',
        learningObjectives: [
          'Write parameterized tests with Pytest fixtures and mocks',
          'Author multi-stage Dockerfiles for minimal production containers',
          'Deploy FastAPI containerized service to Render or Cloud Run',
        ],
        practicalExercises: [
          'Containerize a FastAPI application with docker-compose and PostgreSQL',
        ],
        capstoneProjects: [
          'Production-Deployed Scalable Backend API Service',
        ],
      ),
    ],
  );

  static const CareerRoadmap _fullStackDeveloperRoadmap = CareerRoadmap(
    id: 'full_stack_developer',
    roleName: 'Full Stack Developer',
    tagline: 'End-to-End Modern Web Applications',
    description:
        'Bridge interactive frontend user interfaces and resilient backend web services, databases, authentication pipelines, and containerized deployment.',
    icon: Icons.layers_rounded,
    skills: [
      RoadmapSkillItem(
        order: 1,
        name: 'HTML5, CSS3 & Responsive UI',
        category: 'Web Development',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 20,
        description:
            'Semantic markup, CSS Grid, Flexbox, responsive media queries, Tailwind CSS, and web accessibility (a11y).',
        learningResourceUrl: 'https://developer.mozilla.org/en-US/docs/Learn',
        learningObjectives: [
          'Design fluid responsive web layouts with Flexbox and CSS Grid',
          'Ensure WCAG AA accessibility compliance',
        ],
        practicalExercises: [
          'Code a responsive SaaS landing page without UI frameworks',
        ],
        capstoneProjects: [
          'Responsive Agency Showcase Website',
        ],
      ),
      RoadmapSkillItem(
        order: 2,
        name: 'JavaScript & Modern TypeScript',
        category: 'Programming Languages',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 25,
        description:
            'ES6+ syntax, asynchronous event loop, promises, TypeScript strict type checking, generics, and interfaces.',
        learningResourceUrl: 'https://www.typescriptlang.org/docs/',
        learningObjectives: [
          'Master async/await, closures, and prototypical inheritance',
          'Use TypeScript generics, mapped types, and strict compiler settings',
        ],
        practicalExercises: [
          'Build an interactive Kanban board with TypeScript type checking',
        ],
        capstoneProjects: [
          'Browser-Based Markdown Editor & Live Previewer',
        ],
      ),
      RoadmapSkillItem(
        order: 3,
        name: 'React or Vue Frontend Frameworks',
        category: 'Frameworks and Libraries',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 35,
        description:
            'Component architecture, hooks, virtual DOM, client-side routing, and global state management with Zustand or Redux.',
        learningResourceUrl: 'https://react.dev/learn',
        learningObjectives: [
          'Create reusable component libraries with hooks',
          'Manage complex state with Redux Toolkit or Zustand',
        ],
        practicalExercises: [
          'Build a real-time collaborative notes app in React',
        ],
        capstoneProjects: [
          'Interactive Developer Community Platform',
        ],
      ),
      RoadmapSkillItem(
        order: 4,
        name: 'Node.js & Express Backend',
        category: 'Web Development',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 30,
        description:
            'Event-driven server runtime, middleware architectures, REST controller routing, request parsing, and security headers.',
        learningResourceUrl: 'https://nodejs.org/en/docs',
        learningObjectives: [
          'Build RESTful API architectures using Express middleware',
          'Handle file streaming, multipart uploads, and background workers',
        ],
        practicalExercises: [
          'Implement middleware for rate limiting and request logging',
        ],
        capstoneProjects: [
          'Cloud File Storage & Media Streaming Backend',
        ],
      ),
      RoadmapSkillItem(
        order: 5,
        name: 'Database Design (PostgreSQL & MongoDB)',
        category: 'Databases',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 30,
        description:
            'Relational schema normalization vs NoSQL document modeling, Prisma/Mongoose ORMs, indexing, and aggregate pipelines.',
        learningResourceUrl: 'https://www.prisma.io/docs',
        learningObjectives: [
          'Model database relationships with Prisma ORM migrations',
          'Write high-performance aggregation pipelines in MongoDB',
        ],
        practicalExercises: [
          'Design an e-commerce database with inventory and transactions',
        ],
        capstoneProjects: [
          'Multi-Tenant SaaS Database Architecture',
        ],
      ),
      RoadmapSkillItem(
        order: 6,
        name: 'RESTful APIs & Authentication',
        category: 'Web Development',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 25,
        description:
            'Session management, JWT access & refresh tokens, OAuth2 integration, password hashing (bcrypt), and CORS policies.',
        learningResourceUrl: 'https://auth0.com/intro-to-iam/what-is-jwt',
        learningObjectives: [
          'Implement secure JWT authentication and token rotation',
          'Integrate GitHub and Google OAuth2 single sign-on',
        ],
        practicalExercises: [
          'Create secure authentication flow with refresh cookie rotation',
        ],
        capstoneProjects: [
          'Identity & Access Management Microservice',
        ],
      ),
      RoadmapSkillItem(
        order: 7,
        name: 'Git, GitHub & CI/CD Pipelines',
        category: 'Developer Tools',
        proficiencyLevel: 'Intermediate',
        stage: 'Advanced',
        estimatedHours: 15,
        description:
            'Collaborative Git workflows, automated linting, test validation, and GitHub Actions continuous deployment workflows.',
        learningResourceUrl: 'https://docs.github.com/en/actions',
        learningObjectives: [
          'Configure automated testing and preview deployments in GitHub Actions',
          'Enforce strict commit conventions and PR review templates',
        ],
        practicalExercises: [
          'Write a multi-stage GitHub Actions CI/CD workflow',
        ],
        capstoneProjects: [
          'Automated CI/CD Delivery Pipeline for Full Stack Apps',
        ],
      ),
      RoadmapSkillItem(
        order: 8,
        name: 'Cloud Deployment & Containerization',
        category: 'Cloud and DevOps',
        proficiencyLevel: 'Advanced',
        stage: 'Advanced',
        estimatedHours: 35,
        description:
            'Dockerfile optimization, Docker Compose multi-service environments, Nginx reverse proxies, and deployment on AWS/Vercel.',
        learningResourceUrl: 'https://docs.docker.com/get-started/',
        learningObjectives: [
          'Containerize full-stack apps with Docker and Docker Compose',
          'Deploy production frontend to Vercel and backend to Render/AWS',
        ],
        practicalExercises: [
          'Deploy a full stack application with automated SSL on Nginx',
        ],
        capstoneProjects: [
          'Production-Deployed Scalable SaaS Web Application',
        ],
      ),
    ],
  );

  static const CareerRoadmap _dataAnalystRoadmap = CareerRoadmap(
    id: 'data_analyst',
    roleName: 'Data Analyst',
    tagline: 'Data Wrangling, Business Intelligence & Insights',
    description:
        'Transform complex raw datasets into actionable executive insights through advanced SQL, Python analytics libraries, and high-impact visual dashboards.',
    icon: Icons.insights_rounded,
    skills: [
      RoadmapSkillItem(
        order: 1,
        name: 'Advanced Spreadsheets & Excel Modeling',
        category: 'Other',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 20,
        description:
            'XLOOKUP, INDEX/MATCH, pivot tables, conditional logic formulas, what-if analyses, and interactive data modeling.',
        learningResourceUrl: 'https://support.microsoft.com/en-us/excel',
        learningObjectives: [
          'Build dynamic financial and sales forecasting models',
          'Automate data transformation with Power Query',
        ],
        practicalExercises: [
          'Construct a multi-sheet financial model with scenario analysis',
        ],
        capstoneProjects: [
          'Company Annual Financial Performance Dashboard',
        ],
      ),
      RoadmapSkillItem(
        order: 2,
        name: 'Relational Databases & Complex SQL',
        category: 'Databases',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 30,
        description:
            'Window functions (ROW_NUMBER, RANK, LAG/LEAD), subqueries, Common Table Expressions (CTEs), and query profiling.',
        learningResourceUrl: 'https://mode.com/sql-tutorial/',
        learningObjectives: [
          'Write advanced analytical window functions and recursive CTEs',
          'Calculate cohort retention and churn rates via SQL queries',
        ],
        practicalExercises: [
          'Perform cohort retention analysis on 100k customer transactions',
        ],
        capstoneProjects: [
          'Customer Lifetime Value & Churn Prediction SQL Engine',
        ],
      ),
      RoadmapSkillItem(
        order: 3,
        name: 'Python for Data Analysis (Pandas & NumPy)',
        category: 'Programming Languages',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 35,
        description:
            'Vectorized numerical operations, DataFrame manipulations, grouping, merging datasets, and datetime handling.',
        learningResourceUrl:
            'https://pandas.pydata.org/docs/user_guide/index.html',
        learningObjectives: [
          'Master Pandas vectorized operations, grouping, and aggregations',
          'Clean and preprocess messy real-world datasets with missing values',
        ],
        practicalExercises: [
          'Clean and merge 5 disparate e-commerce CSV datasets',
        ],
        capstoneProjects: [
          'Automated Retail Sales & Inventory Analysis Pipeline',
        ],
      ),
      RoadmapSkillItem(
        order: 4,
        name: 'Data Visualization (Matplotlib & Seaborn)',
        category: 'Artificial Intelligence and Machine Learning',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 25,
        description:
            'Statistical plotting, distributions, heatmaps, boxplots, multi-panel visual storytelling, and chart customization.',
        learningResourceUrl: 'https://seaborn.pydata.org/tutorial.html',
        learningObjectives: [
          'Choose optimal chart typologies to communicate key metrics',
          'Create publication-quality statistical charts and distributions',
        ],
        practicalExercises: [
          'Generate correlation heatmaps and violin plots for sales data',
        ],
        capstoneProjects: [
          'Interactive Exploratory Data Analysis Report',
        ],
      ),
      RoadmapSkillItem(
        order: 5,
        name: 'BI Dashboards (Power BI / Tableau)',
        category: 'Other',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 30,
        description:
            'Data modeling, DAX calculated measures, interactive filters, KPI cards, and executive business reporting.',
        learningResourceUrl: 'https://learn.microsoft.com/en-us/power-bi/',
        learningObjectives: [
          'Design star-schema dimensional data models',
          'Write DAX measures for Year-over-Year (YoY) performance metrics',
        ],
        practicalExercises: [
          'Build an interactive executive sales dashboard with drill-down',
        ],
        capstoneProjects: [
          'Enterprise Executive KPI & Operations Dashboard',
        ],
      ),
      RoadmapSkillItem(
        order: 6,
        name: 'Applied Statistics & Exploratory Data Analysis',
        category: 'Computer Science Fundamentals',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 25,
        description:
            'Descriptive statistics, hypothesis testing (t-tests, z-tests, ANOVA), correlation vs causation, and sampling methods.',
        learningResourceUrl: 'https://openintro-ims.netlify.app/',
        learningObjectives: [
          'Formulate statistical hypotheses and conduct A/B tests',
          'Analyze confidence intervals, p-values, and statistical power',
        ],
        practicalExercises: [
          'Analyze web conversion A/B test experiment with hypothesis tests',
        ],
        capstoneProjects: [
          'Digital Marketing Campaign A/B Test Statistical Analysis',
        ],
      ),
      RoadmapSkillItem(
        order: 7,
        name: 'Data Cleaning & Feature Engineering',
        category: 'Artificial Intelligence and Machine Learning',
        proficiencyLevel: 'Intermediate',
        stage: 'Advanced',
        estimatedHours: 25,
        description:
            'Handling missing values, outlier detection, string normalization, categorical encoding, and automated pipeline scripts.',
        learningResourceUrl:
            'https://towardsdatascience.com/data-cleaning-in-python',
        learningObjectives: [
          'Detect and treat anomalies and outliers with IQR and Z-scores',
          'Engineer meaningful features from timestamps and categorical fields',
        ],
        practicalExercises: [
          'Build an automated data validation and cleaning script',
        ],
        capstoneProjects: [
          'Healthcare Records Cleaning & Risk Feature Engineering',
        ],
      ),
      RoadmapSkillItem(
        order: 8,
        name: 'Business Reporting & Stakeholder Presentation',
        category: 'Other',
        proficiencyLevel: 'Advanced',
        stage: 'Advanced',
        estimatedHours: 20,
        description:
            'Translating quantitative data into business metrics (CAC, LTV, churn, ROI), writing analytical summaries, and executive decks.',
        learningResourceUrl: 'https://hbr.org/topic/subject/data-visualization',
        learningObjectives: [
          'Formulate executive-ready business recommendations backed by data',
          'Present technical findings clearly to non-technical stakeholders',
        ],
        practicalExercises: [
          'Write an executive briefing memo analyzing quarterly product churn',
        ],
        capstoneProjects: [
          'Complete Board-Level Quarterly Business Review Presentation',
        ],
      ),
    ],
  );

  static const CareerRoadmap _aiMlEngineerRoadmap = CareerRoadmap(
    id: 'ai_ml_engineer',
    roleName: 'AI/ML Engineer',
    tagline: 'Intelligent Models, Deep Learning & Generative AI',
    description:
        'Design, train, optimize, and deploy cutting-edge machine learning and deep learning models into production systems with modern MLOps pipelines.',
    icon: Icons.psychology_rounded,
    skills: [
      RoadmapSkillItem(
        order: 1,
        name: 'Python for Machine Learning & Numerical Computing',
        category: 'Programming Languages',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 25,
        description:
            'NumPy array broadcasting, vector calculations, matrix manipulations, and scientific Python ecosystem essentials.',
        learningResourceUrl:
            'https://numpy.org/doc/stable/user/absolute_beginners.html',
        learningObjectives: [
          'Perform vectorized calculations and tensor operations in NumPy',
          'Implement distance metrics (Euclidean, Cosine) from scratch',
        ],
        practicalExercises: [
          'Implement basic k-Nearest Neighbors classifier purely with NumPy',
        ],
        capstoneProjects: [
          'Pure NumPy Neural Network from Scratch',
        ],
      ),
      RoadmapSkillItem(
        order: 2,
        name: 'Mathematics (Linear Algebra, Calculus & Probability)',
        category: 'Computer Science Fundamentals',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 30,
        description:
            'Matrix decompositions (SVD, PCA), gradients & backpropagation calculus, probability distributions, and Bayes theorem.',
        learningResourceUrl: 'https://mml-book.github.io/',
        learningObjectives: [
          'Calculate partial derivatives and gradient descent step updates',
          'Derive eigenvalues and eigenvectors for PCA dimensionality reduction',
        ],
        practicalExercises: [
          'Code gradient descent optimization algorithm with momentum in Python',
        ],
        capstoneProjects: [
          'PCA Dimensionality Reduction Engine from Scratch',
        ],
      ),
      RoadmapSkillItem(
        order: 3,
        name: 'Data Wrangling & Feature Extraction',
        category: 'Artificial Intelligence and Machine Learning',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 25,
        description:
            'Feature scaling, one-hot encoding, imputation, dimensionality reduction, train/validation/test splitting, and cross-validation.',
        learningResourceUrl:
            'https://scikit-learn.org/stable/modules/preprocessing.html',
        learningObjectives: [
          'Construct Scikit-Learn Pipelines with ColumnTransformer',
          'Prevent data leakage during cross-validation transformations',
        ],
        practicalExercises: [
          'Build end-to-end preprocessing pipeline for tabular dataset',
        ],
        capstoneProjects: [
          'Automated Feature Engineering Pipeline for Kaggle Datasets',
        ],
      ),
      RoadmapSkillItem(
        order: 4,
        name: 'Supervised & Unsupervised Machine Learning',
        category: 'Artificial Intelligence and Machine Learning',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 35,
        description:
            'Linear/Logistic Regression, Decision Trees, Random Forests, XGBoost, K-Means clustering, and evaluation metrics (ROC-AUC, F1).',
        learningResourceUrl:
            'https://scikit-learn.org/stable/supervised_learning.html',
        learningObjectives: [
          'Train and evaluate tree-based ensembles (Random Forest, XGBoost)',
          'Tune hyperparameters with Optuna / GridSearchCV',
        ],
        practicalExercises: [
          'Train XGBoost model to predict loan default probability',
        ],
        capstoneProjects: [
          'Credit Risk Scoring & Default Prediction System',
        ],
      ),
      RoadmapSkillItem(
        order: 5,
        name: 'Deep Learning & Neural Networks',
        category: 'Artificial Intelligence and Machine Learning',
        proficiencyLevel: 'Advanced',
        stage: 'Intermediate',
        estimatedHours: 40,
        description:
            'Multi-layer perceptrons, activation functions, optimizers (Adam, SGD), loss functions, PyTorch or TensorFlow model development.',
        learningResourceUrl: 'https://pytorch.org/tutorials/',
        learningObjectives: [
          'Build neural network architectures in PyTorch using nn.Module',
          'Implement training loops with validation, checkpointing, and early stopping',
        ],
        practicalExercises: [
          'Train PyTorch CNN classifier on CIFAR-10 dataset with 85%+ accuracy',
        ],
        capstoneProjects: [
          'Medical Image Diagnostic Classification CNN',
        ],
      ),
      RoadmapSkillItem(
        order: 6,
        name: 'Natural Language Processing & Computer Vision',
        category: 'Artificial Intelligence and Machine Learning',
        proficiencyLevel: 'Advanced',
        stage: 'Intermediate',
        estimatedHours: 40,
        description:
            'Tokenization, embeddings (Word2Vec), Transformer architectures, Convolutional Neural Networks (CNNs), and transfer learning.',
        learningResourceUrl: 'https://huggingface.co/learn/nlp-course',
        learningObjectives: [
          'Fine-tune HuggingFace Transformers (BERT, RoBERTa) for classification',
          'Implement transfer learning with ResNet / Vision Transformers',
        ],
        practicalExercises: [
          'Fine-tune DistilBERT for sentiment analysis on financial news',
        ],
        capstoneProjects: [
          'Financial News Sentiment & Entity Extraction System',
        ],
      ),
      RoadmapSkillItem(
        order: 7,
        name: 'MLOps, Model Deployment & API Serving',
        category: 'Cloud and DevOps',
        proficiencyLevel: 'Advanced',
        stage: 'Advanced',
        estimatedHours: 35,
        description:
            'Serving models with FastAPI, ONNX runtime, model tracking with MLflow, containerized inference with Docker, and monitoring.',
        learningResourceUrl: 'https://ml-ops.org/',
        learningObjectives: [
          'Package models with ONNX Runtime for low-latency inference',
          'Deploy model API inside Docker container to AWS/GCP with latency metrics',
        ],
        practicalExercises: [
          'Deploy PyTorch model behind FastAPI endpoint with Docker',
        ],
        capstoneProjects: [
          'Production Real-Time Computer Vision Inference API',
        ],
      ),
      RoadmapSkillItem(
        order: 8,
        name: 'Generative AI, LLMs & RAG Architectures',
        category: 'Artificial Intelligence and Machine Learning',
        proficiencyLevel: 'Advanced',
        stage: 'Advanced',
        estimatedHours: 40,
        description:
            'Prompt engineering, fine-tuning pretrained models, vector databases (Chroma/Pinecone), LangChain/LlamaIndex, and RAG pipelines.',
        learningResourceUrl:
            'https://platform.openai.com/docs/guides/prompt-engineering',
        learningObjectives: [
          'Build Retrieval-Augmented Generation (RAG) pipelines with vector databases',
          'Integrate LangChain / LlamaIndex for autonomous agent workflows',
        ],
        practicalExercises: [
          'Build a PDF Question-Answering chatbot using Chroma and OpenAI/Gemini',
        ],
        capstoneProjects: [
          'Enterprise Technical Documentation AI Research Assistant',
        ],
      ),
    ],
  );

  static const CareerRoadmap _javaDeveloperRoadmap = CareerRoadmap(
    id: 'java_developer',
    roleName: 'Java Developer',
    tagline: 'Enterprise Applications, Spring Boot & Distributed Services',
    description:
        'Engineer robust, high-throughput enterprise systems with Java, the Spring framework, relational databases, microservices, and containerization.',
    icon: Icons.coffee_rounded,
    skills: [
      RoadmapSkillItem(
        order: 1,
        name: 'Java Core & Object-Oriented Programming',
        category: 'Programming Languages',
        proficiencyLevel: 'Beginner',
        stage: 'Beginner',
        estimatedHours: 25,
        description:
            'Java syntax, classes, inheritance, polymorphism, encapsulation, abstract classes, exception handling, and JVM memory model.',
        learningResourceUrl: 'https://dev.java/learn/',
        learningObjectives: [
          'Master Java OOP principles, access modifiers, and JVM garbage collection',
          'Implement robust custom exception hierarchies and try-with-resources',
        ],
        practicalExercises: [
          'Build a multi-account banking management CLI application',
        ],
        capstoneProjects: [
          'Core Java Employee Management System',
        ],
      ),
      RoadmapSkillItem(
        order: 2,
        name: 'Java Collections, Generics & Streams API',
        category: 'Programming Languages',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 25,
        description:
            'Lists, Sets, Maps, generics type bounds, lambdas, functional interfaces, and stream filter/map/reduce operations.',
        learningResourceUrl:
            'https://dev.java/learn/api/collections-framework/',
        learningObjectives: [
          'Use Java Collections framework with thread safety (ConcurrentHashMap)',
          'Write functional data pipelines using Java 17+ Streams API and Lambdas',
        ],
        practicalExercises: [
          'Refactor imperative data loops to declarative Streams API pipelines',
        ],
        capstoneProjects: [
          'Real-Time In-Memory Transaction Filtering Engine',
        ],
      ),
      RoadmapSkillItem(
        order: 3,
        name: 'Data Structures & Algorithms in Java',
        category: 'Data Structures and Algorithms',
        proficiencyLevel: 'Intermediate',
        stage: 'Beginner',
        estimatedHours: 35,
        description:
            'Custom linked lists, binary search trees, hashing collisions, graph algorithms, and algorithmic complexity in Java.',
        learningResourceUrl: 'https://algs4.cs.princeton.edu/home/',
        learningObjectives: [
          'Implement generic collections, linked lists, and BSTs from scratch',
          'Solve complex graph traversals (BFS, DFS) and sorting algorithms',
        ],
        practicalExercises: [
          'Solve 30+ DSA coding interview questions in Java',
        ],
        capstoneProjects: [
          'Graph-Based Route Optimization & Navigation Engine',
        ],
      ),
      RoadmapSkillItem(
        order: 4,
        name: 'Relational Databases & SQL (PostgreSQL / MySQL)',
        category: 'Databases',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 25,
        description:
            'Schema design, foreign keys, normalization, joins, indexes, transaction isolation levels, and JDBC connection pooling.',
        learningResourceUrl:
            'https://dev.mysql.com/doc/refman/8.0/en/tutorial.html',
        learningObjectives: [
          'Design ACID-compliant relational schemas with HikariCP connection pools',
          'Execute JDBC prepared statements with transaction rollbacks',
        ],
        practicalExercises: [
          'Build raw JDBC DAO persistence layer with connection pool',
        ],
        capstoneProjects: [
          'High-Throughput Inventory Ledger Database System',
        ],
      ),
      RoadmapSkillItem(
        order: 5,
        name: 'Spring Boot & Spring Framework Ecosystem',
        category: 'Frameworks and Libraries',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 35,
        description:
            'Inversion of Control (IoC), Dependency Injection, Spring Boot auto-configuration, application.properties, and Actuator.',
        learningResourceUrl: 'https://spring.io/guides/gs/spring-boot/',
        learningObjectives: [
          'Master Spring Dependency Injection, Bean lifecycles, and scopes',
          'Configure Spring Boot auto-configuration, profiles, and health Actuators',
        ],
        practicalExercises: [
          'Create a Spring Boot REST application with layered service architecture',
        ],
        capstoneProjects: [
          'E-Commerce Order Processing Spring Boot Service',
        ],
      ),
      RoadmapSkillItem(
        order: 6,
        name: 'Hibernate / JPA & RESTful Microservices',
        category: 'Web Development',
        proficiencyLevel: 'Intermediate',
        stage: 'Intermediate',
        estimatedHours: 35,
        description:
            'Entity mappings, relationships (@OneToMany, @ManyToMany), Spring Data JPA repositories, REST controllers, and DTOs.',
        learningResourceUrl: 'https://spring.io/guides/gs/accessing-data-jpa/',
        learningObjectives: [
          'Model entity relationships and avoid N+1 query performance problems',
          'Build RESTful controllers with validation, pagination, and DTO mappers',
        ],
        practicalExercises: [
          'Implement Spring Data JPA repository with custom JPQL queries',
        ],
        capstoneProjects: [
          'Multi-Service Hotel Reservation & Billing Microservice',
        ],
      ),
      RoadmapSkillItem(
        order: 7,
        name: 'Build Automation (Maven / Gradle) & Git',
        category: 'Developer Tools',
        proficiencyLevel: 'Beginner',
        stage: 'Advanced',
        estimatedHours: 15,
        description:
            'Managing dependencies, build lifecycles, plugins with pom.xml / build.gradle, and standard Git branch management.',
        learningResourceUrl: 'https://maven.apache.org/guides/getting-started/',
        learningObjectives: [
          'Manage multi-module Maven/Gradle enterprise projects',
          'Automate build lifecycle, dependency verification, and artifact packaging',
        ],
        practicalExercises: [
          'Configure a multi-module Maven project with shared domain entities',
        ],
        capstoneProjects: [
          'Enterprise Multi-Module Microservices Scaffold',
        ],
      ),
      RoadmapSkillItem(
        order: 8,
        name: 'JUnit Testing, Mockito & Docker Containerization',
        category: 'Developer Tools',
        proficiencyLevel: 'Advanced',
        stage: 'Advanced',
        estimatedHours: 35,
        description:
            'Unit and integration tests with JUnit 5 & Mockito, Testcontainers, building JVM Docker images, and cloud deployments.',
        learningResourceUrl:
            'https://junit.org/junit5/docs/current/user-guide/',
        learningObjectives: [
          'Write unit tests with Mockito mocks and SpringBootTest integrations',
          'Test database queries with Testcontainers running real PostgreSQL',
          'Build optimized layered Docker images using Eclipse Temurin JRE',
        ],
        practicalExercises: [
          'Test Spring Boot controllers and services with 90%+ branch coverage',
        ],
        capstoneProjects: [
          'Production-Ready Cloud Containerized Spring Boot Service',
        ],
      ),
    ],
  );
}
