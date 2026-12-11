# Family Ledger — Complete System Context

This document captures the full architecture, domain rules, database schema, REST API contract, Flutter client structure, design system, security model, and operational workflows of **Family Ledger**.

---

## 1. Tech Stack & Versions

- **Front End (Web, Android, iOS from one codebase)**:
  - **Flutter** `3.50.3` / **Dart** `3.14.3`
  - **UI library**: `material_ui: ^1.1.0` (used instead of `package:flutter/material.dart`, which is deprecated on Flutter 3.50.3)
  - **State management**: `flutter_riverpod: ^3.5.0` (`Notifier` / `NotifierProvider` / `FutureProvider`)
  - **Routing**: `go_router: ^18.2.0`
  - **HTTP client**: `dio: ^5.11.1`
  - **Token storage**: `flutter_secure_storage: ^11.2.0`
  - **Charts**: `fl_chart: ^1.3.2`
  - **Formatting**: `intl: ^0.20.3` (Indian rupee grouping `en_IN`, local-time date formatting)
- **Back End**:
  - **Python** `3.11.9` in isolated `backend/.venv`
  - **Flask** `3.1.3` (app factory `create_app` in `backend/app/__init__.py`)
  - **ORM & Migrations**: `Flask-SQLAlchemy 3.1.1`, `SQLAlchemy 2.1.10`, `Flask-Migrate 4.1.0` (`alembic 1.20.1`)
  - **Auth & Security**: `PyJWT 2.15.1` (HS256), `bcrypt 5.1.0`, `Flask-Limiter 4.1.1`, `Flask-Cors 6.0.5`
  - **Database**: SQLite for development (`backend/instance/family_ledger_dev.db`), PostgreSQL-ready (`psycopg2-binary 2.9.13`) via `DATABASE_URL`
  - **Tests**: `pytest 9.2.0`

---

## 2. Core Product & Security Rules

1. **Family Codes**:
   - Format `XXXX-XXXX-XXXX` (12 chars from unambiguous alphabet `23456789ABCDEFGHJKLMNPQRSTUVWXYZ`), generated with Python's `secrets` module (`generate_family_code()`).
   - Only the **Super Admin** can create or deactivate family codes.
   - Deactivating a code blocks new sign-ups with that code (`403 family_code_inactive`); existing family members and data remain intact.
2. **Sign-Up & Approval Flow**:
   - Inputs: `name`, `email`, `password` (min 8 chars), `family_code`, and `role` (`Father`, `Mother`, `Brother`, `Sister`, `Son`, `Daughter`, `Grandfather`, `Grandmother`, `Uncle`, `Aunt`, `Cousin`, `Other` — display label only).
   - The **first person** to sign up with a fresh code becomes `access_level = 'family_head'` and `status = 'active'` immediately.
   - Everyone who signs up later with that code becomes `access_level = 'member'` and `status = 'pending'`, seeing only the **Waiting for approval** screen until approved by the Family Head.
   - `rejected`, `removed`, and `suspended` users receive `403 account_inactive` on all endpoints and cannot sign in.
   - One family per account (`users.family_id`).
3. **Access Levels & Clearing Permission (`can_clear`)**:
   - `super_admin`: manages families/codes, user accounts, suspension, and `can_clear` (default `False`). **Never** has access to any family's expenses, clearings, activity log, dashboard, or member lists (`403 forbidden`).
   - `family_head`: active family member who also sees the family code, pending join requests, and can approve/reject requests or remove other active members.
   - `member`: active family member who can view family data, upload expenses, and edit their own uncleared expenses.
   - Only `super_admin` can modify `can_clear`. Only active family users with `can_clear == True` can create clearings.
4. **Expenses & Computed Status**:
   - Amounts are **integer whole rupees** (`>= 1`). Descriptions are capped at **100 characters**. Category is optional (`<= 50` chars).
   - **Status is never stored**: `cleared_amount` is summed from `clearings`, `remaining_amount = amount - cleared_amount`, and status is computed dynamically:
     - `pending`: `cleared_amount <= 0`
     - `partial`: `0 < cleared_amount < amount`
     - `cleared`: `cleared_amount >= amount`
   - Clearing amount must be an integer between `1` and `remaining_amount`.
   - Uploader may edit their own expense **only while `cleared_amount == 0`**; old and new field values are stored in `activity_log`.
   - No deletion of expenses in v1.
5. **Immutable Append-Only Activity Log**:
   - Every mutation (`expense_uploaded`, `expense_edited`, `expense_cleared_partial`, `expense_cleared_full`, `join_requested`, `member_approved`, `member_rejected`, `member_removed`, `can_clear_changed`) writes an `ActivityLog` entry **inside the same database transaction** as the action. Failed or rejected actions leave zero log entries.
   - The API exposes only `GET /api/v1/activity` (no update or delete routes).
