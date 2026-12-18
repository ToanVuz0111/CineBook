# TV3 Day 6 clean rebuild and verification

Revision `ad7af679daab267af5f61cdd4a199386f932c60e`, 18 December 2026. The objective was to rebuild from tracked SQL, package the application and repeat the [Day 5 checks](tv3-day5-integration-testing.md) on fresh state.

## Reproduction

1. Start at the repository root with SQL Server, SQLCMD and JDK 25 available. Choose an unused database name matching `CineBook_Test_TV3_<unique suffix>`. Create it with the setup principal. The run used CREATE DATABASE on a previously absent name. Leave the shared database and existing fixtures intact.
2. Apply all 14 scripts from the [database installation table](../../database/README.md) in order using SQLCMD with `-b -d` and the selected database. The order is auth, cinema and transaction schemas, integrity index, auth and catalog seeds, scheduling procedures, schedule trigger, future screenings, booking procedures, ledger view and the TV2, TV4 and TV3 grants. All scripts exited successfully. The auth seed created four accounts and the schedule seed reported 18 shows.
3. Run [schema verification](../../database/tests/01_verify_schema_and_constraints.sql) on its **own** seeded database. Use a second clean database for transactional regression. The schema checker intentionally inserts inconsistent ledger and ticket history to exercise individual constraints.
4. Set DB_URL to the JDBC URL for the transaction database and supply DB_USERNAME and DB_PASSWORD through the environment. The normal runtime user belongs to cinebook_app_role. For BookingSqlServerTests only, use a separate fixture principal with additional UPDATE rights on Seats and Showtimes. Enable CINEBOOK_BOOKING_SQL_TESTS=true for that run.
5. From `backend` run `.\mvnw.cmd clean package` on Windows or `sh ./mvnw clean package` on Linux/macOS. Use the resulting executable JAR with `java -jar` or start the app with `.\mvnw.cmd spring-boot:run` / `sh ./mvnw spring-boot:run`. Return to the normal runtime principal before starting the application.
6. From the repository root, load booking_fixture.sql and 03_test_booking_procedures.sql **in the same connection**. Execute the two [concurrency sessions](../../database/tests/booking_concurrency/README.md), then the [read-only whole-database audit](../../database/tests/05_tv3_integrity_audit.sql). For example, in a POSIX shell with SQLCMD authentication configured:

```sh
sqlcmd -b -S "$SQL_SERVER" -d "$TEST_DB" -i database/tests/booking_fixture.sql,database/tests/03_test_booking_procedures.sql
sqlcmd -b -S "$SQL_SERVER" -d "$TEST_DB" -i database/tests/05_tv3_integrity_audit.sql
```

Use the server and database variables from the shared PowerShell guide on Windows. These shell variables are for the operator's SQLCMD invocation. The application reads the existing DB variables. No native Windows paths are required. POSIX execution was not exercised in this Windows run.

## Results

| Verification | Observed | Status |
|---|---|---|
| Schema verifier | T01 through T10b, 14 dbo tables, 58 columns, filtered index, composite FKs, case and amount checks and refund uniqueness | PASS |
| Clean compile, tests and JAR | 110 discovered, 98 passed, 12 unrelated environment-gated SQL tests skipped, zero failures/errors | PASS |
| Real SQL regression | B01–B19 repeated, including the fixed predicate and the independent-session cases | PASS |
| JDBC booking | Both live booking tests ran inside the clean package build | PASS |
| Packaged resources and API | Edge loaded customer, staff and admin interfaces from the clean JAR and exercised all eight booking routes | PASS |
| Authorization | Actual customer read and cancellation for a different owner's booking both returned 403. Logged-out history returned 401. Ineligible and repeated cancellation returned 409. Missing counter customer returned 404 | PASS |
| Runtime permissions | Both EXECUTE permissions returned 1, db_owner membership returned 0. All nine INSERT/UPDATE/DELETE permission probes on Bookings, Tickets and Payments returned zero. Real browser sales and cancellations used this role | PASS |
| First audit after schema checker | 53203 on status consistency. The checker directly cancels a ticket on a confirmed header for T09 and inserts synthetic ledger rows for T10 | FAIL |
| Independent transaction-only rebuild | Same tracked scripts, sequential suite and race suite. Audit succeeded on 15 postings, gross 1129000, refunds 320000, net 809000 VND | PASS |
| Future fixtures | 20 scheduled shows more than an hour away with free active seats in both price classes at verification time | PASS |

