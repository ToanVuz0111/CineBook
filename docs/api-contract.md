# CineBook – REST API Contract

**Version:** 1.0 Draft  
**Task:** TL06  
**Course:** Database Lab

## 1. Overview

This document defines the REST API contract between the CineBook frontend and backend.

CineBook manages a single cinema with multiple screening rooms, Standard and VIP seats, and simulated payment processing.

Base URL: `http://localhost:8080/api`

## 2. API Conventions

- REST-based communication.
- JSON request and response bodies.
- camelCase JSON properties.
- Plural resource names.
- Integer resource identifiers.
- ISO 8601 date and time formats.
- Showtime timestamps include a UTC offset.
- Business reporting uses the Asia/Ho_Chi_Minh time zone.
- Monetary amounts are represented in VND using integer JSON values.
- Password hashes and database credentials must never appear in API responses.

## 3. Authentication and Authorization

The application uses session-based authentication with Spring Security.

Supported application roles:

- ADMIN
- STAFF
- CUSTOMER

Authenticated requests use the session cookie issued after successful login.

State-changing requests must include a valid CSRF token where required.

The CSRF endpoint provides the token and its expected request header name. The frontend must obtain a fresh token after authentication or logout when required.

Authorization must be enforced on the server.

Customers can only access their own private booking records.

Public registration assigns the CUSTOMER role automatically.

## 4. HTTP Status Codes

| Code | Description |
|---|---|
| 200 | Successful request |
| 201 | Resource created |
| 204 | Successful request without a response body |
| 400 | Invalid request or simulated payment failure |
| 401 | Authentication required or invalid credentials |
| 403 | Access denied |
| 404 | Resource not found |
| 409 | Data or business conflict |
| 500 | Unexpected internal server error |
| 503 | Service unavailable |

## 5. Error Response Format

Example:

```json
{
    "code": "SEAT_UNAVAILABLE",
    "message": "One or more selected seats are unavailable."
}
```

Validation errors may include a fieldErrors property.

Internal exception details and SQL statements must not be exposed to clients.

## 6. Authentication and User Management

Owner: Member 1.

| Method | Endpoint | Access |
|---|---|---|
| POST | /auth/register | Public |
| POST | /auth/login | Public |
| POST | /auth/logout | Authenticated |
| GET | /auth/me | Authenticated |
| GET | /auth/csrf | Public |
| GET | /users/me | Authenticated |
| PUT | /users/me | Authenticated |
| PUT | /users/me/password | Authenticated |
| GET | /admin/users | ADMIN |
| GET | /admin/users/{id} | ADMIN |
| PATCH | /admin/users/{id}/status | ADMIN |
| PUT | /admin/users/{id}/roles | ADMIN |
| GET | /admin/roles | ADMIN |

### 6.1. Register

POST /auth/register

Request:

```json
{
    "username": "customer01",
    "password": "ExamplePassword123!",
    "fullName": "Nguyen Van A",
    "email": "customer@example.com"
}
```

Success: HTTP 201.

```json
{
    "userId": 101,
    "username": "customer01",
    "fullName": "Nguyen Van A",
    "roles": ["CUSTOMER"]
}
```

Errors: VALIDATION_ERROR, USERNAME_ALREADY_EXISTS.

### 6.2. Login

POST /auth/login

Request:

```json
{
    "username": "customer01",
    "password": "ExamplePassword123!"
}
```

Success: HTTP 200.

```json
{
    "userId": 101,
    "username": "customer01",
    "roles": ["CUSTOMER"]
}
```

The server establishes an authenticated session.

Errors: INVALID_CREDENTIALS, ACCESS_DENIED.

### 6.3. CSRF Token

GET /auth/csrf

Success: HTTP 200.

```json
{
    "headerName": "X-CSRF-TOKEN",
    "token": "example-token"
}
```

### 6.4. Update User Roles

PUT /admin/users/{id}/roles

Request:

```json
{
    "roles": ["STAFF"]
}
```

Success: HTTP 200.

The server validates role names and administrative permissions.

## 7. Movie and Showtime Management

Owner: Member 2.