6. **Strict Family Isolation**:
   - Every query on `expenses`, `clearings`, `activity_log`, `dashboard`, and `members` filters by `g.current_user.family_id` derived from the authenticated database user (never from request parameters). Cross-family IDs return `404`.
7. **Timezones**:
   - Dates are stored in UTC (`DateTime(timezone=True)`), serialized as ISO-8601 `...Z` strings, and converted to local time in the Flutter UI. `/api/v1/dashboard` and `/api/v1/expenses` accept `tz_offset_minutes` so monthly buckets align with the user's local calendar.

---

## 3. Database Schema (`backend/app/models.py`)

Migrations live in `backend/migrations/versions/`:
- `5a0bc3017c22_phase_1_models.py`
- `fef5559d911a_phase_2_expenses_and_clearings.py`

| Table | Key Columns | Notes |
| --- | --- | --- |
| `families` | `id`, `name`, `code` (unique), `is_active`, `created_by_id`, `created_at`, `deactivated_at` | `code` is `XXXX-XXXX-XXXX` |
| `users` | `id`, `family_id` (FK), `name`, `email` (unique), `password_hash`, `role_label`, `access_level`, `can_clear`, `status`, `created_at`, `joined_at`, `updated_at` | `status`: `pending` / `active` / `rejected` / `removed` / `suspended` |
| `expenses` | `id`, `family_id` (FK), `uploaded_by_id` (FK), `title`, `description` (`<=100`), `amount` (`>0`), `category`, `created_at`, `updated_at` | Check constraint `amount > 0`; no stored `status` column |
| `clearings` | `id`, `family_id` (FK), `expense_id` (FK), `cleared_by_id` (FK), `amount` (`>0`), `note`, `created_at` | Check constraint `amount > 0` |
| `activity_log` | `id`, `family_id` (FK), `actor_id` (FK), `target_user_id` (FK), `expense_id` (FK), `action`, `summary`, `details` (JSON), `created_at` | Append-only; read-only via API |
| `refresh_tokens` | `id`, `user_id` (FK), `token_hash` (SHA-256 unique), `expires_at`, `revoked_at`, `replaced_by_id`, `created_at` | Rotated on every refresh; replay revokes all user tokens |
| `device_tokens` | `id`, `user_id` (FK), `token` (unique), `platform`, `created_at` | Reserved for future push notifications |

---

## 4. Flask REST API Reference (`/api/v1`)

All error responses return JSON:
```json
{ "error": { "code": "...", "message": "..." } }
```
Paginated endpoints return:
```json
{ "items": [...], "page": 1, "per_page": 20, "total": 42, "pages": 3 }
```

### Health (`backend/app/api/v1/health.py`)
- `GET /api/v1/health` — Runs `SELECT 1` and returns `{"status": "ok", "database": "ok"}`.

### Auth & Profile (`backend/app/api/v1/auth.py`)
- `POST /api/v1/auth/signup` *(rate-limited `10/min`)* — Registers user with family code & role.
- `POST /api/v1/auth/login` *(rate-limited `10/min`)* — Verifies bcrypt password; allows `active` and `pending` users; blocks `rejected`/`removed`/`suspended`.
- `POST /api/v1/auth/refresh` — Rotates SHA-256 refresh token; detects reuse and revokes all user sessions on replay.
- `POST /api/v1/auth/logout` — Revokes the supplied refresh token.
- `GET /api/v1/auth/me` *(allows `pending`)* — Returns authenticated user profile + `family_name`.
- `PATCH /api/v1/auth/me` *(allows `pending`)* — Updates `name`, `role` / `role_label` (non-super-admin), and password (`current_password` + `new_password`).
- `DELETE /api/v1/auth/me` *(allows `pending`; blocks `super_admin`)* — Optional `password` check; anonymizes PII, sets `status='removed'`, revokes refresh tokens & deletes device tokens while preserving audit log integrity.

### Super Admin (`backend/app/api/v1/admin.py`, requires `super_admin`)
- `GET /api/v1/admin/families` — Filterable by `q`, `is_active`; returns member/pending counts (never expenses/activity).
- `POST /api/v1/admin/families` — Creates family with generated `XXXX-XXXX-XXXX` code.
- `POST /api/v1/admin/families/<id>/deactivate` — Deactivates code.
- `GET /api/v1/admin/users` — Filterable by `q`, `status`, `family_id`, `can_clear`.
- `PATCH /api/v1/admin/users/<id>/can-clear` — Sets `can_clear` boolean and records `can_clear_changed` in that family's `activity_log` in the same transaction.
- `PATCH /api/v1/admin/users/<id>/suspend` — Suspends or reactivates user; revokes refresh tokens on suspension.

