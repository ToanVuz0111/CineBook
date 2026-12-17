# CineBook Database Scripts – Run Order & TV2 Day 2 Handoff

All scripts target Microsoft SQL Server (compatibility level `130+` for `OPENJSON`) and strictly implement the finalized Day 1 schema in [docs/database-design.md](../docs/database-design.md) and [docs/data-dictionary.md](../docs/data-dictionary.md) (14 tables, 58 columns).

Schema, index, seed, procedure, trigger, and security scripts intentionally omit `USE CineBook;` so the exact same scripts can run against either `CineBook` or a disposable test database (`CineBook_Test`). Each script guards against accidental execution in `master`, `tempdb`, `model`, or `msdb`.

## 1. Execution Order

### Quick path for TV1 (Authentication-only unblock)
If TV1 only needs the 3 Authentication tables and role/account seeds immediately:

1. `database/schema/00_create_database.sql` (or `database/tests/00_create_test_database.sql` for `CineBook_Test`)
2. `database/schema/01_auth_tables.sql`
3. `database/seed/01_seed_auth.sql`

### Full database initialization order (TV1–TV4)
Run in the following exact dependency order against the target database (`CineBook` or `CineBook_Test`):

| Step | Script | Contents |
|---:|---|---|
| 1 | `database/schema/00_create_database.sql` | Creates `CineBook` (run against `master`) |
| 2 | `database/schema/01_auth_tables.sql` | `Users`, `Roles`, `UserRoles` (CI username, binary `RoleCode` CHECK, `IsActive` default `1`) |
| 3 | `database/schema/02_cinema_tables.sql` | `Movies`, `Genres`, `MovieGenres`, `Rooms`, `SeatTypes`, `Seats`, `Showtimes`, `ShowtimeSeats` (with composite FKs & supporting UNIQUE keys) |
| 4 | `database/schema/03_booking_payment_tables.sql` | `Bookings`, `Tickets`, `Payments` (with composite FKs & lifetime unique `(BookingId, PaymentType)`) |
| 5 | `database/indexes/01_integrity_indexes.sql` | Required filtered unique index `UX_Tickets_ActiveSeat` on `Tickets (ShowtimeId, SeatId) WHERE Status = 'CONFIRMED'` |
| 6 | `database/seed/01_seed_auth.sql` | 3 roles (`ADMIN`, `STAFF`, `CUSTOMER`) + 4 active demo accounts (BCrypt hashes) |
| 7 | `database/seed/02_seed_cinema_catalog.sql` | 2 seat types (`STANDARD`, `VIP`), 6 genres, 9 movies, 21 `MovieGenres`, 3 rooms, 120 seats (40/room) |
| 8 | `database/procedures/01_showtime_procedures.sql` | `dbo.CreateShowtime`, `dbo.UpdateShowtime`, `dbo.CancelShowtime` |
| 9 | `database/triggers/01_showtime_triggers.sql` | `dbo.trg_Showtimes_EnforceScheduleIntegrity` (table-level defense for BR22/BR26/BR27/BR53) |
| 10 | `database/seed/03_seed_demo_showtimes.sql` | 18 future demo showtimes + 720 `ShowtimeSeats` created transactionally via `dbo.CreateShowtime` |
| 11 | `database/security/01_tv2_app_role_grants_template.sql` | Least-privilege `cinebook_app_role` grants (no `db_owner`, no hardcoded passwords) |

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

## 3. Seeded Demo Accounts

Only BCrypt (`$2a$10`) hashes generated with Spring Security `BCryptPasswordEncoder` are stored in `database/seed/01_seed_auth.sql`. Do not reuse demo credentials outside local development, and never commit SQL Server login passwords.

| Username | Role | Full Name | Local Demo Password |
|---|---|---|---|
| `admin` | `ADMIN` | CineBook Administrator | `AdminDemo123!` |
| `staff01` | `STAFF` | Counter Staff 01 | `StaffDemo123!` |
| `customer01` | `CUSTOMER` | Nguyen Van A | `CustomerDemo123!` |
| `customer02` | `CUSTOMER` | Tran Thi B | `CustomerDemo123!` |

## 4. Least-Privilege SQL Server Permissions Guide

Do **not** grant `db_owner` to the Spring Boot runtime account (`cinebook_app`), and never commit its SQL Server login password to GitHub.

1. Locally in SSMS (or `sqlcmd` using an admin session), create a SQL Login `cinebook_app` with a local password stored only in your local environment (`$env:DB_PASSWORD`) and map it to a database user `cinebook_app` in `CineBook` (and `CineBook_Test` if running `SqlServerRegistrationTests`).
2. Run `database/security/01_tv2_app_role_grants_template.sql` against the target database. It creates `cinebook_app_role` with:
   - `SELECT, INSERT` on `dbo.Users`, `dbo.UserRoles`; `SELECT` on `dbo.Roles`
   - `SELECT, INSERT, UPDATE` on `dbo.Movies`; `SELECT, INSERT, DELETE` on `dbo.MovieGenres`; `SELECT` on `dbo.Genres`, `dbo.SeatTypes`; `SELECT, INSERT` on `dbo.Rooms`, `dbo.Seats`
   - `SELECT` only on `dbo.Showtimes`, `dbo.ShowtimeSeats`, `dbo.Bookings`, `dbo.Tickets`, `dbo.Payments`
   - `EXECUTE` on `dbo.CreateShowtime`, `dbo.UpdateShowtime`, `dbo.CancelShowtime` (SQL Server ownership chaining permits writes inside these `dbo` procedures without direct table DML)
3. As TV3 and TV4 add booking procedures and reporting views, TV1 will extend `cinebook_app_role` with `EXECUTE` on `dbo.CreateBooking`, `dbo.CancelBookingAndRefund`, and `SELECT` on TV4's reporting views.
4. Note for TV1's `SqlServerRegistrationTests`: that test cleans up its own synthetic `tv1-*` rows via `DELETE FROM dbo.UserRoles` / `DELETE FROM dbo.Users`, so run it against a dedicated test DB (`CineBook_Test`) with a test principal that has cleanup `DELETE` permission on `dbo.UserRoles` and `dbo.Users`.
