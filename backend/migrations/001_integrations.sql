-- Run in existing AssetOne database, after original schema creation.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;

IF OBJECT_ID('assetone.verification_record','U') IS NULL
BEGIN
 CREATE TABLE assetone.verification_record (
  user_id uniqueidentifier NOT NULL,
  fingerprint char(64) NOT NULL,
  result nvarchar(max) NOT NULL,
  checked_at datetime2 NOT NULL DEFAULT SYSUTCDATETIME(),
  CONSTRAINT PK_verification_record PRIMARY KEY(user_id,fingerprint),
  CONSTRAINT FK_verification_user FOREIGN KEY(user_id) REFERENCES assetone.app_user(user_id),
  CONSTRAINT CK_verification_json CHECK(ISJSON(result)=1)
 );
END;
IF OBJECT_ID('assetone.bank_connection','U') IS NULL
BEGIN
 CREATE TABLE assetone.bank_connection (
  user_id uniqueidentifier NOT NULL PRIMARY KEY REFERENCES assetone.app_user(user_id),
  state_hash char(64) NULL,
  state_expires datetime2 NULL,
  encrypted_token nvarchar(max) NULL,
  token_expires datetime2 NULL
 );
 CREATE UNIQUE INDEX UX_bank_state ON assetone.bank_connection(state_hash) WHERE state_hash IS NOT NULL;
END;
IF OBJECT_ID('assetone.verification_evidence','U') IS NULL
BEGIN
 CREATE TABLE assetone.verification_evidence (
  user_id uniqueidentifier NOT NULL REFERENCES assetone.app_user(user_id),
  fingerprint char(64) NOT NULL,
  digest char(64) NOT NULL,
  submitted_at datetime2 NOT NULL DEFAULT SYSUTCDATETIME(),
  CONSTRAINT PK_verification_evidence PRIMARY KEY(user_id,fingerprint,digest)
 );
END;
