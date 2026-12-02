# Backend environment variables (secrets live outside the repo)

| Variable | Purpose |
|---|---|
| `FIRMS_MAP_KEY` | NASA FIRMS API key for archive/daily Egypt fire feeds (`fetch_archive.py`, `update_firms.sh`). |
| `GMAIL_USER` | OTP sender address (ekhalaf978@gmail.com). |
| `GMAIL_APP_PASSWORD` | Gmail App Password for SMTP (whitespace is stripped). Without it OTP delivery is reported as `unavailable`. |
| `FIREBASE_SERVICE_ACCOUNT` | Path to the Firebase service-account JSON (project terraflare-775ad). Without it, push sending is dormant. |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | Alternative: the same JSON inline. |

Current live secrets are held in the vault and in `/home/sandbox/.terraflare/` on the build machine, never in this repo or the Flutter app.