### Members & Join Requests (`backend/app/api/v1/members.py`, strictly `family_id`-scoped)
- `GET /api/v1/members` *(active family user)* — Paginated active members, searchable via `q`; includes `family.code` and `pending_count` only for `family_head`.
- `GET /api/v1/members/requests` *(`family_head` only)* — Paginated `pending` join requests.
- `POST /api/v1/members/requests/<id>/approve` *(`family_head` only)* — Activates member + logs `member_approved`.
- `POST /api/v1/members/requests/<id>/reject` *(`family_head` only)* — Rejects member, revokes tokens + logs `member_rejected`.
- `POST /api/v1/members/<id>/remove` *(`family_head` only; cannot remove self)* — Sets `removed`, clears `can_clear`, revokes tokens + logs `member_removed`.

### Expenses, Clearings, Activity & Dashboard *(active family users only; `pending` & `super_admin` blocked with `403`)*
- `GET /api/v1/expenses` (`backend/app/api/v1/expenses.py`) — Filters: `q`, `month` (`YYYY-MM`), `status` (`pending`/`partial`/`cleared`), `member_id`, `tz_offset_minutes`; returns `items`, pagination, `summary` (`count`, `total_amount`, `cleared_amount`, `remaining_amount`), and `available_months`.
- `POST /api/v1/expenses` — Creates expense + logs `expense_uploaded`.
- `GET /api/v1/expenses/<id>` — Expense detail including `clearings` history.
- `PATCH /api/v1/expenses/<id>` — Uploader-only while `cleared_amount == 0`; logs `expense_edited` with `{old, new}` changes.
- `POST /api/v1/clearings` (`backend/app/api/v1/clearings.py`) — Requires `can_clear == True`; validates `1 <= amount <= remaining`; locks row (`with_for_update()`); logs `expense_cleared_partial` or `expense_cleared_full`.
- `GET /api/v1/activity` (`backend/app/api/v1/activity.py`) — Filters: `q`, `action` (`uploaded`, `edited`, `cleared`, `member`, or exact action), `member_id`, `date_from`, `date_to`.
- `GET /api/v1/dashboard` (`backend/app/api/v1/dashboard.py`) — Returns `months` (current month first, where `cleared_amount + remaining_amount + pending_amount == total_amount`, `percent_cleared`, `waiting_items`, `last_cleared_items`) and `recent_activity` (latest 5 entries).