| Method | Endpoint | Access |
|---|---|---|
| GET | /movies | Public |
| GET | /movies/{id} | Public |
| POST | /movies | ADMIN |
| PUT | /movies/{id} | ADMIN |
| PATCH | /movies/{id}/status | ADMIN |
| GET | /genres | Public |
| POST | /genres | ADMIN |
| PUT | /genres/{id} | ADMIN |
| DELETE | /genres/{id} | ADMIN |
| GET | /rooms | ADMIN, STAFF |
| GET | /rooms/{id} | ADMIN, STAFF |
| POST | /rooms | ADMIN |
| PUT | /rooms/{id} | ADMIN |
| PATCH | /rooms/{id}/status | ADMIN |
| GET | /rooms/{id}/seats | ADMIN, STAFF |
| POST | /rooms/{id}/seats | ADMIN |
| PUT | /seats/{id} | ADMIN |
| PATCH | /seats/{id}/status | ADMIN |
| GET | /seat-types | ADMIN, STAFF |
| GET | /showtimes | Public |
| GET | /showtimes/{id} | Public |
| POST | /showtimes | ADMIN, STAFF |
| PUT | /showtimes/{id} | ADMIN, STAFF |
| POST | /showtimes/{id}/cancel | ADMIN, STAFF |

### 7.1. Movie Representation

```json
{
    "movieId": 1,
    "title": "Interstellar",
    "durationMinutes": 169,
    "releaseDate": "2014-11-07",
    "genres": ["Science Fiction", "Adventure"],
    "status": "ACTIVE"
}
```

### 7.2. Create Showtime

POST /showtimes

Request:

```json
{
    "movieId": 1,
    "roomId": 2,
    "startTime": "2026-12-20T19:00:00+07:00",
    "standardPrice": 75000,
    "vipPrice": 110000
}
```

Success: HTTP 201.

The server calculates the showtime end time using the movie duration.

A minimum cleaning interval of 15 minutes is required between consecutive showtimes in the same room.

Errors: SHOWTIME_CONFLICT, INVALID_ROOM, INVALID_MOVIE, INVALID_PRICE.

### 7.3. Search Showtimes

GET /showtimes?movieId=1&date=2026-12-20

The endpoint returns publicly accessible showtimes matching the provided filters.

## 8. Booking and Payment

Owner: Member 3.

| Method | Endpoint | Access |
|---|---|---|
| GET | /showtimes/{id}/seats | Public |
| POST | /bookings | CUSTOMER |
| GET | /bookings/me | CUSTOMER |
| GET | /bookings/{id} | Owner, ADMIN, STAFF |
| POST | /bookings/{id}/cancel | Owner |
| GET | /bookings/{id}/tickets | Owner, ADMIN, STAFF |
| GET | /bookings/{id}/payments | Owner, ADMIN, STAFF |
| GET | /staff/customers | STAFF |
| POST | /staff/bookings | STAFF |
| GET | /admin/bookings | ADMIN, STAFF |

### 8.1. Available Seats

GET /showtimes/{id}/seats

Success: HTTP 200.

```json
{
    "showtimeId": 501,
    "seats": [
        {
            "seatId": 1,
            "seatCode": "A01",
            "seatType": "STANDARD",
            "price": 75000,
            "available": true
        }
    ]
}
```

### 8.2. Create Booking

POST /bookings

Request:

```json
{
    "showtimeId": 501,
    "seatIds": [1, 3],
    "paymentOutcome": "SUCCESS"
}
```

Success: HTTP 201.

```json
{
    "bookingId": 1001,
    "showtimeId": 501,
    "status": "CONFIRMED",
    "totalAmount": 185000,
    "tickets": [
        {
            "ticketId": 2001,
            "seatCode": "A01",
            "price": 75000
        },
        {
            "ticketId": 2002,
            "seatCode": "A03",
            "price": 110000
        }
    ]
}
```

Business requirements:

- The customer identifier is obtained from the authenticated session.
- Selected seats must belong to the selected showtime.
- Duplicate seat identifiers are rejected.
- Seat availability is revalidated within the booking transaction.
- Prices are retrieved from the database.
- The booking must succeed or fail as a whole.
- Failed simulated payments must roll back the booking transaction.
- Concurrent requests must not create duplicate active seat bookings.

The paymentOutcome field is permitted only for the simulated payment environment.

### 8.3. Counter Booking

POST /staff/bookings

Request:

```json
{
    "customerId": 101,
    "showtimeId": 501,
    "seatIds": [4, 5],
    "paymentOutcome": "SUCCESS"
}
```

Success: HTTP 201.

The selected customer must have an existing active account.

The responsible staff member is identified through the authenticated session.

Counter bookings reuse the same transactional booking logic as online bookings.

