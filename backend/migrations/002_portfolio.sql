-- Run in the existing AssetOne database. Safe to rerun.
IF OBJECT_ID(N'assetone.app_user', N'U') IS NULL
  THROW 51000, 'Missing assetone.app_user. Apply the base schema first.', 1;
IF COL_LENGTH('assetone.app_user','full_name') IS NOT NULL AND EXISTS (
  SELECT 1 FROM sys.columns WHERE object_id=OBJECT_ID('assetone.app_user')
  AND name='full_name' AND system_type_id=167 AND max_length BETWEEN 1 AND 200)
  ALTER TABLE assetone.app_user ALTER COLUMN full_name nvarchar(200) NOT NULL;
IF OBJECT_ID('assetone.portfolio_backup','U') IS NULL
BEGIN
 CREATE TABLE assetone.portfolio_backup (
   user_id uniqueidentifier NOT NULL PRIMARY KEY REFERENCES assetone.app_user(user_id),
   revision int NOT NULL CHECK (revision>0),
   payload nvarchar(max) NOT NULL,
   saved_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
 );
END;
IF OBJECT_ID('assetone.password_challenge','U') IS NULL
BEGIN
 CREATE TABLE assetone.password_challenge (
   user_id uniqueidentifier NOT NULL PRIMARY KEY REFERENCES assetone.app_user(user_id),
   challenge_id uniqueidentifier NOT NULL UNIQUE,
   otp_hash char(64) NULL,
   ticket_hash char(64) NULL,
   attempts tinyint NOT NULL DEFAULT 0,
   sent_at datetime2(3) NOT NULL,
   expires_at datetime2(3) NOT NULL
 );
END;
