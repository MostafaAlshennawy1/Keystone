import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../features/auth/data/datasources/auth_local_datasource.dart';
import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/focus/data/repositories/focus_repository_impl.dart';
import '../../features/focus/domain/repositories/focus_repository.dart';
import '../../features/focus/presentation/cubit/focus_cubit.dart';
import '../../features/focus/presentation/themes/theme_registry.dart';
import '../../features/habits/data/habit_repository.dart';
import '../../features/plan/data/daily_plan_repository.dart';
import '../../features/plan/presentation/cubit/daily_plan_cubit.dart';
import '../../features/progress/data/daily_stats_calculator.dart';
import '../../features/tasks/data/datasources/task_local_datasource.dart';
import '../../features/tasks/data/datasources/task_remote_datasource.dart';
import '../../features/tasks/data/repositories/task_repository_impl.dart';
import '../../features/tasks/domain/repositories/task_repository.dart';
import '../../features/tasks/presentation/cubit/sync_cubit.dart';
import '../../features/tasks/presentation/cubit/tasks_cubit.dart';
import '../../features/unlocks/data/unlocks_repository.dart';
import '../../features/unlocks/presentation/cubit/unlocks_cubit.dart';
import '../constants/api_constants.dart';
import '../database/local_database.dart';
import '../network/dio_client.dart';
import '../network/network_info.dart';
import '../network/token_storage.dart';
import '../routing/app_router.dart';
import '../services/auth_deep_link_service.dart';
import '../services/backup_coordinator.dart';
import '../services/backup_service.dart';
import '../services/home_widget_service.dart';
import '../services/notification_service.dart';
import '../sound/keystone_sound_service.dart';
import '../sync/companion_table_sync_service.dart';
import '../sync/sync_service.dart';
import '../sync/synced_row_engine.dart';
import '../theme/theme_cubit.dart';
import '../time/clock.dart';

/// Global [GetIt] service locator instance.
final sl = GetIt.instance;

