# CineBook – Business Rules

**Version:** 1.1  
**Status:** DEC01–DEC07 confirmed. Section 10 contains proposals for team review.

## 1. Confirmed Business Decisions

| ID | Decision |
|---|---|
| DEC01 | The system manages a single cinema with multiple screening rooms. |
| DEC02 | Customers can cancel eligible bookings at least 30 minutes before the showtime starts. |
| DEC03 | A minimum cleaning interval of 15 minutes is required between consecutive showtimes in the same room. |
| DEC04 | The system supports Standard and VIP seats. |
| DEC05 | Payment processing is simulated with successful and failed outcomes. |
| DEC06 | Users authenticate using a username and password. |
| DEC07 | Counter bookings require an existing registered customer account. |

All seven decisions apply to P0. P1 defers screens or workflows while retaining the rules that constrain the data.

- BR05–BR07 apply to seeded roles and genres. Role administration and genre maintenance screens are P1.
- BR17–BR18 still apply to inactive rooms and seats. Status management screens are P1.
- BR26–BR27 require P0 to reject changes that invalidate confirmed bookings, including cancellation of the booked showtime.
- BR45–BR46 and BR48–BR49 apply to both P0 revenue reports. BR58 covers daily and movie grouping in P0. Room and monthly grouping and BR47 occupancy reporting are P1.

## 2. User Management

| ID | Business Rule |
|---|---|
| BR01 | Each user must have a unique username. |
| BR02 | Each user must have at least one authorized role. |
| BR03 | Inactive accounts cannot perform authenticated operations. |
| BR04 | Customers can only access their own private booking records. |
| BR05 | Only authorized administrators can manage user roles. |
| BR50 | Passwords must be securely hashed before being stored. |
| BR51 | Public registration must assign the Customer role only. |

## 3. Movie Management

| ID | Business Rule |
|---|---|
| BR06 | A movie can belong to multiple genres. |
| BR07 | A genre can be associated with multiple movies. |
| BR08 | Movie duration must be greater than zero. |
| BR09 | Movies referenced by historical transactions must not be physically deleted. |

## 4. Room and Seat Management

| ID | Business Rule |
|---|---|
| BR10 | The system manages a single cinema containing multiple screening rooms. |
| BR11 | All screening rooms belong to the same cinema. |
| BR12 | A screening room can contain multiple seats. |
| BR13 | Each seat belongs to exactly one screening room. |
| BR14 | Each seat has exactly one seat type. |
| BR15 | Seat codes must be unique within the same screening room. |
| BR16 | Room codes must be unique throughout the system. |
| BR17 | Inactive rooms cannot receive new showtimes. |
| BR18 | Inactive seats cannot be included in new bookings. |
| BR52 | Supported seat types are Standard and VIP. |

## 5. Showtime Management

| ID | Business Rule |
|---|---|
| BR19 | Each showtime is associated with exactly one movie. |
| BR20 | Each showtime takes place in exactly one screening room. |
| BR21 | Showtime end time must be later than start time. |
| BR22 | Active showtimes in the same room must not overlap, including the required cleaning interval. |
| BR23 | Seats assigned to a showtime must belong to its screening room. |
| BR24 | Sellable ticket prices must be greater than zero. |
| BR25 | Customers cannot book tickets for a showtime that has already started. |
| BR26 | A showtime with confirmed bookings cannot be directly modified in a way that invalidates those bookings. |
| BR27 | Cancellation of a showtime with confirmed bookings requires a consistent cancellation and refund process. |
| BR53 | A minimum interval of 15 minutes must be maintained between consecutive active showtimes in the same room. |

## 6. Booking and Ticket Management

| ID | Business Rule |
|---|---|
| BR28 | Every booking must belong to an existing registered customer account. |
| BR29 | Each confirmed booking must contain at least one ticket. |
| BR30 | All tickets within a booking must belong to the same showtime. |
| BR31 | A seat can have at most one active ticket for a specific showtime. |
| BR32 | A booking request containing multiple seats must succeed or fail as a whole. |
| BR33 | Booking amounts must be calculated from authoritative database prices. |
| BR34 | Ticket prices at the time of booking must be preserved. |
| BR35 | A successful booking must generate a unique booking identifier. |
| BR36 | Customers may cancel confirmed bookings at least 30 minutes before the showtime starts. |
| BR37 | Successfully cancelled tickets must release their associated seats. |
| BR38 | Historical booking and ticket records must be preserved. |
| BR54 | Staff must identify an existing active customer account before creating a counter booking. |
| BR55 | Counter bookings must follow the same seat availability and transaction rules as online bookings. |

