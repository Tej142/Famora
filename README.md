# Family Ledger

A family expense management system built with **Flutter** (Web, Android, iOS from one codebase) and a **Flask** REST API back end.

## Architecture & Key Rules

- **Strict family isolation**: Every expense, clearing, earning, member, and activity query is scoped server-side to the authenticated user's `family_id`.
- **Computed status & totals**: Expense status (`pending`, `partial`, `cleared`) is computed dynamically from integer rupees and `clearings` rows—never stored. Earnings summary metrics (`earned`, `paid`, `uploaded`, `left_now = earned - paid`, `free_after_bills = earned - uploaded`) are computed from active (`non-voided`) `earnings`, `clearings`, and `expenses`.
- **No hard delete on earnings**: Earnings can be **voided** with a mandatory reason (`earning_voided`); voided rows stay visible in logs/history and are excluded from all totals.
- **Immutable audit log**: Every mutation (expense upload/edit/clearing, earning add/edit/void, join request/approval/rejection, member removal, `can_clear` toggle) writes an append-only `activity_log` row in the same database transaction.
- **Role separation**: Only the **Super Admin** creates/deactivates `XXXX-XXXX-XXXX` family codes and sets `can_clear`, and the API never exposes family expenses, earnings, or activity to the Super Admin.

## Earnings API (`/api/v1/earnings`)

- `GET /api/v1/earnings` — Paginated family earnings with filters (`month=YYYY-MM`, `source`, `member_id`, `status=active|voided`, `q` search on source/note) and `available_months`.
- `GET /api/v1/earnings/summary` — Monthly metrics (`earned`, `paid`, `uploaded`, `left_now`, `free_after_bills`, `entry_count`) plus a 6-month `series` (`earned` vs `paid`).
- `POST /api/v1/earnings` — Create an earning (`source` in `Salary`, `Business`, `Freelance`, `Rent`, `Gift`, `Other`; optional `note` <= 100 chars; whole integer `amount` > 0; `received_on` <= local today; `type` `one_time` or `monthly`). Regular members add for themselves; the Family Head may also add on behalf of another active family member.
- `PATCH /api/v1/earnings/<id>` — Edit an active earning (allowed for the creator or Family Head; logs old/new values).
- `POST /api/v1/earnings/<id>/void` — Void an earning with a required `reason` (allowed for the creator or Family Head).
- `GET /api/v1/dashboard` — Each month card also includes `earned`, `paid`, and `left_now`.
- `GET /api/v1/activity?action=earnings` — Filters activity to `earning_added`, `earning_edited`, and `earning_voided`.

## Project Structure

- `lib/` — Flutter application
  - `lib/core/` — Design tokens (`app_colors.dart`, `app_theme.dart`, `constants.dart`, `format.dart`) & `go_router` guards (`router.dart`)
  - `lib/models/` — Domain models (`app_user.dart`, `expense.dart`, `dashboard_data.dart`, `activity_entry.dart`, `family_member.dart`, `admin_family.dart`)
  - `lib/data/` — `Dio` client with single-flight refresh (`api_client.dart`), `flutter_secure_storage` token store, and repositories
  - `lib/features/` — `auth`, `home`, `expenses`, `activity`, `members`, `admin`
  - `lib/widgets/` — Shared UI components (`app_shell.dart`, `status_chip.dart`, `expense_card.dart`, `skeleton_box.dart`, `activity_dot.dart`)
- `backend/` — Flask REST API (`/api/v1`)
  - `backend/app/` — App factory, config, extensions, models, security, serializers, blueprints (`auth`, `admin`, `members`, `expenses`, `clearings`, `activity`, `dashboard`, `health`)
  - `backend/migrations/` — Alembic / Flask-Migrate migrations
  - `backend/tests/` — Pytest suite
- `screens/` — UI reference mockups (`Home.png`, `Expenses.png`, `Activity.png`, `Members.png`)

---

## Local Development Setup

### 1. Back End (`backend/`)

