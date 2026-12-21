# TV4 — Day 6 restore and Day 7 defense

**Verified on 21 December 2026.** The first and final fetch of develop identified `8ba257d3db7a270bd0330b28443b37beadb22d87`. The two shipping report queries, schema, business procedures and UI used in this run came from that revision. [Measured change and actual plans](../performance-report.md)

## SQL Server restore

Source `CineBook_TV4_Bench_20261221_160638` was idle during the snapshot and backup. Setup took a full COPY_ONLY backup with CHECKSUM, verified the backup and read the logical file names using FILELISTONLY. RESTORE DATABASE WITH MOVE and RECOVERY created **CineBook_TV4_Restore_a314c461e5174347b44f3c61bc7b45a2** on the same instance. The script checked that the target database and all three paths were unused before writing. DBCC CHECKDB on the restored database returned zero diagnostic rows.

| Item | Observed path under D:\Microsoft SQL Server\MSSQL17.MSSQLSERVER\MSSQL |
|---|---|
| Full backup | Backup\CineBook_TV4_Restore_a314c461e5174347b44f3c61bc7b45a2.bak |
| MOVE logical CineBook_TV4_Bench_20261221_160638 | DATA\CineBook_TV4_Restore_a314c461e5174347b44f3c61bc7b45a2.mdf |
| MOVE logical CineBook_TV4_Bench_20261221_160638_log | DATA\CineBook_TV4_Restore_a314c461e5174347b44f3c61bc7b45a2.ldf |

| Snapshot field | Before backup | Immediately after restore |
|---|---:|---:|
| Bookings / Tickets / Payments | 100,000 / 120,000 / 110,000 | 100,000 / 120,000 / 110,000 |
| December gross / refund / net (VND) | 3,032,550,000 / 252,750,000 / 2,779,800,000 | 3,032,550,000 / 252,750,000 / 2,779,800,000 |
| Daily rows incl. header / movie rows incl. header | 32 / 10 | 32 / 10 |
| Movie ranking | The Dark Knight 310,200,000 (#1), Spirited Away 309,750,000 (#2), seven films 308,550,000 each (#3) | All IDs, titles, amounts, ranks and row order matched |

The script compared counts for all 14 tables plus the lists of foreign keys, indexes and procedures. On both databases SQL Server executed both complete report queries under `EXECUTE AS LOGIN='cinebook_app'`. IS_ROLEMEMBER for cinebook_app_role returned 1; db_owner and sysadmin returned 0. This exercises the restored user-to-login mapping on the same instance. After the comparison, a separate runtime sale and cancellation on the restored copy created booking 200001, showtime 3, seat A01, one PAYMENT and one REFUND of 75,000 VND. The counts above describe the verification point before that write.

**Reproduction.** Complete the benchmark and map your existing limited runtime login to a user in the source and add it to cinebook_app_role. Keep writers stopped. Run the following as setup on the SQL Server host, where the SQL service can write to its default backup, data and log directories. The script expects one data file and one log file and generates a new target name for every run. It preserves the backup and restored copy for inspection.

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File database/tests/reporting_benchmark/restore.ps1 -Server localhost -Source $db -RuntimeLogin cinebook_app
```

## Reporting regression

Both test databases were newly created with the 15 setup scripts. Only the named test flag was enabled in each Maven invocation. Each Java suite connected with a temporary login mapped to cinebook_app_role. Fixture setup used a separate Windows setup principal.

| Check | Result |
|---|---|
| SQLCMD: 03_reporting_fixture.sql followed by 04_verify_reporting.sql on CineBook_Reporting_Test_20261221_160902 | 9 scenarios PASS. Validated per-posting rows, multi-ticket charges, cross-day refund, tied ranks, negative net, empty interval and Vietnam midnight. |
| backend: mvnw.cmd -o -Dtest=SqlServerReportingTests test, CINEBOOK_REPORTING_TESTS=true on the same fixed fixture | 5 PASS, 0 FAIL/ERROR, 0 SKIP. Full HTTP results including Dec 2 net −185,000 and Dec 3 empty. |
| backend: mvnw.cmd -o -Dtest=BookingRevenueSqlServerTests test, CINEBOOK_RECON_TESTS=true on CineBook_TV4_Recon_20261221_160902 | 1 PASS, 0 FAIL/ERROR, 0 SKIP. One online seat, two counter seats, one full refund. FAILURE returned PAYMENT_FAILED, all Payments rows and both entire reports matched pre-failure values. |

During setup SQLCMD initially rejected DML because QUOTED_IDENTIFIER was off. The benchmark seed and fixed-fixture verifier now explicitly enable it. The table records the successful reruns. No remaining benchmark or restore blocker.

### TV3 booking regression with the reporting index installed

On 21 December 2026, all 15 README setup scripts completed on the fresh database `CineBook_Test_TV3_QI_20261221_193052`. A default ODBC sqlcmd connection reported initial QUOTED_IDENTIFIER = 0 and confirmed the installed IX_Payments_TransactionUtc filter on successful payments. From the repository root, the fixture and suite ran in one connection:

```powershell
sqlcmd -S localhost -E -C -b -d CineBook_Test_TV3_QI_20261221_193052 -i database/tests/booking_fixture.sql,database/tests/03_test_booking_procedures.sql
```

Observed `PASS refund uniqueness rollback expected=2627 actual=2627`. The suite then deleted the injected duplicate refund, retried cancellation successfully and passed its final open-transaction check. Final result: 42 PASS lines, sqlcmd exit code 0.

## TV1 slide handoff and TV4 demo (4 minutes)

| Time | Presenter action | Evidence to display |
|---|---|---|
| 0:00–1:00 | Sign in as ADMIN on the benchmark database. Select 01–31 December 2026. | Gross 3,032,550,000; refunded 252,750,000; net 2,779,800,000 VND. Point to the seven films sharing rank 3 from DENSE_RANK. |
| 1:00–1:40 | Explain booking 130556, payment of 75,000 on 01 Dec at 00:07 ICT and refund of 75,000 on 02 Dec at 00:07 ICT. | The UTC timestamps are Nov 30 and Dec 1 at 17:07. Grouping uses the posting date in Vietnam. Ticket count does not multiply the charge. |
| 1:40–2:50 | Open the two saved actual plans and the comparison table. | Daily/day 712 → 10 reads; movies/day 932 → 230. For movies/month, elapsed median was 217 → 214 ms despite 932 → 409 reads. |
| 2:50–4:00 | Show the separate restored database name, the CHECKDB outcome and the snapshot comparison above. | All 110,000 postings and both ranked/dated result sets matched at restore time. Use the saved [ADMIN screenshots](tv4-day4-reporting-ui.md) for the fixed fixture if the browser is unavailable. |
