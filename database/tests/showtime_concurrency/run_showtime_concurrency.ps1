param(
    [string]$Server = 'localhost,1433',
    [string]$Database = 'CineBook_Test'
)

$ErrorActionPreference = 'Stop'

if ($Database -in @('master', 'tempdb', 'model', 'msdb', 'CineBook')) {
    throw "Refusing to run concurrency tests against '$Database'. Use a disposable test database."
}

function Invoke-SqlScalar([string]$Query) {
    $out = & sqlcmd -S $Server -d $Database -E -C -b -h -1 -W -Q "SET NOCOUNT ON; $Query"
    if ($LASTEXITCODE -ne 0) { throw "SQL query failed: $out" }
    return ($out | Where-Object { $_ -and $_.Trim() -ne '' } | Select-Object -First 1).Trim()
}

function Run-ParallelSql([string]$SqlA, [string]$SqlB) {
    $jA = Start-Job -ScriptBlock {
        param($srv, $db, $q)
        $res = & sqlcmd -S $srv -d $db -E -C -b -Q $q 2>&1
        [pscustomobject]@{ Session = 'SessionA'; ExitCode = $LASTEXITCODE; Output = ($res -join "`n") }
    } -ArgumentList $Server, $Database, $SqlA

    $jB = Start-Job -ScriptBlock {
        param($srv, $db, $q)
        $res = & sqlcmd -S $srv -d $db -E -C -b -Q $q 2>&1
        [pscustomobject]@{ Session = 'SessionB'; ExitCode = $LASTEXITCODE; Output = ($res -join "`n") }
    } -ArgumentList $Server, $Database, $SqlB

    $results = Wait-Job $jA, $jB | Receive-Job
    Remove-Job $jA, $jB
    return $results
}

Write-Host "=== Setting up isolated concurrency rooms & movie in $Database ==="
$setup = @"
SET NOCOUNT ON;
DECLARE @Std int = (SELECT SeatTypeId FROM dbo.SeatTypes WHERE TypeCode = 'STANDARD');
DECLARE @Vip int = (SELECT SeatTypeId FROM dbo.SeatTypes WHERE TypeCode = 'VIP');
DECLARE @MovieId int, @RoomA int, @RoomB int, @RoomC int;

INSERT INTO dbo.Movies (Title, DurationMinutes, ReleaseDate, IsActive)
VALUES (N'TV2-Race-Film-90m', 90, '2026-01-01', 1);
SET @MovieId = SCOPE_IDENTITY();

INSERT INTO dbo.Rooms (RoomCode, IsActive) VALUES (N'RACE-A-' + LEFT(CAST(NEWID() AS nvarchar(36)), 8), 1);
SET @RoomA = SCOPE_IDENTITY();
INSERT INTO dbo.Rooms (RoomCode, IsActive) VALUES (N'RACE-B-' + LEFT(CAST(NEWID() AS nvarchar(36)), 8), 1);
SET @RoomB = SCOPE_IDENTITY();
INSERT INTO dbo.Rooms (RoomCode, IsActive) VALUES (N'RACE-C-' + LEFT(CAST(NEWID() AS nvarchar(36)), 8), 1);
SET @RoomC = SCOPE_IDENTITY();

INSERT INTO dbo.Seats (RoomId, SeatCode, SeatTypeId, IsActive)
VALUES
    (@RoomA, N'A01', @Std, 1), (@RoomA, N'A02', @Vip, 1),
    (@RoomB, N'B01', @Std, 1), (@RoomB, N'B02', @Vip, 1),
    (@RoomC, N'C01', @Std, 1), (@RoomC, N'C02', @Vip, 1);

SELECT CAST(@MovieId AS varchar(20)) + ',' + CAST(@RoomA AS varchar(20)) + ',' + CAST(@RoomB AS varchar(20)) + ',' + CAST(@RoomC AS varchar(20));
"@
$ids = (Invoke-SqlScalar $setup).Split(',')
$movieId = [int]$ids[0]
$roomA   = [int]$ids[1]
$roomB   = [int]$ids[2]
$roomC   = [int]$ids[3]
$adminId = [int](Invoke-SqlScalar "SELECT UserId FROM dbo.Users WHERE Username = N'admin'")
$staffId = [int](Invoke-SqlScalar "SELECT UserId FROM dbo.Users WHERE Username = N'staff01'")

