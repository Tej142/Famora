"""Standalone development seed runner: `python seed_dev.py` inside backend/."""

from app import create_app
from app.dev_seed import seed_development_data

if __name__ == "__main__":
    app = create_app("development")
    with app.app_context():
        res = seed_development_data()
        print(res)
