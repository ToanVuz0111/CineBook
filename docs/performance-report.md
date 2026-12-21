# TV4 — Revenue query benchmark, 21/12/2026

Tested the shipping queries and RevenueLedger from `origin/develop@8ba257d3db7a270bd0330b28443b37beadb22d87` on SQL Server 17.0.1165.4, compatibility level 170. Database: `CineBook_TV4_Bench_20261221_160638`. The corpus spans October–December 2026: 100,000 bookings, 120,000 tickets, 100,000 successful charges and 10,000 full refunds posted the next day. Every fifth booking has two seats. Nine movies share 5,000 benchmark screenings in addition to the demo seed. The ledger reads Payments independently of ticket count.

## Before and after the index

The day is **01 December** and the month is **01–31 December**, Asia/Ho_Chi_Minh. Both start at 30 November 17:00 UTC. Exclusive end bounds are 01 December 17:00 and 31 December 17:00 UTC. The same connection, rows, statistics and query text were used for both phases. Each case had one warmup, three timed executions with STATISTICS IO/TIME and one additional execution with STATISTICS XML for the actual plan. No instance cache flushes. The harness compared every ordered field of both headers and all detail rows, including dates, movie IDs and ranks, on every execution.

| Report | Window | Logical reads before → after | Reduction | Median CPU ms before → after | Median elapsed ms before → after |
|---|---|---:|---:|---:|---:|
| Daily | Day | 712 → 10 | 98.6% | 31 → 15 | 33 → 22 |
| Daily | Month | 712 → 189 | 73.5% | 610 → 515 | 659 → 631 |
| Movies | Day | 932 → 230 | 75.3% | 47 → 31 | 49 → 40 |
| Movies | Month | 932 → 409 | 56.1% | 219 → 218 | 217 → 214 |

Reads by table were identical across all three repetitions. Payments accounted for 712 reads before, then 10 (day) and 189 (month). On movie queries Bookings added 176, Showtimes 42 and Movies 2 in both phases. Worktable and Workfile each reported zero. The monthly movie report still handles 37,065 matching postings and joins and ranks movie groups. Its elapsed time was nearly flat despite the IO reduction.

| Query/window | Baseline CPU / elapsed ms, runs 1–3 | Indexed CPU / elapsed ms, runs 1–3 |
|---|---|---|
| Daily/day | 32/36, 31/33, 16/26 | 0/10, 15/24, 32/22 |
| Daily/month | 610/659, 547/649, 656/695 | 500/631, 515/622, 594/686 |
| Movies/day | 47/49, 47/46, 46/53 | 32/36, 16/40, 31/43 |
| Movies/month | 219/215, 219/221, 203/217 | 219/211, 218/214, 188/216 |

The baseline clustered scan on PK_Payments read 110,000 rows to return 1,196 for one day. The covering index on TransactionUtc filtered to successful postings seeks the same range and reads 1,196 rows. It includes BookingId, PaymentType and Amount. For December it reads 37,065 rows. The measured index used 549 pages (about 4.3 MiB) and adds index maintenance per posting. The benchmark measures report reads; it does not quantify write latency. The separate UX_Tickets_ActiveSeat still enforces active-seat uniqueness. [Baseline actual plan](evidence/tv4-plans/baseline-01_daily_revenue-day.sqlplan) · [Indexed actual plan](evidence/tv4-plans/indexed-01_daily_revenue-day.sqlplan)

## Reproduce

1. Use Windows PowerShell, SQLCMD, Windows integrated setup access, SQL Server 2019+ with the instance default backup path available (tested on 2025). From the repository root, choose a **new** database named `CineBook_TV4_Bench_<unique suffix>`. For the baseline only, run steps 1–14 of [database setup](../database/README.md) and omit step 15. Run in isolation without other writers. The seed expects a fresh catalog and empty booking tables.
2. Execute the following commands. Supply an output directory that does not exist. The harness creates the candidate after the baseline, writes eight actual plans, raw messages for each timed run and the four ordered result sets. To repeat both phases start with another fresh database.

```powershell
$db = 'CineBook_TV4_Bench_<unique suffix>' # substitute the database initialized above
sqlcmd -S localhost -E -C -b -d $db -i database/tests/reporting_benchmark/seed.sql
if ($LASTEXITCODE) { throw 'Seed failed' }
$out = Join-Path $env:TEMP $db
powershell -NoProfile -ExecutionPolicy RemoteSigned -File database/tests/reporting_benchmark/measure.ps1 -Database $db -OutputDir $out
```

3. For a normal application install, use all 15 steps. The index is in its own idempotent script. The new SQL verifier sets QUOTED_IDENTIFIER ON for fixture DML with the filtered index. [Restore evidence and reproduction](evidence/tv4-final-verification.md)