### Security Enforcement (`backend/app/security.py`, `backend/app/__init__.py`)
- `authenticate_current_user` re-loads the `User` row from the DB on every request so suspended/removed/rejected users lose access immediately.
- Security response headers on every response: `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, plus `Cache-Control: no-store` on `/api/*`.
- Production mode (`FLASK_ENV=production`) refuses default secrets and enables `ProxyFix` when `TRUST_PROXY=true`.

---

## 5. Flutter Client Architecture (`lib/`)

```
lib/
├── main.dart                           # ProviderScope + MaterialApp.router
├── core/
│   ├── app_colors.dart                 # Exact palette, chip colors, donut & current-card tokens
│   ├── app_theme.dart                  # Typography scale, 16px cards, 10px inputs, 44px buttons (Inter TODO)
│   ├── constants.dart                  # API_BASE_URL (--dart-define), breakpoints (1120 / 900), 44px tap target, roles
│   ├── format.dart                     # Indian rupee formatting (₹) & local-time date formatters
│   └── router.dart                     # GoRouter + AuthRouterNotifier + role/status redirects
├── models/
│   ├── api_exception.dart
│   ├── app_user.dart
│   ├── expense.dart                    # Expense, ClearingRecord, computed status & remaining
│   ├── dashboard_data.dart
│   ├── activity_entry.dart
│   ├── family_member.dart
│   └── admin_family.dart
├── data/
│   ├── api/
│   │   ├── token_storage.dart          # SecureTokenStorage (flutter_secure_storage)
│   │   └── api_client.dart             # Dio + Bearer injector + single-flight 401 refresh lock
│   └── repositories/
│       ├── auth_repository.dart
│       ├── dashboard_repository.dart
│       ├── expenses_repository.dart
│       ├── activity_repository.dart
│       ├── members_repository.dart
│       └── admin_repository.dart
├── features/
│   ├── auth/                           # auth_controller, sign_in, sign_up, waiting_approval, account_settings
│   ├── home/                           # home_controller, home_screen, month_card (140px fl_chart donut)
│   ├── expenses/                       # expenses_controller, expenses_screen, expense_filter_logic, form/detail/clear dialogs
│   ├── activity/                       # activity_controller, activity_screen (day-grouped timeline)
│   ├── members/                        # members_controller, members_screen (family code, join requests, members table)
│   └── admin/                          # admin_controller, admin_shell_screen (families/codes & users tabs)
└── widgets/
    ├── app_shell.dart                  # >=900px top nav + profile menu; <900px bottom NavigationBar + FAB
    ├── brand_logo.dart
    ├── status_chip.dart
    ├── expense_card.dart
    ├── activity_dot.dart
    └── skeleton_box.dart               # SkeletonBox + StateFeedbackCard (empty/error retry)
```

### Routing Guards (`lib/core/router.dart`)
- `AuthStatus.initializing` → `/loading`
- `AuthStatus.unauthenticated` → `/sign-in` or `/sign-up`
- `AuthStatus.pending` → locked to `/waiting`
- `AuthStatus.superAdmin` → `/admin` or `/settings`
- `AuthStatus.active` → `/` (Home), `/expenses`, `/activity`, `/members`, `/settings`

---

## 6. Configuration, CLI Commands & Dev Seed Data

### Environment Variables (`backend/.env.example` / `backend/.env`)
- `FLASK_ENV` (`development` | `testing` | `production`)
- `SECRET_KEY`, `JWT_SECRET_KEY`
- `DATABASE_URL` (currently `sqlite:///family_ledger_dev.db` → `backend/instance/family_ledger_dev.db`; supports `postgresql://...`)
- `CORS_ORIGINS` (`*` for local Flutter Chrome random ports; exact origin list in production)
- `JWT_ACCESS_EXPIRES_MINUTES` (`15`), `JWT_REFRESH_EXPIRES_DAYS` (`30`)
- `SUPER_ADMIN_EMAIL`, `SUPER_ADMIN_PASSWORD` (used by `flask seed-admin`)

### CLI & Run Commands
From `backend\`:
```bat
.venv\Scripts\flask.exe --app wsgi:app db upgrade
.venv\Scripts\flask.exe --app wsgi:app seed-admin
.venv\Scripts\flask.exe --app wsgi:app seed-dev
.venv\Scripts\flask.exe --app wsgi:app run --host 0.0.0.0 --port 5000 --debug
```
From project root:
```bat
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:5000
```

### Seeded Development Families (`backend/app/dev_seed.py`, dev-only)
- **Sharma Family** (code `K7Q2-9XMD-4PWT`, password `Password123!`):
  - `ramesh@sharma.dev` (`Father`, `family_head`, `can_clear=True`, `active`)
  - `lakshmi@sharma.dev` (`Mother`, `member`, `can_clear=True`, `active`)
  - `karthik@sharma.dev` (`Brother`, `member`, `can_clear=False`, `active`)
  - `divya@sharma.dev` (`Sister`, `member`, `can_clear=False`, `active`)
  - `ravi@sharma.dev` (`Uncle`, `pending`) and `anika@sharma.dev` (`Cousin`, `pending`)
  - Sample expenses across Oct, Nov, and Dec 2026 + activity log entries.
- **Patel Family** (code `M4N8-2PQR-7VXY`, password `Password123!`):
  - `amit@patel.dev` (`Father`, `family_head`, `can_clear=True`, `active`)
  - `priya@patel.dev` (`Mother`, `member`, `can_clear=False`, `active`)

---

## 7. Verification Suite

- **Back End (`backend/tests/`)** — Run `.venv\Scripts\pytest.exe -v` inside `backend\`:
  - `test_health.py` (3 tests): health check, 404 JSON format, security headers, production secret guard.
  - `test_auth_and_admin.py` (5 tests): `seed-admin`, family code lifecycle & deactivation, first-user Family Head vs pending signup, refresh token rotation & reuse detection, self-delete, Super Admin `can_clear`/suspend & family endpoint isolation, profile & password update.
  - `test_members_and_isolation.py` (2 tests): join request approve/reject/remove, failed actions leave no log, strict cross-family isolation.
  - `test_expenses_clearings_activity.py` (6 tests): expense upload/edit/clear rules, atomic activity logging, immutable activity log, pending & Super Admin blocks, cross-family isolation, dashboard math, `seed-dev`.
- **Front End (`test/`)** — Run `flutter analyze` and `flutter test` from root:
  - `components_and_filters_test.dart` (4 tests): `StatusChip`, `ExpenseCard`, `MonthCard`, `applyExpenseFilters`.
  - `widget_test.dart` (7 tests): Auth redirects & sign-up, waiting screen guard, wide/narrow shell layout, Super Admin console, Activity/Members & top-right Profile management navigation, Expenses `Clear` button `canClear` gating, `StatusChip` & `ExpenseCard`.
