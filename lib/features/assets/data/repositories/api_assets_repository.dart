import '../../../../core/error/app_failure.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/result/result.dart';
import '../../domain/entities/asset_summary.dart';
import '../../domain/repositories/assets_repository.dart';
import '../models/asset_summary_model.dart';

final class ApiAssetsRepository implements AssetsRepository {
  const ApiAssetsRepository(this._api);

  final ApiClient _api;

  @override
  Future<Result<List<AssetSummary>>> getAssets() async {
    try {
      final response = await _api.get('/api/assets', authenticated: true);

      final data = response['data'];

      if (data is! Map) {
        throw const FormatException('Backend thiếu đối tượng data.');
      }

      final rawAssets = data['assets'];

      if (rawAssets is! List) {
        throw const FormatException('Backend thiếu danh sách data.assets.');
      }

      final assets = <AssetSummary>[];

      for (final item in rawAssets) {
        if (item is! Map) {
          throw const FormatException('Một bản ghi tài sản không hợp lệ.');
        }

        final json = Map<String, Object?>.from(item);

        assets.add(AssetSummaryModel.fromJson(json).toEntity());
      }

      return Success(List.unmodifiable(assets));
    } on ApiException catch (error) {
      return Failure(
        AppFailure(
          error.message,
          code: error.statusCode == 401 ? 'unauthorized' : 'api_assets',
        ),
      );
    } on FormatException catch (error) {
      return Failure(
        AppFailure(
          'Dữ liệu tài sản không hợp lệ: ${error.message}',
          code: 'invalid_assets_response',
        ),
      );
    } on Exception catch (error) {
      return Failure(
        AppFailure(
          'Không thể tải tài sản từ máy chủ: $error',
          code: 'api_assets_error',
        ),
      );
    }
  }
}
