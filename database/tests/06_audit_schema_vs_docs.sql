/*
 * CineBook - 06 Day 6 Schema, Constraint, Index, Procedure & Trigger Audit
 * Audits a cleanly rebuilt database against docs/database-design.md,
 * docs/data-dictionary.md, docs/normalization.md, and docs/diagrams/erd.md.
 *
 * Exits with error if ANY expected table, column count, key, collation,
 * composite FK, filtered index, stored procedure, trigger, or reporting view
 * is missing or mismatched.
 */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

IF DB_NAME() IN (N'master', N'tempdb', N'model', N'msdb')
BEGIN
    THROW 50000, 'Select a CineBook database before running the schema audit.', 1;
END;
GO

/* 1. Verify exact 14 tables and 58 columns in dbo */
DECLARE @TableCount int = (
    SELECT COUNT(*) FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE s.name = N'dbo'
);
DECLARE @ColumnCount int = (
    SELECT COUNT(*)
    FROM sys.columns c
    JOIN sys.tables t ON t.object_id = c.object_id
    JOIN sys.schemas s ON s.schema_id = t.schema_id
    WHERE s.name = N'dbo'
);

IF @TableCount <> 14
    THROW 55001, 'AUDIT FAIL: Expected exactly 14 tables in dbo.', 1;
IF @ColumnCount <> 58
    THROW 55002, 'AUDIT FAIL: Expected exactly 58 columns across the 14 dbo tables.', 1;

/* 2. Verify per-table column counts match docs/data-dictionary.md */
DECLARE @ExpectedTables TABLE (TableName sysname PRIMARY KEY, ExpectedCols int NOT NULL);
INSERT INTO @ExpectedTables VALUES
    (N'Users', 6), (N'Roles', 2), (N'UserRoles', 2),
    (N'Movies', 5), (N'Genres', 2), (N'MovieGenres', 2),
    (N'Rooms', 3), (N'SeatTypes', 2), (N'Seats', 5),
    (N'Showtimes', 8), (N'ShowtimeSeats', 3),
    (N'Bookings', 6), (N'Tickets', 6), (N'Payments', 6);

IF EXISTS (
    SELECT 1
    FROM @ExpectedTables e
    LEFT JOIN (
        SELECT t.name, COUNT(*) AS ActualCols
        FROM sys.tables t
        JOIN sys.schemas s ON s.schema_id = t.schema_id
        JOIN sys.columns c ON c.object_id = t.object_id
        WHERE s.name = N'dbo'
        GROUP BY t.name
    ) a ON a.name = e.TableName
    WHERE a.ActualCols IS NULL OR a.ActualCols <> e.ExpectedCols
)
    THROW 55003, 'AUDIT FAIL: Per-table column count mismatch against data-dictionary.md.', 1;

/* 3. Verify critical collations: CI on Users.Username, BIN2 on all 7 coded columns */
IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Users')
      AND name = N'Username'
      AND collation_name = N'Latin1_General_100_CI_AS'
)
    THROW 55004, 'AUDIT FAIL: Users.Username must use Latin1_General_100_CI_AS.', 1;

DECLARE @BinCols int = (
    SELECT COUNT(*)
    FROM (VALUES
        (N'dbo.Roles',     N'RoleCode'),
        (N'dbo.SeatTypes', N'TypeCode'),
        (N'dbo.Showtimes', N'Status'),
        (N'dbo.Bookings',  N'Status'),
        (N'dbo.Tickets',   N'Status'),
        (N'dbo.Payments',  N'PaymentType'),
        (N'dbo.Payments',  N'PaymentStatus')
    ) v(Tbl, Col)
    JOIN sys.columns c ON c.object_id = OBJECT_ID(v.Tbl) AND c.name = v.Col
    WHERE c.collation_name = N'Latin1_General_100_BIN2'
);
IF @BinCols <> 7
    THROW 55005, 'AUDIT FAIL: All 7 coded columns must use Latin1_General_100_BIN2.', 1;

/* 4. Verify all FKs use NO_ACTION for both DELETE and UPDATE */
IF EXISTS (
    SELECT 1 FROM sys.foreign_keys
    WHERE delete_referential_action <> 0 OR update_referential_action <> 0
)
    THROW 55006, 'AUDIT FAIL: Every FK must use ON DELETE NO ACTION and ON UPDATE NO ACTION.', 1;

/* 5. Verify composite FKs on ShowtimeSeats (2) and Tickets (2) */
DECLARE @CompositeFks int = (
    SELECT COUNT(*)
    FROM (
        SELECT fk.object_id
        FROM sys.foreign_keys fk
        JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
        WHERE fk.parent_object_id IN (OBJECT_ID(N'dbo.ShowtimeSeats'), OBJECT_ID(N'dbo.Tickets'))
        GROUP BY fk.object_id
        HAVING COUNT(*) = 2
    ) x
);
IF @CompositeFks <> 4
    THROW 55007, 'AUDIT FAIL: Expected 4 two-column composite FKs across ShowtimeSeats and Tickets.', 1;

/* 6. Verify required filtered unique index UX_Tickets_ActiveSeat */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.Tickets')
      AND name = N'UX_Tickets_ActiveSeat'
      AND is_unique = 1
      AND has_filter = 1
)
    THROW 55008, 'AUDIT FAIL: Missing filtered unique index UX_Tickets_ActiveSeat.', 1;

/* 7. Verify all 5 stored procedures, 1 trigger, and 1 reporting view */
DECLARE @ProcCount int = (
    SELECT COUNT(*) FROM sys.procedures
    WHERE schema_id = SCHEMA_ID(N'dbo')
      AND name IN (N'CreateShowtime', N'UpdateShowtime', N'CancelShowtime', N'CreateBooking', N'CancelBookingAndRefund')
);
IF @ProcCount <> 5
    THROW 55009, 'AUDIT FAIL: Expected all 5 contract stored procedures in dbo.', 1;

IF OBJECT_ID(N'dbo.trg_Showtimes_EnforceScheduleIntegrity', N'TR') IS NULL
    THROW 55010, 'AUDIT FAIL: Missing trigger dbo.trg_Showtimes_EnforceScheduleIntegrity.', 1;

IF OBJECT_ID(N'dbo.RevenueLedger', N'V') IS NULL
    THROW 55011, 'AUDIT FAIL: Missing reporting view dbo.RevenueLedger.', 1;

/* Summary output */
SELECT
    DB_NAME() AS AuditedDatabase,
    @TableCount AS TablesCount,
    @ColumnCount AS ColumnsCount,
    (SELECT COUNT(*) FROM sys.key_constraints WHERE type = 'PK') AS PrimaryKeys,
    (SELECT COUNT(*) FROM sys.key_constraints WHERE type = 'UQ') AS UniqueConstraints,
    (SELECT COUNT(*) FROM sys.foreign_keys) AS ForeignKeys,
    (SELECT COUNT(*) FROM sys.check_constraints) AS CheckConstraints,
    @ProcCount AS ContractProcedures,
    1 AS TriggersVerified,
    1 AS ReportingViewsVerified;

PRINT 'PASS AUDIT: 14 tables, 58 columns, collations, composite FKs, UX_Tickets_ActiveSeat, 5 procedures, 1 trigger, and RevenueLedger all match docs.';
GO
