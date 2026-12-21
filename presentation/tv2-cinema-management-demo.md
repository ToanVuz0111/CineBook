# CineBook – TV2 Defense Presentation & Live Demo Runbook (Day 7)

**Presenter:** TV2 – Thủy (Database Design & Cinema Management)  
**Scope:** Shared 14-table / 58-column SQL Server schema, ERD, Functional Dependencies & 3NF, Integrity Constraints, Showtime Stored Procedures & Trigger, and Cinema Management UI/APIs (15/15 P0 APIs).

---

## 1. Slide Deck Outline & Speaker Notes (Target: 5–7 Minutes)

### Slide 1 – Shared Database Architecture & ERD (`docs/diagrams/erd.md`)
- **Key facts:** Single cinema, 14 `dbo` tables, 58 columns, 14 PKs, 11 UNIQUE constraints, 16 FKs (`ON DELETE NO ACTION`, `ON UPDATE NO ACTION`), 20 CHECK constraints, 1 filtered unique index (`UX_Tickets_ActiveSeat`), 5 contract stored procedures, 1 integrity trigger, 1 reporting view (`RevenueLedger`).
- **3 logical domains:**
  1. **Authentication (3 tables):** `Users`, `Roles`, `UserRoles` (`Username` uses `Latin1_General_100_CI_AS`; `RoleCode` uses binary `Latin1_General_100_BIN2`).
  2. **Cinema Management (8 tables):** `Movies`, `Genres`, `MovieGenres`, `Rooms`, `SeatTypes`, `Seats`, `Showtimes`, `ShowtimeSeats`.
  3. **Booking & Payment (3 tables):** `Bookings`, `Tickets`, `Payments`.
- **Key modeling distinction:** Physical `Seats` (permanent room layout) vs. `ShowtimeSeats` (active layout snapshot admitted to a screening) vs. `Tickets` (actual sale at historical `Price`). Separating inventory from sales allows seat resale after cancellation while preserving all historical rows.

### Slide 2 – Functional Dependencies & 3NF (`docs/normalization.md`)
- **11 of 14 relations satisfy 3NF** (`Users`, `Roles`, `UserRoles`, `Movies`, `Genres`, `MovieGenres`, `Rooms`, `SeatTypes`, `Seats`, `Showtimes`, `Bookings`).
- **3 deliberate, justified 2NF/3NF exceptions:**
  1. `ShowtimeSeats (ShowtimeId, SeatId, RoomId)`: `RoomId` depends on both `ShowtimeId` and `SeatId`, retained as a **witness column** so two composite FKs—`(ShowtimeId, RoomId) → Showtimes` and `(SeatId, RoomId) → Seats`—guarantee at the database layer that a screening's inventory seat can never belong to a different room (BR23).
  2. `Tickets (TicketId, BookingId, ShowtimeId, SeatId, Price, Status)`: `ShowtimeId` and `Status` depend on `BookingId` under whole-booking cancellation; retained so composite FKs `(BookingId, ShowtimeId) → Bookings` + `(ShowtimeId, SeatId) → ShowtimeSeats` prevent cross-screening tickets (BR30), and the filtered unique index `UX_Tickets_ActiveSeat` (`WHERE Status = 'CONFIRMED'`) enforces at most one active ticket per seat while permitting resale after cancellation (BR31).
  3. `Payments (PaymentId, BookingId, PaymentType, PaymentStatus, Amount, TransactionUtc)`: `Amount` repeats the charge on full refund and `PaymentStatus` is fixed at `'SUCCESS'` (`CHECK`); retained so every payment and refund is an independently reportable ledger posting by `TransactionUtc` (TV4), with `UNIQUE (BookingId, PaymentType)` preventing duplicate charges or refunds (BR44).

