# CineBook Database Scripts – Run Order & TV2 Day 2 Handoff

All scripts target Microsoft SQL Server (compatibility level `130+` for `OPENJSON`) and strictly implement the finalized Day 1 schema in [docs/database-design.md](../docs/database-design.md) and [docs/data-dictionary.md](../docs/data-dictionary.md) (14 tables, 58 columns).

Schema, index, seed, procedure, trigger, and security scripts intentionally omit `USE CineBook;` so the exact same scripts can run against either `CineBook` or a disposable test database (`CineBook_Test`). Each script guards against accidental execution in `master`, `tempdb`, `model`, or `msdb`.

## 1. Execution Order

### Quick path for TV1 (3-table Authentication-only setup)
If TV1 only initializes the 3 Authentication tables (`dbo.Users`, `dbo.Roles`, `dbo.UserRoles`) before the remaining 11 tables are loaded:

1. `database/schema/00_create_database.sql` (or `database/tests/00_create_test_database.sql` for `CineBook_Test`)
2. `database/schema/01_auth_tables.sql`
3. `database/seed/01_seed_auth.sql`
4. `database/security/00_tv1_auth_only_grants_template.sql` (minimum least-privilege grants for those 3 tables only)

### Full database initialization order (TV1–TV4)
Run in the following exact dependency order against the target database (`CineBook` or `CineBook_Test`):

| Step | Script | Contents |
|---:|---|---|
| 1 | `database/schema/00_create_database.sql` | Creates `CineBook` (run against `master`) |
| 2 | `database/schema/01_auth_tables.sql` | `Users`, `Roles`, `UserRoles` (CI username, binary `RoleCode` CHECK, `IsActive` default `1`) |
| 3 | `database/schema/02_cinema_tables.sql` | `Movies`, `Genres`, `MovieGenres`, `Rooms`, `SeatTypes`, `Seats`, `Showtimes`, `ShowtimeSeats` (with composite FKs & supporting UNIQUE keys) |
| 4 | `database/schema/03_booking_payment_tables.sql` | `Bookings`, `Tickets`, `Payments` (with composite FKs & lifetime unique `(BookingId, PaymentType)`) |
| 5 | `database/indexes/01_integrity_indexes.sql` | Required filtered unique index `UX_Tickets_ActiveSeat` on `Tickets (ShowtimeId, SeatId) WHERE Status = 'CONFIRMED'` |
| 6 | `database/seed/01_seed_auth.sql` | 3 roles (`ADMIN`, `STAFF`, `CUSTOMER`) + 4 active demo accounts (BCrypt hashes; refuses to grant roles to conflicting pre-existing accounts) |
| 7 | `database/seed/02_seed_cinema_catalog.sql` | 2 seat types (`STANDARD`, `VIP`), 6 genres, 9 movies, 21 `MovieGenres`, 3 rooms, 120 seats (40/room) |
| 8 | `database/procedures/01_showtime_procedures.sql` | `dbo.CreateShowtime`, `dbo.UpdateShowtime`, `dbo.CancelShowtime` |
| 9 | `database/triggers/01_showtime_triggers.sql` | `dbo.trg_Showtimes_EnforceScheduleIntegrity` (table-level defense for BR22/BR26/BR27/BR53) |
| 10 | `database/seed/03_seed_demo_showtimes.sql` | 18 future demo showtimes + 720 `ShowtimeSeats` created transactionally via `dbo.CreateShowtime` |
| 11 | `database/security/01_tv2_app_role_grants_template.sql` | Least-privilege `cinebook_app_role` grants across all 14 tables + TV2 scheduling procedures (no `db_owner`, no hardcoded passwords) |

> **Note for TV4:** Performance candidate indexes are intentionally excluded from `01_integrity_indexes.sql` so TV4 has a clean baseline for Day 5 index benchmarking.

## 2. Creating a Disposable Test Database (`CineBook_Test`)

Run from the repository root in PowerShell (adjust `-S` for your SQL Server instance, e.g. `localhost,1433` or `.\SQLEXPRESS`):