## 7. Payment Management

| ID | Business Rule |
|---|---|
| BR39 | Each payment transaction must reference an existing booking. |
| BR40 | Payment transaction amounts must be positive. |
| BR41 | Tickets must not be confirmed before successful simulated payment. |
| BR42 | Failed booking transactions must not leave partial confirmed records. |
| BR43 | Refund amounts must not exceed the successfully paid amount. |
| BR44 | Repeated cancellation requests must not generate duplicate refunds. |
| BR56 | Payment processing must support simulated success and failure outcomes. |
| BR57 | Failed payments must not leave seats permanently reserved. |

## 8. Reporting

| ID | Business Rule |
|---|---|
| BR45 | Net revenue equals successful payment amounts minus successful refund amounts. |
| BR46 | Failed payments must not contribute to revenue. |
| BR47 | Occupancy rate is calculated from active booked seats divided by sellable seats for the relevant showtime. |
| BR48 | Revenue reports must use consistent date boundaries. |
| BR49 | Only authorized administrators can access business revenue reports. |
| BR58 | Revenue reports may be grouped by movie, screening room, and reporting period. |

## 9. Proposed Enforcement Strategy

| Business Rule | Enforcement |
|---|---|
| BR01 | UNIQUE constraint |
| BR06–BR07 | Junction table and foreign keys |
| BR08 | CHECK constraint |
| BR13–BR14 | Foreign keys and NOT NULL |
| BR15 | Composite UNIQUE constraint |
| BR16 | UNIQUE constraint |
| BR21 | CHECK constraint |
| BR22, BR53 | Stored procedure and concurrency control |
| BR23 | Composite foreign keys or equivalent validated constraints |
| BR24 | CHECK constraint |
| BR28 | Foreign key and customer-role validation |
| BR30 | Composite foreign keys or equivalent validated constraints |
| BR31 | Unique filtered index and transaction control |
| BR32 | Transaction |
| BR33–BR34 | Stored procedure and historical price storage |
| BR36 | Cancellation procedure and server-side time validation |
| BR37 | Cancellation procedure and transaction |
| BR41–BR44 | Payment and cancellation procedures |
| BR45–BR48 | SQL views, functions, and reporting queries |
| BR49 | Application authorization and database permissions |
| BR50 | Secure password hashing in the application layer |
| BR51 | Application authorization and controlled registration |
| BR52 | SeatTypes reference table |
| BR54–BR55 | Counter-booking service and booking procedure |
| BR56–BR57 | Simulated payment and transaction rollback |

## 10. Proposed MVP database choices

Review these proposals on Day 1 before implementing the schema and procedures. Team approval is pending for every row.

| Topic | Proposed choice |
|---|---|
| Eligible booking cancellation | Refund 100% of the successful payment once, in the same transaction as cancellation and seat release. |
| Booking status | `CONFIRMED`, `CANCELLED` |
| Ticket status | `CONFIRMED`, `CANCELLED` |
| Payment type | `PAYMENT` for a charge, `REFUND` for a refund. Both store a positive amount. |
| Payment status | Store only `SUCCESS` transactions. |
| Showtime status | `SCHEDULED`, `CANCELLED` |
| Failed simulated payment | Roll back the booking transaction. Record neither a payment nor a failure audit entry. |
| Showtime with ticket sales | Reject showtime cancellation once any ticket has been sold, including when the customer later cancels that ticket. |
| Staff cancellation on behalf of a customer | Omit this workflow. The customer cancels their own eligible booking. |
| AuditLogs | Omit the audit table and its API from the MVP. Retain historical booking, ticket, payment and refund records. |
| Time zone | Store timestamps in UTC. Use `Asia/Ho_Chi_Minh` for display and reporting dates. Convert local date boundaries to UTC for queries. |

The schema owners still need to select isolation and locking for seat purchases, refunds and same-room showtime writes, and document the keys, constraints and procedure signatures that enforce these rules.