### Slide 3 – Core Constraints & Data Integrity Proof
- **Case-insensitive login vs. strict coded domains:** `Users.Username` (`Latin1_General_100_CI_AS` UNIQUE) blocks `ADMIN` when `admin` exists; all 7 status/code columns use `Latin1_General_100_BIN2` so lowercase `'admin'` or `'scheduled'` fails CHECK.
- **Composite FK guards:** Wrong-room seat insert into `ShowtimeSeats` → rejected (Error `547`); cross-screening insert into `Tickets` → rejected (Error `547`).
- **Least privilege:** Runtime role `cinebook_app_role` is **not** `db_owner` and has **zero** direct `INSERT`/`UPDATE`/`DELETE` rights on `Showtimes`, `ShowtimeSeats`, `Bookings`, `Tickets`, `Payments`; writes succeed solely through `dbo` stored procedure ownership chaining.

### Slide 4 – Showtime Concurrency Control, Stored Procedures & Trigger
- **3 Procedures:** `dbo.CreateShowtime`, `dbo.UpdateShowtime`, `dbo.CancelShowtime` (`READ COMMITTED`, `XACT_ABORT ON`, `TRY/CATCH` rollback, no outer Spring `@Transactional`).
- **Deadlock-free lock order (`sys.sp_getapplock`, `@DbPrincipal = 'public'`):**
  - Scheduling acquires `Room:<RoomId>` in **ascending numeric order** (both old & new rooms for a room move), then `Showtime:<ShowtimeId>`.
  - Booking & cancellation (TV3) acquire **only** `Showtime:<ShowtimeId>`, never a room lock.
  - Result: opposite-direction room swaps (`Room A ↔ Room B`) and concurrent `CreateBooking` vs. `UpdateShowtime`/`CancelShowtime` (B18/B19) complete with **zero deadlocks**.
- **Exact 15-minute cleaning interval (BR22, BR53):**
  ```sql
  @StartUtc < DATEADD(minute, 15, s.EndUtc)
  AND s.StartUtc < DATEADD(minute, 15, @EndUtc)
  ```
  Strict `<` rejects a 14-minute gap (`51006 SHOWTIME_CONFLICT`) and allows an exact 15-minute gap.
- **Defense-in-depth trigger (`dbo.trg_Showtimes_EnforceScheduleIntegrity`):** Blocks direct DML bypasses—rejects `UPDATE`/`DELETE` on any showtime with ticket history (even if all tickets were cancelled, BR26/BR27) and rejects overlapping/`< 15 min` `SCHEDULED` intervals on direct `INSERT`/`UPDATE`.

---

## 2. Live Demo Runbook (3–4 Minutes)

### Pre-Defense Preparation Checklist (Run Before Defense Day)
1. Ensure demo database `CineBook` has valid **future** showtimes (see `database/README.md` Section 5: either clean rebuild right before Day 6 backup, or add future defense-window showtimes via `dbo.CreateShowtime` at least 35+ minutes ahead of live demo time).
2. Confirm Spring Boot runs cleanly against `CineBook` using the least-privilege `cinebook_app` SQL login (`http://localhost:8080/api/health/database` returns `connected: true`).
3. Keep SSMS open on `CineBook` with one inspection query tab ready.

### Live Demo Steps (Web UI + SQL Verification)
1. **Sign in as Admin (`/login.html` → `/admin/index.html`):**
   - Sign in with `admin` / `AdminDemo123!`.
2. **Demo Room & Seat Creation (`Phòng chiếu & Ghế` tab):**
   - Create room `ROOM-DEMO` → verify `ROOM-DEMO (0 ghế)` appears; try creating `ROOM-DEMO` again to show `409 ROOM_CODE_ALREADY_EXISTS`.
   - Add `A01, A02` (`STANDARD`) and `B01, B02` (`VIP`) → show visual seat map distinguishing `STANDARD` vs `VIP`.
   - Attempt `C01, A01` (`STANDARD`) → show HTTP `409 SEAT_CODE_ALREADY_EXISTS` and confirm `C01` was **not** added (atomic batch rollback).
3. **Demo Movie Creation (`Quản lý phim` tab):**
   - Add a movie with multiple genres (e.g. `Demo Sci-Fi`, `90` minutes, `Action` + `Science Fiction`) → show it appears live in the catalog.
