# CineBook – Project Plan

## 1. Project Information

| Item | Description |
|---|---|
| Project Name | CineBook |
| Project Type | Cinema Management and Ticket Booking System |
| Course | Database Lab |
| Team Size | 4 members |
| Duration | 4 weeks |
| Development Approach | Database-first |
| Application Type | Web Application |

## 2. Project Objectives

- Design and implement a normalized relational database.
- Ensure data integrity and consistency.
- Manage movies, rooms, seats, and showtimes at a single cinema.
- Implement a reliable ticket booking system.
- Prevent duplicate seat bookings and overlapping showtimes.
- Provide revenue reports and business statistics.
- Apply advanced SQL techniques.
- Evaluate database performance and query optimization.
- Develop a functional web application connected to SQL Server.

## 3. Technology Stack

| Component | Technology |
|---|---|
| Database | Microsoft SQL Server |
| Database Management | SSMS |
| Query Language | T-SQL |
| Backend | Java, Spring Boot |
| Database Access | Spring JdbcTemplate |
| Security | Spring Security |
| Frontend | HTML, CSS, JavaScript |
| UI Framework | Bootstrap |
| Data Visualization | Chart.js |
| API Testing | Postman |
| Version Control | Git and GitHub |
| Project Management | GitHub Projects |

## 4. Team Responsibilities

### Member 1 – Team Leader & System Architect

- Project planning and requirement analysis.
- System architecture.
- Backend initialization.
- User management and username authentication.
- Application and database authorization.
- API contract management.
- System integration.
- Security testing and documentation.

### Member 2 – Database Design & Management

- Conceptual and logical database design.
- ER diagrams and relational schema.
- Functional dependencies and normalization.
- Database constraints and seed data.
- Movie, room, seat, and showtime management.
- Showtime conflict prevention.
- Database integrity testing.

### Member 3 – Booking & Transaction

- Booking workflow and business rules.
- Booking, ticket, and payment database design.
- Stored procedures for booking and cancellation.
- Transaction and concurrency management.
- Simulated payment processing.
- Customer website.
- Booking and rollback testing.

### Member 4 – Analytics & Database Optimization

- Reporting requirements.
- Advanced SQL queries.
- Views and functions.
- Window functions.
- Index design and query optimization.
- Admin dashboard.
- Performance evaluation.
- Integration testing and database backup.

## 5. Development Roadmap

### Sprint 1 – Requirements & Database Foundation

Duration: Day 1–7.

Deliverables:

- Project requirements and business rules.
- ER diagram and relational schema.
- Normalization analysis.
- Initial database schema and seed data.
- System architecture.
- Spring Boot foundation.
- API contract v1.
- UI wireframes.

### Sprint 2 – Core Database & Management Features

Duration: Day 8–14.

Deliverables:

- Username authentication and authorization.
- Movie and genre management.
- Room and seat management.
- Showtime management.
- Showtime conflict prevention.
- Database-connected management interfaces.

### Sprint 3 – Advanced SQL & Booking System

Duration: Day 15–21.

Deliverables:

- Ticket booking and cancellation.
- Simulated payment processing.
- Transaction and concurrency control.
- Booking history.
- Views, stored procedures, functions, and triggers.
- Revenue reports, including revenue by screening room, and dashboard.
- Window functions.

### Sprint 4 – Testing, Optimization & Final Presentation

Duration: Day 22–28.

Deliverables:

- System integration.
- Database integrity testing.
- Security testing.
- Concurrency and rollback testing.
- Index performance evaluation.
- Database backup and restore.
- Final documentation.
- Presentation slides and live demo.

## 6. Git Workflow

- main: stable and reviewed versions.
- develop: integration branch.
- feature/*: individual development tasks.
- fix/*: bug fixes.

Every development task should have a GitHub Issue and a corresponding feature branch.

Changes must be reviewed through Pull Requests before merging into develop.

Database schema changes require approval from the database design owner and affected module owners.

## 7. Definition of Done

A task is considered complete when:

- Its acceptance criteria are satisfied.
- Source code or documentation is committed.
- Relevant tests have passed.
- A Pull Request has been reviewed.
- Required evidence is recorded.
- The changes are merged into develop.

## 8. Success Criteria

- No duplicate active seat bookings in concurrency tests.
- No overlapping active showtimes in the same room.
- Failed booking transactions leave no partial data.
- Database integrity tests pass.
- Revenue reports match transaction records.
- Unauthorized operations are rejected.
- At least one relevant query demonstrates reduced logical reads after index optimization.
- All mandatory features are completed.

## 9. Final Deliverables

- Database design documentation.
- SQL implementation scripts.
- Spring Boot backend.
- Web frontend.
- API documentation.
- Database testing report.
- Performance evaluation report.
- Installation and user guides.
- Final presentation.
- Live demonstration and backup video.

## 10. Project Status

Sprint 1 – Requirements and Database Foundation.

The project plan is subject to team review and approval.