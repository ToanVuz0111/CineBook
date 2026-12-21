# TV3 Day 5 integration testing

On 18 December 2026, branch `feature/booking-final-verification` started clean at `ad7af679daab267af5f61cdd4a199386f932c60e`. The fast-forward-only pull reported up to date and the divergence count was 0/0. TV1 supplied session, account and CSRF filters. TV2 supplied inventory and scheduling procedures. TV4 supplied the successful-postings view and report APIs. The integrated UI already included the start-time guard and Vietnam time formatting. No earlier TV3 branch was imported.

## Acceptance evidence

Java 25.0.5.1, Maven Wrapper, SQL Server, SQLCMD and headless Edge were used. Each row records the input and the expected result actually asserted. The [procedure suite](../../database/tests/03_test_booking_procedures.sql) creates independent [fixtures](../../database/tests/booking_fixture.sql). Rejections compare full booking, ticket and payment snapshots, row counts, transaction count and transaction state. B03, B16, B18 and B19 use the [two-session suite](../../database/tests/booking_concurrency/README.md). B13 tests the exact predicate with a fixed clock. B12 and B14 call the real procedure on opposite sides of the deadline.

| Case | Input or precondition | Expected and observed | Status |
|---|---|---|---|
| B01 | Single free STANDARD seat | One header, one ticket, 70000 PAYMENT and NULL seller | PASS |
| B02 | STANDARD and VIP | Two tickets, purchase prices 70000 and 110000 and one 180000 charge | PASS |
| B03 | Two buyers, same free seat | One confirmed sale, second session 51012 | PASS |
| B04 | Free seat plus missing seat | 51011, unchanged rows | PASS |
| B05 | Same ID twice | 51011, unchanged rows | PASS |
| B06 | Seat from another room | 51011, unchanged rows | PASS |
| B07 | Started screening | 51009, unchanged rows | PASS |
| B08 | Cancelled screening | 51010, unchanged rows | PASS |
| B09 | Two seats and FAILURE | 51013, unchanged rows and no open transaction | PASS |
| B10 | Active staff sells to customer | Selected buyer and actual staff on resale | PASS |
| B11 | Missing, inactive or noncustomer buyer | 51008, unchanged rows | PASS |
| B12 | Owner cancels eligible mixed sale | Two cancelled tickets, original prices and charge, one 180000 refund | PASS |
| B13 | Fixed timestamp at exactly 30 minutes | Equality accepted and one millisecond below rejected by predicate | PASS |
| B14 | Owner cancels within 30 minutes | 51016 and unchanged rows | PASS |
| B15 | Different customer requests cancellation | 51001, unchanged rows. Detail access also denied in MockMvc | PASS |
| B16 | Two concurrent cancellations | One refund and second session 51015 | PASS |
| B17 | Released seat sold to second customer | Historical cancelled ticket plus one active ticket and new charge | PASS |
| B18 | Sale and TV2 update in both orders | Sale first rejects update with 51006. Update first sets ticket and payment to 99000 | PASS |
| B19 | Sale and TV2 cancel in both orders | Sale first rejects cancellation with 51006. Cancellation first rejects sale with 51010 | PASS |

## Independent sessions

Session B held Tickets inside a test transaction until APPLOCK_TEST detected session A's exclusive Showtime lock. Both sessions checked the SQL result and transaction count. Session A checked committed header, seat, status, historical price, payment and refund rows. Online/counter and counter/counter competitors both returned 51012. The supplemental three-seat fixture gives A and B one common seat and one distinct seat each. Only A's two tickets and one 180000 charge committed. The unshared seat requested by B stayed free. Session identifiers and UTC timestamps below are from the final rerun on the Day 5 database.

