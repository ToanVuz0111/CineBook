# TV2 Day 4 – Showtime Scheduling APIs, Shared UI & Concurrency Verification Evidence

- **Branch:** `feature/cinema-management`
- **Owner:** TV2 (Database Design & Cinema Management)
- **Execution Date (Local):** 2026-12-18 (`+07:00`)
- **Runtime / Build:** Java 25.0.2 (`jbr-25.0.2`), Spring Boot 4.2.0, Spring JdbcTemplate, Spring Security, Maven Wrapper (`backend/mvnw.cmd`)
- **Live SQL Server Target:** `localhost:1433` (`.\SQLEXPRESS`, SQL Server 2025 Express `17.0.1000.7`, compat `170`, Mixed Mode enabled), disposable `CineBook_Test` database with test-only principal `cinebook_test` (zero permissions on main `CineBook`).

---

## 1. Delivered P0 Showtime Endpoints (5/5 Day 4 Scope; 15/15 Total TV2 P0 APIs Complete)

| # | Method & Path | Access (`SecurityConfig`) | Stored Procedure / SQL | MockMvc | Live SQL / UI |
|---:|---|---|---|---|---|
| 1 | `GET /api/showtimes` | Public | Parameterized `SELECT` on `dbo.Showtimes` (`movieId`, `roomId`, local `Asia/Ho_Chi_Minh` `date` → half-open UTC `[fromUtc, toUtc)`, `status=SCHEDULED\|CANCELLED\|ALL`) | PASS | PASS |
| 2 | `GET /api/showtimes/{id}` | Public | Parameterized `SELECT` (`404 SHOWTIME_NOT_FOUND`) | PASS | PASS |
| 3 | `POST /api/showtimes` | `ADMIN`, `STAFF` + CSRF | `EXEC dbo.CreateShowtime` (no outer Spring `@Transactional`; SP owns `sp_getapplock` + tx) | PASS | PASS |
| 4 | `PUT /api/showtimes/{id}` | `ADMIN`, `STAFF` + CSRF | `EXEC dbo.UpdateShowtime` (no outer Spring `@Transactional`; room move rebuilds `ShowtimeSeats`) | PASS | PASS |
| 5 | `POST /api/showtimes/{id}/cancel` | `ADMIN`, `STAFF` + CSRF | `EXEC dbo.CancelShowtime` (no outer Spring `@Transactional`; updates `Status = 'CANCELLED'`) | PASS | PASS |

All SQL Server `THROW` error codes (`51001`–`51007`) are mapped directly in `ShowtimeRepository` to the exact API codes and HTTP statuses in `docs/api-contract.md` §7.2 (`403 ACCESS_DENIED`, `400 VALIDATION_ERROR`, `400 INVALID_MOVIE`, `400 INVALID_ROOM`, `400 INVALID_PRICE`, `409 SHOWTIME_CONFLICT`, `404 SHOWTIME_NOT_FOUND`).

---

## 2. Delivered Frontend UI (Shared ADMIN/STAFF Module + Public Schedule Browse)

- `web/js/showtime-manage.js`: Reusable Showtime Management module mounted on **both** `web/admin/index.html` (`Lịch chiếu` tab) and `web/staff/index.html` (`#staff-showtimes-workspace`) using TV1's `/js/api.js` (session + CSRF).
- `web/js/catalog.js` (`web/index.html`): Public movie detail panel now loads live `SCHEDULED` showtimes via `GET /api/showtimes?movieId={id}` with a Vietnam local date filter (`GET /api/showtimes?movieId={id}&date=YYYY-MM-DD`).
- Caught and fixed HTML5 numeric input bug during live browser QA: changed `step="1000"` → `step="1"` on `min="1"` VND price fields in both `web/admin/index.html` and `web/staff/index.html` so round VND amounts (`70000`, `75000`, `100000`, etc.) submit cleanly.

---

## 3. Automated Test Results

### 3.1. Maven Clean Build & Unit/MockMvc Suite (`backend/mvnw.cmd clean test`)
- **Build:** `BUILD SUCCESS` (0 compiler deprecation warnings with `-Dmaven.compiler.showDeprecation=true`)
- **Summary:** `Tests run: 38, Failures: 0, Errors: 0, Skipped: 6`

| Test Suite | Run | Passed | Skipped | Status |
|---|---:|---:|---:|---|
| `com.cinebook.auth.AuthApiTests` | 7 | 7 | 0 | PASS |
| `com.cinebook.auth.SecurityFoundationTests` | 7 | 7 | 0 | PASS |
| `com.cinebook.cinebook.CinebookApplicationTests` | 1 | 1 | 0 | PASS |
| `com.cinebook.cinema.MovieApiTests` | 8 | 8 | 0 | PASS |
| `com.cinebook.cinema.RoomApiTests` | 4 | 4 | 0 | PASS |
| `com.cinebook.cinema.ShowtimeApiTests` | 5 | 5 | 0 | PASS |
| `com.cinebook.cinema.CinemaSqlServerTests` | 2 | — | 2 | Run live below |
| `com.cinebook.cinema.ShowtimeSqlServerTests` | 2 | — | 2 | Run live below |
| `com.cinebook.auth.SqlServerRegistrationTests` | 2 | — | 2 | **NOT RUN** (TV1 scope) |

