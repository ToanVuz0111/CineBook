# TV2 Day 5 – Showtime Multi-Session Concurrency Test Suite

Run against a **disposable test database** (e.g. `CineBook_Test_TV2_Day5`, never `CineBook`) with all 14 setup scripts from `database/README.md` applied.

## Scenarios Covered

| ID | Scenario | Expected Result |
|---|---|---|
| S1 | 2 sessions simultaneously call `dbo.CreateShowtime` for the same empty room and overlapping slot (and 14-min gap) | Exactly 1 commits; losing session waits on `sp_getapplock` (`Room:<id>`) and fails with `51006 SHOWTIME_CONFLICT`. |
| S2 | 2 sessions simultaneously call `dbo.CreateShowtime` for the same room with an exact 15-minute gap | Both commit cleanly with zero conflicts and zero deadlocks. |
| S3 | 2 sessions simultaneously call `dbo.UpdateShowtime` moving two showtimes in opposite directions (`Room A -> Room B` vs `Room B -> Room A`) | Ascending numeric `Room:<RoomId>` lock acquisition prevents deadlocks; both commit and rebuild `ShowtimeSeats` for their new rooms. |
| S4 | 2 sessions simultaneously race `dbo.UpdateShowtime` vs `dbo.CancelShowtime` on the same showtime | Zero deadlocks; if Cancel wins first, Update receives `51006 SHOWTIME_CONFLICT`; if Update wins first (even moving rooms), Cancel re-reads and retries under the new room lock cleanly (`CANCELLED`). |

## Run Command (PowerShell from repository root)

```powershell
pwsh -NoProfile -File database\tests\showtime_concurrency\run_showtime_concurrency.ps1 -Server 'localhost,1433' -Database 'CineBook_Test'
# Or in Windows PowerShell 5.1:
powershell -NoProfile -ExecutionPolicy Bypass -File database\tests\showtime_concurrency\run_showtime_concurrency.ps1 -Server 'localhost,1433' -Database 'CineBook_Test'
```
