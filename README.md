# 📚 Digital Library Management System

> A full-stack library management application built with **Java Swing** and **PostgreSQL** — managing books, physical copies, members, loans, overdue penalties, and damage reports with role-based access control.

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-15%2B-336791?logo=postgresql&logoColor=white)
![Java](https://img.shields.io/badge/Java-17%2B-ED8B00?logo=openjdk&logoColor=white)
![Swing](https://img.shields.io/badge/GUI-Java%20Swing-007396)
![License](https://img.shields.io/badge/license-Academic-blue)

---

## Table of Contents

1. [Overview](#overview)
2. [Features](#features)
3. [Roles & Permissions](#roles--permissions)
4. [Tech Stack](#tech-stack)
5. [Architecture](#architecture)
6. [Database Schema](#database-schema)
7. [Business Rules & Triggers](#business-rules--triggers)
8. [Getting Started](#getting-started)
9. [Demo Accounts](#demo-accounts)
10. [Usage Walkthrough](#usage-walkthrough)
11. [Project Structure](#project-structure)
12. [Analytical Dashboard](#analytical-dashboard)
13. [Team & Collaboration](#team--collaboration)
14. [License](#license)

---

## Overview

The **Digital Library Management System** is a desktop application for running a real library's day-to-day operations. It tracks the library's **catalog** (books), the **physical copies** on the shelves, **members** who borrow them, and every **loan** from checkout to return. When a loan runs past its deadline, the system automatically calculates the penalty. When a copy comes back damaged, staff can report it and the copy is taken out of circulation.

All business rules — availability checks, overdue penalties, duplicate prevention, permission enforcement — live in the **database** (triggers, constraints, stored procedures, and role grants), not in the GUI. The Java Swing front-end is a thin client that sends `PreparedStatement` queries and displays whatever the database decides.

The project is developed by two teams working against a single shared contract:

- **Team A (SQL)** — schema, seed data, triggers, procedures, analytical queries, and security roles.
- **Team B (GUI)** — Swing application, JDBC connectivity, login flow, CRUD panels, and dashboard.

---

## Features

### 📖 Catalog & Inventory Management
- Add, edit, and remove **books** (title, author, ISBN, etc.)
- Register and track **physical copies** of each book by barcode
- Each copy has a live **status**: `available`, `borrowed`, `damaged`, or `lost`
- Duplicate ISBNs and barcodes are rejected by unique constraints

### 👥 Member Management
- Register **members** with contact details (email enforced unique)
- View a member's full loan history
- Track open loans per member

### 🔄 Loans & Returns
- **Check out** a copy to a member — creates a loan with a borrow date and deadline
- **Return** a copy via the `return_loan(loan_id, date)` procedure
- A copy cannot be borrowed if it is already borrowed, damaged, or lost
- A copy cannot be manually flipped to `borrowed` without an active loan (and vice versa)

### ⏰ Overdue Tracking & Penalties
- The `v_loan_overdue` view lists every loan past its deadline with:
  - `loan_id`, `member_id`, `copy_id`, `borrows_date`, `deadline`
  - `days_overdue` — how many days late
  - `projected_penalty` — the fine owed so far
- Triggers **auto-create penalties** when a loan becomes overdue

### 🛠️ Damage Reporting
- Staff call `report_damage(copy_id, date)` to flag a returned copy as damaged
- The copy's status is updated and it is removed from the borrowable pool

### 🔐 Role-Based Access Control
- Three application roles: **ADMIN**, **LIBRARIAN**, **READONLY**
- Each app role reconnects to PostgreSQL as a matching **database role** with real `GRANT`-level enforcement
- READONLY users physically cannot write — PostgreSQL itself rejects the query

### 📊 Analytical Dashboard
- Live **overdue loans** panel powered by `v_loan_overdue`
- Five analytical queries (**Q1–Q5**) for library insights (most borrowed titles, top borrowers, overdue trends, etc.)

### 🧹 Clean Error Handling
- All trigger and constraint errors are caught as `SQLException` and shown as friendly `JOptionPane` dialogs — **never** a stack trace

---

## Roles & Permissions

| App Role | DB Role | View Data | Create / Edit | Delete | Manage Loans | Run Dashboard |
|----------|---------|:---------:|:-------------:|:------:|:------------:|:-------------:|
| **ADMIN** | `app_admin` | ✅ | ✅ | ✅ | ✅ | ✅ |
| **LIBRARIAN** | `app_librarian` | ✅ | ✅ | ❌ | ✅ | ✅ |
| **READONLY** | `app_readonly` | ✅ | ❌ | ❌ | ❌ | ✅ |

> Permissions are enforced **twice**: the GUI enables/disables buttons by app role, and PostgreSQL enforces the same rules via `GRANT`s on the DB role. A READONLY user who somehow sends an `INSERT` gets `permission denied for table ...` from the database.

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| **Front-end** | Java 17+, Swing (`JFrame`, `JPanel`, `JTable`, `JOptionPane`) |
| **Data Access** | JDBC with `PreparedStatement` (all queries parameterised — no string concatenation) |
| **Database** | PostgreSQL 15+ |
| **Password Hashing** | `pgcrypto` extension — `crypt()` / `gen_salt('bf')` |
| **Security** | PostgreSQL roles + `GRANT` / `REVOKE` |
| **Business Logic** | PL/pgSQL triggers, stored procedures, views |
| **Build** | `javac` + `java` (plain classpath, no build tool required) |

---

## Architecture

Three-tier, database-centric design:

```
┌─────────────────────────────────────────────────────┐
│  PRESENTATION LAYER  (Java Swing — Team B)          │
│  LoginFrame · CrudPanel · QueryPanel · JOptionPane  │
└───────────────────────┬─────────────────────────────┘
                        │ JDBC PreparedStatement
                        │ (reconnects as DB role after login)
┌───────────────────────▼─────────────────────────────┐
│  DATA ACCESS LAYER  (Java — Team B)                 │
│  DB.java — connection factory + role switching      │
└───────────────────────┬─────────────────────────────┘
                        │ SQL over TCP :5432
┌───────────────────────▼─────────────────────────────┐
│  DATABASE LAYER  (PostgreSQL — Team A)              │
│  Tables · Views · Triggers · Procedures · Roles     │
│  ─────────────────────────────────────────────      │
│  The single source of truth for all business rules  │
└─────────────────────────────────────────────────────┘
```

### Login & role-switch flow

1. User enters username + password in `LoginFrame`.
2. The app runs `PreparedStatement` with `crypt(?, password_hash)` against the `users` table; `pgcrypto` verifies the hash.
3. The user's app role is read and mapped to a DB role:
   - `ADMIN → app_admin`
   - `LIBRARIAN → app_librarian`
   - `READONLY → app_readonly`
4. Team B **reconnects** to PostgreSQL as that DB role.
5. All subsequent CRUD and dashboard queries run under that role's real permissions.
6. Triggers validate every state change; errors bubble up as `SQLException` and are shown as clean dialogs.

---

## Database Schema

### Core tables

| Table | Key column(s) | Purpose |
|-------|---------------|---------|
| `users` | `user_id` | App accounts — `username`, `password_hash`, `role` |
| `books` | `book_id` | Book titles — ISBN (unique), author, etc. |
| `copies` | `copy_id` | Physical copies — barcode (unique), `status`, FK to `books` |
| `members` | `member_id` | Library members — email (unique), contact info |
| `loans` | `loan_id` | Loan records — `member_id`, `copy_id`, `borrows_date`, `deadline`, return date |
| `penalties` | — | Fines auto-created by triggers for overdue loans |

### Views

| View | Columns | Used by |
|------|---------|---------|
| `v_loan_overdue` | `loan_id`, `member_id`, `copy_id`, `borrows_date`, `deadline`, `days_overdue`, `projected_penalty` | Dashboard "Overdue Loans" tab |

### Stored procedures

| Procedure | Signature | Purpose |
|-----------|-----------|---------|
| `return_loan` | `(loan_id, date)` | Closes an open loan and frees the copy |
| `report_damage` | `(copy_id, date)` | Flags a copy as damaged and removes it from circulation |

### Database name & connection

```
Database : digital_library_sys
JDBC URL : jdbc:postgresql://localhost:5432/digital_library_sys
```

---

## Business Rules & Triggers

All rules are enforced **inside PostgreSQL** — the GUI cannot bypass them.

| Trigger message (from DB) | When it fires | What the user sees |
|---------------------------|---------------|--------------------|
| `Copy X is not available (status = ...)` | `INSERT` on `loans` when the copy is borrowed, damaged, or lost | *"This copy cannot be borrowed — it is not available."* |
| `Copy X does not exist` | `INSERT` on `loans` with an unknown `copy_id` | *"Selected copy was not found."* |
| `Cannot mark copy X available: N open loan(s) remain` | `UPDATE` on `copies.status` while a loan is still open | *"Return the open loan before marking the copy available."* |
| `Cannot mark copy X borrowed without an active loan` | `UPDATE` on `copies.status` with no open loan | *"A copy can only be marked borrowed by creating a loan."* |
| `duplicate key value violates unique constraint ...` | Duplicate barcode, ISBN, email, or username | *"A record with this unique value already exists."* |
| `permission denied for table ...` | READONLY user attempts `INSERT` / `UPDATE` / `DELETE` | *"You do not have permission to modify this data."* |

Additional guarantees:

- **Overdue penalties are never computed in Java.** A trigger inserts the penalty row when a loan passes its deadline.
- **Copy status is derived, not free-form.** You can only flip status to `borrowed` by creating a loan, and back to `available` only by returning one.
- **Passwords are never stored or transmitted in plaintext.** `seed.sql` hashes with `crypt()`; the GUI sends the plaintext only through a `PreparedStatement` parameter.

---

## Getting Started

### Prerequisites

- **PostgreSQL 15+** (with the `pgcrypto` extension available)
- **Java 17+** (JDK)
- **PostgreSQL JDBC driver** — `postgresql-42.x.jar`
- `psql` or pgAdmin to run the SQL scripts

### 1. Create the database

```bash
createdb digital_library_sys
```

```sql
-- or from psql
CREATE DATABASE digital_library_sys;
```

### 2. Enable pgcrypto

```sql
\c digital_library_sys
CREATE EXTENSION IF NOT EXISTS pgcrypto;
```

### 3. Load the database (Team A's scripts, in order)

```bash
psql -d digital_library_sys -f db/schema.sql          # tables, views, triggers, procedures
psql -d digital_library_sys -f db/security_roles.sql  # roles + grants
psql -d digital_library_sys -f db/seed.sql            # demo users, books, copies, members
psql -d digital_library_sys -f db/queries.sql         # Q1..Q5 analytical queries
```

### 4. Configure the connection

`src/db/DB.java` points at `jdbc:postgresql://localhost:5432/digital_library_sys`. Update the host/port if your PostgreSQL instance runs elsewhere.

### 5. Compile

```bash
javac -cp ".:lib/postgresql-42.x.jar" -d out $(find src -name "*.java")
```

> On Windows use `;` instead of `:` in the classpath.

### 6. Run

```bash
java -cp "out:lib/postgresql-42.x.jar" Main
```

---

## Demo Accounts

Seeded by `seed.sql` for evaluation:

| Username | Password | App Role | DB Role | What you can do |
|----------|----------|----------|---------|-----------------|
| `admin` | `Admin@123` | ADMIN | `app_admin` | Everything — full CRUD + delete + dashboard |
| `librarian` | `Lib@123` | LIBRARIAN | `app_librarian` | Add/edit records, manage loans, no delete |
| `readonly` | `Read@123` | READONLY | `app_readonly` | Browse data and run dashboard queries only |

> These are **demo plaintext credentials** for the README. The database stores only `crypt(?, password_hash)` values.

DB role credentials (used internally on reconnect):

| DB Role | Password |
|---------|----------|
| `app_admin` | `StrongAdminPass!2027` |
| `app_librarian` | `StrongLibrarianPass!2027` |
| `app_readonly` | `StrongReadPass!2027` |

---

## Usage Walkthrough

### As **admin** — full library workflow

1. **Log in** as `admin / Admin@123` → app reconnects as `app_admin`.
2. **Books tab** → add a book (e.g. *Clean Code*, ISBN `9780132350884`).
3. **Copies tab** → add a physical copy with barcode `BC-001`, status `available`.
4. **Members tab** → register a member with a unique email.
5. **Loans tab** → create a loan: member + copy `BC-001` + borrow date + deadline.
   - The trigger flips `BC-001` to `borrowed`.
   - Try borrowing the same copy again → *"This copy cannot be borrowed — it is not available."*
6. **Overdue tab** → view `v_loan_overdue` to see late loans with `days_overdue` and `projected_penalty`.
7. **Return** the loan via `return_loan(loan_id, today)` → copy becomes `available` again.
8. **Damage** a copy via `report_damage(copy_id, today)` → status becomes `damaged`, excluded from borrowing.

### As **readonly** — permission demo

1. Log in as `readonly / Read@123` → reconnect as `app_readonly`.
2. Browse books, copies, members, and the overdue dashboard — everything loads.
3. Try to add or edit a record → the button is disabled in the GUI, and even a forced `INSERT` returns *"You do not have permission to modify this data."* from PostgreSQL.

### Error handling demo

- Add a copy with a barcode that already exists → *"A record with this unique value already exists."*
- Try to set a borrowed copy back to `available` while a loan is open → *"Return the open loan before marking the copy available."*
- Try to set a copy to `borrowed` manually with no loan → *"A copy can only be marked borrowed by creating a loan."*

All errors appear as `JOptionPane` dialogs showing the database's message — no stack traces, no raw SQLSTATE codes.

---

## Project Structure

```
digital-library-sys/
│
├── db/                          # Team A — SQL layer (single source of truth)
│   ├── schema.sql               # Tables, views, triggers, procedures, constraints
│   ├── security_roles.sql       # app_admin / app_librarian / app_readonly + grants
│   ├── seed.sql                 # Demo users (hashed), books, copies, members
│   └── queries.sql              # Challenge query + Q1..Q5 analytical queries
│
├── src/                         # Team B — Java Swing application
│   ├── Main.java                # Entry point
│   ├── db/
│   │   └── DB.java              # JDBC connection + role-based reconnect
│   └── ui/
│       ├── LoginFrame.java      # Authentication + app-role → DB-role mapping
│       ├── CrudPanel.java       # Generic CRUD for books / members / copies
│       └── QueryPanel.java      # Dashboard: overdue view + Q1..Q5
│
├── docs/
│   └── overlap.pdf              # DB ↔ GUI Contract (cross-team agreement)
│
├── lib/
│   └── postgresql-42.x.jar      # JDBC driver
│
├── CHANGELOG.md                 # Every cross-team change, dated
└── README.md
```

---

## Analytical Dashboard

The **QueryPanel** exposes the library's analytical layer. Each query is a fixed SQL statement delivered by Team A and executed read-only.

| Query | Question it answers |
|-------|---------------------|
| **Challenge query** | The project's signature analysis (see `queries.sql`) |
| **Q1** | Most borrowed titles |
| **Q2** | Top borrowers by loan count |
| **Q3** | Overdue rate / trends |
| **Q4** | Inventory utilisation by status |
| **Q5** | Penalty totals per member |

Plus the live **`v_loan_overdue`** table showing every late loan with `days_overdue` and `projected_penalty`.

---

## Team & Collaboration

This project is split across two teams under a shared **DB ↔ GUI Contract** (`docs/overlap.pdf`). The contract freezes the exact table names, column names, role names, credentials, query text, and trigger error messages that cross the boundary between the database and the GUI. Neither side renames anything unilaterally.

**Team A — SQL / Database Layer**
- `schema.sql`, `seed.sql`, `queries.sql`, `security_roles.sql`
- Tables, views, triggers, stored procedures, constraints
- Security model: PostgreSQL roles, `GRANT`s, `pgcrypto` hashing

**Team B — Java / GUI Layer**
- `Main.java`, `DB.java`, `LoginFrame`, `CrudPanel`, `QueryPanel`
- JDBC connectivity, role-based reconnect, button enabling
- Error handling and user-facing dialogs

### Cross-team ground rules

1. **Schema is frozen** once handed over — changes are announced and confirmed by both teams.
2. **Team B never writes DDL.** Need a column or view? Request it from Team A.
3. **Team A never touches Java.** Query returns unexpected columns? Team A adjusts the query.
4. **Single source of truth.** SQL files belong to Team A; Java files belong to Team B.
5. **No plaintext passwords anywhere.** Hashing happens in `seed.sql`; the GUI sends passwords only through `PreparedStatement`.
6. **Every cross-team change is logged** in `CHANGELOG.md` with date, author, and reason.
7. **No hidden assumptions.** If a value isn't in the contract, it doesn't exist — ask, then add it.

---

## License

Developed for academic purposes as part of the **ENSCS · Introduction to Databases** course. All rights reserved by the authors.
