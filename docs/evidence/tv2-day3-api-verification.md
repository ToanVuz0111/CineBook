# TV2 Day 3 – Cinema Catalog, Room & Seat API + UI Verification Evidence

- **Branch:** `feature/cinema-management`
- **Owner:** TV2 (Database Design & Cinema Management)
- **Execution Date (Local):** 2026-12-17 (`+07:00`)
- **Runtime / Build:** Java 25.0.2 (`jbr-25.0.2`), Spring Boot 4.2.0, Spring JdbcTemplate, Spring Security, Maven Wrapper (`backend/mvnw.cmd`)

---

## 1. Delivered P0 Endpoints (10/10 Day 3 Scope)

| # | Method & Path | Access (`SecurityConfig`) | Implementation | Verified By |
|---:|---|---|---|---|
| 1 | `GET /api/genres` | Public | `MovieController.listGenres` | `MovieApiTests` (PASS) |
| 2 | `GET /api/movies` | Public | `MovieController.listMovies` (pagination, escaped `LIKE` search, optional `ACTIVE`/`INACTIVE` filter) | `MovieApiTests` (PASS) |
| 3 | `GET /api/movies/{id}` | Public | `MovieController.getMovie` | `MovieApiTests` (PASS) |
| 4 | `POST /api/movies` | `ADMIN` + CSRF | `MovieController.createMovie` (`@Transactional` movie + `MovieGenres`) | `MovieApiTests` (PASS) |
| 5 | `PUT /api/movies/{id}` | `ADMIN` + CSRF | `MovieController.updateMovie` (`@Transactional` movie + replace `MovieGenres`) | `MovieApiTests` (PASS) |
| 6 | `PATCH /api/movies/{id}/status` | `ADMIN` + CSRF | `MovieController.updateMovieStatus` (`ACTIVE` / `INACTIVE`) | `MovieApiTests` (PASS) |
| 7 | `GET /api/rooms` | `ADMIN`, `STAFF` | `RoomController.listRooms` | `RoomApiTests` (PASS) |
| 8 | `POST /api/rooms` | `ADMIN` + CSRF | `RoomController.createRoom` (`409 ROOM_CODE_ALREADY_EXISTS`) | `RoomApiTests` (PASS) |
| 9 | `GET /api/rooms/{id}/seats` | `ADMIN`, `STAFF` | `RoomController.listRoomSeats` | `RoomApiTests` (PASS) |
| 10 | `POST /api/rooms/{id}/seats` | `ADMIN` + CSRF | `RoomController.addSeats` (`@Transactional` batch insert, `409 SEAT_CODE_ALREADY_EXISTS`) | `RoomApiTests` (PASS) |

---

## 2. Delivered Frontend Integration (TV1 Shared Shell Compatible)

- `web/css/cinema.css`: Dark-theme catalog grid, detail card, admin tables/forms, and visual `STANDARD`/`VIP` seat map styling extending `web/css/cinebook.css` without modifying TV1's shared assets.
- `web/js/catalog.js` wired into `web/index.html`: Public movie browse, title search, pagination, and movie detail view calling `GET /api/movies` and `GET /api/movies/{id}`.
- `web/js/cinema-admin.js` wired into `web/admin/index.html`: Admin tabs for Movie management (list, filter, create/edit with live `/api/genres` checkboxes, status toggle) and Room/Seat management (list/create rooms, row-grouped visual seat map distinguishing `STANDARD` vs `VIP`, batch/single seat creation) using TV1's `/js/api.js` (session + CSRF).

---

## 3. Automated Test Execution (`backend/mvnw.cmd test`)

- **Command:** `$env:JAVA_HOME = 'C:\Users\PC\.jdks\jbr-25.0.2'; .\mvnw.cmd test`
- **Build Result:** `BUILD SUCCESS` (0 compiler deprecation warnings)
- **Summary:** `Tests run: 30, Failures: 0, Errors: 0, Skipped: 4`

| Test Suite | Run | Passed | Skipped | Status |
|---|---:|---:|---:|---|
| `com.cinebook.auth.AuthApiTests` | 7 | 7 | 0 | PASS |
| `com.cinebook.auth.SecurityFoundationTests` | 7 | 7 | 0 | PASS |
| `com.cinebook.cinebook.CinebookApplicationTests` | 1 | 1 | 0 | PASS |
| `com.cinebook.cinema.MovieApiTests` | 7 | 7 | 0 | PASS |
| `com.cinebook.cinema.RoomApiTests` | 4 | 4 | 0 | PASS |
| `com.cinebook.auth.SqlServerRegistrationTests` | 2 | 0 | 2 | NOT RUN (SQL-gated) |
| `com.cinebook.cinema.CinemaSqlServerTests` | 2 | 0 | 2 | NOT RUN (SQL-gated) |

---

## 4. Items NOT YET RUN Against Live SQL Server via JDBC / Browser

- **`CinemaSqlServerTests` (2 tests) & `SqlServerRegistrationTests` (2 tests):** Gated behind `CINEBOOK_SQL_TESTS=true`. Local `.\SQLEXPRESS` currently runs with `WinAuthOnly = 1` and TCP/IP disabled on port `1433`, so JDBC live-DB integration tests and live browser E2E checks remain **NOT RUN** until TCP/IP + Mixed Mode SQL login (`cinebook_app`) are enabled locally (planned for Day 4/5 integration).
- **Day 4 TV2 scope (not yet started):** 5 Showtime REST APIs (`/api/showtimes*` invoking `dbo.CreateShowtime`, `dbo.UpdateShowtime`, `dbo.CancelShowtime`) and Showtime management UI.
