# Root Super Admin bootstrap

Set `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, and `FIREBASE_PRIVATE_KEY` in the operator environment.

Existing account: `node scripts/bootstrap_root_admin.mjs --phone <ROOT_PHONE>`

Explicit new account: `node scripts/bootstrap_root_admin.mjs --phone <ROOT_PHONE> --create`

The password is requested twice in a TTY, never echoed, logged, stored in Firestore, or accepted as a command-line argument. The tool is idempotent for the same UID and refuses to replace a different Root.
