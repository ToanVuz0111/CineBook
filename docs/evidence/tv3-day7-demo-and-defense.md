# TV3 Day 7 demo and technical defense

Verified base `ad7af679daab267af5f61cdd4a199386f932c60e`. On 18 December 2026 the packaged application ran against the audited transaction fixture. The rehearsal exercised online and counter sales, failed payment, a full refund, booking history, staff and admin management, negative API cases and a separate two-session race. No team-wide timed presentation or backup video was recorded.

## Setup and speaking order

Allow about 12 minutes as a presentation budget. Before presenting, complete the [clean setup](tv3-day6-clean-rebuild-verification.md), start the backend with the normal runtime role, and open separate browser profiles for the two customers, staff and admin. Obtain demo account configuration from the [seed guide](../../database/README.md). Open two SQLCMD connections to the disposable database. Confirm the current SQL UTC time, the show start, both price classes and free seats. Leave at least an hour until the eligible show. Keep the verification queries and [Day 5 results](tv3-day5-integration-testing.md) available.

| Demo | Preparation, role and actions | Visible result and verification |
|---|---|---|
| A · Online, 2 min | Customer signs in, chooses a future movie/show, selects STANDARD and VIP, chooses SUCCESS, opens history and detail | One CONFIRMED header, two historical ticket prices, one PAYMENT. Rehearsal sale was 185000 VND. Use the three detail queries below |
| B · Counter, 2 min | Staff searches for an active customer, selects the buyer, a free seat and SUCCESS. Open the new detail from management | CustomerId is the selected buyer, StaffId is the seller and one PAYMENT covers the sale. Rehearsal charge was 75000 VND |
| C · Concurrent sale, 2 min | With two active buyers, run the [coordinated sessions](../../database/tests/booking_concurrency/README.md) once on the same test instance. Show B03 and the overlap case | A commits, B receives 51012, SQL assertions verify the ledger and tickets. Use the active-seat query below |
| D · Failure, 1 min | Customer selects available inventory, sets FAILURE and submits. Refresh the seat map and retry with SUCCESS | Failure message, seats still selectable, no partial sale. The [SQL rejection suite](../../database/tests/03_test_booking_procedures.sql) proves table equality |
| E · Full refund and resale, 2 min | Owner opens the eligible sale in history and confirms whole-booking cancellation. Return to the released seat and sell it to another test buyer | One full REFUND and preserved PAYMENT, cancelled historical tickets, one active ticket after resale. See B12/B17 and the screenshot |
| F · Wrong owner, 1 min | In customer 2's signed-in session, request the first customer's booking detail and submit cancel using the normal CSRF-aware client | Both returned 403 for rehearsal booking 15. The booking remained in the owner's history. SQL B15 verifies unchanged rows |
| G · Revenue, 2 min | Admin opens daily and movie reports for today's Vietnam date. Compare posting changes for online and counter sales and the refund | On the rehearsal fixture gross rose 260000, refunds 185000 and net 75000. The separate controlled TV4 test checked both report APIs against their ledger |

Use fresh unsold screenings for repeat performances. For C use the harness's new fixtures each run. For G use a new empty reconciliation database or record before/after totals for the selected interval. Keep historical sales intact. If the catalog is empty, check role grants, active movies and SQL UTC. If seats disappear, refresh actual availability. If the response to a write is lost, open history before retrying.

### Verification SQL

Bind @BookingId and @ShowtimeId to the values just displayed. Run each SELECT in the selected disposable database. The last query returns whole-fixture totals. Use the TV4 date queries for a presentation spanning multiple reporting days.

```sql
SELECT CustomerId, StaffId, ShowtimeId, Status FROM dbo.Bookings WHERE BookingId=@BookingId;
SELECT SeatId, Price, Status FROM dbo.Tickets WHERE BookingId=@BookingId ORDER BY TicketId;
SELECT PaymentType, Amount, TransactionUtc FROM dbo.Payments WHERE BookingId=@BookingId ORDER BY PaymentId;
SELECT SeatId, COUNT(*) AS ActiveTickets FROM dbo.Tickets
WHERE ShowtimeId=@ShowtimeId AND Status='CONFIRMED' GROUP BY SeatId;
SELECT SUM(grossRevenue) AS Gross, SUM(refundAmount) AS Refunds, SUM(netRevenue) AS Net
FROM dbo.RevenueLedger;
```

## API and database implementation