From `backend\` (PowerShell or Command Prompt):

```bat
python -m venv .venv
.venv\Scripts\pip install -r requirements.txt
copy .env.example .env
```

Edit `backend/.env` to set `SUPER_ADMIN_EMAIL` and `SUPER_ADMIN_PASSWORD`, then apply migrations and seed data:

```bat
.venv\Scripts\flask.exe --app wsgi:app db upgrade
.venv\Scripts\flask.exe --app wsgi:app seed-admin
.venv\Scripts\flask.exe --app wsgi:app seed-dev
.venv\Scripts\flask.exe --app wsgi:app run --host 0.0.0.0 --port 5000 --debug
```

- Health check: `GET http://localhost:5000/api/v1/health`
- Seeded dev accounts (`Password123!`):
  - `ramesh@sharma.dev` (Father, Family Head, `can_clear=True`)
  - `karthik@sharma.dev` (Brother, Member, `can_clear=False`)
  - `ravi@sharma.dev` (Uncle, Pending approval)

### 2. Flutter App (project root)

```bat
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:5000
```

For an Android emulator pointing to your host machine:

```bat
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5000
```

> **Typography note**: Inter font files are not bundled under `assets/fonts/`; the app uses the system font with a `TODO` in `lib/core/app_theme.dart`.

---

## Running Tests & Static Analysis

```bat
REM Back end tests (from backend\)
.venv\Scripts\pytest.exe -v

REM Flutter static analysis & widget/unit tests (from project root)
flutter analyze
flutter test
```

---

## Production Deployment Notes

### 1. Environment Variables (`backend/.env` or platform secrets)

Never commit `.env` or hardcode secrets. In `FLASK_ENV=production`, startup will fail if `SECRET_KEY` or `JWT_SECRET_KEY` uses a default placeholder.

| Variable | Description |
| --- | --- |
| `FLASK_ENV` | Set to `production` |
| `SECRET_KEY` | Strong random 32+ byte secret |
| `JWT_SECRET_KEY` | Distinct strong random 32+ byte secret |
| `DATABASE_URL` | PostgreSQL URI, e.g. `postgresql://user:pass@host:5432/family_ledger` |
| `CORS_ORIGINS` | Exact comma-separated web origins, e.g. `https://ledger.example.com` (never `*` in production) |
| `RATELIMIT_STORAGE_URI` | Redis URI (e.g. `redis://localhost:6379/0`) for multi-worker rate limiting |
| `TRUST_PROXY` | `true` (default in production) enables `ProxyFix` for `X-Forwarded-*` headers |
| `JWT_ACCESS_EXPIRES_MINUTES` | Short access token TTL (default `15`) |
| `JWT_REFRESH_EXPIRES_DAYS` | Refresh token TTL (default `30`) |
| `SUPER_ADMIN_EMAIL` / `SUPER_ADMIN_PASSWORD` | Used only by `flask seed-admin` |

### 2. HTTPS & Reverse Proxy

- Always serve both the Flutter web app and Flask API behind **HTTPS** (e.g. Nginx, Caddy, or a managed cloud load balancer with TLS 1.2+/1.3).
- Terminate TLS at the reverse proxy and forward `X-Forwarded-For`, `X-Forwarded-Proto`, and `X-Forwarded-Host` to Gunicorn/Waitress (`TRUST_PROXY=true` applies `Werkzeug` `ProxyFix` so rate limiting uses real client IPs).
- Build Flutter clients pointing exclusively to the `https://` API origin:
  ```bat
  flutter build web --release --dart-define=API_BASE_URL=https://api.ledger.example.com
  flutter build apk --release --dart-define=API_BASE_URL=https://api.ledger.example.com
  flutter build ipa --release --dart-define=API_BASE_URL=https://api.ledger.example.com
  ```

### 3. Database & Backups

- **PostgreSQL**: Use PostgreSQL in production (`DATABASE_URL`) and run `flask --app wsgi:app db upgrade` during deployment before starting workers. Do **not** run `flask seed-dev` in production (it is blocked outside development mode).
- **Automated backups**: Schedule daily encrypted `pg_dump` backups (or managed RDS/Cloud SQL snapshots) with point-in-time recovery (PITR) enabled, stored in a separate region/bucket:
  ```bash
  pg_dump --format=custom --no-owner "$DATABASE_URL" > "family_ledger_$(date -u +%Y%m%dT%H%M%SZ).dump"
  ```
- **Restore drills**: Regularly test `pg_restore` against a staging database to verify integrity of `families`, `users`, `expenses`, `clearings`, and `activity_log`.
- If running a small single-node SQLite deployment, use SQLite's online backup API (`sqlite3 db.sqlite ".backup 'backup.sqlite'"`) rather than copying the file while writes are active.
