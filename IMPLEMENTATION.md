## Production-Grade RAG Platform — Feature List

Product idea: A multi-tenant AI Knowledge Platform where businesses upload documents, connect data sources, and ask questions using AI, with answers grounded in their own data.

## Phase 1 — Core RAG Features (MVP)

1. ✅ User Authentication — Login, registration, Google OAuth, and account management.
   - Done: Google login (Better Auth cookie sessions) and account settings (display name, active sessions, logout, delete account).
   - Hardened: login rate limits are stored in the database (shared and restart-safe), the real client IP is found behind trusted proxies (`TRUSTED_PROXIES`), deleting an account first removes its stored files, and the API and client send standard security headers, including a Content-Security-Policy on both (the client's uses a new nonce for every page request).
   - By design: login is Google-only. The first login creates the account, so there is no separate registration, password, or password-reset flow.
2. ✅ Workspace Management — Create separate workspaces for different teams or organizations.
   - Done: create, list, rename, and delete workspaces. Each workspace belongs to the user who created it, and no other user can see or change it. One user can own up to 15 workspaces (set in the server's config file).
   - Later, building on this feature:
     - Members and invites — invite people into a workspace and list who has access (#44 Team Collaboration).
     - Roles — owner, admin, editor, and viewer permissions (#28 RBAC). This adds a workspace members table, filled from the current `owner_id`.
     - Permission-aware retrieval — the AI answers only from what a person is allowed to see (#29).
     - Workspace switcher in the sidebar, once a workspace holds content such as knowledge bases (#3).
     - Ownership rules — transfer ownership, and decide what happens to a workspace with other members when its owner deletes their account.
     - Workspace settings — default AI models and RAG settings, usage and cost tracking (#34), and plan limits (#39).
3. ✅ Knowledge Base Management — Create, update, and delete multiple knowledge bases.
   - Done: create, list, edit (name and optional description) and delete knowledge bases inside a workspace. A workspace page lists its knowledge bases as cards, with "New knowledge base" in the page header and rename and delete in the header's actions menu; each knowledge base has its own page.
   - By design: a knowledge base belongs to one workspace and is visible only to that workspace's owner (404 for anyone else). Names do not have to be unique. Deleting a workspace or an account deletes its knowledge bases. A workspace can hold up to 50 knowledge bases (set in the server's config file), and the list is shown in pages of 12.
   - Later, building on this feature:
     - Sources and documents inside a knowledge base (#4 Multi-Source Data Ingestion); deleting a knowledge base will then also remove its content and embeddings.
     - Roles and members replace the owner-only check (#28 RBAC, #44 Team Collaboration).
     - Plan limits on the number of knowledge bases (#39).
4. Multi-Source Data Ingestion — Bring content into a knowledge base from several kinds of sources. Sources are first only stored. A separate event-driven pipeline (#5 to #8) processes them afterwards.
   - Done so far (Phase A intake for the first three sources): PDF upload, a single web page address, and text files (TXT, Markdown, CSV, JSON, HTML). Each is stored with the status `stored`, listed on the knowledge base page (newest first, in pages of 20, with a filter by type; the server counts the totals), and can be deleted. Several files can be added at once, with the button or by dropping them anywhere on the page. Files go from the browser straight to object storage with presigned upload links (they do not pass through the API), one at a time, and wait on the page as "Ready to add". Nothing becomes a source until the user clicks "Add N files"; failed files stay listed with the reason. Deleting a source, a knowledge base, a workspace or an account also removes its stored files. Nothing is read or processed yet.
     - Upload flow: (1) `POST .../sources/files/upload-urls` checks name, type and size and returns one upload link per accepted file (no database row yet). A file of 8 MiB or less gets a presigned POST link sent in one request; a bigger file gets a presigned PUT link per part (at most 100 parts), sent one part at a time, each part's link signed for that part's exact size. (2) The browser sends the file (or its parts) to storage into `tmp/{knowledgeBaseId}/{uploadId}`; for a multipart upload it then calls `POST .../sources/files/uploads/{uploadId}/complete` with every part's number and ETag, which joins the parts into one file at that key (safe to call again if the first answer was lost). (3) `POST .../sources/files/confirm` checks the stored file (size, and that the content matches its type), copies it to `knowledge-bases/{knowledgeBaseId}/sources/{sourceId}` and creates the `stored` source. It is safe to send again: one upload always becomes one source, and the page asks again by itself when the connection was lost. `DELETE .../sources/files/uploads/{uploadId}` cancels an upload, including one still arriving in parts. Every file has its own result.
     - No worker: files that are never confirmed are deleted by a bucket lifecycle rule on `tmp/` (1 day, the smallest unit a lifecycle rule has; the local `silo-init` container creates it, and Amazon S3 needs the same rule plus a CORS rule that allows POST and PUT from the client and exposes the ETag response header). A second lifecycle rule aborts multipart uploads that are never completed or cancelled (a closed tab, a crashed browser) after 1 day, so their parts do not stay in storage indefinitely. A confirm after the `tmp/` rule has run answers "not found or has expired" for the file. No `pending` rows exist, so there is nothing in the database to clean up.
     - API: `GET` (with `page`, `pageSize` and `type`), `POST .../sources/files/upload-urls`, `POST .../sources/files/uploads/{uploadId}/complete`, `POST .../sources/files/confirm`, `DELETE .../sources/files/uploads/{uploadId}`, `POST .../sources/web-pages` and `DELETE .../sources/{id}` under `/api/workspaces/{workspaceId}/knowledge-bases/{knowledgeBaseId}`.
     - Limits: files up to 50 MB (`UPLOAD_MAX_FILE_MB`), enforced by storage itself through the signed link, and up to 20 files per request. The type comes from the file extension, and the content is checked at confirm (a PDF must start with the PDF signature, a text file must not look binary; UTF-16 text from Windows programs is accepted). A user can ask for upload links 30 times in any 60 seconds (set in the server's config file), and links are only given when storage answers. Invisible characters that make a file name look different are removed. A big upload that failed continues after the parts that already arrived. A web address must be http or https, up to 2048 characters, without a user name or password, and public (localhost and private network addresses are refused). The same page can be added only once per knowledge base (a `#section` at the end does not make it a different page). A knowledge base can hold up to 200 sources, files and web pages together (set in the server's config file).
     - Not done yet: the other sources in the catalog, Phase B, and a cleanup for files that storage failed to delete (the failure is logged and the file stays in storage).
   - Approach: two phases, each built one piece at a time, so every change is small enough to review and test.
     - Phase A, intake (this item): support one source at a time and only store it. Nothing is read, fetched or processed. A stored source has the status `stored`.
     - Phase B, pipeline (#5 to #8 and #23): react to stored sources, extract the text, chunk it, embed it and save the vectors, one stage at a time and one source type at a time.
   - Why two phases: intake stays fast and cannot fail because of a slow website, a large file or an AI model that is down. Processing runs in the background, and a failure in one stage does not lose the work of the earlier stages.
   - What intake stores: a file goes to object storage (Amazon S3 in production, a local Silo container in development, both through the S3 API; Silo is the maintained community fork of MinIO, used because the official MinIO community Docker images are no longer published), and the database keeps its key, original name, size and content type. A URL is stored in the database as text and is not fetched at intake. Every source is a row under a knowledge base. Deleting a knowledge base or a source deletes its stored file and, later, its processing results.
   - Source status: `stored`, `processing`, `ready`, `failed`. While processing, the source also records its current stage (extract, chunk, embed or store). When it fails, it records the failed stage and a message that is safe to show to the user.
   - Sources on the knowledge base page: list, add and delete sources in Phase A. Phase B adds a status badge, the current or failed stage, a Retry button on failed sources, and a refresh while sources are processing. The client has no polling today, and IngestIQ's UI has none either, so this is new.
   - IngestIQ source catalog. These are the sources IngestIQ supports. The last column records which ones Ekam will support; confirm it before each source is built.

     | Source | How IngestIQ handles it | Ekam |
     | --- | --- | --- |
     | File upload | PDF, with DOCX and PPTX converted to PDF. Also links to files, and a bulk CSV or Excel file of links | PDF: intake done (Phase A). DOCX, PPTX and bulk links: to decide |
     | Web pages | A list of URLs or an XML sitemap, scraped to markdown through a Crawl4AI server | Single URL: intake done (Phase A). Sitemap and bulk: to decide |
     | Text files | TXT, Markdown, CSV, JSON and HTML are read when they come from S3, Drive or SharePoint. IngestIQ has no pasted-text source | Intake done (Phase A) for upload. CSV is handled as a text file |
     | Spreadsheets | Google Sheets, Excel and CSV links, chunked by rows | Later, under #45 |
     | Images | A file or URL; an AI model captions the image and extracts its text | Later, after the first three sources work end to end |
     | Audio | A file, transcribed | Later, after the first three sources work end to end |
     | Video | A file, a direct URL or YouTube; FFmpeg extracts the audio (yt-dlp for YouTube) and it is transcribed | Later, after the first three sources work end to end |
     | Google Drive | OAuth, selected folders, changes detected by modified time | Later, under #45 |
     | Amazon S3 | The user's own bucket and credentials, changes detected by object key | Later, under #45 |
     | SharePoint | Microsoft Graph with delta sync and eTags | Later, under #45 |
     | Gmail | Emails and attachments through OAuth | Later, under #45 |

   - Phase A order: PDF upload first, then web page URL, then text files (TXT, Markdown, CSV, JSON and HTML), one per change. CSV is handled as a text file here. Excel files and Google Sheets are spreadsheets and belong to #45. Images, audio and video are added later, after file upload, web pages and text files have been checked end to end through the full pipeline (Phase B). A source is done when it can be added, listed, shown with the status `stored` and deleted, and when its stored file or URL is removed on delete. A file is checked for allowed type and size before it is stored. A URL is checked for a valid HTTP or HTTPS address.
   - Phase B design (event-driven):
     - Stages: extract, then chunk, then embed, then store the vectors. Each stage is a background job that starts when the previous stage finishes. A job receives only IDs, loads fresh data, does its work, saves its result and triggers the next stage.
     - Each stage saves its output (extracted text, chunks, vectors), so a later stage can run again without repeating the earlier ones. A stage is safe to run twice: it replaces its own earlier output for that source.
     - Extraction is specific to the source type: parse a PDF, fetch a web page, transcribe audio or video, and so on. Extractors are added one source type at a time, in the same order as Phase A. Every extractor produces the same output: pieces of text with metadata, such as a page number, a URL or a timestamp. The later stages read only that output.
     - Automatic retries: temporary failures (network errors, rate limits, a model that is down) are retried with a delay. When the attempts are used up, the source becomes `failed` with the failed stage. Permanent failures (the source was deleted, the file cannot be read) fail at once without retries.
     - Manual retry: a failed source has a Retry button in the UI. The API restarts only the failed stage. For example, if embedding fails because the model is down, Retry starts at embedding and reuses the extracted text and chunks.
     - Pickup: when the pipeline is introduced it also processes sources that are already `stored`. A periodic check starts any source that is stuck at `stored` or `processing`, because a job could be lost between saving the source and queuing the job.
     - Build order: (1) pipeline foundation: the event and queue mechanism, the worker process, stage tracking, polling in the UI and the retry API (the first part of #23). (2) PDF extraction (#5). (3) Chunking (#6). (4) Embeddings (#7). (5) Vector storage (#8), which sets a PDF to `ready`. (6) Extractors for web pages and text files, one per change. Images, audio and video come after the full process is verified for file upload, web pages and text files. Until the last stage exists, a source rests as `processing` at its last finished stage.
     - Done when, for each stage: the stage works, a failure in it records the failed stage, and Retry resumes from that stage without redoing earlier ones.
   - Reference: IngestIQ (`ingestiq-backend`). It handles each source in its own execution service (`src/application/useCases/pipeline/helpers/*-execution.service.ts`), chosen by the source type in `execute-pipeline.usecase.ts`. After that, one shared chain of events (NATS JetStream) runs document processing, chunking, embedding and vector storage. It records the failed stage on a document (`document_processing`, `embedding_generation` or `vector_storage`), but its reprocess action re-fetches the source and starts over. Resuming at the failed stage is new in Ekam. Ekam also stores sources before processing them, while IngestIQ fetches and processes during the same run. Nothing is imported from IngestIQ.
   - Open decisions: which of the remaining sources Ekam supports (see the catalog), the event and queue mechanism (pg-boss on the existing PostgreSQL can queue a job in the same transaction that saves the source, which avoids a lost job; BullMQ needs Redis), where stage outputs are kept (the database or object storage) and the embedding model and its dimension. Decided in Phase A: object storage (S3 API; Silo locally), the allowed file types, and the 50 MB size limit.
   - Not in scope for #4: Notion, GitHub, Confluence and Slack. IngestIQ has no connectors for them.
5. Document Processing — Extract clean text, headings, tables, and document metadata.
   - Built in Phase B of #4, as the extract stage. PDF first, then one extractor per source type. The extracted text is saved so the chunk stage can be retried alone.
   - Reference: IngestIQ reads PDFs in small page batches, up to 10 at a time with 3 retries, and asks an AI model to return the content with page numbers and section titles. It parses and chunks in one call; Ekam keeps extraction (#5) and chunking (#6) as separate stages.
6. Intelligent Chunking — Split documents using recursive, semantic, and parent-child chunking techniques.
   - Built in Phase B of #4, as the chunk stage. Each chunk keeps its source, page number and section title, so #11 can cite them. Chunks are saved so the embed stage can be retried alone. Other kinds of text may need their own splitting: character windows for text and rows for spreadsheets.
   - Reference: IngestIQ chunks with an AI model (semantic chunking, with a configurable chunk size that defaults to 1,000), not with rule-based splitting. Recursive and parent-child chunking have no IngestIQ equivalent and are designed here.
7. Embedding Generation — Convert document chunks into vector embeddings.
   - Built in Phase B of #4, as the embed stage. The embedding model and its dimension must be fixed before the vector table is created (#8). If the model is down, the source fails at this stage and Retry starts here.
   - Reference: IngestIQ embeds in batches with 3 retries and stores two vectors per chunk, one for the content and one for AI-generated questions the chunk answers. The default dimension is 1536. Whether Ekam keeps the question vectors is a design choice.
8. Vector Database — Store and search embeddings using PostgreSQL with pgvector or another vector database.
   - Built in Phase B of #4, as the store stage. The local PostgreSQL image (`postgres:17`) has no pgvector, so the image and the hosted database both need the extension. Chunks are scoped by knowledge base and deleted with their source. A repeated store replaces the earlier vectors of that source.
   - Reference: IngestIQ's default store is pgvector with `documents` and `document_chunks` tables and cosine similarity search. It can also use Pinecone, Qdrant, Milvus and MongoDB Atlas, chosen per pipeline. Ekam starts with pgvector only.
9. Semantic Search — Retrieve documents based on meaning rather than exact keywords.
10. AI Chat Interface — Ask questions about uploaded knowledge.
11. Source Citations — Show the document, page, and relevant text supporting each answer.
12. Conversation History — Save previous conversations and maintain relevant context.
13. Streaming Responses — Display AI answers progressively instead of waiting for the complete response.

## Phase 2 — Advanced RAG Features

14. Hybrid Search — Combine vector similarity with traditional keyword search.
15. Reranking — Reorder retrieved chunks to improve answer relevance.
16. Query Rewriting — Improve unclear user questions before retrieval.
17. Multi-Query Retrieval — Generate different versions of a query to retrieve more relevant information.
18. Metadata Filtering — Search by document type, source, date, category, or custom metadata.
19. Multi-Source Reasoning — Generate answers using information from several documents.
20. OCR Support — Extract information from scanned PDFs and images.
21. Document Versioning — Track updated documents and replace outdated embeddings.
22. Incremental Data Synchronization — Reprocess only newly added or modified content.
23. Background Job Processing — Use queues and workers for document ingestion, embedding generation, and retries.
   - The first part is built as the pipeline foundation in Phase B of #4: the event and queue mechanism, the worker process, stage tracking, automatic retries for temporary failures, and the manual Retry that resumes at the failed stage. This item covers the rest: dead-letter handling, scheduling and scaling.
24. Response Caching — Cache appropriate repeated queries to reduce latency and AI costs.
25. AI Model Switching — Support multiple LLM and embedding providers.
26. No-Answer Detection — Avoid generating unsupported answers when retrieved information is insufficient.

## Phase 3 — Production Engineering Features

27. Multi-Tenant Architecture — Securely isolate each organization's data.
28. Role-Based Access Control (RBAC) — Manage owner, admin, editor, and viewer permissions.
29. Permission-Aware Retrieval — Ensure users can retrieve only documents they are authorized to access.
30. Rate Limiting — Prevent API abuse and control resource consumption.
31. API Key Management — Allow developers to access knowledge bases through API keys.
32. REST API / SDK — Enable external applications to integrate your RAG service.
33. Logging and Monitoring — Track errors, latency, requests, and system performance.
34. Token Usage and Cost Tracking — Monitor AI token consumption and estimated costs per workspace.
35. RAG Evaluation Framework — Evaluate retrieval relevance, answer accuracy, citation quality, and groundedness.
36. User Feedback System — Collect thumbs-up/down ratings and feedback on generated answers.
37. Security Controls — Add prompt-injection defenses, file validation, encryption, and sensitive-data handling.
38. Automated Testing and CI/CD — Implement unit tests, integration tests, E2E tests, and automated deployments.
   - Done for the server: integration tests with Vitest that send real HTTP requests to the app, with a temporary PostgreSQL and Silo started by Testcontainers (only the Google login is replaced). They cover readiness, workspaces, knowledge bases, web page and file sources, the source list, deleting stored files and deleting an account, including privacy, limits under requests at the same moment and storage or the database being down. GitHub Actions runs the type checks, the build and the tests on every push to `main` and every pull request. See `server/README.md` and `server/rules/general/testing-rules.md`.
   - By design for now: the client has no tests and no CI.
   - Later: E2E tests and automated deployments.

## Phase 4 — SaaS and Monetization Features

39. Subscription Plans — Offer Free, Pro, and Business plans.
40. Payment Integration — Integrate Stripe or Razorpay for subscriptions.
41. Usage-Based Billing — Charge based on document storage, queries, or token usage.
42. Embeddable AI Chatbot — Let businesses integrate their knowledge chatbot into their websites.
43. Custom Chatbot Branding — Customize chatbot name, logo, colors, and instructions.
44. Team Collaboration — Invite members into workspaces and manage their access.
45. Third-Party Integrations — Connect Google Drive, Notion, GitHub, and other knowledge sources.
46. Analytics Dashboard — Show query volume, unanswered questions, popular topics, latency, and costs.
47. Webhooks — Notify external systems when document processing or other events complete.

## Phase 5 — Differentiating Features (Optional)

48. RAG Playground — Compare different chunking, retrieval, and model configurations.
49. Retrieval Debugger — Display retrieved chunks, similarity scores, reranking results, and retrieval latency.
50. Knowledge Gap Detection — Identify frequently asked questions that the knowledge base cannot answer.
51. Automatic Evaluation Datasets — Generate test questions from documents and review their quality.
52. Document-Level Analytics — Identify which sources are most frequently used in answers.
53. Human Escalation — Route unanswered customer questions to human support.
54. Multilingual Query Support — Ask questions in different languages, even when documents are in English.

My recommendation: Don't attempt all 54 features initially.

For a resume-worthy production project, prioritize Phases 1–3, especially hybrid search, reranking, asynchronous pipelines, tenant isolation, evaluation, and observability. They demonstrate backend and RAG engineering more convincingly than simply integrating an LLM API.

For potential revenue, prioritize the embeddable chatbot, API access, workspace management, analytics, and billing.

The strongest differentiator would be a measurable, observable RAG platform where you can demonstrate retrieval quality, latency, throughput, reliability, and cost using actual benchmarks—not just claim that the system is production-grade.&#x20;