```text
B03 first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:37.887 to 2026-12-18T13:46:38.041
PASS B03 show=41 bookings=1 ticket price=70000
B16 first=1 refund expected=0 actual=0 spid=83 utc=2026-12-18T13:46:38.113 to 2026-12-18T13:46:38.224
PASS B16 show=42 bookings=1 ticket price=70000
B18-sale first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:38.409 to 2026-12-18T13:46:38.479
PASS B18-sale show=43 bookings=1 ticket price=70000
B18-update first=1 update expected=0 actual=0 spid=83 utc=2026-12-18T13:46:38.659 to 2026-12-18T13:46:38.714
PASS B18-update show=44 bookings=1 ticket price=99000
B19-sale first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:38.895 to 2026-12-18T13:46:38.960
PASS B19-sale show=45 bookings=1 ticket price=70000
B19-cancel first=1 cancel expected=0 actual=0 spid=83 utc=2026-12-18T13:46:39.204 to 2026-12-18T13:46:39.270
PASS B19-cancel show=46 bookings=0 ticket price=70000
online-counter first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:39.455 to 2026-12-18T13:46:39.521
PASS online-counter show=47 bookings=1 ticket price=70000
counter-counter first=1 counter expected=0 actual=0 spid=83 utc=2026-12-18T13:46:39.695 to 2026-12-18T13:46:39.708
PASS counter-counter show=48 bookings=1 ticket price=70000
overlap first=1 sale expected=0 actual=0 spid=83 utc=2026-12-18T13:46:39.893 to 2026-12-18T13:46:39.961
PASS overlap show=49 bookings=1 ticket price=70000

B03 first=0 sale expected=51012 actual=51012 spid=86 utc=2026-12-18T13:46:38.034 to 2026-12-18T13:46:38.042
B16 first=0 refund expected=51015 actual=51015 spid=86 utc=2026-12-18T13:46:38.221 to 2026-12-18T13:46:38.225
B18-sale first=0 update expected=51006 actual=51006 spid=86 utc=2026-12-18T13:46:38.471 to 2026-12-18T13:46:38.578
B18-update first=0 sale expected=0 actual=0 spid=86 utc=2026-12-18T13:46:38.708 to 2026-12-18T13:46:38.717
B19-sale first=0 cancel expected=51006 actual=51006 spid=86 utc=2026-12-18T13:46:38.958 to 2026-12-18T13:46:39.022
B19-cancel first=0 sale expected=51010 actual=51010 spid=86 utc=2026-12-18T13:46:39.269 to 2026-12-18T13:46:39.272
online-counter first=0 counter expected=51012 actual=51012 spid=86 utc=2026-12-18T13:46:39.517 to 2026-12-18T13:46:39.521
counter-counter first=0 counter expected=51012 actual=51012 spid=86 utc=2026-12-18T13:46:39.705 to 2026-12-18T13:46:39.709
overlap first=0 sale expected=51012 actual=51012 spid=86 utc=2026-12-18T13:46:39.956 to 2026-12-18T13:46:39.962
```

## Java, browser and reporting

- Baseline from `backend`: `mvnw.cmd test` discovered 110, passed 96, skipped 14 environment-gated SQL tests, and recorded zero failures or errors. The separate JDBC booking run passed 2/2. Its fixture principal also had UPDATE on Seats and Showtimes for rollback-only setup. The application ran with the normal shared role.
- [BookingApiTests](../../backend/src/test/java/com/cinebook/booking/BookingApiTests.java) passed 30 MockMvc cases covering catalog access, role restrictions, invalid input, session identity, CSRF, inactive users, ownership, price input and SQL error mapping. [BookingSqlServerTests](../../backend/src/test/java/com/cinebook/booking/BookingSqlServerTests.java) exercised real JDBC and MockMvc, including counter sales, private detail and refunds.
- The packaged app served a real Edge session. Customer at 1280 px selected a show, simulated FAILURE, bought a seat, opened history/detail and confirmed a refund. Staff at 390 px selected a customer and sold a seat. Admin opened the resulting booking ledger. Initial browser attempts used a show within the cancellation cutoff and then a sold-out show. The successful run selected available future inventory from SQL. The [Day 7 report](tv3-day7-demo-and-defense.md) records additional authenticated rejection checks.
- [BookingRevenueSqlServerTests](../../backend/src/test/java/com/cinebook/reporting/BookingRevenueSqlServerTests.java) passed 1/1 on its own empty seeded database using the runtime role. Online sale 75000, two-seat counter sale 150000, refund 75000. Both report endpoints agreed on 225000 gross, 75000 refunded and 150000 net VND. A subsequent failed sale preserved all postings. The daily query groups UTC transaction timestamps in Vietnam local time.
- The production procedures use READ COMMITTED, XACT_ABORT, TRY/CATCH, explicit commit and XACT_STATE-guarded rollback. Both request transaction-owned exclusive `Showtime:<id>` locks. The owner cancellation reads server UTC after obtaining the lock. Booking uses HOLDLOCK for inventory and account checks. TV2 can acquire Room before Showtime without a reverse dependency from TV3. [Procedure source](../../database/procedures/02_booking_procedures.sql)

All 19 defined cases have execution evidence at the stated layer. No production defect required a TV3 fix. The new test coverage addresses the previous absence of a competing multi-seat fixture. A timed expiry of a live session and a visual inspection of every error screen were not part of this Day 5 browser run.

## Supplemental runtime controls

A separate loopback application with a one-minute test session timeout returned 200 for authenticated history and 401 after 70 idle seconds. A second isolated application initially failed to serve when started against an unreachable database. For a live disconnect test, the application started with a working test-only TCP relay, returned 200 for public seat inventory, then returned 503 after the relay stopped. The SQL Server service stayed available to other sessions. These were actual HTTP checks. The complete browser error-screen matrix was not visually inspected.