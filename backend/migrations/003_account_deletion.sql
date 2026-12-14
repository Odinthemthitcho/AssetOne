CREATE OR ALTER PROCEDURE assetone.delete_account
  @userId uniqueidentifier,
  @passwordHash nvarchar(max)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;

  BEGIN TRY
    BEGIN TRANSACTION;

    IF NOT EXISTS (
      SELECT 1 FROM assetone.app_user WITH (XLOCK, HOLDLOCK)
      WHERE user_id = @userId AND status = 'active' AND password_hash = @passwordHash
    )
    BEGIN
      ROLLBACK TRANSACTION;
      SELECT CAST(0 AS bit) AS deleted;
      RETURN;
    END;

    DECLARE @categories TABLE (id uniqueidentifier PRIMARY KEY);
    INSERT @categories SELECT ownership_category_id
      FROM assetone.ownership_category WHERE user_id = @userId;
    DECLARE @assets TABLE (id uniqueidentifier PRIMARY KEY);
    INSERT @assets SELECT asset_id FROM assetone.asset
      WHERE ownership_category_id IN (SELECT id FROM @categories);
    DECLARE @debts TABLE (id uniqueidentifier PRIMARY KEY);
    INSERT @debts SELECT debt_id FROM assetone.debt
      WHERE ownership_category_id IN (SELECT id FROM @categories);
    DECLARE @policies TABLE (id uniqueidentifier PRIMARY KEY);
    INSERT @policies SELECT policy_id FROM assetone.insurance_policy
      WHERE asset_id IN (SELECT id FROM @assets);

    DELETE FROM assetone.login_session WHERE user_id = @userId;
    DELETE FROM assetone.login_identity WHERE user_id = @userId;
    DELETE FROM assetone.password_challenge WHERE user_id = @userId;
    DELETE FROM assetone.password_reset_request WHERE user_id = @userId;
    DELETE FROM assetone.portfolio_backup WHERE user_id = @userId;
    DELETE FROM assetone.bank_connection WHERE user_id = @userId;
    DELETE FROM assetone.verification_record WHERE user_id = @userId;
    DELETE FROM assetone.verification_evidence WHERE user_id = @userId;

    DELETE FROM assetone.reminder WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.attachment WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.collateral_asset WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.debt_payment_allocation WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.cash_movement WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.asset_movement WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.blockchain_transaction WHERE transaction_id IN (
      SELECT transaction_id FROM assetone.financial_transaction
      WHERE ownership_category_id IN (SELECT id FROM @categories)
    );
    DELETE FROM assetone.financial_transaction WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.investment_order WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.asset_valuation WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.debt_installment WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.credit_card_terms WHERE debt_id IN (SELECT id FROM @debts);
    DELETE FROM assetone.debt_terms WHERE debt_id IN (SELECT id FROM @debts);

    DELETE FROM assetone.insurance_benefit WHERE policy_id IN (SELECT id FROM @policies);
    DELETE FROM assetone.beneficiary WHERE policy_id IN (SELECT id FROM @policies);
    DELETE FROM assetone.insured_person WHERE policy_id IN (SELECT id FROM @policies);
    DELETE FROM assetone.insurance_policy WHERE policy_id IN (SELECT id FROM @policies);
    DELETE FROM assetone.retirement_plan WHERE asset_id IN (SELECT id FROM @assets);
    DELETE FROM assetone.lease_agreement WHERE asset_id IN (SELECT id FROM @assets);
    DELETE FROM assetone.vehicle_cost_estimate WHERE asset_id IN (SELECT id FROM @assets);
    DELETE FROM assetone.vehicle_profile WHERE asset_id IN (SELECT id FROM @assets);
    DELETE FROM assetone.real_estate_profile WHERE asset_id IN (SELECT id FROM @assets);
    DELETE FROM assetone.other_asset_profile WHERE asset_id IN (SELECT id FROM @assets);
    DELETE FROM assetone.deposit_terms WHERE asset_id IN (SELECT id FROM @assets);
    DELETE FROM assetone.recurring_plan WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.debt WHERE debt_id IN (SELECT id FROM @debts);
    DELETE FROM assetone.asset WHERE asset_id IN (SELECT id FROM @assets);
    DELETE FROM assetone.financial_account WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.ownership_category WHERE ownership_category_id IN (SELECT id FROM @categories);
    DELETE FROM assetone.app_user WHERE user_id = @userId;

    COMMIT TRANSACTION;
    SELECT CAST(1 AS bit) AS deleted;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH;
END;