| Method | Route | Access | Result |
|---|---|---|---|
| GET | /api/showtimes/{id}/seats | Public | Current seats, prices and availability |
| POST | /api/bookings | CUSTOMER | Create online sale from session identity |
| GET | /api/bookings/me | CUSTOMER | Paginated personal history |
| GET | /api/bookings/{id} | Owner, STAFF, ADMIN | Header, historical tickets and postings |
| POST | /api/bookings/{id}/cancel | Customer owner | Cancel entire booking and refund original payment |
| GET | /api/staff/customers | STAFF | Search active registered buyers |
| POST | /api/staff/bookings | STAFF | Record selected buyer and actual seller |
| GET | /api/admin/bookings | ADMIN, STAFF | Search management list |

Spring routes requests through BookingController, BookingService and BookingRepository. The repository binds procedure arguments, reads the confirmation header, then advances to the ticket result set. BookingErrors maps numbered SQL business failures to stable API responses. Java leaves financial transaction ownership in SQL. [Controller](../../backend/src/main/java/com/cinebook/booking/BookingController.java), [service](../../backend/src/main/java/com/cinebook/booking/BookingService.java), [repository](../../backend/src/main/java/com/cinebook/booking/BookingRepository.java), [error mapping](../../backend/src/main/java/com/cinebook/booking/BookingErrors.java)

Users identify buyers and counter sellers. A booking belongs to one screening. ShowtimeSeats maps the screening to room seats, whose SeatTypes determine the applicable screening price. Each ticket references its booking and inventory through composite keys. Payments belong to the booking and record separate sale/refund postings. Primary keys identify individual historical rows. Foreign keys enforce relationships, CHECK constraints restrict states and positive amounts, and unique constraints constrain seat occupancy and posting multiplicity. [Schema](../../database/schema/03_booking_payment_tables.sql), [filtered index](../../database/indexes/01_integrity_indexes.sql)

Atomicity comes from the single transaction in each procedure. Status and financial checks enforce consistency together with schema constraints. READ COMMITTED, transaction-owned application locks and row/key locks isolate competing commands. Committed data relies on SQL Server's transaction log and configured durability. These runs verified committed rows from independent sessions. Crash recovery and storage failure were outside the rehearsal. [Procedures](../../database/procedures/02_booking_procedures.sql), [TV2 lock order](../../database/procedures/01_showtime_procedures.sql)

## Defense questions

The answers below refer to the linked implementation above, the [authorization tests](../../backend/src/test/java/com/cinebook/booking/BookingApiTests.java), [effective grants](../../database/security/03_tv3_booking_grants.sql), [reporting view](../../database/views/01_revenue_ledger.sql) and the observed results in the Day 5 and Day 6 reports.