$dayBase = (Get-Date).ToUniversalTime().AddDays(90).Date

# --- S1: Concurrent CreateShowtime in empty room (14-min gap overlap race) ---
Write-Host "`n=== S1: Concurrent CreateShowtime in empty room (14-min gap conflict race) ==="
$s1StartA = $dayBase.AddHours(10).ToString('yyyy-MM-ddTHH:mm:ss.000')
$s1StartB = $dayBase.AddHours(10).AddMinutes(104).ToString('yyyy-MM-ddTHH:mm:ss.000') # 90m + 14m = 104m (conflict!)
$r1 = Run-ParallelSql `
    "EXEC dbo.CreateShowtime $adminId, $movieId, $roomA, '$s1StartA', 70000, 100000;" `
    "EXEC dbo.CreateShowtime $staffId, $movieId, $roomA, '$s1StartB', 75000, 105000;"
$r1 | ForEach-Object { Write-Host "  $($_.Session) ExitCode=$($_.ExitCode)"; if ($_.ExitCode -ne 0) { Write-Host "    $($_.Output.Trim())" } }
$s1Pass = @($r1 | Where-Object { $_.ExitCode -eq 0 }).Count -eq 1 -and @($r1 | Where-Object { $_.ExitCode -ne 0 -and $_.Output -match '51006' }).Count -eq 1
if (-not $s1Pass) { throw "FAIL S1: Expected exactly 1 commit and 1 error 51006." }
Write-Host "PASS S1: Exactly 1 CreateShowtime committed; loser failed with 51006 SHOWTIME_CONFLICT."

# --- S2: Concurrent CreateShowtime with exact 15-minute gap ---
Write-Host "`n=== S2: Concurrent CreateShowtime with exact 15-minute cleaning gap ==="
$s2StartA = $dayBase.AddDays(1).AddHours(10).ToString('yyyy-MM-ddTHH:mm:ss.000')
$s2StartB = $dayBase.AddDays(1).AddHours(10).AddMinutes(105).ToString('yyyy-MM-ddTHH:mm:ss.000') # 90m + 15m = 105m (valid!)
$r2 = Run-ParallelSql `
    "EXEC dbo.CreateShowtime $adminId, $movieId, $roomB, '$s2StartA', 70000, 100000;" `
    "EXEC dbo.CreateShowtime $staffId, $movieId, $roomB, '$s2StartB', 75000, 105000;"
$r2 | ForEach-Object { Write-Host "  $($_.Session) ExitCode=$($_.ExitCode)" }
if (@($r2 | Where-Object { $_.ExitCode -eq 0 }).Count -ne 2) { throw "FAIL S2: Expected both exact-15-min creates to succeed." }
Write-Host "PASS S2: Both concurrent exact-15-minute CreateShowtime calls committed cleanly."

# --- S3: Opposite-direction room-move UpdateShowtime race (Room A <-> Room B) ---
Write-Host "`n=== S3: Concurrent opposite-direction UpdateShowtime room swap (deadlock-freedom) ==="
$s3SlotA = $dayBase.AddDays(2).AddHours(10).ToString('yyyy-MM-ddTHH:mm:ss.000')
$s3SlotB = $dayBase.AddDays(2).AddHours(13).ToString('yyyy-MM-ddTHH:mm:ss.000')
$stA = [int](Invoke-SqlScalar "DECLARE @t TABLE(ShowtimeId int, MovieId int, RoomId int, StartUtc datetime2(3), EndUtc datetime2(3), StandardPrice bigint, VipPrice bigint, Status varchar(10)); INSERT INTO @t EXEC dbo.CreateShowtime $adminId, $movieId, $roomA, '$s3SlotA', 70000, 100000; SELECT ShowtimeId FROM @t;")
$stB = [int](Invoke-SqlScalar "DECLARE @t TABLE(ShowtimeId int, MovieId int, RoomId int, StartUtc datetime2(3), EndUtc datetime2(3), StandardPrice bigint, VipPrice bigint, Status varchar(10)); INSERT INTO @t EXEC dbo.CreateShowtime $adminId, $movieId, $roomB, '$s3SlotB', 70000, 100000; SELECT ShowtimeId FROM @t;")