4. **Demo Showtime Scheduling, 14-Min Conflict & Exact 15-Min Gap (`Lịch chiếu` tab):**
   - Create showtime in `ROOM-DEMO` for `Demo Sci-Fi` (90 min) on a future date (e.g. tomorrow `10:00` → auto-computed end `11:30`, 4 `ShowtimeSeats` snapshotted).
   - Attempt second showtime in `ROOM-DEMO` at `11:44` (**14-minute gap**) → rejected with HTTP `409` (`SHOWTIME_CONFLICT`).
   - Create second showtime in `ROOM-DEMO` at `11:45` (**exact 15-minute gap**) → succeeds (`11:45 – 13:15`)!
5. **Show Database Proof in SSMS (30 seconds):**
   ```sql
   SELECT s.ShowtimeId, m.Title, r.RoomCode, s.StartUtc, s.EndUtc, s.Status,
          COUNT(ss.SeatId) AS SnapshotSeats
   FROM dbo.Showtimes s
   JOIN dbo.Movies m ON m.MovieId = s.MovieId
   JOIN dbo.Rooms r ON r.RoomId = s.RoomId
   LEFT JOIN dbo.ShowtimeSeats ss ON ss.ShowtimeId = s.ShowtimeId
   WHERE r.RoomCode = N'ROOM-DEMO'
   GROUP BY s.ShowtimeId, m.Title, r.RoomCode, s.StartUtc, s.EndUtc, s.Status
   ORDER BY s.StartUtc;
   ```
6. **Handoff to TV3:** Hand off the freshly created future showtime for online/counter booking, seat race, and cancellation demo (and point out that once a ticket is sold—even if later cancelled—editing or cancelling that showtime returns `409 SHOWTIME_CONFLICT`).

---

## 3. Defense Q&A Cheat Sheet (TV2)

- **Q: Why does `ShowtimeSeats` store `RoomId` if `Showtimes` and `Seats` already have `RoomId`?**
  - **A:** Deliberate 2NF/3NF exception so SQL Server can enforce both composite FKs `(ShowtimeId, RoomId) → Showtimes` and `(SeatId, RoomId) → Seats`, guaranteeing a seat from Room 2 can never be inserted into a Room 1 screening even via direct SQL.
- **Q: Why use a filtered unique index instead of a normal `UNIQUE (ShowtimeId, SeatId)` on `Tickets`?**
  - **A:** A full unique constraint would prevent reselling a seat after a customer cancels their booking (since we preserve cancelled ticket history). `WHERE Status = 'CONFIRMED'` enforces at most one active ticket per seat while allowing resale under a new `BookingId`.
- **Q: How do you prevent deadlocks when two users swap rooms or when a buyer books while staff edits a showtime?**
  - **A:** Every writer uses transaction-owned `sys.sp_getapplock` under `@DbPrincipal = 'public'` in strict canonical order: `Room:<RoomId>` ascending first, then `Showtime:<ShowtimeId>`. Booking/cancellation only acquires `Showtime:<ShowtimeId>` and never requests a room lock, so lock cycles cannot occur.
- **Q: Why isn't `ShowtimeService.createShowtime` annotated with `@Transactional` in Spring?**
  - **A:** Per ADR03 / `database-design.md` §7, SQL Server stored procedures own the short `READ COMMITTED` transaction and `sp_getapplock` boundary; wrapping them in an outer Spring transaction would conflict with `ROLLBACK` inside `TRY/CATCH` and extend lock duration unnecessarily.
- **Q: Why add `trg_Showtimes_EnforceScheduleIntegrity` when stored procedures already check overlaps and ticket history?**
  - **A:** CHECK constraints in SQL Server cannot query other rows or tables. The trigger enforces BR22/BR26/BR27/BR53 at the table level so even direct SSMS/ad-hoc DML bypassing the procedures cannot corrupt schedule gaps or alter sold showtimes.