```powershell
$server = '.\SQLEXPRESS'

# 1. Create clean disposable CineBook_Test
sqlcmd -S $server -d master -E -C -b -i database\tests\00_create_test_database.sql

# 2. Apply schema, integrity index, seed, procedures, trigger, and role grants
$scripts = @(
  'database\schema\01_auth_tables.sql',
  'database\schema\02_cinema_tables.sql',
  'database\schema\03_booking_payment_tables.sql',
  'database\indexes\01_integrity_indexes.sql',
  'database\seed\01_seed_auth.sql',
  'database\seed\02_seed_cinema_catalog.sql',
  'database\procedures\01_showtime_procedures.sql',
  'database\triggers\01_showtime_triggers.sql',
  'database\seed\03_seed_demo_showtimes.sql',
  'database\security\01_tv2_app_role_grants_template.sql'
)
foreach ($f in $scripts) {
  sqlcmd -S $server -d CineBook_Test -E -C -b -i $f
  if ($LASTEXITCODE -ne 0) { throw "Failed at $f" }
}

# 3. Run TV2 constraint, procedure, and trigger verification suites
sqlcmd -S $server -d CineBook_Test -E -C -b -i database\tests\01_verify_schema_and_constraints.sql
sqlcmd -S $server -d CineBook_Test -E -C -b -i database\tests\02_test_showtime_procedures.sql
```

## 3. Seeded Demo Accounts & Safety Guarantees

Only BCrypt (`$2a$10`) hashes generated with Spring Security `BCryptPasswordEncoder` are stored in `database/seed/01_seed_auth.sql`. Do not reuse demo credentials outside local development, and never commit SQL Server login passwords.

| Username | Role | Full Name | Local Demo Password |
|---|---|---|---|
| `admin` | `ADMIN` | CineBook Administrator | `AdminDemo123!` |
| `staff01` | `STAFF` | Counter Staff 01 | `StaffDemo123!` |
| `customer01` | `CUSTOMER` | Nguyen Van A | `CustomerDemo123!` |
| `customer02` | `CUSTOMER` | Tran Thi B | `CustomerDemo123!` |

**Re-run safety (`01_seed_auth.sql`):**
- Re-running `01_seed_auth.sql` on an already-seeded database where all 4 demo accounts match the canonical hashes, active state, and exact expected roles is an **idempotent no-op**.
- Roles are granted **only** to rows newly inserted during that run (`OUTPUT INSERTED`).
- If a pre-existing account already uses one of the demo usernames (`admin`, `staff01`, `customer01`, `customer02`) with different credentials, inactive status, or mismatched/missing roles, `01_seed_auth.sql` rolls back and raises error `50001` (`AUTH_SEED_CONFLICT`) rather than escalating privileges on the existing account.

## 4. Least-Privilege SQL Server Permissions Guide

Do **not** grant `db_owner` to the Spring Boot runtime account (`cinebook_app`), and never commit its SQL Server login password to GitHub.

### 4.1. Minimum Authentication Permissions for TV1 (3-Table-Only Setup)
When only `dbo.Users`, `dbo.Roles`, and `dbo.UserRoles` have been initialized:

1. Locally in SSMS (or `sqlcmd` using an admin session), create the SQL Login `cinebook_app` with a local password stored only in your environment (`$env:DB_PASSWORD`) and map it to database user `cinebook_app` in the target database:
   ```sql
   -- Run locally (never commit real passwords)
   -- In master: CREATE LOGIN cinebook_app WITH PASSWORD = '<local-strong-password>';
   -- In CineBook (or CineBook_Test):
   CREATE USER cinebook_app FOR LOGIN cinebook_app;
   ```
2. Run `database/security/00_tv1_auth_only_grants_template.sql` against that database. It creates `cinebook_app_role`, maps `cinebook_app` into it, and grants **only** the minimum statements needed by `AccountRepository`:
   ```sql
   GRANT SELECT, INSERT ON dbo.Users     TO cinebook_app_role;
   GRANT SELECT         ON dbo.Roles     TO cinebook_app_role;
   GRANT SELECT, INSERT ON dbo.UserRoles TO cinebook_app_role;
   ```
   - `SELECT` on `dbo.Users`, `dbo.Roles`, `dbo.UserRoles` supports login (`loadUserByUsername`) and active-account session checks (`isActive`).
   - `INSERT` on `dbo.Users` and `dbo.UserRoles` supports public `CUSTOMER` registration (`insertUser`, `assignCustomer`).
   - No `UPDATE`, `DELETE`, or `db_owner` permissions are granted to the runtime principal.
