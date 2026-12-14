SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @first uniqueidentifier = NEWID(), @second uniqueidentifier = NEWID();
DECLARE @group1 uniqueidentifier = NEWID(), @group2 uniqueidentifier = NEWID();
DECLARE @asset1 uniqueidentifier = NEWID(), @asset2 uniqueidentifier = NEWID();
DECLARE @transaction uniqueidentifier = NEWID();
DECLARE @kind varchar(40) = (SELECT TOP 1 asset_type_code FROM assetone.asset_type);

INSERT assetone.app_user (user_id, email, full_name, password_hash)
  VALUES (@first, 'first@example.invalid', N'Test One', 'test-only-one'),
         (@second, 'second@example.invalid', N'Test Two', 'test-only-two');
INSERT assetone.ownership_category (ownership_category_id, user_id, category_name, reporting_currency_code)
  VALUES (@group1, @first, 'Ledger One', 'VND'), (@group2, @second, 'Ledger Two', 'VND');
INSERT assetone.asset (asset_id, ownership_category_id, asset_type_code, asset_name, currency_code)
  VALUES (@asset1, @group1, @kind, 'Asset One', 'VND'), (@asset2, @group2, @kind, 'Asset Two', 'VND');
INSERT assetone.financial_transaction (transaction_id, ownership_category_id, asset_id, transaction_type, occurred_at)
  VALUES (@transaction, @group1, @asset1, 'other', SYSDATETIMEOFFSET());
INSERT assetone.attachment (ownership_category_id, transaction_id, file_name, storage_key, media_type, size_bytes)
  VALUES (@group1, @transaction, 'fixture', 'fixture-key', 'text/plain', 1);
INSERT assetone.login_session (user_id, refresh_token_hash, expires_at)
  VALUES (@first, 'fixture-one', DATEADD(day, 1, SYSDATETIMEOFFSET())),
         (@second, 'fixture-two', DATEADD(day, 1, SYSDATETIMEOFFSET()));
INSERT assetone.portfolio_backup (user_id, revision, payload)
  VALUES (@first, 1, 'fixture-one'), (@second, 1, 'fixture-two');
INSERT assetone.bank_connection (user_id) VALUES (@first), (@second);
INSERT assetone.verification_record (user_id, fingerprint, result)
  VALUES (@first, REPLICATE('a', 64), '{}'), (@second, REPLICATE('b', 64), '{}');

EXEC assetone.delete_account @first, 'wrong-fixture';
IF NOT EXISTS(SELECT 1 FROM assetone.asset WHERE asset_id = @asset1)
  THROW 51000, 'An incorrect credential changed owned data.', 1;

EXEC assetone.delete_account @first, 'test-only-one';
IF EXISTS(SELECT 1 FROM assetone.app_user WHERE user_id = @first)
   OR EXISTS(SELECT 1 FROM assetone.asset WHERE asset_id = @asset1)
   OR EXISTS(SELECT 1 FROM assetone.portfolio_backup WHERE user_id = @first)
   OR EXISTS(SELECT 1 FROM assetone.login_session WHERE user_id = @first)
   OR EXISTS(SELECT 1 FROM assetone.attachment WHERE transaction_id = @transaction)
  THROW 51000, 'An owned record survived deletion.', 1;
IF NOT EXISTS(SELECT 1 FROM assetone.app_user WHERE user_id = @second)
   OR NOT EXISTS(SELECT 1 FROM assetone.asset WHERE asset_id = @asset2)
   OR NOT EXISTS(SELECT 1 FROM assetone.portfolio_backup WHERE user_id = @second)
   OR NOT EXISTS(SELECT 1 FROM assetone.login_session WHERE user_id = @second)
  THROW 51000, 'A different account was affected.', 1;
PRINT 'SQL Server: credentials, related records and account isolation verified.';
