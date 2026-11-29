
import { findAssetsByUserId } from '../repositories/assets.repository.js';

/**
 * GET /api/assets
 * Return assets belonging to the authenticated user.
 */
export async function getAssets(req, res) {
  try {
    const userId = req.auth?.userId;

    if (!userId) {
      return res.status(401).json({
        status: 'error',
        message: 'Bạn chưa đăng nhập.',
      });
    }

    const assets = await findAssetsByUserId(userId);

    return res.status(200).json({
      status: 'success',
      message: 'Lấy danh sách tài sản thành công.',
      data: {
        assets,
        count: assets.length,
      },
    });
  } catch (error) {
    console.error('Get assets error:', error);

    return res.status(500).json({
      status: 'error',
      message: 'Không thể lấy danh sách tài sản.',
    });
  }
}
