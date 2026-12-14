
import { getPool, sql } from '../config/database.js';

/**
 * Get all assets belonging to the authenticated user.
 * Only assets under the user's ownership categories are returned.
 */
export async function findAssetsByUserId(userId) {
  const pool = await getPool();

  const result = await pool.request()
    .input('userId', sql.UniqueIdentifier, userId)
    .query(`
      SELECT
        a.asset_id AS assetId,
        a.ownership_category_id AS ownershipCategoryId,
        oc.category_name AS categoryName,

        a.asset_name AS assetName,
        a.asset_type_code AS assetTypeCode,
        at.asset_type_name AS assetTypeName,
        at.asset_group_name AS assetGroupName,

        a.currency_code AS currencyCode,
        a.quantity_unit AS quantityUnit,
        a.acquired_on AS acquiredOn,
        a.status,
        a.notes,

        latest.currentValue,
        latest.valuationCurrencyCode,
        latest.valuedAt,
        latest.valuationBasis,

        a.created_at AS createdAt,
        a.updated_at AS updatedAt

      FROM assetone.asset a

      INNER JOIN assetone.ownership_category oc
        ON oc.ownership_category_id = a.ownership_category_id

      LEFT JOIN assetone.asset_type at
        ON at.asset_type_code = a.asset_type_code

      OUTER APPLY (
        SELECT TOP (1)
          CONVERT(varchar(50), av.value_amount) AS currentValue,
          av.currency_code AS valuationCurrencyCode,
          av.valued_at AS valuedAt,
          av.valuation_basis AS valuationBasis

        FROM assetone.asset_valuation av

        WHERE av.asset_id = a.asset_id
          AND av.ownership_category_id =
              a.ownership_category_id

        ORDER BY
          av.valued_at DESC,
          av.created_at DESC
      ) latest

      WHERE oc.user_id = @userId AND a.status='active'

      ORDER BY a.created_at DESC;
    `);

  return result.recordset ?? [];
}
