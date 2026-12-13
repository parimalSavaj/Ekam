# Reminders

Things we decided to do later.

## 1. Delete leftover files when storage was down

**When to do it:** when we build the background jobs (Phase B in `IMPLEMENTATION.md`).

**Problem:** when a workspace is deleted, its files are deleted from storage too. If storage is down at that moment, the workspace is deleted but its files stay in storage. The server only writes an error in the log and does not try again.

The same thing can happen when a knowledge base or a single source is deleted.

**Log messages to watch until then:**

- `Files of a deleted workspace could not be removed from storage`
- `Files of a deleted knowledge base could not be removed from storage`
- `Deleted source file could not be removed from storage`

**What to build:**

1. Add a small database table that keeps a list of "files to delete".
2. When something is deleted, save its file locations in this table in the same transaction.
3. A background job deletes those files from storage and keeps trying until each one is gone.
4. When a file is gone, remove it from the list.

**Done when:** we stop storage, delete a workspace, start storage again, and the files are deleted without anyone doing anything.

## 2. Make the upload URL limit count the last 60 seconds

**When to do it:** before real users use the app.

**What the limit does:** one user can ask for file upload URLs 30 times per minute (`POST .../sources/files/upload-urls`). One request can ask for up to 10 files from our page. Nothing else is counted: not sending the file, not "Add", not web pages. The count is in the `upload_link_limits` table.

**Problem:** the count starts again from zero when its minute is over, so a user can pass the limit around that moment. Example:

- 10:00:00: 1 request. The minute starts.
- 10:00:55: 29 requests. The count is 30.
- 10:01:00: the count starts again, so 30 more are allowed.

That is 59 requests in about 5 seconds. It is not urgent: over a longer time the user still cannot go faster than about 30 per minute.

**What to build:**

1. Add a new migration (do not edit the old one, it is already applied). In `upload_link_limits`, remove `window_started_at` and `request_count`, and add `request_times TIMESTAMPTZ[] NOT NULL DEFAULT '{}'`. It stays one row per user.
2. Change the query in `server/src/infrastructure/repositories/upload-link-limits/`. In one query: remove times older than 60 seconds, and add the current time only if fewer than 30 are left. It must be one query, so two requests at the same moment cannot both pass.
3. A refused request is not saved, so the list never has more than 30 times and needs no cleanup job.
4. In `create-upload-urls.use-case.ts`, use the yes or no answer instead of comparing the count.
5. Update the limit description in `server/AGENTS.md`.

The number 30 stays in `server/src/shared/config/index.ts` (`maxLinkRequestsPerMinute`). The page does not change.

**Done when:** with the example above, only 1 request is allowed at 10:01:00 and the others are refused, and 35 requests at the same moment give exactly 30 allowed.