3. **Disposable test DB cleanup for `SqlServerRegistrationTests`:** TV1's `SqlServerRegistrationTests` cleans up its synthetic `tv1-*` test rows via `DELETE FROM dbo.UserRoles` and `DELETE FROM dbo.Users`. Grant those two `DELETE` statements **only** on a disposable test database (e.g. `CineBook_Test`) to your test login—never on the demo/production `CineBook` database:
   ```sql
   -- Disposable CineBook_Test ONLY:
   GRANT DELETE ON dbo.UserRoles TO cinebook_app_role;
   GRANT DELETE ON dbo.Users     TO cinebook_app_role;
   ```

### 4.2. Full TV1 + TV2 Day 2 Permissions (All 14 Tables + Showtime Procedures)
Once all 14 tables and TV2 procedures are installed, run `database/security/01_tv2_app_role_grants_template.sql`. In addition to the 3 auth tables above, it grants:
- `SELECT, INSERT, UPDATE` on `dbo.Movies`; `SELECT, INSERT, DELETE` on `dbo.MovieGenres`; `SELECT` on `dbo.Genres`, `dbo.SeatTypes`; `SELECT, INSERT` on `dbo.Rooms`, `dbo.Seats`
- `SELECT` only on `dbo.Showtimes`, `dbo.ShowtimeSeats`, `dbo.Bookings`, `dbo.Tickets`, `dbo.Payments`
- `EXECUTE` on `dbo.CreateShowtime`, `dbo.UpdateShowtime`, `dbo.CancelShowtime` (SQL Server ownership chaining permits writes inside these `dbo` procedures without direct table DML)

As TV3 and TV4 add booking procedures and reporting views, TV1 will extend `cinebook_app_role` with `EXECUTE` on `dbo.CreateBooking`, `dbo.CancelBookingAndRefund`, and `SELECT` on TV4's reporting views.

## 5. Re-Preparing Valid Demo Showtimes Prior to the Defense Date

`database/seed/03_seed_demo_showtimes.sql` anchors its 18 demo showtimes to tomorrow (`DATEADD(day, 1, SYSUTCDATETIME())`) and skips execution if `dbo.Showtimes` already contains rows. If the database was seeded days earlier (e.g. on Day 2) and the defense takes place later (e.g. Day 7), earlier showtimes will have passed (`StartUtc <= SYSUTCDATETIME()`) and will no longer be eligible for booking, updating, or cancellation (BR25–BR27).

Before Day 6 rehearsal / Day 7 defense, re-prepare valid future showtimes using one of the two supported workflows below:

### Option A (Recommended for clean defense DB & Day 6 backup) – Full clean rebuild
Rebuild the demo database from scratch right before Day 6 rehearsal/backup so every script is verified in order and all 18 seeded showtimes fall cleanly after the defense date:

1. Drop and recreate the demo database (or build a fresh DB via `00_create_database.sql`), then run Steps 2–11 from Section 1 in order.
2. `03_seed_demo_showtimes.sql` will automatically schedule 18 valid future showtimes starting tomorrow at `02:00 UTC` (`09:00 Asia/Ho_Chi_Minh`) across `ROOM-01`–`ROOM-03` with 40 active `ShowtimeSeats` each.
3. Run TV3/TV4 demo fixtures if needed, verify all future showtimes have `StartUtc > SYSUTCDATETIME()`, and take TV4's Day 6 backup.

### Option B (Keep existing historical bookings/revenue data) – Add fresh future showtimes via `dbo.CreateShowtime`
If the demo database already holds historical `Bookings`, `Tickets`, and `Payments` needed for TV4's revenue report demo, **do NOT delete sold showtimes** (prohibited by BR26/BR27, foreign keys, and `trg_Showtimes_EnforceScheduleIntegrity`):

1. **Optional cleanup of expired unsold showtimes only:** If you want to clear old unsold demo slots first, delete only `Showtimes` that have zero `Bookings` and zero `Tickets` (remove child `ShowtimeSeats` first):
   ```sql
   DELETE ss
   FROM dbo.ShowtimeSeats ss
   JOIN dbo.Showtimes s ON s.ShowtimeId = ss.ShowtimeId
   WHERE s.StartUtc <= SYSUTCDATETIME()
     AND NOT EXISTS (SELECT 1 FROM dbo.Bookings b WHERE b.ShowtimeId = s.ShowtimeId)
     AND NOT EXISTS (SELECT 1 FROM dbo.Tickets  t WHERE t.ShowtimeId = s.ShowtimeId);

   DELETE s
   FROM dbo.Showtimes s
   WHERE s.StartUtc <= SYSUTCDATETIME()
     AND NOT EXISTS (SELECT 1 FROM dbo.Bookings b WHERE b.ShowtimeId = s.ShowtimeId)
     AND NOT EXISTS (SELECT 1 FROM dbo.Tickets  t WHERE t.ShowtimeId = s.ShowtimeId);
   ```
   *(If `dbo.Showtimes` is now completely empty, you may re-run `database/seed/03_seed_demo_showtimes.sql` directly.)*
