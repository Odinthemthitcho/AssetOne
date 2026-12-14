import '../../core/config/app_config.dart';
import '../../core/storage/local_storage.dart';
import '../../core/storage/secure_token_storage.dart';
import '../../core/network/api_client.dart';
import '../../core/network/http_api_client.dart';

import '../../features/auth/data/api_auth.dart';
import 'package:flutter/foundation.dart';
import '../../features/assets/data/repositories/api_assets_repository.dart';
import '../../features/assets/domain/repositories/assets_repository.dart';
import '../../features/assets/domain/usecases/get_assets.dart';
import '../../features/assets/presentation/controllers/assets_controller.dart';
import '../../features/portfolio/data/portfolio_store.dart';

/// Composition root: choose implementations outside widgets and domain.
final class AppDependencies {
  AppDependencies(this.config, {LocalStorage? storage})
    : storage = storage ?? createLocalStorage();

  final AppConfig config;
  final LocalStorage storage;

  // Secure storage for JWT.
  late final SecureTokenStorage tokenStorage = SecureTokenStorage();

  // Authentication through Node.js Backend.
  late final ApiAuth auth = ApiAuth(
    apiClient: apiClient,
    tokenStorage: tokenStorage,
    profileStorage: storage,
  );

  // Portfolio - existing implementation.
  late final PortfolioStore portfolio = PortfolioStore(storage);

  // HTTP API - shared Backend connection.
  late final HttpApiClient _httpApiClient = HttpApiClient(
    baseUrl: config.apiBaseUrl ?? (config.isProduction ? '' : null),
    requireHttps: config.isProduction,
    currentAccessToken: () => auth.currentAccessToken,
    accessTokenProvider: () async {
      final wasSignedIn = auth.hasSession;
      final accessToken = await auth.getAccessToken();
      if (wasSignedIn && !auth.hasSession) sessionExpired.value++;
      return accessToken;
    },
    onUnauthorized: (token) async {
      if (await auth.invalidate(token)) sessionExpired.value++;
    },
  );

  ApiClient get apiClient => _httpApiClient;

  // Check Node.js Backend.
  Future<Map<String, Object?>> checkBackend() {
    return apiClient.get('/api/health', authenticated: false);
  }

  // Check SQL Server through Node.js Backend.
  Future<Map<String, Object?>> checkDatabase() {
    return apiClient.get('/api/readiness', authenticated: false);
  }

  final sessionExpired = ValueNotifier<int>(0);
  late final AssetsRepository assetsRepository = ApiAssetsRepository(apiClient);

  AssetsController createAssetsController() =>
      AssetsController(GetAssets(assetsRepository));

  void dispose() {
    _httpApiClient.close();
    sessionExpired.dispose();
    portfolio.dispose();
  }
}