/// Registers all core, auth, task, and sync dependencies.
Future<void> initDependencies() async {
  // The mock store path is resolved lazily by MockRemoteInterceptor on
  // first use, so startup does not block on a platform-path lookup.
  Future<String?> mockStorePath() async {
    if (kIsWeb) return null;
    try {
      final dbPath = await databaseFactory.getDatabasesPath();
      return p.join(dbPath, 'mock_remote_store.json');
    } catch (_) {
      return null;
    }
  }

  sl.registerLazySingleton<FlutterSecureStorage>(
    () => const FlutterSecureStorage(),
  );
  sl.registerLazySingleton<Clock>(() => const SystemClock());
  sl.registerLazySingleton<LocalDatabase>(() => LocalDatabase());
  sl.registerLazySingleton<SyncedRowEngine>(
    () => SyncedRowEngine(sl<LocalDatabase>()),
  );
  sl.registerLazySingleton<ThemeRegistry>(() => ThemeRegistry.instance);
  sl.registerLazySingleton<FocusRepository>(
    () => FocusRepositoryImpl(
      database: sl<LocalDatabase>(),
      syncEngine: sl<SyncedRowEngine>(),
      clock: sl<Clock>(),
    ),
  );
  sl.registerLazySingleton<FocusCubit>(
    () => FocusCubit(repository: sl<FocusRepository>(), clock: sl<Clock>()),
  );
  sl.registerLazySingleton<DailyPlanRepository>(
    () => DailyPlanRepository(
      localDatabase: sl<LocalDatabase>(),
      syncedRowEngine: sl<SyncedRowEngine>(),
      clock: sl<Clock>(),
    ),
  );
  sl.registerLazySingleton<DailyPlanCubit>(
    () => DailyPlanCubit(
      repository: sl<DailyPlanRepository>(),
      clock: sl<Clock>(),
    ),
  );
  sl.registerLazySingleton<DailyStatsCalculator>(
    () => DailyStatsCalculator(
      database: sl<LocalDatabase>(),
      clock: sl<Clock>(),
    ),
  );
  sl.registerLazySingleton<UnlocksRepository>(
    () => UnlocksRepository(
      database: sl<LocalDatabase>(),
      syncEngine: sl<SyncedRowEngine>(),
      clock: sl<Clock>(),
    ),
  );
  sl.registerLazySingleton<HabitRepository>(
    () => HabitRepository(
      database: sl<LocalDatabase>(),
      syncEngine: sl<SyncedRowEngine>(),
      clock: sl<Clock>(),
    ),
  );
  sl.registerLazySingleton<UnlocksCubit>(
    () => UnlocksCubit(
      unlocksRepository: sl<UnlocksRepository>(),
      statsCalculator: sl<DailyStatsCalculator>(),
      clock: sl<Clock>(),
    ),
  );
  sl.registerLazySingleton<NetworkInfo>(() => ConnectivityNetworkInfo());
  sl.registerLazySingleton<NotificationService>(
    () => NotificationService(localDatabase: sl<LocalDatabase>()),
  );
  sl.registerLazySingleton<KeystoneSoundService>(
    () => KeystoneSoundService(localDatabase: sl<LocalDatabase>()),
  );
  sl.registerLazySingleton<HomeWidgetService>(
    () => HomeWidgetService(localDatabase: sl<LocalDatabase>()),
  );
  sl.registerLazySingleton<BackupService>(() => const BackupService());
  sl.registerLazySingleton<BackupCoordinator>(
    () => BackupCoordinator(
      localDatabase: sl<LocalDatabase>(),
      upsertRows: (txn, tableName, primaryKey, versionColumn, rows) {
        final table = SyncedTable.byName(tableName);
        if (table == null) return Future<int>.value(0);
        return sl<SyncedRowEngine>().upsertBatchInTransaction(
          txn,
          table,
          rows,
        );
      },
    ),
  );
  sl.registerFactory<ThemeCubit>(
    () => ThemeCubit(localDatabase: sl<LocalDatabase>()),
  );

  // Auth data source & TokenStorage abstraction
  sl.registerLazySingleton<AuthLocalDataSource>(
    () => AuthLocalDataSource(secureStorage: sl<FlutterSecureStorage>()),
  );
  sl.registerLazySingleton<TokenStorage>(() => sl<AuthLocalDataSource>());

  // Network client & Dio instance
  sl.registerLazySingleton<DioClient>(
    () => DioClient(
      tokenStorage: sl<TokenStorage>(),
      mockStoragePathProvider: mockStorePath,
      onSessionExpired: () {
        if (sl.isRegistered<AuthCubit>()) {
          sl<AuthCubit>().handleSessionExpired();
        }
      },
    ),
  );
  sl.registerLazySingleton<Dio>(() => sl<DioClient>().dio);

  // Auth repository, cubit, and router
  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(
      dio: sl<Dio>(),
      localDataSource: sl<AuthLocalDataSource>(),
      onUserChanged: (email) async {
        sl<DioClient>().mockRemoteInterceptor?.setActiveUser(email);
        await sl<LocalDatabase>().switchUser(email);
      },
      onPushBeforeLogout: () async {
        final taskRes = await sl<SyncService>().pushAllAndCountRemaining();
        final compRes = await sl<CompanionTableSyncService>()
            .pushAllAndCountRemaining();
        final byKind = <String, int>{
          if (taskRes.remainingTasks > 0) 'tasks': taskRes.remainingTasks,
          ...compRes.remainingByKind,
        };
        return SignOutSyncReport(
          unsyncedByKind: byKind,
          pushError: taskRes.error ?? compRes.error,
        );
      },
      onBeforeLogout: () async {
        await sl<SyncService>().cancelAndReset();
        await sl<CompanionTableSyncService>().cancelAndReset();
        await sl<NotificationService>().cancelAll();
        await sl<HomeWidgetService>().clearWidget();
      },
      onDeleteLocalData: () async {
        await sl<LocalDatabase>().clearCurrentUserData();
      },
    ),
  );
  sl.registerLazySingleton<AuthCubit>(
    () => AuthCubit(authRepository: sl<AuthRepository>()),
  );
  sl.registerLazySingleton<AppRouter>(
    () => AppRouter(authCubit: sl<AuthCubit>()),
  );
  sl.registerLazySingleton<AuthDeepLinkService>(
    () => AuthDeepLinkService(authCubit: sl<AuthCubit>()),
  );

  // Tasks data sources & repository
  sl.registerLazySingleton<TaskLocalDataSource>(
    () => TaskLocalDataSourceImpl(sl<LocalDatabase>()),
  );
  sl.registerLazySingleton<TaskRemoteDataSource>(
    () => TaskRemoteDataSourceImpl(
      sl<Dio>(),
      getUserId: () => sl<AuthLocalDataSource>().getUserId(),
    ),
  );
  sl.registerLazySingleton<TaskRepository>(
    () => TaskRepositoryImpl(localDataSource: sl<TaskLocalDataSource>()),
  );

  // Synchronization engine
  sl.registerLazySingleton<CompanionTableSyncService>(
    () => CompanionTableSyncService(
      dio: sl<Dio>(),
      localDatabase: sl<LocalDatabase>(),
      syncEngine: sl<SyncedRowEngine>(),
      getUserId: () => sl<AuthLocalDataSource>().getUserId(),
      isCodeforcesEnabled: () async {
        final val = await sl<LocalDatabase>().getSetting(
          'module.codeforces.enabled',
        );
        return val == 'true';
      },
    ),
  );
  sl.registerLazySingleton<SyncService>(
    () => SyncService(
      localDataSource: sl<TaskLocalDataSource>(),
      remoteDataSource: sl<TaskRemoteDataSource>(),
      networkInfo: sl<NetworkInfo>(),
      canSync: () async {
        if (!ApiConstants.useSupabase && !ApiConstants.useMockRemote) {
          return false;
        }
        final t = await sl<TokenStorage>().getAccessToken();
        return t != null && t.isNotEmpty;
      },
    ),
  );

  // Guard daily_stats rebuilds whenever a sync pull failed/aborted early
  // (protects both SyncService and UnlocksCubit._reload()).
  sl<DailyStatsCalculator>().setPullIncompleteGuard(
    () =>
        sl<SyncService>().lastPullIncomplete ||
        sl<CompanionTableSyncService>().lastPullIncomplete,
  );

  // Task & Sync Cubits
  sl.registerFactory<TasksCubit>(
    () => TasksCubit(
      taskRepository: sl<TaskRepository>(),
      syncService: sl<SyncService>(),
      notificationService: sl<NotificationService>(),
      homeWidgetService: sl<HomeWidgetService>(),
      localDatabase: sl<LocalDatabase>(),
    ),
  );
  sl.registerFactory<SyncCubit>(
    () => SyncCubit(
      syncService: sl<SyncService>(),
      companionSyncService: sl<CompanionTableSyncService>(),
      networkInfo: sl<NetworkInfo>(),
      checkAuthenticated: () async {
        final t = await sl<TokenStorage>().getAccessToken();
        return t != null && t.isNotEmpty;
      },
    ),
  );
}