$r3 = Run-ParallelSql `
    "EXEC dbo.UpdateShowtime $adminId, $stA, $movieId, $roomB, '$s3SlotA', 80000, 115000;" `
    "EXEC dbo.UpdateShowtime $staffId, $stB, $movieId, $roomA, '$s3SlotB', 82000, 118000;"
$r3 | ForEach-Object { Write-Host "  $($_.Session) ExitCode=$($_.ExitCode)"; if ($_.ExitCode -ne 0) { Write-Host "    $($_.Output.Trim())" } }
if (@($r3 | Where-Object { $_.ExitCode -eq 0 }).Count -ne 2) { throw "FAIL S3: Expected both opposite room moves to succeed with zero deadlocks." }
$verifyS3 = Invoke-SqlScalar "SELECT CASE WHEN EXISTS(SELECT 1 FROM dbo.Showtimes WHERE ShowtimeId=$stA AND RoomId=$roomB) AND EXISTS(SELECT 1 FROM dbo.Showtimes WHERE ShowtimeId=$stB AND RoomId=$roomA) AND (SELECT COUNT(*) FROM dbo.ShowtimeSeats WHERE ShowtimeId=$stA AND RoomId=$roomB)=2 AND (SELECT COUNT(*) FROM dbo.ShowtimeSeats WHERE ShowtimeId=$stB AND RoomId=$roomA)=2 THEN 'OK' ELSE 'BAD' END"
if ($verifyS3 -ne 'OK') { throw "FAIL S3: Room swap ShowtimeSeats inventory mismatch." }
Write-Host "PASS S3: Opposite room moves (${stA}: A->B, ${stB}: B->A) completed with 0 deadlocks and rebuilt ShowtimeSeats."

# --- S4: Concurrent UpdateShowtime (moving room) vs CancelShowtime on same showtime ---
Write-Host "`n=== S4: Concurrent UpdateShowtime (room move) vs CancelShowtime on same showtime ==="
$s4Slot = $dayBase.AddDays(3).AddHours(10).ToString('yyyy-MM-ddTHH:mm:ss.000')
$stC = [int](Invoke-SqlScalar "DECLARE @t TABLE(ShowtimeId int, MovieId int, RoomId int, StartUtc datetime2(3), EndUtc datetime2(3), StandardPrice bigint, VipPrice bigint, Status varchar(10)); INSERT INTO @t EXEC dbo.CreateShowtime $adminId, $movieId, $roomA, '$s4Slot', 70000, 100000; SELECT ShowtimeId FROM @t;")

$r4 = Run-ParallelSql `
    "EXEC dbo.UpdateShowtime $adminId, $stC, $movieId, $roomC, '$s4Slot', 90000, 130000;" `
    "EXEC dbo.CancelShowtime $staffId, $stC;"
$r4 | ForEach-Object { Write-Host "  $($_.Session) ExitCode=$($_.ExitCode)"; if ($_.ExitCode -ne 0) { Write-Host "    $($_.Output.Trim())" } }
$deadlockS4 = @($r4 | Where-Object { $_.Output -match '1205' }).Count
if ($deadlockS4 -gt 0) { throw "FAIL S4: Deadlock detected." }
$finalStatusS4 = Invoke-SqlScalar "SELECT Status FROM dbo.Showtimes WHERE ShowtimeId = $stC"
$cancelOk = @($r4 | Where-Object { $_.Session -eq 'SessionB' -and $_.ExitCode -eq 0 }).Count -eq 1
$updateOk = @($r4 | Where-Object { $_.Session -eq 'SessionA' -and $_.ExitCode -eq 0 }).Count -eq 1
$updateConflict = @($r4 | Where-Object { $_.Session -eq 'SessionA' -and $_.Output -match '51006' }).Count -eq 1
if (-not ($cancelOk -and $finalStatusS4 -eq 'CANCELLED' -and ($updateOk -or $updateConflict))) {
    throw "FAIL S4: Unexpected outcome (cancelOk=$cancelOk, updateOk=$updateOk, updateConflict=$updateConflict, status=$finalStatusS4)."
}
$orderDesc = if ($updateConflict) { 'Cancel won first -> Update rejected with 51006' } else { 'Update moved room first -> Cancel re-locked new room and cancelled cleanly' }
Write-Host "PASS S4: Zero deadlocks; final Status=CANCELLED ($orderDesc)."

Write-Host "`nALL 4 SHOWTIME MULTI-SESSION CONCURRENCY SCENARIOS PASSED."