The audit independently checks header/ticket/inventory references, seat uniqueness, matching statuses, buyer and seller roles, original totals, number and amount of charges and refunds. The procedure suite separately verifies identities and purchase-time snapshots after changing a seat type. No audit filter excludes schema-checker data. Isolating that checker resolved the fixture conflict without changing team scripts.

## Race regression

The clean build repeated the original races and the two-seat competition. The final fixture refinement used a different extra seat for the second buyer. These are the results of running the refined suite on the separately rebuilt transaction-only database.

```text
B03 first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:45.734 to 2026-12-18T13:46:45.917
PASS B03 show=33 bookings=1 ticket price=70000
B16 first=1 refund expected=0 actual=0 spid=83 utc=2026-12-18T13:46:46.060 to 2026-12-18T13:46:46.173
PASS B16 show=34 bookings=1 ticket price=70000
B18-sale first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:46.358 to 2026-12-18T13:46:46.423
PASS B18-sale show=35 bookings=1 ticket price=70000
B18-update first=1 update expected=0 actual=0 spid=83 utc=2026-12-18T13:46:46.608 to 2026-12-18T13:46:46.644
PASS B18-update show=36 bookings=1 ticket price=99000
B19-sale first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:46.827 to 2026-12-18T13:46:46.891
PASS B19-sale show=37 bookings=1 ticket price=70000
B19-cancel first=1 cancel expected=0 actual=0 spid=83 utc=2026-12-18T13:46:47.139 to 2026-12-18T13:46:47.203
PASS B19-cancel show=38 bookings=0 ticket price=70000
online-counter first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:47.388 to 2026-12-18T13:46:47.455
PASS online-counter show=39 bookings=1 ticket price=70000
counter-counter first=1 counter expected=0 actual=0 spid=83 utc=2026-12-18T13:46:47.640 to 2026-12-18T13:46:47.705
PASS counter-counter show=40 bookings=1 ticket price=70000
overlap first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:47.887 to 2026-12-18T13:46:47.952
PASS overlap show=41 bookings=1 ticket price=70000

B03 first=0 sale expected=51012 actual=51012 spid=86 utc=2026-12-18T13:46:45.917 to 2026-12-18T13:46:45.922
B16 first=0 refund expected=51015 actual=51015 spid=86 utc=2026-12-18T13:46:46.170 to 2026-12-18T13:46:46.174
B18-sale first=0 update expected=51006 actual=51006 spid=86 utc=2026-12-18T13:46:46.420 to 2026-12-18T13:46:46.524
B18-update first=0 sale expected=0 actual=0 spid=86 utc=2026-12-18T13:46:46.640 to 2026-12-18T13:46:46.647
B19-sale first=0 cancel expected=51006 actual=51006 spid=86 utc=2026-12-18T13:46:46.889 to 2026-12-18T13:46:46.954
B19-cancel first=0 sale expected=51010 actual=51010 spid=86 utc=2026-12-18T13:46:47.201 to 2026-12-18T13:46:47.206
online-counter first=0 counter expected=51012 actual=51012 spid=86 utc=2026-12-18T13:46:47.450 to 2026-12-18T13:46:47.459
counter-counter first=0 counter expected=51012 actual=51012 spid=86 utc=2026-12-18T13:46:47.701 to 2026-12-18T13:46:47.707
overlap first=0 sale expected=51012 actual=51012 spid=86 utc=2026-12-18T13:46:47.949 to 2026-12-18T13:46:47.952
```

## Demo preparation

Use the shared seed accounts and future inventory, refreshed by the TV2 procedure. The [booking fixture](../../database/tests/booking_fixture.sql) accepts minutes from server UTC. Use 4320 for an eligible sale, 15 for a late-cancellation sale, and different fresh fixtures for failed payment and seat races. Bind the three output IDs and use the returned show and seat values. This run retained the disposable databases for inspection and removed temporary SQL logins after use. The clean build and transaction regression passed. Refresh time-sensitive fixtures before presenting.

## Catalog and consistency diagnostics

The transaction-only database contained 14 primary keys, 16 foreign keys, 11 unique constraints, 20 CHECK constraints, 10 defaults, five procedures, one trigger and one view. No foreign key or CHECK constraint was disabled or untrusted. The optional generic DBCC CHECKCONSTRAINTS diagnostic failed with 446/2509 while constructing an internal CASE expression across collations. DBCC CHECKDB completed with exit code zero and no messages. The explicit booking audit and schema enforcement tests above passed independently. TV2 can investigate generic diagnostic compatibility without changing the agreed schema.