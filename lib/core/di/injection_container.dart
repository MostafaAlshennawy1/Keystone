import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';

import '../../features/auth/data/datasources/auth_local_datasource.dart';
import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/tasks/data/datasources/task_local_datasource.dart';
import '../../features/tasks/data/datasources/task_remote_datasource.dart';
import '../../features/tasks/data/repositories/task_repository_impl.dart';
import '../../features/tasks/domain/repositories/task_repository.dart';
import '../../features/tasks/presentation/cubit/sync_cubit.dart';
import '../../features/tasks/presentation/cubit/tasks_cubit.dart';
import '../database/local_database.dart';
import '../network/dio_client.dart';
import '../network/network_info.dart';
import '../network/token_storage.dart';
import '../routing/app_router.dart';
import '../sync/sync_service.dart';

/// Global [GetIt] service locator instance.
final sl = GetIt.instance;

/// Registers all core, auth, task, and sync dependencies.
Future<void> initDependencies() async {
  // Core storage, database, and connectivity
  sl.registerLazySingleton<FlutterSecureStorage>(
    () => const FlutterSecureStorage(),
  );
  sl.registerLazySingleton<LocalDatabase>(() => LocalDatabase());
  sl.registerLazySingleton<NetworkInfo>(() => ConnectivityNetworkInfo());

  // Auth data source & TokenStorage abstraction
  sl.registerLazySingleton<AuthLocalDataSource>(
    () => AuthLocalDataSource(secureStorage: sl<FlutterSecureStorage>()),
  );
  sl.registerLazySingleton<TokenStorage>(() => sl<AuthLocalDataSource>());

  // Network client & Dio instance
  sl.registerLazySingleton<DioClient>(
    () => DioClient(
      tokenStorage: sl<TokenStorage>(),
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
    ),
  );
  sl.registerLazySingleton<AuthCubit>(
    () => AuthCubit(authRepository: sl<AuthRepository>()),
  );
  sl.registerLazySingleton<AppRouter>(
    () => AppRouter(authCubit: sl<AuthCubit>()),
  );

  // Tasks data sources & repository
  sl.registerLazySingleton<TaskLocalDataSource>(
    () => TaskLocalDataSourceImpl(sl<LocalDatabase>()),
  );
  sl.registerLazySingleton<TaskRemoteDataSource>(
    () => TaskRemoteDataSourceImpl(sl<Dio>()),
  );
  sl.registerLazySingleton<TaskRepository>(
    () => TaskRepositoryImpl(localDataSource: sl<TaskLocalDataSource>()),
  );

  // Synchronization engine
  sl.registerLazySingleton<SyncService>(
    () => SyncService(
      localDataSource: sl<TaskLocalDataSource>(),
      remoteDataSource: sl<TaskRemoteDataSource>(),
      networkInfo: sl<NetworkInfo>(),
    ),
  );

  // Task & Sync Cubits
  sl.registerFactory<TasksCubit>(
    () => TasksCubit(
      taskRepository: sl<TaskRepository>(),
      syncService: sl<SyncService>(),
    ),
  );
  sl.registerFactory<SyncCubit>(
    () => SyncCubit(
      syncService: sl<SyncService>(),
      networkInfo: sl<NetworkInfo>(),
    ),
  );
}
