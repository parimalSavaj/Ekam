# Ekam migration plan

## What we are doing

Build the platform inside the Git submodule repositories `client/` and `server/`. Ekam is built from `IMPLEMENTATION.md` (the feature list) and this file (the rules).

Migrate features deliberately, applying the requested changes along the way. Specific behavior changes will be defined before implementing each feature.

## Fresh repository boundaries

Treat `client/` and `server/` as fresh, independently runnable repositories. Each repository must own its package manifest, lockfile, installed dependencies, configuration, scripts, and any environment files it needs.

Do not import code, load environment variables, reference assets or configuration, or resolve dependencies from sibling repositories. Create any needed environment setup inside the destination repository, with a local `.env.example` containing placeholders and real environment files excluded from Git. Do not create environment files until configuration is actually needed.

## Client technology and component direction

- Framework: Next.js App Router with React and TypeScript.
- UI foundation: shadcn/ui components, heavily customized for Ekam rather than retaining the default visual style.
- Styling direction: Tailwind CSS with shared theme tokens for the agreed palette, spacing, borders, and typography.
- Icons: Lucide React.
- Package management: npm with a client-owned `package-lock.json`.

Use locally owned shadcn components for reusable controls such as buttons, dialogs, tabs, and cards. Keep application components separate from these primitives. Preserve the agreed full-height left sidebar layout and color palette while customizing the components.

Current starter status: the landing home screen uses Next.js, React, Lucide, Tailwind CSS, and locally owned shadcn Button, Card, Dialog, and Tabs components customized with Ekam theme tokens.

## Where things live

| Area | Location |
| --- | --- |
| Frontend and UI | `client/` |
| API and backend features | `server/` |
| Background processing | Placement and architecture to be decided as part of the backend design (see Phase B in `IMPLEMENTATION.md`) |

## Features to carry forward

Backend implementation must follow `server/AGENTS.md` and the documents in `server/rules/`. Read the general rules and relevant detailed rules before each backend feature. Keep these as plain Markdown files without tool-specific folders or metadata.

- Authentication and user sessions.
- Notebook creation, listing, editing, settings, and deletion.
- Sources: PDF, text, Markdown, URLs, and YouTube.
- Background source extraction, chunking, and embeddings.
- Chat with notebook sources using retrieval, streamed responses, and source references.
- Conversations, history, summaries, and web search.

Confirm changes as feature work is defined.

## UI direction

The public landing page uses a top header with the brand, page navigation, and a primary action. Keep this header inside the landing page components, outside the shared root layout.

Inside the platform, use a modern, full-height left sidebar layout only. **No top header inside the platform.** Keep the same visual language across both experiences.

| Role | Color | Usage |
| --- | --- | --- |
| Main background | `#FAFAFA` — Pearl White | Main application canvas |
| Sidebar and panels | `#F1F5F9` — Soft Cloud | Sidebar and panel surfaces |
| Primary text | `#1E293B` — Deep Slate | Headings and main content |
| Secondary text and borders | `#4B5E77` — Slate Blue | Supporting text and borders |
| Action accent | `#D86A5D` — Matte Coral | Use sparingly for primary buttons and active states |

Define these colors as shared theme tokens in the new client so screens stay consistent.

## Development server lifecycle

If an agent starts the client server for testing, it must stop that server after checking, including when a check fails. Do not leave agent-started servers running or occupy the user's client port. Do not stop an unrelated user-started server.

## Working approach

1. Define the feature and its frontend/backend contract.
2. Implement it in the submodules using the agreed architecture and UI direction.
3. Verify the feature before moving to the next one.

## Decisions still open

- Specific feature and behavior modifications.
- Backend layering follows the adopted server rules; background job technology and deployment placement remain open.
- Whether existing database data needs migration.
- Implementation order and first feature to rebuild.

This file records the migration direction and decisions. The client starter and landing home screen have been authorized and implemented; additional feature migration follows the user's subsequent instructions.
