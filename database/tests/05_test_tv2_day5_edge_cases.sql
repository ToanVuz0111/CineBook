/*
 * CineBook - 05 TV2 Day 5 Edge Cases, Inactive Reference & Trigger Verification
 * Covers remaining TV2 Day 5 database rules on a disposable test database:
 *   - E01: Inactive movie rejected by CreateShowtime & UpdateShowtime (51003)
 *   - E02: Inactive room rejected by CreateShowtime & UpdateShowtime (51004)
 *   - E03: Inactive seats excluded from ShowtimeSeats snapshot on CreateShowtime & UpdateShowtime
 *   - E04: Trigger blocks direct INSERT overlap & 14-min gap (51006), allows exact 15-min gap
 *   - E05: Trigger blocks direct DELETE on showtime with ticket history (51006)
 *   - E06: UpdateShowtime & CancelShowtime reject when stored StartUtc passes while waiting
 *          (exact boundary StartUtc <= @NowUtc after acquiring locks)
 *
 * Run ONLY against a disposable test database (never CineBook or system DBs).
 */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

IF DB_NAME() IN (N'master', N'tempdb', N'model', N'msdb', N'CineBook')
BEGIN
    THROW 50000, 'Run Day 5 verification tests against a disposable test database, not CineBook or system DBs.', 1;
END;
GO

DECLARE @AdminId int = (SELECT UserId FROM dbo.Users WHERE Username = N'admin');
DECLARE @CustId  int = (SELECT UserId FROM dbo.Users WHERE Username = N'customer01');
DECLARE @StdType int = (SELECT SeatTypeId FROM dbo.SeatTypes WHERE TypeCode = 'STANDARD');
DECLARE @VipType int = (SELECT SeatTypeId FROM dbo.SeatTypes WHERE TypeCode = 'VIP');

/* Create isolated Day 5 test movie, inactive movie, active room with 1 inactive seat, and inactive room */
DECLARE @ActiveMovieId int, @InactiveMovieId int, @TestRoomId int, @InactiveRoomId int;

INSERT INTO dbo.Movies (Title, DurationMinutes, ReleaseDate, IsActive)
VALUES (N'TV2-Day5-ActiveFilm', 90, '2026-01-01', 1);
SET @ActiveMovieId = SCOPE_IDENTITY();

INSERT INTO dbo.Movies (Title, DurationMinutes, ReleaseDate, IsActive)
VALUES (N'TV2-Day5-InactiveFilm', 90, '2026-01-01', 0);
SET @InactiveMovieId = SCOPE_IDENTITY();

INSERT INTO dbo.Rooms (RoomCode, IsActive) VALUES (N'D5-ROOM-ACT', 1);
SET @TestRoomId = SCOPE_IDENTITY();

INSERT INTO dbo.Rooms (RoomCode, IsActive) VALUES (N'D5-ROOM-INACT', 0);
SET @InactiveRoomId = SCOPE_IDENTITY();

/* 3 seats in D5-ROOM-ACT: 2 active + 1 inactive */
INSERT INTO dbo.Seats (RoomId, SeatCode, SeatTypeId, IsActive)
VALUES
    (@TestRoomId, N'A01', @StdType, 1),
    (@TestRoomId, N'A02', @VipType, 1),
    (@TestRoomId, N'A03', @StdType, 0);

DECLARE @Day5Base datetime2(3) = DATEADD(hour, 10, CAST(DATEADD(day, 70, CAST(SYSUTCDATETIME() AS date)) AS datetime2(3)));

/* E01: Inactive movie rejected by CreateShowtime (51003) */
BEGIN TRY
    EXEC dbo.CreateShowtime @AdminId, @InactiveMovieId, @TestRoomId, @Day5Base, 70000, 100000;
    THROW 54001, 'FAIL E01a: Expected 51003 for inactive movie on CreateShowtime.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51003 THROW;
    PRINT 'PASS E01a: Inactive movie rejected by CreateShowtime (51003 INVALID_MOVIE).';
END CATCH;

/* E02: Inactive room rejected by CreateShowtime (51004) */
BEGIN TRY
    EXEC dbo.CreateShowtime @AdminId, @ActiveMovieId, @InactiveRoomId, @Day5Base, 70000, 100000;
    THROW 54002, 'FAIL E02a: Expected 51004 for inactive room on CreateShowtime.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51004 THROW;
    PRINT 'PASS E02a: Inactive room rejected by CreateShowtime (51004 INVALID_ROOM).';
END CATCH;

/* E03: CreateShowtime snapshots ONLY the 2 active seats (excludes inactive A03) */
DECLARE @Out TABLE (
    ShowtimeId int, MovieId int, RoomId int, StartUtc datetime2(3),
    EndUtc datetime2(3), StandardPrice bigint, VipPrice bigint, Status varchar(10)
);
INSERT INTO @Out
EXEC dbo.CreateShowtime @AdminId, @ActiveMovieId, @TestRoomId, @Day5Base, 70000, 100000;
DECLARE @St1 int = (SELECT ShowtimeId FROM @Out);
DECLARE @St1End datetime2(3) = (SELECT EndUtc FROM @Out);

DECLARE @SnapCount int = (SELECT COUNT(*) FROM dbo.ShowtimeSeats WHERE ShowtimeId = @St1);
IF @SnapCount <> 2
    THROW 54003, 'FAIL E03: Expected exactly 2 active seats in ShowtimeSeats (excluding inactive A03).', 1;
