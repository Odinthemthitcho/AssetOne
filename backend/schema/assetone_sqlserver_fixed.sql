/* ASSETONE - SQL Server schema conversion
   Converted from assetone_postgresql.sql for Microsoft SQL Server 2019+.
   Run this complete script in SSMS. It creates/selects the AssetOne database.
   This script creates the 40 core tables and indexes, plus expanded reference data for the Flutter categories.

   Important conversion notes:
   - PostgreSQL PL/pgSQL ownership-validation triggers and updated_at triggers
     are NOT carried over as-is; implement equivalent checks in SQL Server triggers
     or in the backend before production use.
   - PostgreSQL partial indexes are converted to SQL Server filtered indexes.
   - JSONB is stored as NVARCHAR(MAX) with ISJSON validation.
   - UUID becomes UNIQUEIDENTIFIER; timestamptz becomes DATETIMEOFFSET(7).
   - ON DELETE RESTRICT becomes SQL Server's default NO ACTION behavior.
*/
IF DB_ID(N'AssetOne') IS NULL
    CREATE DATABASE [AssetOne];
GO
USE [AssetOne];
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF SCHEMA_ID(N'assetone') IS NULL EXEC(N'CREATE SCHEMA assetone');
GO

IF OBJECT_ID(N'assetone.app_user', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.app_user (
    user_id                 uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    email                   varchar(320) NOT NULL,
    full_name               nvarchar(200) NOT NULL,
    password_hash           nvarchar(max),
    email_verified_at       datetimeoffset(7),
    time_zone               varchar(64) NOT NULL DEFAULT 'Asia/Ho_Chi_Minh',
    default_currency_code   varchar(16),
    hide_balances           bit NOT NULL DEFAULT 0,
    status                  varchar(20) NOT NULL DEFAULT 'active'
                            CHECK (status IN ('active', 'pending', 'locked', 'closed')),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ux_app_user_email_lower' AND object_id = OBJECT_ID(N'assetone.app_user'))
    CREATE UNIQUE INDEX [ux_app_user_email_lower] ON assetone.app_user (email) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_app_user_status' AND object_id = OBJECT_ID(N'assetone.app_user'))
    CREATE INDEX [ix_app_user_status] ON assetone.app_user (status) 
GO

IF OBJECT_ID(N'assetone.currency', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.currency (
    currency_code           varchar(16) PRIMARY KEY,
    currency_name           varchar(100) NOT NULL,
    decimal_places          smallint NOT NULL CHECK (decimal_places BETWEEN 0 AND 18),
    currency_kind           varchar(20) NOT NULL DEFAULT 'fiat'
                            CHECK (currency_kind IN ('fiat', 'token', 'commodity', 'other')),
    is_active               bit NOT NULL DEFAULT 1,
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF OBJECT_ID(N'assetone.ownership_category', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.ownership_category (
    ownership_category_id   uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    user_id                 uniqueidentifier NOT NULL REFERENCES assetone.app_user(user_id),
    category_name           varchar(160) NOT NULL,
    reporting_currency_code varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    UNIQUE (user_id, category_name),
    UNIQUE (ownership_category_id, user_id)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_ownership_category_user' AND object_id = OBJECT_ID(N'assetone.ownership_category'))
    CREATE INDEX [ix_ownership_category_user] ON assetone.ownership_category (user_id) 
GO

IF OBJECT_ID(N'assetone.asset_type', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.asset_type (
    asset_type_code         varchar(40) PRIMARY KEY,
    asset_type_name         varchar(120) NOT NULL,
    asset_group_name        varchar(120) NOT NULL,
    valuation_method        varchar(40) NOT NULL DEFAULT 'market'
                            CHECK (valuation_method IN
                              ('market', 'cost', 'appraisal', 'manual', 'deposit_balance', 'custom')),
    is_active               bit NOT NULL DEFAULT 1,
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF OBJECT_ID(N'assetone.login_identity', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.login_identity (
    login_identity_id       uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    user_id                 uniqueidentifier NOT NULL REFERENCES assetone.app_user(user_id),
    provider                varchar(80) NOT NULL,
    external_subject        varchar(255) NOT NULL,
    linked_at               datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    UNIQUE (provider, external_subject),
    UNIQUE (user_id, provider)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_login_identity_user' AND object_id = OBJECT_ID(N'assetone.login_identity'))
    CREATE INDEX [ix_login_identity_user] ON assetone.login_identity (user_id) 
GO

IF OBJECT_ID(N'assetone.login_session', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.login_session (
    session_id              uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    user_id                 uniqueidentifier NOT NULL REFERENCES assetone.app_user(user_id),
    refresh_token_hash      nvarchar(255) NOT NULL UNIQUE,
    remember_me             bit NOT NULL DEFAULT 0,
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    expires_at              datetimeoffset(7) NOT NULL,
    revoked_at              datetimeoffset(7),
    last_seen_at            datetimeoffset(7),
    CHECK (expires_at > created_at),
    CHECK (revoked_at IS NULL OR revoked_at >= created_at)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_login_session_user_active' AND object_id = OBJECT_ID(N'assetone.login_session'))
    CREATE INDEX [ix_login_session_user_active] ON assetone.login_session (user_id, expires_at) WHERE revoked_at IS NULL
GO

IF OBJECT_ID(N'assetone.password_reset_request', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.password_reset_request (
    reset_request_id        uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    user_id                 uniqueidentifier NOT NULL REFERENCES assetone.app_user(user_id),
    confirmation_code_hash  nvarchar(max) NOT NULL,
    reset_token_hash        nvarchar(255) UNIQUE,
    failed_attempts         integer NOT NULL DEFAULT 0 CHECK (failed_attempts >= 0),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    expires_at              datetimeoffset(7) NOT NULL,
    confirmed_at            datetimeoffset(7),
    completed_at            datetimeoffset(7),
    CHECK (expires_at > created_at),
    CHECK (completed_at IS NULL OR confirmed_at IS NOT NULL)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_password_reset_user_recent' AND object_id = OBJECT_ID(N'assetone.password_reset_request'))
    CREATE INDEX [ix_password_reset_user_recent] ON assetone.password_reset_request (user_id, created_at DESC) 
GO

IF OBJECT_ID(N'assetone.financial_account', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.financial_account (
    account_id              uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    account_name            varchar(160) NOT NULL,
    account_type            varchar(40) NOT NULL,
    provider_name           varchar(160) NOT NULL,
    masked_account_number   varchar(100) NOT NULL,
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    is_primary              bit NOT NULL DEFAULT 0,
    is_active               bit NOT NULL DEFAULT 1,
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_financial_account_owner' AND object_id = OBJECT_ID(N'assetone.financial_account'))
    CREATE INDEX [ix_financial_account_owner] ON assetone.financial_account (ownership_category_id, is_active) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ux_financial_account_one_primary' AND object_id = OBJECT_ID(N'assetone.financial_account'))
    CREATE UNIQUE INDEX [ux_financial_account_one_primary] ON assetone.financial_account (ownership_category_id) WHERE is_primary = 1 AND is_active = 1
GO

IF OBJECT_ID(N'assetone.investment_instrument', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.investment_instrument (
    instrument_id           uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    asset_type_code         varchar(40) NOT NULL REFERENCES assetone.asset_type(asset_type_code),
    ticker_symbol           varchar(80) NOT NULL,
    instrument_name         varchar(200) NOT NULL,
    exchange_name           varchar(120) NOT NULL,
    issuer_name             varchar(200),
    quote_currency_code     varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    quote_unit              varchar(40) NOT NULL DEFAULT 'unit',
    supplemental_attributes nvarchar(max) NOT NULL DEFAULT N'{}'
                            CHECK (ISJSON(supplemental_attributes) = 1),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    UNIQUE (exchange_name, ticker_symbol)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_investment_instrument_type' AND object_id = OBJECT_ID(N'assetone.investment_instrument'))
    CREATE INDEX [ix_investment_instrument_type] ON assetone.investment_instrument (asset_type_code) 
GO

IF OBJECT_ID(N'assetone.asset', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.asset (
    asset_id                uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    asset_type_code         varchar(40) NOT NULL REFERENCES assetone.asset_type(asset_type_code),
    instrument_id           uniqueidentifier REFERENCES assetone.investment_instrument(instrument_id),
    account_id              uniqueidentifier REFERENCES assetone.financial_account(account_id),
    asset_name              varchar(200) NOT NULL,
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    acquired_on             date,
    quantity_unit           varchar(40) NOT NULL DEFAULT 'unit',
    status                  varchar(30) NOT NULL DEFAULT 'active'
                            CHECK (status IN ('active', 'inactive', 'sold', 'disposed', 'archived')),
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_owner_status' AND object_id = OBJECT_ID(N'assetone.asset'))
    CREATE INDEX [ix_asset_owner_status] ON assetone.asset (ownership_category_id, status) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_type' AND object_id = OBJECT_ID(N'assetone.asset'))
    CREATE INDEX [ix_asset_type] ON assetone.asset (asset_type_code) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_instrument' AND object_id = OBJECT_ID(N'assetone.asset'))
    CREATE INDEX [ix_asset_instrument] ON assetone.asset (instrument_id) WHERE instrument_id IS NOT NULL
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_account' AND object_id = OBJECT_ID(N'assetone.asset'))
    CREATE INDEX [ix_asset_account] ON assetone.asset (account_id) WHERE account_id IS NOT NULL
GO

IF OBJECT_ID(N'assetone.asset_report_tag', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.asset_report_tag (
    asset_id                uniqueidentifier NOT NULL REFERENCES assetone.asset(asset_id) ON DELETE CASCADE,
    tag                     varchar(80) NOT NULL CHECK (LEN(LTRIM(RTRIM(tag))) > 0),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    PRIMARY KEY (asset_id, tag)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_report_tag_lower' AND object_id = OBJECT_ID(N'assetone.asset_report_tag'))
    CREATE INDEX [ix_asset_report_tag_lower] ON assetone.asset_report_tag (tag) 
GO

IF OBJECT_ID(N'assetone.investment_order', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.investment_order (
    investment_order_id     uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    asset_id                uniqueidentifier NOT NULL REFERENCES assetone.asset(asset_id),
    account_id              uniqueidentifier REFERENCES assetone.financial_account(account_id),
    side                    varchar(8) NOT NULL CHECK (side IN ('buy', 'sell')),
    order_type              varchar(30) NOT NULL,
    quantity                numeric(28,10) NOT NULL CHECK (quantity > 0),
    limit_price             numeric(28,10) CHECK (limit_price IS NULL OR limit_price >= 0),
    reserved_amount         numeric(28,10) NOT NULL DEFAULT 0 CHECK (reserved_amount >= 0),
    status                  varchar(24) NOT NULL DEFAULT 'open'
                            CHECK (status IN ('open', 'partially_filled', 'filled', 'cancelled', 'rejected', 'expired')),
    placed_at               datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    external_reference      varchar(160),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_investment_order_owner_status' AND object_id = OBJECT_ID(N'assetone.investment_order'))
    CREATE INDEX [ix_investment_order_owner_status] ON assetone.investment_order (ownership_category_id, status, placed_at DESC) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_investment_order_asset' AND object_id = OBJECT_ID(N'assetone.investment_order'))
    CREATE INDEX [ix_investment_order_asset] ON assetone.investment_order (asset_id, placed_at DESC) 
GO

IF OBJECT_ID(N'assetone.debt', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.debt (
    debt_id                 uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    debt_name               varchar(180) NOT NULL,
    debt_type               varchar(40) NOT NULL,
    lender_name             varchar(200) NOT NULL,
    loan_contract_number    varchar(160),
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    original_principal      numeric(28,10) NOT NULL CHECK (original_principal >= 0),
    opening_balance         numeric(28,10) NOT NULL CHECK (opening_balance >= 0),
    opening_balance_date    date NOT NULL,
    loan_started_on         date NOT NULL,
    repayment_started_on    date,
    maturity_date           date,
    status                  varchar(24) NOT NULL DEFAULT 'active'
                            CHECK (status IN ('active', 'paid_off', 'delinquent', 'paused', 'closed')),
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    CHECK (maturity_date IS NULL OR maturity_date >= loan_started_on),
    CHECK (repayment_started_on IS NULL OR repayment_started_on >= loan_started_on)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_debt_owner_status' AND object_id = OBJECT_ID(N'assetone.debt'))
    CREATE INDEX [ix_debt_owner_status] ON assetone.debt (ownership_category_id, status) 
GO

IF OBJECT_ID(N'assetone.debt_terms', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.debt_terms (
    debt_id                 uniqueidentifier PRIMARY KEY REFERENCES assetone.debt(debt_id),
    interest_type           varchar(30) NOT NULL,
    annual_interest_rate    numeric(12,8) NOT NULL CHECK (annual_interest_rate >= 0),
    reference_rate_name     varchar(120),
    rate_margin             numeric(12,8) CHECK (rate_margin IS NULL OR rate_margin >= 0),
    rate_reset_interval     varchar(40),
    next_rate_reset_date    date,
    repayment_method        varchar(40) NOT NULL,
    repayment_frequency     varchar(30) NOT NULL,
    expected_payment       numeric(28,10) CHECK (expected_payment IS NULL OR expected_payment >= 0),
    day_count_convention    varchar(30),
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF OBJECT_ID(N'assetone.credit_card_terms', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.credit_card_terms (
    debt_id                 uniqueidentifier PRIMARY KEY REFERENCES assetone.debt(debt_id),
    credit_limit            numeric(28,10) NOT NULL CHECK (credit_limit >= 0),
    interest_free_days      smallint NOT NULL DEFAULT 0 CHECK (interest_free_days >= 0),
    statement_day           smallint NOT NULL CHECK (statement_day BETWEEN 1 AND 31),
    payment_day              smallint NOT NULL CHECK (payment_day BETWEEN 1 AND 31),
    minimum_payment_rate    numeric(8,6) CHECK (minimum_payment_rate IS NULL OR minimum_payment_rate BETWEEN 0 AND 1),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF OBJECT_ID(N'assetone.recurring_plan', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.recurring_plan (
    recurring_plan_id       uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    asset_id                uniqueidentifier REFERENCES assetone.asset(asset_id),
    account_id              uniqueidentifier REFERENCES assetone.financial_account(account_id),
    debt_id                 uniqueidentifier REFERENCES assetone.debt(debt_id),
    plan_type               varchar(40) NOT NULL,
    amount                  numeric(28,10) NOT NULL CHECK (amount >= 0),
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    recurrence_rule         varchar(80) NOT NULL,
    next_due_on             date NOT NULL,
    auto_debit              bit NOT NULL DEFAULT 0,
    is_active               bit NOT NULL DEFAULT 1,
    ends_on                 date,
    payment_method          varchar(80),
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    CHECK (ends_on IS NULL OR ends_on >= next_due_on)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_recurring_plan_due' AND object_id = OBJECT_ID(N'assetone.recurring_plan'))
    CREATE INDEX [ix_recurring_plan_due] ON assetone.recurring_plan (ownership_category_id, next_due_on) WHERE is_active = 1
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_recurring_plan_debt' AND object_id = OBJECT_ID(N'assetone.recurring_plan'))
    CREATE INDEX [ix_recurring_plan_debt] ON assetone.recurring_plan (debt_id) WHERE debt_id IS NOT NULL
GO

IF OBJECT_ID(N'assetone.financial_transaction', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.financial_transaction (
    transaction_id          uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    transaction_type        varchar(32) NOT NULL
                            CHECK (transaction_type IN
                              ('income', 'expense', 'transfer', 'investment_buy', 'investment_sell',
                               'debt_payment', 'contribution', 'insurance_premium', 'fee', 'adjustment', 'other')),
    occurred_at             datetimeoffset(7) NOT NULL,
    account_id              uniqueidentifier REFERENCES assetone.financial_account(account_id),
    investment_order_id     uniqueidentifier REFERENCES assetone.investment_order(investment_order_id),
    debt_id                 uniqueidentifier REFERENCES assetone.debt(debt_id),
    asset_id                uniqueidentifier REFERENCES assetone.asset(asset_id),
    recurring_plan_id       uniqueidentifier REFERENCES assetone.recurring_plan(recurring_plan_id),
    status                  varchar(20) NOT NULL DEFAULT 'posted'
                            CHECK (status IN ('draft', 'posted', 'voided')),
    external_reference      varchar(160),
    idempotency_key         varchar(160),
    reversal_of_id          uniqueidentifier REFERENCES assetone.financial_transaction(transaction_id),
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    CHECK (reversal_of_id IS NULL OR reversal_of_id <> transaction_id)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_transaction_owner_time' AND object_id = OBJECT_ID(N'assetone.financial_transaction'))
    CREATE INDEX [ix_transaction_owner_time] ON assetone.financial_transaction (ownership_category_id, occurred_at DESC) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_transaction_debt' AND object_id = OBJECT_ID(N'assetone.financial_transaction'))
    CREATE INDEX [ix_transaction_debt] ON assetone.financial_transaction (debt_id, occurred_at DESC) WHERE debt_id IS NOT NULL
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_transaction_asset' AND object_id = OBJECT_ID(N'assetone.financial_transaction'))
    CREATE INDEX [ix_transaction_asset] ON assetone.financial_transaction (asset_id, occurred_at DESC) WHERE asset_id IS NOT NULL
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_transaction_order' AND object_id = OBJECT_ID(N'assetone.financial_transaction'))
    CREATE INDEX [ix_transaction_order] ON assetone.financial_transaction (investment_order_id) WHERE investment_order_id IS NOT NULL
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ux_transaction_idempotency' AND object_id = OBJECT_ID(N'assetone.financial_transaction'))
    CREATE UNIQUE INDEX [ux_transaction_idempotency] ON assetone.financial_transaction (ownership_category_id, idempotency_key) WHERE idempotency_key IS NOT NULL
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ux_transaction_external_reference' AND object_id = OBJECT_ID(N'assetone.financial_transaction'))
    CREATE UNIQUE INDEX [ux_transaction_external_reference] ON assetone.financial_transaction (ownership_category_id, external_reference) WHERE external_reference IS NOT NULL
GO

IF OBJECT_ID(N'assetone.cash_movement', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.cash_movement (
    cash_movement_id        uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    transaction_id          uniqueidentifier NOT NULL REFERENCES assetone.financial_transaction(transaction_id),
    account_id              uniqueidentifier NOT NULL REFERENCES assetone.financial_account(account_id),
    amount                  numeric(28,10) NOT NULL CHECK (amount <> 0),
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    cash_flow_group         varchar(40) NOT NULL,
    amount_component        varchar(40) NOT NULL,
    available_on            date NOT NULL,
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_cash_movement_account_date' AND object_id = OBJECT_ID(N'assetone.cash_movement'))
    CREATE INDEX [ix_cash_movement_account_date] ON assetone.cash_movement (account_id, available_on DESC) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_cash_movement_transaction' AND object_id = OBJECT_ID(N'assetone.cash_movement'))
    CREATE INDEX [ix_cash_movement_transaction] ON assetone.cash_movement (transaction_id) 
GO

IF OBJECT_ID(N'assetone.asset_movement', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.asset_movement (
    asset_movement_id       uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    transaction_id          uniqueidentifier NOT NULL REFERENCES assetone.financial_transaction(transaction_id),
    asset_id                uniqueidentifier NOT NULL REFERENCES assetone.asset(asset_id),
    quantity_delta          numeric(28,10) NOT NULL CHECK (quantity_delta <> 0),
    cost_basis_delta        numeric(28,10) NOT NULL DEFAULT 0,
    unit_price              numeric(28,10) CHECK (unit_price IS NULL OR unit_price >= 0),
    price_currency_code     varchar(16) REFERENCES assetone.currency(currency_code),
    exchange_rate           numeric(28,12) CHECK (exchange_rate IS NULL OR exchange_rate > 0),
    fee_amount              numeric(28,10) NOT NULL DEFAULT 0 CHECK (fee_amount >= 0),
    tax_amount              numeric(28,10) NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_movement_asset_date' AND object_id = OBJECT_ID(N'assetone.asset_movement'))
    CREATE INDEX [ix_asset_movement_asset_date] ON assetone.asset_movement (asset_id, created_at DESC) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_movement_transaction' AND object_id = OBJECT_ID(N'assetone.asset_movement'))
    CREATE INDEX [ix_asset_movement_transaction] ON assetone.asset_movement (transaction_id) 
GO

IF OBJECT_ID(N'assetone.blockchain_transaction', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.blockchain_transaction (
    transaction_id          uniqueidentifier PRIMARY KEY REFERENCES assetone.financial_transaction(transaction_id),
    chain_name              varchar(80) NOT NULL,
    chain_transaction_hash  varchar(200) NOT NULL,
    confirmations_current   integer NOT NULL DEFAULT 0 CHECK (confirmations_current >= 0),
    confirmations_required  integer NOT NULL DEFAULT 1 CHECK (confirmations_required > 0),
    status                  varchar(24) NOT NULL DEFAULT 'pending'
                            CHECK (status IN ('pending', 'confirmed', 'failed', 'replaced')),
    last_updated_at         datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    UNIQUE (chain_name, chain_transaction_hash)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_blockchain_status' AND object_id = OBJECT_ID(N'assetone.blockchain_transaction'))
    CREATE INDEX [ix_blockchain_status] ON assetone.blockchain_transaction (status, last_updated_at DESC) 
GO

IF OBJECT_ID(N'assetone.market_quote', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.market_quote (
    quote_id                uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    instrument_id           uniqueidentifier NOT NULL REFERENCES assetone.investment_instrument(instrument_id),
    quoted_at               datetimeoffset(7) NOT NULL,
    market_price            numeric(28,10) NOT NULL CHECK (market_price >= 0),
    quote_currency_code     varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    data_source             varchar(120) NOT NULL,
    is_manual               bit NOT NULL DEFAULT 0,
    provider_bid            numeric(28,10) CHECK (provider_bid IS NULL OR provider_bid >= 0),
    provider_ask            numeric(28,10) CHECK (provider_ask IS NULL OR provider_ask >= 0),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    UNIQUE (instrument_id, quoted_at, data_source)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_market_quote_latest' AND object_id = OBJECT_ID(N'assetone.market_quote'))
    CREATE INDEX [ix_market_quote_latest] ON assetone.market_quote (instrument_id, quoted_at DESC) 
GO

IF OBJECT_ID(N'assetone.fx_rate', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.fx_rate (
    base_currency_code      varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    quote_currency_code     varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    effective_at            datetimeoffset(7) NOT NULL,
    data_source             varchar(120) NOT NULL,
    rate                    numeric(28,12) NOT NULL CHECK (rate > 0),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    PRIMARY KEY (base_currency_code, quote_currency_code, effective_at, data_source),
    CHECK (base_currency_code <> quote_currency_code)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_fx_rate_lookup' AND object_id = OBJECT_ID(N'assetone.fx_rate'))
    CREATE INDEX [ix_fx_rate_lookup] ON assetone.fx_rate (base_currency_code, quote_currency_code, effective_at DESC) 
GO

IF OBJECT_ID(N'assetone.asset_valuation', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.asset_valuation (
    valuation_id            uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    asset_id                uniqueidentifier NOT NULL REFERENCES assetone.asset(asset_id),
    valued_at               datetimeoffset(7) NOT NULL,
    value_amount            numeric(28,10) NOT NULL CHECK (value_amount >= 0),
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    valuation_basis         varchar(40) NOT NULL,
    data_source             varchar(120) NOT NULL,
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_valuation_latest' AND object_id = OBJECT_ID(N'assetone.asset_valuation'))
    CREATE INDEX [ix_asset_valuation_latest] ON assetone.asset_valuation (asset_id, valued_at DESC) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_asset_valuation_owner' AND object_id = OBJECT_ID(N'assetone.asset_valuation'))
    CREATE INDEX [ix_asset_valuation_owner] ON assetone.asset_valuation (ownership_category_id, valued_at DESC) 
GO

IF OBJECT_ID(N'assetone.debt_installment', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.debt_installment (
    installment_id          uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    debt_id                 uniqueidentifier NOT NULL REFERENCES assetone.debt(debt_id),
    sequence_number         integer NOT NULL CHECK (sequence_number > 0),
    due_on                  date NOT NULL,
    principal_due           numeric(28,10) NOT NULL DEFAULT 0 CHECK (principal_due >= 0),
    interest_due            numeric(28,10) NOT NULL DEFAULT 0 CHECK (interest_due >= 0),
    fee_due                 numeric(28,10) NOT NULL DEFAULT 0 CHECK (fee_due >= 0),
    applied_interest_rate   numeric(12,8) NOT NULL DEFAULT 0 CHECK (applied_interest_rate >= 0),
    status                  varchar(24) NOT NULL DEFAULT 'scheduled'
                            CHECK (status IN ('scheduled', 'partially_paid', 'paid', 'overdue', 'waived')),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    UNIQUE (debt_id, sequence_number)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_debt_installment_due' AND object_id = OBJECT_ID(N'assetone.debt_installment'))
    CREATE INDEX [ix_debt_installment_due] ON assetone.debt_installment (ownership_category_id, due_on, status) 
GO

IF OBJECT_ID(N'assetone.debt_payment_allocation', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.debt_payment_allocation (
    allocation_id           uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    transaction_id          uniqueidentifier NOT NULL REFERENCES assetone.financial_transaction(transaction_id),
    installment_id          uniqueidentifier NOT NULL REFERENCES assetone.debt_installment(installment_id),
    principal_paid          numeric(28,10) NOT NULL DEFAULT 0 CHECK (principal_paid >= 0),
    interest_paid           numeric(28,10) NOT NULL DEFAULT 0 CHECK (interest_paid >= 0),
    fee_paid                numeric(28,10) NOT NULL DEFAULT 0 CHECK (fee_paid >= 0),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    UNIQUE (transaction_id, installment_id),
    CHECK (principal_paid + interest_paid + fee_paid > 0)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_debt_payment_installment' AND object_id = OBJECT_ID(N'assetone.debt_payment_allocation'))
    CREATE INDEX [ix_debt_payment_installment] ON assetone.debt_payment_allocation (installment_id) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_debt_payment_transaction' AND object_id = OBJECT_ID(N'assetone.debt_payment_allocation'))
    CREATE INDEX [ix_debt_payment_transaction] ON assetone.debt_payment_allocation (transaction_id) 
GO

IF OBJECT_ID(N'assetone.collateral_asset', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.collateral_asset (
    collateral_asset_id     uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    debt_id                 uniqueidentifier NOT NULL REFERENCES assetone.debt(debt_id),
    asset_id                uniqueidentifier REFERENCES assetone.asset(asset_id),
    external_description    nvarchar(max),
    allocated_value         numeric(28,10) CHECK (allocated_value IS NULL OR allocated_value >= 0),
    currency_code           varchar(16) REFERENCES assetone.currency(currency_code),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    CHECK (asset_id IS NOT NULL OR external_description IS NOT NULL)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_collateral_debt' AND object_id = OBJECT_ID(N'assetone.collateral_asset'))
    CREATE INDEX [ix_collateral_debt] ON assetone.collateral_asset (debt_id) 
GO

IF OBJECT_ID(N'assetone.reminder', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.reminder (
    reminder_id             uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    debt_id                 uniqueidentifier REFERENCES assetone.debt(debt_id),
    recurring_plan_id       uniqueidentifier REFERENCES assetone.recurring_plan(recurring_plan_id),
    days_before_due         integer NOT NULL DEFAULT 0 CHECK (days_before_due >= 0),
    channel                 varchar(40) NOT NULL,
    is_enabled              bit NOT NULL DEFAULT 1,
    next_reminder_at        datetimeoffset(7),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    CHECK (debt_id IS NOT NULL OR recurring_plan_id IS NOT NULL)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_reminder_next' AND object_id = OBJECT_ID(N'assetone.reminder'))
    CREATE INDEX [ix_reminder_next] ON assetone.reminder (next_reminder_at) WHERE is_enabled = 1
GO

IF OBJECT_ID(N'assetone.attachment', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.attachment (
    attachment_id           uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    ownership_category_id   uniqueidentifier NOT NULL REFERENCES assetone.ownership_category(ownership_category_id),
    asset_id                uniqueidentifier REFERENCES assetone.asset(asset_id),
    transaction_id          uniqueidentifier REFERENCES assetone.financial_transaction(transaction_id),
    debt_id                 uniqueidentifier REFERENCES assetone.debt(debt_id),
    file_name               varchar(255) NOT NULL,
    storage_key             varchar(500) NOT NULL UNIQUE,
    media_type              varchar(160) NOT NULL,
    size_bytes              bigint NOT NULL CHECK (size_bytes >= 0),
    uploaded_at             datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    CHECK (
        (CASE WHEN asset_id IS NOT NULL THEN 1 ELSE 0 END) +
        (CASE WHEN transaction_id IS NOT NULL THEN 1 ELSE 0 END) +
        (CASE WHEN debt_id IS NOT NULL THEN 1 ELSE 0 END) = 1
    )
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_attachment_owner' AND object_id = OBJECT_ID(N'assetone.attachment'))
    CREATE INDEX [ix_attachment_owner] ON assetone.attachment (ownership_category_id, uploaded_at DESC) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_attachment_asset' AND object_id = OBJECT_ID(N'assetone.attachment'))
    CREATE INDEX [ix_attachment_asset] ON assetone.attachment (asset_id) WHERE asset_id IS NOT NULL
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_attachment_transaction' AND object_id = OBJECT_ID(N'assetone.attachment'))
    CREATE INDEX [ix_attachment_transaction] ON assetone.attachment (transaction_id) WHERE transaction_id IS NOT NULL
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_attachment_debt' AND object_id = OBJECT_ID(N'assetone.attachment'))
    CREATE INDEX [ix_attachment_debt] ON assetone.attachment (debt_id) WHERE debt_id IS NOT NULL
GO

IF OBJECT_ID(N'assetone.deposit_terms', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.deposit_terms (
    asset_id                uniqueidentifier PRIMARY KEY REFERENCES assetone.asset(asset_id),
    institution_name        varchar(200) NOT NULL,
    account_or_contract_no  varchar(160),
    annual_interest_rate    numeric(12,8) NOT NULL CHECK (annual_interest_rate >= 0),
    interest_rate_type      varchar(40) NOT NULL,
    opened_on               date NOT NULL,
    matures_on              date NOT NULL,
    interest_payment_method varchar(40) NOT NULL,
    compounding_method      varchar(40),
    day_count_convention    varchar(30),
    previous_deposit_asset_id uniqueidentifier REFERENCES assetone.asset(asset_id),
    CHECK (matures_on >= opened_on),
    CHECK (previous_deposit_asset_id IS NULL OR previous_deposit_asset_id <> asset_id)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_deposit_terms_maturity' AND object_id = OBJECT_ID(N'assetone.deposit_terms'))
    CREATE INDEX [ix_deposit_terms_maturity] ON assetone.deposit_terms (matures_on) 
GO

IF OBJECT_ID(N'assetone.real_estate_profile', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.real_estate_profile (
    asset_id                uniqueidentifier PRIMARY KEY REFERENCES assetone.asset(asset_id),
    property_type           varchar(60) NOT NULL,
    street_address          nvarchar(max) NOT NULL,
    city_or_province        varchar(120) NOT NULL,
    district                varchar(120),
    area_square_meters      numeric(18,4) NOT NULL CHECK (area_square_meters > 0),
    bedroom_count           smallint CHECK (bedroom_count IS NULL OR bedroom_count >= 0),
    bathroom_count          smallint CHECK (bathroom_count IS NULL OR bathroom_count >= 0),
    legal_status             varchar(80),
    legal_document_ref      varchar(200),
    ownership_percentage    numeric(8,6) NOT NULL DEFAULT 1 CHECK (ownership_percentage BETWEEN 0 AND 1),
    usage_status            varchar(40) NOT NULL,
    external_reference      varchar(200)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_real_estate_location' AND object_id = OBJECT_ID(N'assetone.real_estate_profile'))
    CREATE INDEX [ix_real_estate_location] ON assetone.real_estate_profile (city_or_province, district) 
GO

IF OBJECT_ID(N'assetone.lease_agreement', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.lease_agreement (
    lease_agreement_id      uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    asset_id                uniqueidentifier NOT NULL REFERENCES assetone.asset(asset_id),
    tenant_name             varchar(200),
    starts_on               date,
    ends_on                 date,
    rent_plan_id            uniqueidentifier REFERENCES assetone.recurring_plan(recurring_plan_id),
    maintenance_plan_id     uniqueidentifier REFERENCES assetone.recurring_plan(recurring_plan_id),
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    CHECK (ends_on IS NULL OR starts_on IS NULL OR ends_on >= starts_on)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_lease_agreement_asset' AND object_id = OBJECT_ID(N'assetone.lease_agreement'))
    CREATE INDEX [ix_lease_agreement_asset] ON assetone.lease_agreement (asset_id) 
GO

IF OBJECT_ID(N'assetone.vehicle_profile', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.vehicle_profile (
    asset_id                uniqueidentifier PRIMARY KEY REFERENCES assetone.asset(asset_id),
    manufacturer            varchar(120) NOT NULL,
    model_name              varchar(120) NOT NULL,
    trim_name               varchar(120),
    model_year              smallint NOT NULL CHECK (model_year BETWEEN 1886 AND 2200),
    registration_number     varchar(80),
    registration_document   varchar(160),
    usage_purpose           varchar(120),
    odometer_km             numeric(18,2) CHECK (odometer_km IS NULL OR odometer_km >= 0),
    vehicle_condition       varchar(40),
    next_service_on         date,
    insurance_expires_on    date
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ux_vehicle_registration' AND object_id = OBJECT_ID(N'assetone.vehicle_profile'))
    CREATE UNIQUE INDEX [ux_vehicle_registration] ON assetone.vehicle_profile (registration_number) WHERE registration_number IS NOT NULL
GO

IF OBJECT_ID(N'assetone.vehicle_cost_estimate', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.vehicle_cost_estimate (
    estimate_id             uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    asset_id                uniqueidentifier NOT NULL REFERENCES assetone.vehicle_profile(asset_id),
    cost_type               varchar(80) NOT NULL,
    estimate_year           smallint NOT NULL CHECK (estimate_year BETWEEN 1900 AND 2200),
    annual_amount           numeric(28,10) NOT NULL CHECK (annual_amount >= 0),
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    recurring_plan_id       uniqueidentifier REFERENCES assetone.recurring_plan(recurring_plan_id),
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    UNIQUE (asset_id, cost_type, estimate_year)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_vehicle_cost_asset_year' AND object_id = OBJECT_ID(N'assetone.vehicle_cost_estimate'))
    CREATE INDEX [ix_vehicle_cost_asset_year] ON assetone.vehicle_cost_estimate (asset_id, estimate_year) 
GO

IF OBJECT_ID(N'assetone.other_asset_profile', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.other_asset_profile (
    asset_id                uniqueidentifier PRIMARY KEY REFERENCES assetone.asset(asset_id),
    other_asset_type        varchar(100) NOT NULL,
    short_description       nvarchar(max),
    acquisition_source      varchar(120) NOT NULL,
    external_reference      varchar(200),
    quantity_unit           varchar(40) NOT NULL DEFAULT 'unit',
    custody_or_storage      nvarchar(max),
    proof_of_ownership      nvarchar(max),
    valuation_notes         nvarchar(max),
    provenance_notes        nvarchar(max),
    edition_or_model        varchar(160),
    collection_condition    varchar(80)
)
END
GO

IF OBJECT_ID(N'assetone.bond_terms', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.bond_terms (
    instrument_id           uniqueidentifier PRIMARY KEY REFERENCES assetone.investment_instrument(instrument_id),
    bond_type               varchar(60) NOT NULL,
    face_value              numeric(28,10) NOT NULL CHECK (face_value > 0),
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    interest_type           varchar(40) NOT NULL,
    annual_coupon_rate      numeric(12,8) NOT NULL CHECK (annual_coupon_rate >= 0),
    reference_rate_name     varchar(120),
    rate_margin             numeric(12,8) CHECK (rate_margin IS NULL OR rate_margin >= 0),
    coupon_frequency        varchar(30) NOT NULL,
    issued_on               date NOT NULL,
    matures_on              date NOT NULL,
    collateral_notes        nvarchar(max),
    early_redemption_terms  nvarchar(max),
    CHECK (matures_on >= issued_on)
)
END
GO

IF OBJECT_ID(N'assetone.insurance_policy', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.insurance_policy (
    policy_id               uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    asset_id                uniqueidentifier NOT NULL REFERENCES assetone.asset(asset_id),
    insurer_name            varchar(200) NOT NULL,
    policy_number           varchar(160) NOT NULL,
    insurance_type          varchar(80) NOT NULL,
    effective_on            date NOT NULL,
    expires_on              date,
    premium_plan_id         uniqueidentifier REFERENCES assetone.recurring_plan(recurring_plan_id),
    premium_years           smallint CHECK (premium_years IS NULL OR premium_years >= 0),
    valuation_basis         varchar(120) NOT NULL,
    grace_period_days       integer CHECK (grace_period_days IS NULL OR grace_period_days >= 0),
    contract_notes          nvarchar(max),
    status                  varchar(24) NOT NULL DEFAULT 'active'
                            CHECK (status IN ('active', 'lapsed', 'matured', 'cancelled', 'claimed')),
    total_initial_premium   numeric(28,10) NOT NULL DEFAULT 0 CHECK (total_initial_premium >= 0),
    first_premium_paid_on   date,
    UNIQUE (insurer_name, policy_number),
    CHECK (expires_on IS NULL OR expires_on >= effective_on)
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_insurance_policy_asset' AND object_id = OBJECT_ID(N'assetone.insurance_policy'))
    CREATE INDEX [ix_insurance_policy_asset] ON assetone.insurance_policy (asset_id) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_insurance_policy_expiry' AND object_id = OBJECT_ID(N'assetone.insurance_policy'))
    CREATE INDEX [ix_insurance_policy_expiry] ON assetone.insurance_policy (expires_on) WHERE status = 'active'
GO

IF OBJECT_ID(N'assetone.insured_person', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.insured_person (
    insured_person_id       uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    policy_id               uniqueidentifier NOT NULL REFERENCES assetone.insurance_policy(policy_id),
    full_name               nvarchar(200) NOT NULL,
    birth_date              date,
    relationship_to_owner   varchar(80) NOT NULL,
    insured_role            varchar(80) NOT NULL DEFAULT 'insured',
    is_primary              bit NOT NULL DEFAULT 0,
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_insured_person_policy' AND object_id = OBJECT_ID(N'assetone.insured_person'))
    CREATE INDEX [ix_insured_person_policy] ON assetone.insured_person (policy_id) 
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ux_insured_person_primary' AND object_id = OBJECT_ID(N'assetone.insured_person'))
    CREATE UNIQUE INDEX [ux_insured_person_primary] ON assetone.insured_person (policy_id) WHERE is_primary = 1
GO

IF OBJECT_ID(N'assetone.insurance_benefit', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.insurance_benefit (
    benefit_id              uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    policy_id               uniqueidentifier NOT NULL REFERENCES assetone.insurance_policy(policy_id),
    insured_person_id       uniqueidentifier REFERENCES assetone.insured_person(insured_person_id),
    benefit_name            varchar(160) NOT NULL,
    benefit_type            varchar(80) NOT NULL,
    benefit_limit           numeric(28,10) NOT NULL CHECK (benefit_limit >= 0),
    currency_code           varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    limitation_basis        varchar(160) NOT NULL,
    coverage_notes          nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_insurance_benefit_policy' AND object_id = OBJECT_ID(N'assetone.insurance_benefit'))
    CREATE INDEX [ix_insurance_benefit_policy] ON assetone.insurance_benefit (policy_id) 
GO

IF OBJECT_ID(N'assetone.beneficiary', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.beneficiary (
    beneficiary_id          uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    policy_id               uniqueidentifier NOT NULL REFERENCES assetone.insurance_policy(policy_id),
    full_name               nvarchar(200) NOT NULL,
    relationship_to_owner   varchar(80) NOT NULL,
    allocation_percentage  numeric(8,6) NOT NULL CHECK (allocation_percentage BETWEEN 0 AND 1),
    notes                   nvarchar(max),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_beneficiary_policy' AND object_id = OBJECT_ID(N'assetone.beneficiary'))
    CREATE INDEX [ix_beneficiary_policy] ON assetone.beneficiary (policy_id) 
GO

IF OBJECT_ID(N'assetone.retirement_plan', N'U') IS NULL
BEGIN
    CREATE TABLE assetone.retirement_plan (
    retirement_plan_id      uniqueidentifier PRIMARY KEY DEFAULT NEWID(),
    asset_id                uniqueidentifier NOT NULL REFERENCES assetone.asset(asset_id),
    administrator_name      varchar(200) NOT NULL,
    program_type            varchar(80) NOT NULL,
    external_contract_ref   varchar(160),
    contribution_plan_id    uniqueidentifier REFERENCES assetone.recurring_plan(recurring_plan_id),
    participant_birth_date  date,
    expected_retirement_age smallint CHECK
                            (expected_retirement_age IS NULL OR expected_retirement_age BETWEEN 1 AND 120),
    target_date             date,
    target_amount           numeric(28,10) NOT NULL CHECK (target_amount >= 0),
    target_currency_code    varchar(16) NOT NULL REFERENCES assetone.currency(currency_code),
    expected_annual_return  numeric(12,8) NOT NULL CHECK (expected_annual_return >= -1),
    created_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET(),
    updated_at              datetimeoffset(7) NOT NULL DEFAULT SYSDATETIMEOFFSET()
)
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_retirement_plan_asset' AND object_id = OBJECT_ID(N'assetone.retirement_plan'))
    CREATE INDEX [ix_retirement_plan_asset] ON assetone.retirement_plan (asset_id) 
GO

-- Read models (translated to T-SQL)
CREATE OR ALTER VIEW assetone.account_current_balance AS
SELECT a.account_id, a.ownership_category_id, a.account_name, a.currency_code,
       CAST(COALESCE(SUM(CASE WHEN t.status = 'posted' AND t.occurred_at <= SYSDATETIMEOFFSET() THEN cm.amount ELSE 0 END), 0) AS decimal(28,10)) AS current_balance
FROM assetone.financial_account a
LEFT JOIN assetone.cash_movement cm ON cm.account_id = a.account_id
LEFT JOIN assetone.financial_transaction t ON t.transaction_id = cm.transaction_id
GROUP BY a.account_id, a.ownership_category_id, a.account_name, a.currency_code;
GO
CREATE OR ALTER VIEW assetone.asset_current_quantity AS
SELECT a.asset_id, a.ownership_category_id, a.asset_name, a.quantity_unit,
       CAST(COALESCE(SUM(CASE WHEN t.status = 'posted' AND t.occurred_at <= SYSDATETIMEOFFSET() THEN am.quantity_delta ELSE 0 END), 0) AS decimal(28,10)) AS current_quantity
FROM assetone.asset a
LEFT JOIN assetone.asset_movement am ON am.asset_id = a.asset_id
LEFT JOIN assetone.financial_transaction t ON t.transaction_id = am.transaction_id
GROUP BY a.asset_id, a.ownership_category_id, a.asset_name, a.quantity_unit;
GO
CREATE OR ALTER VIEW assetone.debt_principal_estimate AS
SELECT d.debt_id, d.ownership_category_id, d.currency_code,
       CAST(CASE WHEN d.opening_balance - COALESCE(SUM(CASE WHEN t.status = 'posted' AND t.occurred_at <= SYSDATETIMEOFFSET() THEN pa.principal_paid ELSE 0 END), 0) < 0 THEN 0
                 ELSE d.opening_balance - COALESCE(SUM(CASE WHEN t.status = 'posted' AND t.occurred_at <= SYSDATETIMEOFFSET() THEN pa.principal_paid ELSE 0 END), 0) END AS decimal(28,10)) AS estimated_principal_remaining
FROM assetone.debt d
LEFT JOIN assetone.debt_installment di ON di.debt_id = d.debt_id
LEFT JOIN assetone.debt_payment_allocation pa ON pa.installment_id = di.installment_id
LEFT JOIN assetone.financial_transaction t ON t.transaction_id = pa.transaction_id
GROUP BY d.debt_id, d.ownership_category_id, d.currency_code, d.opening_balance;
GO

-- Starter reference data (safe to rerun)
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'VND') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('VND','Vietnamese dong',0,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'USD') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('USD','US dollar',2,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'EUR') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('EUR','Euro',2,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'BTC') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('BTC','Bitcoin',8,'token');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'ETH') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('ETH','Ether',18,'token');

-- Additional fiat currencies and crypto tokens used by the Flutter app.
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'GBP') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('GBP','Pound sterling',2,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'JPY') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('JPY','Japanese yen',0,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'SGD') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('SGD','Singapore dollar',2,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'AUD') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('AUD','Australian dollar',2,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'CAD') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('CAD','Canadian dollar',2,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'CNY') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('CNY','Chinese yuan',2,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'KRW') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('KRW','South Korean won',0,'fiat');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'USDT') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('USDT','Tether USD',6,'token');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'USDC') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('USDC','USD Coin',6,'token');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'SOL') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('SOL','Solana',9,'token');
-- Precious-metal units are represented as commodity codes, not fiat currencies.
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'XAU') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('XAU','Gold (troy ounce)',6,'commodity');
IF NOT EXISTS (SELECT 1 FROM assetone.currency WHERE currency_code = 'XAG') INSERT INTO assetone.currency(currency_code,currency_name,decimal_places,currency_kind) VALUES ('XAG','Silver (troy ounce)',6,'commodity');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'CASH') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('CASH','Tiền mặt','Tiền','manual');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'BANK_DEPOSIT') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('BANK_DEPOSIT','Tiền gửi','Tiền gửi','deposit_balance');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'EQUITY') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('EQUITY','Cổ phiếu','Chứng khoán','market');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'BOND') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('BOND','Trái phiếu','Chứng khoán','market');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'FUND') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('FUND','Chứng chỉ quỹ','Chứng khoán','market');

-- Separate ETF from conventional investment funds; both use investment_instrument.
IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'ETF') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('ETF','Quỹ ETF','Chứng khoán','market');
-- Physical precious metals and foreign-currency holdings have explicit categories.
IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'PRECIOUS_METAL') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('PRECIOUS_METAL','Vàng và kim loại quý','Kim loại quý','market');
IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'FOREIGN_CURRENCY') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('FOREIGN_CURRENCY','Ngoại tệ','Tiền tệ','market');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'CRYPTO') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('CRYPTO','Tài sản số','Tài sản số','market');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'REAL_ESTATE') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('REAL_ESTATE','Bất động sản','Bất động sản','appraisal');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'VEHICLE') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('VEHICLE','Xe','Phương tiện','market');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'INSURANCE') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('INSURANCE','Bảo hiểm','Bảo hiểm','manual');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'RETIREMENT') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('RETIREMENT','Hưu trí','Hưu trí','manual');

IF NOT EXISTS (SELECT 1 FROM assetone.asset_type WHERE asset_type_code = 'OTHER') INSERT INTO assetone.asset_type(asset_type_code,asset_type_name,asset_group_name,valuation_method) VALUES ('OTHER','Tài sản khác','Khác','custom');


-- Flutter category mapping notes:
-- Cổ phiếu -> EQUITY; ETF -> ETF; Trái phiếu -> BOND; Tiền mã hóa -> CRYPTO
-- Tiền gửi -> BANK_DEPOSIT; Vàng & kim loại -> PRECIOUS_METAL; Xe ô tô -> VEHICLE
-- Quỹ hưu trí -> RETIREMENT; Khoản nợ -> debt table (not asset_type); Tài sản khác -> OTHER
-- Bảo hiểm -> INSURANCE; Bất động sản -> REAL_ESTATE; Quỹ đầu tư -> FUND
-- Ngoại tệ -> FOREIGN_CURRENCY. Store the actual denomination in currency_code (e.g. USD, GBP, JPY).
-- ETF and FUND instruments should set investment_instrument.asset_type_code accordingly.