2. **Schedule fresh defense-window showtimes without touching history:** When historical showtimes remain in `dbo.Showtimes`, schedule new future slots for the defense day (and the next day) directly via `dbo.CreateShowtime` so every new showtime respects the 15-minute gap and snapshots active `ShowtimeSeats`:
   ```sql
   DECLARE @AdminId int = (SELECT UserId FROM dbo.Users WHERE Username = N'admin');
   DECLARE @MovieId int = (SELECT MovieId FROM dbo.Movies WHERE Title = N'Interstellar');
   DECLARE @RoomId  int = (SELECT RoomId  FROM dbo.Rooms  WHERE RoomCode = N'ROOM-01');
   -- Example: tomorrow 12:00 UTC (19:00 Asia/Ho_Chi_Minh), safely > 30 min in the future for booking & cancel demos
   DECLARE @StartUtc datetime2(3) = DATEADD(hour, 12, CAST(DATEADD(day, 1, CAST(SYSUTCDATETIME() AS date)) AS datetime2(3)));

   EXEC dbo.CreateShowtime
       @ActorId       = @AdminId,
       @MovieId       = @MovieId,
       @RoomId        = @RoomId,
       @StartUtc      = @StartUtc,
       @StandardPrice = 75000,
       @VipPrice      = 110000;
   ```
3. Verify that your demo showtimes are strictly future (and at least 35+ minutes ahead of the live demo time if demonstrating customer cancellation's 30-minute rule):
   ```sql
   SELECT ShowtimeId, MovieId, RoomId, StartUtc, EndUtc, Status
   FROM dbo.Showtimes
   WHERE Status = 'SCHEDULED'
     AND StartUtc > DATEADD(minute, 35, SYSUTCDATETIME())
   ORDER BY StartUtc, RoomId;
   ```

## TV4 Day 2 reporting

From the repository root, create a dedicated `CineBook_Reporting_Test` database and apply the full TV2 initialization sequence above to it, starting with the auth tables. Use an otherwise empty payment ledger for the December 1–3 fixture dates. The SQLCMD includes in the verification script resolve relative to the repository root.

```powershell
$reportDb = 'CineBook_Reporting_Test'
$scripts = 'database/views/01_revenue_ledger.sql',
           'database/tests/03_reporting_fixture.sql',
           'database/tests/04_verify_reporting.sql'
foreach ($script in $scripts) {
    sqlcmd -S localhost -E -C -b -d $reportDb -i $script
    if ($LASTEXITCODE -ne 0) { throw "Failed to run $script" }
}
```

Rerun the same sequence to verify again. The fixture reserves room TV4-RECON atomically and verification checks its existing data. The test suite temporarily isolates subsets of its payments and rolls back each scenario. Use a setup account for fixture and verification.

For Day 3, bind local midnight on `from` and midnight on `to.plusDays(1)` in Asia/Ho_Chi_Minh as UTC datetime2(3) parameters. Pass these to the statements in `queries/01_daily_revenue.sql` and `queries/02_movie_revenue.sql` as @FromUtc and @ToUtcExclusive (use bound JDBC placeholders). The first row has a NULL date or movieId and carries the three header totals. Map the remaining rows to the API items. TV1 should apply `GRANT SELECT ON OBJECT::dbo.RevenueLedger TO cinebook_app_role;` after view installation. The movie query also uses the existing SELECT grants on Bookings, Showtimes and Movies.

[Day 2 evidence and benchmark parameters](../docs/evidence/tv4-day2-sql-reporting.md)

For the Day 3 backend, apply `database/security/02_tv4_reporting_grant.sql` after installing the view and the TV2 application role. See the [HTTP integration results and frontend handoff](../docs/evidence/tv4-day3-reporting-api.md).
