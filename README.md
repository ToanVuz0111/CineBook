# CineBook – Cinema Management and Ticket Booking

CineBook is a four-person University Database Lab project for a single cinema. The seven-day MVP targets a browser flow from showtime creation through online or counter sale, eligible cancellation and revenue reconciliation. Database design, constraints, transactional SQL and measured query optimization drive the schedule.

The repository contains the Sprint 1 documentation, Spring Boot scaffold, health routes and a database-creation script. The business tables, booking procedures, management APIs and web screens are planned work.

## Stack and repository

Java 25, Spring Boot 4.2.0, Spring Security and JdbcTemplate connect the HTML/CSS/JavaScript frontend to Microsoft SQL Server. The planned frontend uses the same origin as the backend.

| Directory | Contents |
|---|---|
| backend/ | Spring Boot application and Maven Wrapper |
| database/ | T-SQL scripts organized by purpose |
| web/ | Frontend workspace |
| docs/ | Requirements, rules, architecture, design and evidence |
| presentation/ | Presentation workspace |

## Local setup

1. Install JDK 25 and set `JAVA_HOME` to its installation directory. Start a local SQL Server instance with TCP/IP enabled. The sample URL assumes port 1433. Enable SQL login authentication for the application login.
2. In SQL Server Management Studio (SSMS), connect with an account allowed to create databases. Run [00_create_database.sql](database/schema/00_create_database.sql) in full, including its `GO` batch separators. The final query should return `CineBook`.
3. In SSMS under **Security → Logins**, create a SQL login (for example `cinebook_app`) with a local password. Under **User Mapping**, map it to `CineBook` with the public role for the initial connectivity check. Use a separate setup account for DDL. Grant the app only the object permissions required as implementation scripts arrive.
4. From the repository root in PowerShell, set the variables used by [application.properties](backend/src/main/resources/application.properties). Use your instance address and login. [.env.example](.env.example) is a template. The application reads process environment variables.

```powershell
$env:DB_URL = 'jdbc:sqlserver://localhost:1433;databaseName=CineBook;encrypt=true;trustServerCertificate=true'
$env:DB_USERNAME = 'cinebook_app'
$env:DB_PASSWORD = (Get-Credential -UserName $env:DB_USERNAME -Message 'Local SQL login').GetNetworkCredential().Password
Set-Location backend
.\mvnw.cmd --version
.\mvnw.cmd test
.\mvnw.cmd spring-boot:run
```

5. Open `http://localhost:8080/api/health` for application status and `http://localhost:8080/api/health/database` for connectivity. Check that the latter returns `connected: true` and database `CineBook`. Stop the server with Ctrl+C. On macOS/Linux, export the same environment variables and run `sh ./mvnw` from `backend/` with the same arguments.

### SQL script order

Spring SQL initialization is disabled. Today the only executable project SQL script is `database/schema/00_create_database.sql`. As scripts are added, run them manually in dependency order:

1. Database creation, then schema tables, keys, constraints and integrity indexes.
2. Reference and demo seed data in foreign-key order.
3. Functions and views in dependency order, then stored procedures and triggers.
4. Reporting/performance indexes and application security grants.
5. Verification queries and database tests on a disposable test database.

## Seven-day roadmap

| Day | Integration milestone |
|---|---|
| 1 | Agree schema, integrity constraints and procedure interfaces for the finalized business rules |
| 2 | Build schema and seed data, session authentication, booking SQL and report fixtures |
| 3 | Connect catalog management, online booking and revenue queries |
| 4 | Connect showtimes, counter sales, cancellation and reporting UI |
| 5 | Integrate browser flows and verify concurrency and index choices |
| 6 | Test a clean rebuild, authorization, rollback, reports and backup/restore |
| 7 | Rehearse setup and demonstrate the verified P0 flows and database evidence |

Member 1 owns security and integration, Member 2 schema and management, Member 3 booking and transactions, and Member 4 reporting and optimization. Daily assignments, scope and route ownership are in the [project plan](docs/project-plan.md), [requirements](docs/requirements.md) and [API contract](docs/api-contract.md).