1. **Why use a stored procedure?** Both sale channels need one commit decision over inventory, tickets and payment. CreateBooking enforces that rule for every caller.
2. **What if two customers buy the same seat?** The first transaction commits. The next checks the committed ticket and receives 51012. B03 recorded one charge.
3. **Why is a Java availability check insufficient?** Another connection can sell the seat between a read and a write. The procedure rechecks under the transaction-owned lock.
4. **What is a filtered unique index?** UX_Tickets_ActiveSeat enforces unique ShowtimeId and SeatId over rows satisfying its filter.
5. **Why filter on CONFIRMED?** Only an active ticket consumes inventory. Filtering allows the same seat to appear in historical rows.
6. **Why keep cancelled tickets?** They retain the seat, sale and original price for history, reconciliation and audit.
7. **How does cancellation release a seat?** Changing ticket status to CANCELLED removes it from the active index. Inventory checks can then offer it again.
8. **How are duplicate refunds prevented?** After locking the show, cancellation checks booking status. A unique BookingId and PaymentType pair also rejects a second refund.
9. **What happens on payment failure?** The procedure raises 51013 after ticket insertion, rolls back and leaves no changed header, ticket or payment rows. B09 compares row snapshots.
10. **How is a multi-seat purchase atomic?** All requested seats are validated and sold inside one SQL transaction. The three-seat race left the loser's unshared seat free.
11. **Why share the same Showtime lock?** Sale, cancellation and scheduling changes must observe each other's committed state for the affected show.
12. **Why omit Room locks in booking?** A sale changes ticket occupancy for one screening. TV2 owns room scheduling and takes its own Room lock before Showtime.
13. **Why does lock order matter?** A caller taking Room after Showtime could wait on a scheduler already holding Room and waiting for Showtime. TV3 never introduces that reverse dependency.
14. **Why READ COMMITTED plus explicit locking?** The application lock serializes commands for one show. HOLDLOCK keeps the selected inventory and authorization facts stable during the write.
15. **What does XACT_ABORT do?** It makes many runtime SQL errors abort the transaction. CATCH checks XACT_STATE and rolls back outstanding work before rethrowing.
16. **What do COMMIT and ROLLBACK do?** Commit makes the entire sale or refund visible as a completed transaction. Rollback undoes its pending changes. Neither test identity gaps nor ticket sequence numbers prove a sale occurred.
17. **How is the deadline calculated?** After acquiring the show lock the procedure obtains SQL UTC time and compares StartUtc with that time plus 30 minutes.
18. **Why allow exactly 30 minutes?** The contract uses an inclusive greater-than-or-equal comparison. B13 verifies equality and one millisecond below using fixed datetime2 values.
19. **Why refund the original payment?** That successful charge records what the customer paid. Repricing inventory later cannot change it.
20. **Why store Tickets.Price?** The snapshot explains individual ticket amounts after catalog or seat-class changes. B12 verifies it survives cancellation.
21. **How do online and counter sales differ?** Online binds the current customer and a NULL seller. Counter binds the chosen active customer and the signed-in staff member.
22. **Why share CreateBooking?** Both channels compete for identical inventory and must apply identical price, locking and payment rules.
23. **Where does actor identity come from?** Spring supplies CineBookPrincipal from the authenticated session. The service passes its user ID to the repository.
24. **How is another customer's booking protected?** Role checks gate routes, detail checks the owner before disclosing children, and cancellation validates the actor in SQL. The live browser returned 403 for both operations.
25. **How are SQL inputs bound?** BookingRepository uses JdbcTemplate and bound parameters, including a bound JSON seat list parsed by SQL Server.
26. **Why avoid db_owner?** It would allow callers to bypass transaction rules and alter the schema. The tested runtime role could read approved objects and execute the two procedures.
27. **Why restrict direct transaction-table writes?** Changing a ticket independently could leave its header and ledger inconsistent. The independent schema fixture demonstrates exactly that failure.
28. **How do refunds affect revenue?** Successful PAYMENT contributes to gross and REFUND to refunds. The net is their difference. Aggregate by posting to avoid multiplying a charge by ticket count.
29. **Why store separate transaction timestamps?** A refund may fall on a later reporting date. The UTC time of each posting determines its own Vietnam-local reporting day.
30. **How was SQL transaction correctness verified?** The real procedure suite compared all three tables around rejected commands, tested rollback after ticket insertion, checked XACT_STATE and transaction count, and reconciled successful history.
31. **What evidence proves double-sale protection?** Day 5 records the two SQL sessions, bounded gate, commit, 51012 and final row assertions. The clean database repeated the race.
32. **How do mocks differ from integration evidence?** MockMvc with a mocked repository verifies HTTP routing and error translation. JDBC with SQL Server exercises constraints and procedures. Two SQLCMD connections exercise competing transactions.
33. **How can a teammate reproduce it?** Follow the Day 6 installation order, configure the DB environment, run the wrapper, then the sequential SQL and concurrent session scripts against separate disposable fixtures.
34. **What if the connection fails after a possible commit?** Check the authenticated history and detail before resubmitting. The current contract has no client idempotency key. A lost response alone cannot determine the commit outcome.
35. **Which limits remain?** The exact boundary is a predicate test, the payment is simulated, fixture showtimes age, and these tests do not measure throughput, crash recovery or production durability settings.

## Rehearsal and fallback

The automated Edge rehearsal ran the customer screen at 1280 px and staff at 390 px. The customer bought both seat classes, viewed a ledger and confirmed the refund. The second customer received 403 for detail and cancellation. Staff completed a sale and admin opened its ledger. The additional 409, 404 and 401 checks used authenticated browser HTTP calls. Screenshot capture followed successful refund confirmation. [Rehearsal screenshot](tv3-day7-refund.png)

The audited ledger moved from 15 postings (1129000 gross, 320000 refunds, 809000 net) to 18 (1389000 gross, 505000 refunds, 884000 net). A later rerun of all nine race fixtures passed and the final whole-database audit returned 27 postings, 2088000 gross, 575000 refunds and 1513000 net. The report APIs were independently checked by the Day 5 reconciliation suite. If infrastructure is unavailable, present the real screenshot, the session results and these recorded totals. Label replayed evidence explicitly. TV4 owns backup/restore and performance evidence. The team owns final slides, video and scheduling of the live defense.

The final admin browser check waited for the daily and movie rows to render and asserted the displayed gross, refund and net against the final SQL totals. All three matched. The final remote fetch still identified the initial verified base as the latest develop revision.