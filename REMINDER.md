# Reminders

Things we decided to do later.

## 1. Add automatic tests and CI

**When to do it:** first. Do this before any other item in this file, so the other work is protected by tests.

**Status:** done for the server (2026-12-19). 211 tests cover every rule below, plus file uploads, the source list
and account deletion, and CI runs them on GitHub (`server/.github/workflows/ci.yml`); the first run was green.
Client tests and a client CI workflow were decided against on 2026-12-19 (parts 2 and 3 for `client`), so
`CLIENT-TESTS.md` is kept only as a record. Still unchecked: a push that breaks a rule showing a red mark.

**Problem:** there are no tests. If a change breaks something, nobody knows until a user complains. Example: someone breaks the limit of 200 sources by mistake, and everything still looks fine.

- **Tests** are small programs that check our code.
- **CI** runs them by itself on every push, and shows a red mark when something fails.

**What to build:**

1. Server tests that use a temporary database, never the real one. Start with the most important rules:
   - A user can never see, change or delete another user's workspaces, knowledge bases or sources.
   - The limits hold, also with many requests at the same moment: 15 workspaces, 50 knowledge bases, 200 sources.
   - Private web addresses and pages that were already added are refused.
   - Confirming the same upload twice creates only one source.
   - The source list has the right pages, filter and totals.
   - `/ready` answers 503 when the database is down.
2. ~~Client tests for the upload queue: lost connection, retry and cancel.~~ Not planned.
3. A CI workflow in the `server` repository. It runs the type checks, the build and the tests. (The client gets none, see the status above.)
4. After that, every new feature adds its own tests in the same change.

**Done when:** a push that breaks one of these rules shows a red mark, and a good push shows a green one.

## 2. Delete leftover files when storage was down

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

## 3. Make the upload URL limit count the last 60 seconds

**Status:** done (2026-12-19). Migration `count-upload-link-requests-in-last-minute`, `tryRecordRequest` in the
repository, and tests in `server/src/modules/sources/tests/upload-link-limit.test.ts` for both checks below.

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

## 4. Show the progress of sources that are being processed

**When to do it:** when we build the background jobs (Phase B in `IMPLEMENTATION.md`). Until then every source stays `stored`, so there is no progress to show.

**Problem:** in Phase B a source takes time to process. The page has to show how far it is, without loading the whole list again every few seconds.

**What to show:**

| Status | On the page | Keep asking the server? |
| --- | --- | --- |
| `stored` | "Waiting" | Yes |
| `processing` | The step, for example "Step 2 of 4: splitting text" | Yes |
| `ready` | No progress | No |
| `failed` | The reason and a Retry button | No |

We show the step and not a percentage, because we only know which step is running.

**What to build:**

1. A small API that takes source ids and returns only their status and current step.
2. The page asks it every few seconds, only for the sources on the open page that are `stored` or `processing`. When none are left, it stops asking.
3. A count of unfinished sources in the `summary` of the source list, so the page can show "3 processing" even when they are on another page.

**Done when:** with 20 sources on the page and 2 processing, the page asks about only those 2, shows their step, and stops asking when both are `ready` or `failed`.
