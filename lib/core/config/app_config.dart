import 'package:flutter/foundation.dart';

/// Public build configuration. Never put database credentials or secrets here.
final class AppConfig {
  const AppConfig({
    required this.environment,
    required this.useDemoData,
    this.apiBaseUrl,
  });

  factory AppConfig.fromEnvironment() {
    const apiBaseUrl = String.fromEnvironment(
      'ASSETONE_API_BASE_URL',
      defaultValue: String.fromEnvironment('API_BASE_URL'),
    );
    const environment = String.fromEnvironment(
      'APP_ENV',
      defaultValue: 'development',
    );
    return const AppConfig(
      environment: kReleaseMode ? 'production' : environment,
      useDemoData:
          !kReleaseMode &&
          environment != 'production' &&
          bool.fromEnvironment('USE_DEMO_DATA', defaultValue: true),
      apiBaseUrl: apiBaseUrl == '' ? null : apiBaseUrl,
    );
  }

  final String environment;
  final bool useDemoData;
  final String? apiBaseUrl;

  bool get isProduction => environment == 'production';
}