### 8.4. Cancel Booking

POST /bookings/{id}/cancel

Success: HTTP 200.

```json
{
    "bookingId": 1001,
    "status": "CANCELLED",
    "refundAmount": 185000
}
```

Customers may cancel eligible confirmed bookings at least 30 minutes before the showtime starts.

The refund amount is determined by the finalized refund policy.

Cancellation, seat release, and refund recording must be atomic.

### 8.5. Booking Error Codes

| Error Code | HTTP Status |
|---|---|
| SEAT_UNAVAILABLE | 409 |
| SHOWTIME_STARTED | 409 |
| SHOWTIME_CANCELLED | 409 |
| INVALID_SEAT_SELECTION | 400 |
| PAYMENT_FAILED | 400 |
| CUSTOMER_NOT_FOUND | 404 |
| BOOKING_NOT_FOUND | 404 |
| CANCELLATION_DEADLINE_PASSED | 409 |
| BOOKING_ALREADY_CANCELLED | 409 |
| ACCESS_DENIED | 403 |

## 9. Reporting and Analytics

Owner: Member 4.

| Method | Endpoint | Access |
|---|---|---|
| GET | /reports/dashboard | ADMIN |
| GET | /reports/revenue/daily | ADMIN |
| GET | /reports/revenue/monthly | ADMIN |
| GET | /reports/revenue/movies | ADMIN |
| GET | /reports/revenue/rooms | ADMIN |
| GET | /reports/ticket-sales | ADMIN |
| GET | /reports/occupancy | ADMIN |
| GET | /reports/movie-rankings | ADMIN |
| GET | /reports/export | ADMIN |
| GET | /admin/audit-logs | ADMIN |

### 9.1. Reporting Parameters

| Parameter | Description |
|---|---|
| from | Start date, inclusive |
| to | End date, inclusive |
| movieId | Optional movie filter |
| roomId | Optional room filter |

The backend converts inclusive reporting dates into a half-open timestamp interval using the business time zone.

### 9.2. Daily Revenue

GET /reports/revenue/daily?from=2026-12-01&to=2026-12-31

Success: HTTP 200.

```json
{
    "from": "2026-12-01",
    "to": "2026-12-31",
    "grossRevenue": 15000000,
    "refundAmount": 500000,
    "netRevenue": 14500000,
    "items": [
        {
            "date": "2026-12-01",
            "netRevenue": 6500000
        },
        {
            "date": "2026-12-02",
            "netRevenue": 8000000
        }
    ]
}
```

Net revenue equals successful payment amounts minus successful refund amounts.

Failed payments must not contribute to revenue.

## 10. Pagination and Search

Large collection endpoints should support pagination.

Proposed parameters:

- page: zero-based page number, default 0.
- size: page size, default 20, maximum 100.
- search: optional search keyword.

Example:

GET /movies?page=0&size=20&search=Interstellar

Paginated response:

```json
{
    "items": [],
    "page": 0,
    "size": 20,
    "totalElements": 0,
    "totalPages": 0
}
```

The server must validate pagination and search parameters.

## 11. Health Endpoints

| Method | Endpoint | Access |
|---|---|---|
| GET | /health | Public |
| GET | /health/database | Public, development environment |

Database connectivity response:

```json
{
    "status": "UP",
    "connected": true,
    "database": "CineBook"
}
```

Detailed database health information should be restricted in production.

## 12. Database Integration

- Repositories use Spring JdbcTemplate.
- User-supplied SQL values must be parameterized.
- Critical database operations use stored procedures.
- Booking, cancellation, and showtime transactions must enforce database integrity.
- Reporting APIs use SQL queries, views, functions, and window functions.
- API responses must use DTOs rather than exposing sensitive database records directly.

## 13. API Change Management

- API changes must be documented before implementation.
- Changes affecting another module require review from its owner.
- Breaking changes require approval from the team leader.
- Database schema changes must be coordinated with the database design owner.
- Frontend and backend implementations must follow the approved API contract.

## 14. Pending Decisions

- Final database schema and column definitions.
- Final status enumerations.
- Refund amount policy.
- Staff and administrator booking cancellation permissions.
- Showtime cancellation and refund workflow.
- Stored procedure signatures.
- Complete request and response DTO definitions for remaining endpoints.
- OpenAPI specification and automated API documentation.

All example records and monetary values in this document are illustrative.

This document establishes the initial API baseline and requires team review before final implementation.