### 3.2. Real SQL Server Integration & Concurrency Tests (`CineBook_Test`)
- **Command:** `CINEBOOK_SQL_TESTS=true`, `DB_URL=jdbc:sqlserver://localhost:1433;databaseName=CineBook_Test;encrypt=true;trustServerCertificate=true`, `DB_USERNAME=cinebook_test`, `.\mvnw.cmd test '-Dtest=CinemaSqlServerTests,ShowtimeSqlServerTests'`
- **Result:** `BUILD SUCCESS` — **`Tests run: 4, Failures: 0, Errors: 0, Skipped: 0`**
  - `CinemaSqlServerTests` (2/2): **PASS**
  - `ShowtimeSqlServerTests.createUpdateGapRoomMoveCancelAndErrorMappingAgainstSqlServer`: **PASS** (verified STAFF create, 40 `ShowtimeSeats`, local Vietnam date filter, 14-min gap rejected `409 SHOWTIME_CONFLICT`, exact 15-min gap accepted, `ROOM-01 → ROOM-02` room move rebuilding 40 seats, cancel + repeat-cancel/update rejected, `51001`/`51003`/`51004`/`51007` mappings)
  - `ShowtimeSqlServerTests.concurrentCreateShowtimeForSameRoomAllowsExactlyOneCommit`: **PASS** (2 parallel threads invoking `ShowtimeService.createShowtime` via JDBC for the same room/slot produced exactly 1 commit and 1 `409 SHOWTIME_CONFLICT`)

---

## 4. Live Browser UI Testing Against Real SQL Server (`CineBook_Test`)

Spring Boot was launched against `CineBook_Test` (`http://localhost:8080`, `DB_USERNAME=cinebook_test`) and tested end-to-end across Guest, Admin, and Staff roles, followed by independent SQL verification via `sqlcmd`:

| # | Scenario | Observed Result | Status |
|---:|---|---|---|
| 1 | Public movie showtimes (`/`) | Opened `Interstellar` detail → loaded live `SCHEDULED` showtimes `#1` (`2026-12-19 · 09:00–11:49`) and `#11` (`2026-12-20 · 13:00–15:49`) with STD/VIP VND prices. | **PASS** |
| 2 | Admin login & `Lịch chiếu` tab (`/admin/index.html`) | Logged in as `admin`, opened `Lịch chiếu` tab → loaded 18 seeded showtimes, 9 movies, 3 rooms. | **PASS** |
| 3 | Admin create + 14-min conflict + exact 15-min gap | Created `#22` (`Inside Out 2`, `ROOM-01`, `2027-01-15 10:00–11:36`, `70000`/`100000`); `11:50` (14-min gap) rejected with HTTP 409 conflict notice; `11:51` (exact 15-min gap) succeeded as `#23` (`11:51–13:27`). | **PASS** |
| 4 | Admin edit (room move + price update) | Edited `#23` to `ROOM-02`, `85000`/`120000` → notice `Đã cập nhật suất chiếu #23.`, table updated cleanly. | **PASS** |
| 5 | Admin cancel showtime | Clicked `Hủy suất` on `#23` → notice `Đã hủy suất chiếu #23.`, status filter `ALL` showed badge `CANCELLED`. | **PASS** |
| 6 | Staff showtime management (`/staff/index.html`) | Logged out as `admin`, logged in as `staff01` → shared `Lịch chiếu` workspace loaded live showtimes, created `#24` (`Inside Out 2`, `ROOM-03`, `2027-01-16 14:00–15:36`), verified filtered view. | **PASS** |

**Screenshot evidence:** `docs/evidence/tv2-day4-staff-showtime-ui.png`

### Independent Post-UI SQL Verification (`CineBook_Test`)
```text
ShowtimeId Title        RoomCode StartUtc                EndUtc                  StandardPrice VipPrice Status    SeatInventoryCount
---------- ------------ -------- ----------------------- ----------------------- ------------- -------- --------- ------------------
22         Inside Out 2 ROOM-01  2027-01-15 03:00:00.000 2027-01-15 04:36:00.000 70000         100000   SCHEDULED 40
23         Inside Out 2 ROOM-02  2027-01-15 04:51:00.000 2027-01-15 06:27:00.000 85000         120000   CANCELLED 40
24         Inside Out 2 ROOM-03  2027-01-16 07:00:00.000 2027-01-16 08:36:00.000 70000         100000   SCHEDULED 40
```

---

## 5. Remaining Concurrency / Cross-Module Tests (Day 5 Scope – NOT YET RUN)

- Concurrent `UpdateShowtime` vs. `UpdateShowtime` (including opposite-direction room moves `Room A ↔ Room B` deadlock-freedom test) — planned for Day 5.
- Concurrent `UpdateShowtime` vs. `CancelShowtime` on the same screening — planned for Day 5.
- Cross-module **B18** (`CreateBooking` vs. `UpdateShowtime`) and **B19** (`CreateBooking` vs. `CancelShowtime`) — blocked until TV3 delivers `dbo.CreateBooking`.
- TV1 `SqlServerRegistrationTests` (2 tests) — TV1 scope.