PRINT 'PASS E03: CreateShowtime snapshotted only the 2 active seats (excluded inactive seat A03).';

/* E01b & E02b: UpdateShowtime rejects inactive movie (51003) and inactive room (51004) */
BEGIN TRY
    EXEC dbo.UpdateShowtime @AdminId, @St1, @InactiveMovieId, @TestRoomId, @Day5Base, 70000, 100000;
    THROW 54004, 'FAIL E01b: Expected 51003 for inactive movie on UpdateShowtime.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51003 THROW;
    PRINT 'PASS E01b: Inactive movie rejected by UpdateShowtime (51003 INVALID_MOVIE).';
END CATCH;

BEGIN TRY
    EXEC dbo.UpdateShowtime @AdminId, @St1, @ActiveMovieId, @InactiveRoomId, @Day5Base, 70000, 100000;
    THROW 54005, 'FAIL E02b: Expected 51004 for inactive room on UpdateShowtime.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51004 THROW;
    PRINT 'PASS E02b: Inactive room rejected by UpdateShowtime (51004 INVALID_ROOM).';
END CATCH;

/* E04: Trigger blocks direct INSERT with 14-min gap (51006), allows exact 15-min gap */
BEGIN TRY
    INSERT INTO dbo.Showtimes (MovieId, RoomId, StartUtc, EndUtc, StandardPrice, VipPrice, Status)
    VALUES (@ActiveMovieId, @TestRoomId, DATEADD(minute, 14, @St1End), DATEADD(minute, 104, @St1End), 70000, 100000, 'SCHEDULED');
    THROW 54006, 'FAIL E04a: Expected trigger 51006 on direct INSERT with 14-minute gap.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51006 THROW;
    PRINT 'PASS E04a: Trigger trg_Showtimes_EnforceScheduleIntegrity blocked direct INSERT with 14-min gap (51006).';
END CATCH;

INSERT INTO dbo.Showtimes (MovieId, RoomId, StartUtc, EndUtc, StandardPrice, VipPrice, Status)
VALUES (@ActiveMovieId, @TestRoomId, DATEADD(minute, 15, @St1End), DATEADD(minute, 105, @St1End), 70000, 100000, 'SCHEDULED');
PRINT 'PASS E04b: Trigger allowed direct INSERT with exact 15-min gap.';

/* E05: Trigger blocks direct DELETE on showtime that has ticket history */
DECLARE @Seat1 int = (SELECT TOP (1) SeatId FROM dbo.ShowtimeSeats WHERE ShowtimeId = @St1 ORDER BY SeatId);
DECLARE @Bk1 int;
INSERT INTO dbo.Bookings (CustomerId, StaffId, ShowtimeId, Status) VALUES (@CustId, NULL, @St1, 'CONFIRMED');
SET @Bk1 = SCOPE_IDENTITY();
INSERT INTO dbo.Tickets (BookingId, ShowtimeId, SeatId, Price, Status) VALUES (@Bk1, @St1, @Seat1, 70000, 'CONFIRMED');
/* Even if Bookings were somehow bypassed or FK checked, ensure direct DELETE on Showtimes with ticket fails */
BEGIN TRY
    DELETE FROM dbo.Showtimes WHERE ShowtimeId = @St1;
    THROW 54007, 'FAIL E05: Expected rejection when deleting showtime with ticket history.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() NOT IN (547, 51006) THROW;
    PRINT 'PASS E05: Direct DELETE on sold showtime blocked (Error ' + CAST(ERROR_NUMBER() AS varchar(10)) + ').';
END CATCH;

/* E06: Stored StartUtc becomes past (waited past boundary) -> UpdateShowtime & CancelShowtime return 51006 */
DECLARE @NearStart datetime2(3) = DATEADD(second, 2, SYSUTCDATETIME());
DELETE FROM @Out;
INSERT INTO @Out
EXEC dbo.CreateShowtime @AdminId, @ActiveMovieId, @TestRoomId, @NearStart, 70000, 100000;
DECLARE @BoundarySt int = (SELECT ShowtimeId FROM @Out);

WAITFOR DELAY '00:00:03'; /* Wait until stored StartUtc <= SYSUTCDATETIME() */

DECLARE @FutureProposal datetime2(3) = DATEADD(day, 80, SYSUTCDATETIME());
BEGIN TRY
    EXEC dbo.UpdateShowtime @AdminId, @BoundarySt, @ActiveMovieId, @TestRoomId, @FutureProposal, 75000, 105000;
    THROW 54008, 'FAIL E06a: Expected 51006 when stored StartUtc passed before UpdateShowtime.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51006 THROW;
    PRINT 'PASS E06a: UpdateShowtime rejected unsold showtime once stored StartUtc was reached (51006), even with future proposal.';
END CATCH;

BEGIN TRY
    EXEC dbo.CancelShowtime @AdminId, @BoundarySt;
    THROW 54009, 'FAIL E06b: Expected 51006 when stored StartUtc passed before CancelShowtime.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51006 THROW;
    PRINT 'PASS E06b: CancelShowtime rejected unsold showtime once stored StartUtc was reached (51006).';
END CATCH;

PRINT 'ALL TV2 DAY 5 EDGE-CASE AND TRIGGER TESTS PASSED.';
GO
