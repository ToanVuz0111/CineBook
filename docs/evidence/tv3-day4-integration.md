# TV3 Day 4 — Cancellation, counter sales and booking management

## Integration baseline

On 18 December 2026, the feature checkout was clean at `16fe789` before implementation. Fetching GitHub confirmed develop at `29942d8`, three commits ahead and zero behind this checkout. Its tree differed only in the root and database READMEs. The automatic approval review rejected the proposed fast-forward under the no-merge instruction. Day 4 therefore runs on `16fe789` plus the working-tree changes. The current develop reference was inspected separately.

TV1 supplied the active session checks, endpoint role matchers, CSRF protection and shared browser client. TV2 supplied the catalog API, SQL inventory and scheduling protections. TV3 Day 2 and Day 3 had already reached develop. TV4 supplied the revenue ledger and reporting endpoints. The TV2 cinema-management branch at `288c1df` has a public showtime controller returning a list and a detail object with roomId, startTime and status. That controller had not reached develop at verification time.

## HTTP interface

All paths below are relative to /api. Every write uses the session CSRF token. The backend resolves the actor from CineBookPrincipal.

| Method and path | Access | Result |
|---|---|---|
| GET /showtimes/{id}/seats | Public | Showtime inventory and current seat prices |
| POST /bookings | CUSTOMER | 201, confirmed header and ordered tickets |
| GET /bookings/me | CUSTOMER | Own paginated booking history |
| GET /bookings/{id} | Owner, STAFF or ADMIN | Historical header, tickets and payment/refund postings |
| POST /bookings/{id}/cancel | CUSTOMER owner | 200, bookingId, status and refundAmount |
| GET /staff/customers | STAFF | Active registered customers, paginated |
| POST /staff/bookings | STAFF | 201, same confirmation shape as online booking |
| GET /admin/bookings | STAFF or ADMIN | Paginated online and counter bookings across customers |

The [API contract](../api-contract.md) and [booking design](../booking-design.md) define the routes, roles, pagination envelope and purchase/refund fields. The documents describe lookup and management contents without a complete item-level JSON example. Lookup items contain customerId, username and fullName. Management items contain the existing booking summary, a customer identification object and nullable staffId. A null staffId identifies an online sale.

Both search routes accept search, page and size with the existing defaults (page 0, size 20, maximum size 100). Lookup searches username and full name; management searches customer name, username, movie title or an exact booking ID. No-match results have an empty items array. The lookup uses EXISTS for role membership. Count and page queries share the same filter. Listing joins only the original successful PAYMENT, sorts by BookedUtc and BookingId descending, and includes cancelled sales at their original total.

## Commands and ledger

Counter checkout accepts customerId, showtimeId, seatIds and paymentOutcome. Online and counter sales use the same seat validation, bound Unicode JSON, procedure invocation and result-set reader. The server supplies the seller and channel. The database checks the active staff actor and active customer, resolves authoritative tariffs and commits a single PAYMENT. SQL Server owns the write transaction. The Java service does not retry ambiguous writes.

Cancellation calls dbo.CancelBookingAndRefund once with the session actor and booking ID. The procedure checks ownership, status and the inclusive 30-minute cutoff under the Showtime application lock. It cancels the whole booking, releases the seats through the filtered index and records the original positive charge amount as a REFUND with its own posting time. Error mapping uses the existing [SQL number and HTTP status table](tv3-day2-booking-sql.md). The customer page uses local time only to decide whether to offer cancellation; SQL Server makes the authoritative decision.

## Customer and staff interfaces

- On `web/customer/index.html`, open a confirmed, potentially eligible booking. The confirmation identifies the booking, screening, ticket count and estimated full refund. A successful response refreshes history and detail and displays the server's refund amount.
- On `web/staff/index.html`, search customers, select one, then select the movie, screening, seats and payment outcome. The browser shares the online checkout module and the session-aware API client. A counter sale returns the actual booking ID, ticket prices and historical total.
- Both staff and admin pages provide booking search, pagination and the authorized detail view. Only the customer area offers the cancellation action. Existing navigation and other team-owned page content remain integrated.
- Movie selection reads the real movie list and detail endpoints. The checkout expects TV2's public showtime list and detail endpoints. While the list is unavailable the page displays an error, leaving lookup and booking management usable.

