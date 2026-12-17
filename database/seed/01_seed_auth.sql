/*
 * CineBook - 01 Seed Authentication Roles and Demo Accounts
 * Priority TV1 handoff: seeds ADMIN, STAFF, CUSTOMER roles and active demo users
 * using BCrypt ($2a$10) password hashes generated with Spring Security BCryptPasswordEncoder.
 *
 * Prerequisite: database/schema/01_auth_tables.sql
 * Note: No plaintext credentials or SQL Server login passwords are stored here.
 *       See database/README.md for demo account usernames and local test instructions.
 */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

IF DB_NAME() IN (N'master', N'tempdb', N'model', N'msdb')
BEGIN
    THROW 50000, 'Select a CineBook database (e.g. CineBook or CineBook_Test) before running this script.', 1;
END;
GO

BEGIN TRY
    BEGIN TRANSACTION;

    /* 1. Seed the three required application roles */
    INSERT INTO dbo.Roles (RoleCode)
    SELECT v.RoleCode
    FROM (VALUES
        ('ADMIN'),
        ('STAFF'),
        ('CUSTOMER')
    ) AS v(RoleCode)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.Roles r WHERE r.RoleCode = v.RoleCode
    );

    /* 2. Seed active demo accounts (BCrypt hashes only) */
    INSERT INTO dbo.Users (Username, PasswordHash, FullName, Email, IsActive)
    SELECT v.Username, v.PasswordHash, v.FullName, v.Email, v.IsActive
    FROM (VALUES
        (N'admin',      '$2a$10$G9fNZybGgMI/CmFD17C.SO8kAdD51QUMVS7OOpoKdi9TKBME.DDNy', N'CineBook Administrator', N'admin@cinebook.local',      CAST(1 AS bit)),
        (N'staff01',    '$2a$10$Ng6dloE6vHDSoDTdD/I8CuSLiqza9ggqB9zylsNwLnQAHbjmgdFRy', N'Counter Staff 01',       N'staff01@cinebook.local',    CAST(1 AS bit)),
        (N'customer01', '$2a$10$qLqfm2g7dl0AsBw0.Jmok./2QDN35huvwrFHDaiEjflo4.VObpapq', N'Nguyen Van A',           N'customer01@cinebook.local', CAST(1 AS bit)),
        (N'customer02', '$2a$10$KMou722D2ZLo.qHiVxKtCuj9kwFvKJBcnv5m.wP/cuY0nuaegCUhW', N'Tran Thi B',             N'customer02@cinebook.local', CAST(1 AS bit))
    ) AS v(Username, PasswordHash, FullName, Email, IsActive)
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.Users u WHERE u.Username = v.Username
    );

    /* 3. Assign role memberships */
    INSERT INTO dbo.UserRoles (UserId, RoleId)
    SELECT u.UserId, r.RoleId
    FROM (VALUES
        (N'admin',      'ADMIN'),
        (N'staff01',    'STAFF'),
        (N'customer01', 'CUSTOMER'),
        (N'customer02', 'CUSTOMER')
    ) AS m(Username, RoleCode)
    JOIN dbo.Users u ON u.Username = m.Username
    JOIN dbo.Roles r ON r.RoleCode = m.RoleCode
    WHERE NOT EXISTS (
        SELECT 1
        FROM dbo.UserRoles ur
        WHERE ur.UserId = u.UserId
          AND ur.RoleId = r.RoleId
    );

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
