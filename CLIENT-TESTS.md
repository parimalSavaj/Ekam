# Client tests: what to build later

**Status:** not planned. On 2026-12-19 we decided the client does not get tests or CI for now (see `REMINDER.md`, item 1). This list is kept so the ideas are not lost if that changes.

This file is a list, so we do not forget. The tests themselves go in the `client` repository, not here. The wider plan is in `REMINDER.md`, item 1.

## Part 1. Upload queue (most important)

Code: `client/src/components/sources/use-upload-queue.ts`

**Adding files**

- [ ] A good file goes from "waiting" to "uploading" to "ready".
- [ ] A wrong file type, an empty file or a file over 50 MB fails at once, and nothing is sent.
- [ ] One bad file does not stop the good files.
- [ ] Files are uploaded one at a time.
- [ ] With 25 files, links are asked for in groups of 10, 10 and 5.

**Lost connection**

- [ ] When the internet goes away, the upload waits. When it comes back, it continues by itself.
- [ ] The page knows the connection is lost, so it can show a message.
- [ ] When the connection is lost during "Add files", the page asks again until it gets an answer.

**Retry**

- [ ] A failed upload can be tried again, and it works.
- [ ] A file the server refused (for example a wrong type) has no retry.
- [ ] A big file continues after the parts that already arrived. Example: 3 of 5 parts arrived, so only 2 are sent.
- [ ] When the upload link has expired, the page gets a new link and starts that file again.
- [ ] When the server says "too many requests" (429), the page waits and tries again.

**Cancel and remove**

- [ ] Removing a "ready" file also deletes its copy in storage.
- [ ] A file that is being uploaded or added cannot be removed.
- [ ] "Cancel all" removes ready and failed files, and lets moving files finish.
- [ ] "Clear failed" removes only failed files.

**Add files (confirm)**

- [ ] Added files leave the list, and the count is right.
- [ ] If one file is refused, only that file shows as failed.
- [ ] If the server answers with an error, the files stay "ready", so the user can add them again.
- [ ] Clicking "Add" twice quickly sends only one request.

**Leaving the page**

- [ ] The browser warns the user when files are still uploading or waiting to be added.
- [ ] There is no warning when only failed files are left.

## Part 2. Server calls

Code: `client/src/lib/api-client.ts` and `client/src/lib/connection.ts`

- [ ] No internet shows "Could not reach the server".
- [ ] An ended login (401) shows "Your session has ended".
- [ ] A server error shows the message and its error code.
- [ ] An unknown error never shows technical details to the user.
- [ ] A temporary problem is tried again 2 more times, then it stops.
- [ ] A permanent problem (for example 404) is not tried again.

## Part 3. Small helpers

Code: `client/src/components/sources/source-format.ts` and `client/src/lib/page-number.ts`

- [ ] File size is easy to read: 1,468,006 bytes shows as "1.4 MB".
- [ ] Hidden characters in a file name cannot make a `.exe` file look like a `.pdf`.
- [ ] A wrong page number in the address (`?page=abc`, `?page=-1`) opens page 1.
- [ ] A very long source name is cut off with "…".

## Part 4. Full browser tests (last, optional)

These open a real browser and click like a user. They are slower, so keep only a few.

- [ ] A visitor who is not logged in cannot open the workspace pages.
- [ ] Create a workspace, then a knowledge base, upload a file and see it in the list.
- [ ] Delete that file, and it is gone from the list.

These need a test login, because a test cannot click through the real Google login.

## Part 5. CI

- [ ] Every push to the `client` repository runs: lint, type check, build and tests.

## Done when

- A change that breaks one of these rules shows a red mark on GitHub.
- A good change shows a green mark.