## Reproduce the verification

Use JDK 25, the Maven Wrapper and the [shared database installation order](../../database/README.md). Configure DB_URL, DB_USERNAME and DB_PASSWORD in the backend process environment. For runtime deployment, install both booking procedures before applying the [TV3 EXECUTE grants](../../database/security/03_tv3_booking_grants.sql). The application role requires scoped reads and procedure execution. The test fixture account also needs the setup rights described in the [Day 3 handoff](tv3-day3-booking-implementation.md).

From the repository root, change to `backend/`. On PowerShell run `.\mvnw.cmd test`; on Command Prompt use `mvnw.cmd test`; on Linux or macOS use `sh ./mvnw test`. Set CINEBOOK_BOOKING_SQL_TESTS=true and CINEBOOK_SQL_TESTS=true only for a dedicated, seeded SQL Server test database. Run SqlServerReportingTests separately with CINEBOOK_REPORTING_TESTS=true and the TV4 reconciliation fixture. Use the same wrapper with `spring-boot:run` to launch the application.

For SQL regression, run booking_fixture.sql followed by 03_test_booking_procedures.sql in the same test connection. Then follow the [two-session instructions](../../database/tests/booking_concurrency/README.md). Run the sequential, concurrent and Java fixture tests at separate times. Successful test sales and refunds remain in the dedicated test database.

## Verification results

| Check | Observed result | Status |
|---|---|---|
| Baseline before edits | Maven discovered 66 tests, 55 passed and 11 opt-in tests were skipped | PASS |
| Final Maven run with SQL integration | 70 discovered, 65 passed, 0 failures/errors, 5 reporting tests skipped for their separate fixture. BookingApiTests: 30. BookingServiceTests: 2. BookingSqlServerTests: 2. | PASS |
| TV4 fixture | All five deferred reporting tests passed separately, for 70 distinct Maven tests passed across the two runs | PASS |
| Real booking commands and reads | Single- and multi-seat sales, ticket prices, staff/customer attribution, lookup, original payment totals, payment failure rollback, denied foreign-owner cancellation, missing booking, invalid counter customer, owner cancellation and repeat rejection | PASS |
| SQL transaction regression | Existing assertion suite completed successfully, including the fixed-timestamp equality predicate at 30 minutes and a real late-cancellation rejection | PASS |
| SQL concurrency | Eight scenarios using two independent sessions. Online versus counter and counter versus counter each produced one sale and a 51012 rejection. Double cancellation produced one refund. Sale/update and sale/showtime-cancel passed in both orders. | PASS |
| Browser and ledger | Chrome with the packaged backend and a temporary limited SQL login exercised staff lookup, real catalog access, admin management search and detail, customer cancellation, refund display and expired-session redirect. The fixture's showtime ID was supplied to the real counter API to exercise FAILURE, SUCCESS and a sold-seat conflict. The owner cancelled through the customer UI. TV4 returned a 75000 charge, a 75000 refund and zero net. | PASS |
| Runtime permissions | Verified the test login lacked sysadmin, db_owner and all nine direct DML permissions on Bookings, Tickets and Payments. The actual application executed both procedures. The temporary login was removed. | PASS |
| Browser checkout through the showtime picker | Public showtime listing was unavailable on the tested checkout. Movie browsing, customer lookup and historical management were available. | BLOCKED |
| Browser during a database outage | A live database outage was not induced. | NOT RUN |

The exact 30-minute result is a deterministic predicate test. The two viewport checks verified horizontal fit at 390 and 1280 pixels on the customer page.

## Day 5 handoff

Integrate the TV2 showtime controller through the team's normal Git workflow, then repeat online and counter checkout starting at the movie picker on desktop and mobile. Re-run the eight two-session races and compare the resulting charge/refund postings against reporting. Verify the deployment login separately from the disposable SQL principal used here. No schema, procedure signature or shared security matcher change is required.
