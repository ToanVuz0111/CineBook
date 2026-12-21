# TV2 Days 5–6 – Concurrency, Clean Rebuild & Schema Audit Evidence

- **Branch:** `feature/cinema-management` (synced with `origin/develop` at `ad7af67` — includes all 4 members' Day 4 merges: PR #12 TV2, PR #13 TV3, PR #14 TV1, PR #15 TV4)
- **Owner:** TV2 (Database Design & Cinema Management)
- **Execution Date (Local):** 2026-12-19 (`+07:00`)
- **SQL Server Instance:** `localhost:1433` (`.\SQLEXPRESS`, Microsoft SQL Server 2025 Express `17.0.1000.7`, compat `170`, Mixed Mode enabled)
- **Runtime / Build:** Java 25.0.2 (`jbr-25.0.2`), Spring Boot 4.2.0, Maven Wrapper (`backend/mvnw.cmd`)

---

## 1. Day 6 Clean Database Rebuild & Automated Schema Audit (`CineBook_Test_TV2_Clean`)

Dropped and recreated a brand-new disposable database `CineBook_Test_TV2_Clean`, executed **all 14 initialization scripts** from `database/README.md` in exact dependency order (all exited `0`), then ran `database/tests/06_audit_schema_vs_docs.sql` and a least-privilege runtime check:

### 1.1. Schema-vs-Docs Reconciliation (`06_audit_schema_vs_docs.sql`) — **PASS**
Reconciled `sys.*` metadata directly against `docs/database-design.md`, `docs/data-dictionary.md`, `docs/normalization.md`, and `docs/diagrams/erd.md`:

```text
AuditedDatabase         TablesCount ColumnsCount PrimaryKeys UniqueConstraints ForeignKeys CheckConstraints ContractProcedures TriggersVerified ReportingViewsVerified
----------------------- ----------- ------------ ----------- ----------------- ----------- ---------------- ------------------ ---------------- ----------------------
CineBook_Test_TV2_Clean 14          58           14          11                16          20               5                  1                1
PASS AUDIT: 14 tables, 58 columns, collations, composite FKs, UX_Tickets_ActiveSeat, 5 procedures, 1 trigger, and RevenueLedger all match docs.
```

Verified:
- Exact 14 tables and 58 columns with exact per-table column counts.
- `Users.Username` uses `Latin1_General_100_CI_AS`; all 7 coded status/type columns use `Latin1_General_100_BIN2`.
- All 16 FKs use `ON DELETE NO ACTION` and `ON UPDATE NO ACTION`; all 4 two-column composite FKs exist on `ShowtimeSeats` and `Tickets`.
- Filtered unique index `UX_Tickets_ActiveSeat` (`WHERE Status = 'CONFIRMED'`) exists on `dbo.Tickets`.
- All 5 stored procedures (`CreateShowtime`, `UpdateShowtime`, `CancelShowtime`, `CreateBooking`, `CancelBookingAndRefund`), 1 trigger (`trg_Showtimes_EnforceScheduleIntegrity`), and 1 reporting view (`RevenueLedger`) exist in `dbo`.

### 1.2. Least-Privilege Runtime Verification (`cinebook_app_role`) — **PASS**
Using a temporary database user (`tv2_runtime_probe`) mapped **only** to `cinebook_app_role` (dropped after test):

```text
IsDbOwner DirectInsertShowtimes DirectUpdateShowtimes DirectDeleteShowtimes DirectInsertShowtimeSeats ExecCreateShowtime ExecUpdateShowtime ExecCancelShowtime
--------- --------------------- --------------------- --------------------- ------------------------- ------------------ ------------------ ------------------
0         0                     0                     0                     0                         1                  1                  1
ShowtimeId LeastPrivCancelStatus
---------- ---------------------
19         CANCELLED
PASS: Least-privilege cinebook_app_role verified (0 direct write perms on Showtimes/ShowtimeSeats; all 3 procedures succeeded).
```

---

## 2. Day 5 Full Constraint, Edge-Case & Trigger SQL Suites (`CineBook_Test_TV2_Clean`)

| Script | Assertions | Status | Highlights |
|---|---:|---|---|
| `database/tests/01_verify_schema_and_constraints.sql` | 15 / 15 | **PASS** | 14 tables/58 columns, CI username, BIN2 CHECKs, `DurationMinutes > 0`, duplicate RoomCode/SeatCode, composite FKs on `ShowtimeSeats` & `Tickets`, `UX_Tickets_ActiveSeat` duplicate reject + cancel resale, `Payments` CHECK & unique refund |
| `database/tests/02_test_showtime_procedures.sql` | 19 / 19 | **PASS** | `51001`–`51007` error mapping, 14-min gap rejected vs exact 15-min gap accepted (before & after), room move rebuilding `ShowtimeSeats`, cancelled ticket history freeze (BR26/BR27), already-started rejection, trigger blocking direct `UPDATE` |
| `database/tests/05_test_tv2_day5_edge_cases.sql` | 10 / 10 | **PASS** | Inactive movie (`51003`) & inactive room (`51004`) rejected on create & update, inactive seat excluded from `ShowtimeSeats` snapshot, trigger blocking direct `INSERT` 14-min gap (`51006`) & allowing exact 15-min gap, direct `DELETE` on sold showtime blocked (`547`), `WAITFOR DELAY` past stored `StartUtc` rejected with `51006` on both `UpdateShowtime` (even with future proposal) & `CancelShowtime` |

---

## 3. Day 5 Multi-Session Showtime Concurrency Suite (`run_showtime_concurrency.ps1`)

Executed via two parallel `sqlcmd` sessions against `CineBook_Test_TV2_Clean`:

| ID | Scenario | Observed Result | Status |
|---|---|---|---|
| **S1** | 2 sessions call `dbo.CreateShowtime` concurrently in an empty room with a 14-min gap overlap | `SessionA ExitCode=0`; `SessionB ExitCode=1` (`Msg 51006 SHOWTIME_CONFLICT`) — exactly 1 committed | **PASS** |
| **S2** | 2 sessions call `dbo.CreateShowtime` concurrently in the same room with an exact 15-min gap | `SessionA ExitCode=0`; `SessionB ExitCode=0` — both committed cleanly | **PASS** |
| **S3** | 2 sessions call `dbo.UpdateShowtime` concurrently swapping rooms (`Room A → Room B` vs `Room B → Room A`) | `SessionA ExitCode=0`; `SessionB ExitCode=0` — **0 deadlocks**, showtimes `36` & `37` swapped rooms and rebuilt `ShowtimeSeats` | **PASS** |
| **S4** | 2 sessions race `dbo.UpdateShowtime` (room move `A → C`) vs `dbo.CancelShowtime` on the same showtime | **0 deadlocks**; `Update` moved room first, `Cancel` re-locked new room and cancelled cleanly (`Status = CANCELLED`) | **PASS** |
| **B18 / B19** | Cross-module `CreateBooking` vs `UpdateShowtime` / `CancelShowtime` (both lock orders) | Verified **PASS** in TV3 `docs/evidence/tv3-day2-booking-sql.md` & `tv3-day3-booking-implementation.md` against TV2's procedures | **PASS** |

---

## 4. Full Integrated Maven & Live SQL Server Tests (Post-Day 4 Merge `ad7af67`)

### 4.1. Clean Maven Suite (`backend/mvnw.cmd clean test`, `-Dmaven.compiler.showDeprecation=true`)
- **Build:** `BUILD SUCCESS` (0 deprecation warnings)
- **Summary:** `Tests run: 111, Failures: 0, Errors: 0, Skipped: 15` (`96` passed across TV1, TV2, TV3, TV4):
  - TV1: `AuthApiTests` (7), `SecurityFoundationTests` (39), `CinebookApplicationTests` (1) — **47/47 PASS**
  - TV2: `MovieApiTests` (8), `RoomApiTests` (4), `ShowtimeApiTests` (5) — **17/17 PASS**
  - TV3: `BookingApiTests` (30), `BookingServiceTests` (2) — **32/32 PASS**
  - SQL-gated skipped in default run (15): TV2 (5, run live below), TV1 `SqlServerRegistrationTests` (2, TV1 scope), TV3 `BookingSqlServerTests` (2, TV3 scope), TV4 `SqlServerReportingTests` (5) & `BookingRevenueSqlServerTests` (1, TV4 scope).

### 4.2. Live SQL Server Integration & Concurrency Tests (`CineBook_Test`)
- **Command:** `CINEBOOK_SQL_TESTS=true`, `DB_URL=jdbc:sqlserver://localhost:1433;databaseName=CineBook_Test;encrypt=true;trustServerCertificate=true`, `DB_USERNAME=cinebook_test`, `.\mvnw.cmd test '-Dtest=CinemaSqlServerTests,ShowtimeSqlServerTests'`
- **Result:** `BUILD SUCCESS` — **`Tests run: 5, Failures: 0, Errors: 0, Skipped: 0`**
  - `CinemaSqlServerTests`: **2/2 PASS**
  - `ShowtimeSqlServerTests`: **3/3 PASS** (including `@BeforeEach requireTestDatabase()`, 2-thread `CreateShowtime` race, and new `concurrentOppositeRoomMovesAndUpdateVsCancelHaveZeroDeadlocks` test!)

---

## 5. Day 7 Defense Materials Prepared

- [presentation/tv2-cinema-management-demo.md](../../presentation/tv2-cinema-management-demo.md): Slide-by-slide outline (ERD, 3NF + 3 justified exceptions, constraints, `sp_getapplock` protocol & trigger), live 3–4 minute UI + SSMS demo runbook, and defense Q&A cheat sheet.
