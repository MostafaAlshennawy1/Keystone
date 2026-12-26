import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncpulse/core/routing/app_router.dart';
import 'package:syncpulse/core/theme/app_theme.dart';
import 'package:syncpulse/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:syncpulse/features/auth/presentation/cubit/auth_state.dart';
import 'package:syncpulse/features/auth/presentation/pages/login_page.dart';
import 'package:syncpulse/features/auth/presentation/pages/splash_page.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_cubit.dart';
import 'package:syncpulse/features/focus/presentation/cubit/focus_state.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/sync_cubit.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/sync_state.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/tasks_cubit.dart';
import 'package:syncpulse/features/tasks/presentation/cubit/tasks_state.dart';
import 'package:syncpulse/features/tasks/presentation/pages/tasks_home_page.dart';

class MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class MockTasksCubit extends MockCubit<TasksState> implements TasksCubit {}

class MockSyncCubit extends MockCubit<SyncState> implements SyncCubit {}

class MockFocusCubit extends MockCubit<FocusState> implements FocusCubit {}

void main() {
  late MockAuthCubit mockAuthCubit;
  late MockTasksCubit mockTasksCubit;
  late MockSyncCubit mockSyncCubit;
  late MockFocusCubit mockFocusCubit;
  late StreamController<AuthState> authStateController;
  late AppRouter appRouter;

  setUp(() {
    mockAuthCubit = MockAuthCubit();
    mockTasksCubit = MockTasksCubit();
    mockSyncCubit = MockSyncCubit();
    mockFocusCubit = MockFocusCubit();
    authStateController = StreamController<AuthState>.broadcast();

    when(() => mockAuthCubit.state).thenReturn(const AuthInitial());
    when(
      () => mockAuthCubit.stream,
    ).thenAnswer((_) => authStateController.stream);

    when(() => mockTasksCubit.state).thenReturn(TasksLoaded(allTasks: []));
    when(
      () => mockTasksCubit.stream,
    ).thenAnswer((_) => const Stream<TasksState>.empty());

    when(
      () => mockSyncCubit.state,
    ).thenReturn(const SyncState(isOnline: true, isAuthenticated: false));
    when(
      () => mockSyncCubit.stream,
    ).thenAnswer((_) => const Stream<SyncState>.empty());
    when(
      () => mockSyncCubit.onCompanionTablesUpdated,
    ).thenAnswer((_) => const Stream<Set<String>>.empty());
    when(
      () => mockSyncCubit.syncIncremental(
        forceFullSync: any(named: 'forceFullSync'),
        throttle: any(named: 'throttle'),
      ),
    ).thenAnswer((_) async {});

    when(() => mockFocusCubit.state).thenReturn(const FocusIdle());
    when(
      () => mockFocusCubit.stream,
    ).thenAnswer((_) => const Stream<FocusState>.empty());

    appRouter = AppRouter(authCubit: mockAuthCubit);
  });

  tearDown(() async {
    appRouter.dispose();
    await authStateController.close();
  });

  Widget buildTestApp() {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: mockAuthCubit),
        BlocProvider<TasksCubit>.value(value: mockTasksCubit),
        BlocProvider<SyncCubit>.value(value: mockSyncCubit),
        BlocProvider<FocusCubit>.value(value: mockFocusCubit),
      ],
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: appRouter.router,
      ),
    );
  }

  group('AppRouter', () {
    testWidgets('stays on /splash (SplashPage) when AuthInitial', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pump();

      expect(
        appRouter.router.routeInformationProvider.value.uri.path,
        AppRoutes.splash,
      );
      expect(find.byType(SplashPage), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(TasksHomePage), findsNothing);
    });

    testWidgets('redirects / to /login (LoginPage) when AuthUnauthenticated', (
      tester,
    ) async {
      when(() => mockAuthCubit.state).thenReturn(const AuthUnauthenticated());
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      appRouter.router.go(AppRoutes.home);
      await tester.pumpAndSettle();

      expect(
        appRouter.router.routeInformationProvider.value.uri.path,
        AppRoutes.login,
      );
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(TasksHomePage), findsNothing);
    });

    testWidgets(
      'redirects /login and /splash to / (TasksHomePage) when AuthAuthenticated',
      (tester) async {
        const authenticated = AuthAuthenticated(email: 'demo@syncpulse.app');
        when(() => mockAuthCubit.state).thenReturn(const AuthUnauthenticated());
        await tester.pumpWidget(buildTestApp());
        await tester.pumpAndSettle();

        expect(
          appRouter.router.routeInformationProvider.value.uri.path,
          AppRoutes.login,
        );
        expect(find.byType(LoginPage), findsOneWidget);

        when(() => mockAuthCubit.state).thenReturn(authenticated);
        authStateController.add(authenticated);
        await tester.pumpAndSettle();

        expect(
          appRouter.router.routeInformationProvider.value.uri.path,
          AppRoutes.home,
        );
        expect(find.byType(TasksHomePage), findsOneWidget);
        expect(find.byType(LoginPage), findsNothing);

        appRouter.router.go(AppRoutes.splash);
        await tester.pumpAndSettle();

        expect(
          appRouter.router.routeInformationProvider.value.uri.path,
          AppRoutes.home,
        );
        expect(find.byType(TasksHomePage), findsOneWidget);
      },
    );
  });
}
