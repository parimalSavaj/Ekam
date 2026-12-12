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
