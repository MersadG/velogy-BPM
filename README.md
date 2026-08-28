# Velogy — Process Capture Tool

A single-page web application for capturing a company's business processes as a five-level hierarchy, and for comparing/merging two companies' captured hierarchies into one unified target process. Built on Supabase (Postgres, Auth, and Row Level Security) with no backend server of its own.

Live deployment: https://mersadg.github.io/velogy-BPM/

## Overview

The application is delivered as a single static HTML file (`index.html`) that runs entirely in the browser and talks directly to a Supabase project for authentication, data storage, and access control. There is no build step, no package manager, and no application server — all business logic lives in client-side JavaScript, and all authorization is enforced by PostgreSQL Row Level Security (RLS) policies defined in the SQL migration files included in this repository.

The tool's own UI labels this "Process Capture Tool, Phase 1."

## Purpose and Key Features

The tool is organized around two modes, switchable from the top navigation:

**Process Collection** — capture one company's processes as a five-level hierarchy:
- L1 Mega-cycle (e.g. "Order to Cash")
- L2 Sub-process
- L3 Process step
- L4 Task
- L5 Work instruction

Each level is captured as free text, then explicitly locked (saved) before the level below it becomes available — this prevents a level from being edited out from under work already done deeper in the hierarchy. A live "Process tree" preview shows the whole captured hierarchy at once, color-coded per level, with an accordion-style expand/collapse interaction.

**Process Mapping** — compare two companies' captured hierarchies side by side (Company A / Target / Company B columns) and build a merged target hierarchy, level by level, via drag-and-drop:
- Merge matching items from both companies into one target item
- Adopt an item from a single company as-is
- Add a brand-new target item that exists in neither source company
- Track each target item's status: Merged, Adopted from [company], New, Open, or Eliminated
- A database trigger keeps mapping data in sync with Process Collection: deleting a captured item automatically unlinks or removes any mapping entries that referenced it

Other features observed in the code:
- Excel export of a captured hierarchy or a mapping comparison (via SheetJS)
- Email/password authentication (Supabase Auth) with an admin-approval workflow for new sign-ups
- Company- and mega-cycle-level access control (Viewer / Editor), grantable to individual users or to groups
- An Admin panel: Pending requests, Users, Permissions, Groups, Audit Log, Statistics, and a "Process Mapping stage access" toggle that gates the Process Mapping mode for non-admin users
- A full audit log of role, status, and access changes

## Architecture / Folder Structure

The repository is flat — there is no `src/`, no build output directory, and no framework-specific project scaffolding:

```
velogy-BPM/
├── index.html                              # The entire application (markup, CSS, and JS in one file)
├── migration_*.sql                         # 18 Supabase/PostgreSQL migration scripts (see below)
└── Velogy_Symbol_RGB_OffBlack (2).png       # Brand asset; not referenced by index.html (the app's
                                             # logo is embedded separately as a base64 data URI)
```

`index.html` (~3,700 lines) contains everything: inline `<style>` CSS, and a single inline `<script>` block implementing the whole application as a hand-written state object plus render functions (no framework, no JSX/templating library, no client-side router).

### Database migrations

The `migration_*.sql` files are meant to be run manually, in order, against a Supabase project's SQL editor. Several explicitly declare a dependency on an earlier migration having already been applied. Based on each file's own header comment and internal dependency notes, an applicable order is:

| # | File | Purpose |
|---|------|---------|
| 1 | `migration_companies.sql` | Introduces company + mega-cycle navigation |
| 2 | `migration_profile_companies.sql` | Many-to-many profile ↔ company assignments |
| 3 | `migration_company_visibility.sql` | Scopes company visibility by `profile_companies` assignment (requires #2) |
| 4 | `migration_company_access_levels.sql` | Company-first access levels (view/edit) and scope (all/specific) |
| 5 | `migration_permissions_tab.sql` | Lets admins write per-process access directly (requires #4) |
| 6 | `migration_groups.sql` | User groups as a grantee alongside individual users (requires #4) |
| 7 | `migration_flat_access.sql` | Replaces `profile_companies`-based access with flat `company_access` / `process_access` tables |
| 8 | `migration_protected_admin_audit_log.sql` | Protected super-admin account + audit log table |
| 9 | `migration_simplify_role.sql` | Simplifies `profiles.role` to just `admin` / `user` |
| 10 | `migration_add_created_at_l2_l5.sql` | Adds `created_at` to subprocesses/steps/tasks/work_instructions |
| 11 | `migration_l5_save.sql` | Save/Edit toggle behavior for L5 (work instructions) |
| 12 | `migration_work_instructions_single_field.sql` | Consolidates work-instruction fields into one free-text column |
| 13 | `migration_compare.sql` | Original Compare feature: sessions + match/partial/gap links between two companies' trees |
| 14 | `migration_compare_view_access.sql` | Lets any authenticated user *read* Compare data while writes stay admin-only |
| 15 | `migration_target_build.sql` | Replaces the match/partial/gap model with the current drag-and-drop "build a target process" model (requires #13) |
| 16 | `migration_one_sided_l1_build.sql` | Allows a mega-cycle that exists in only one company to be drilled into (requires #15) |
| 17 | `migration_process_mapping_toggle.sql` | Adds a generic `app_settings` table and the Process Mapping stage-access switch |
| 18 | `migration_target_items_orphan_cleanup.sql` | Trigger + one-time cleanup keeping mapping data in sync with Process Collection deletions |

**Not specified in the repository:** an authoritative, single "run this order" document — the order above is reconstructed from each file's own comments, not stated in one place.

## Technology Stack

| Layer | Technology |
|---|---|
| Frontend | Vanilla HTML, CSS, and JavaScript (no framework, no build tooling) |
| Backend / Database | [Supabase](https://supabase.com) (PostgreSQL, Auth, Row Level Security, auto-generated REST API via PostgREST) |
| Supabase client | `@supabase/supabase-js` v2 (loaded via CDN, UMD build) |
| Excel export | [SheetJS](https://sheetjs.com) `xlsx` v0.18.5 (loaded via CDN) |
| Fonts | Google Fonts — Manrope, IBM Plex Mono |
| Hosting | GitHub Pages (observed live at the URL above; deployed automatically from the `main` branch) |

There is no `package.json`, no `node_modules`, and no JavaScript module bundler — both third-party libraries are loaded directly via `<script src>` tags pointing at public CDNs.

## Prerequisites

- A [Supabase](https://supabase.com) project (free tier is sufficient for evaluation) with:
  - The database schema created by running the migration files (see above)
  - Auth (email/password) enabled
- A way to serve a single static HTML file — any static file host, or simply opening `index.html` in a browser
- No Node.js, npm, or other local tooling is required to run the app itself

## Installation

1. Clone the repository:
   ```
   git clone https://github.com/MersadG/velogy-BPM.git
   cd velogy-BPM
   ```
2. Create a Supabase project (or use an existing one).
3. In the Supabase SQL Editor, run each `migration_*.sql` file once, in the order listed under [Database migrations](#database-migrations).
4. Point the app at your Supabase project — see [Configuration](#configuration-requirements) below.
5. Serve `index.html`:
   - Open it directly in a browser, **or**
   - Serve it with any static file server, **or**
   - Deploy it via GitHub Pages (see [Deployment](#deployment)).
6. Sign up for an account from the app's login screen. New sign-ups are held as "pending" until an existing admin approves them from the Admin panel — the very first account will need to be promoted to `admin` directly in the `profiles` table via the Supabase dashboard, since there is no separate bootstrap script in this repository for that step.

## Configuration Requirements

The app has no `.env` file, build-time configuration, or runtime config loader. The Supabase connection is hardcoded as two constants near the top of the inline `<script>` block in `index.html`:

```js
const SUPABASE_URL = '...';
const SUPABASE_ANON_KEY = '...';
```

To point the app at a different Supabase project, edit these two constants directly and redeploy `index.html`. The anon key is Supabase's public client key by design — actual data access is governed by the RLS policies created in the migrations, not by keeping this key secret.

**Not specified in the repository:** any mechanism for environment-specific configuration (e.g. separate staging/production Supabase projects) — the file supports exactly one hardcoded target at a time.

## Usage Examples

**Capturing a process (Process Collection):**
1. Log in and, as an admin, click **+ Add company**; name it and select which starter mega-cycles to create.
2. Open a mega-cycle, type sub-process names into the L2 card, and click **Save** to lock the list.
3. Select a sub-process, capture its L3 process steps, and lock them; repeat down through L4 tasks and L5 work instructions.
4. Watch the "Process tree" panel on the right update live as each level is captured.

**Comparing two companies (Process Mapping):**
1. Switch to **Process Mapping** in the top navigation and click **+ Add mapping**, choosing two companies to compare.
2. Open a matched (or one-sided) mega-cycle pair to start building its L2 sub-processes.
3. Drag items from either company's column onto the Target column to Adopt them, or drag a second matching item onto an existing target card to Merge, or type a name into "+ new item" to add one directly.
4. Click **Open L3** on a target item to continue building the next level down; click **Finish this layer** once a level is complete.

## Available Scripts / Commands

**Not specified in the repository.** There is no `package.json`, so there are no `npm run` scripts, linter, formatter, or test commands defined anywhere in this project.

## Deployment

The application is deployed to **GitHub Pages**, observed live at https://mersadg.github.io/velogy-BPM/, building automatically from the `main` branch (there is no custom GitHub Actions workflow file in this repository — the deployment uses GitHub's built-in Pages build, which is configured in the repository's Settings rather than in a tracked file, so that configuration itself is not visible from the repository contents alone).

To deploy elsewhere, the only required artifact is `index.html` — any static host will serve it as-is, provided outbound requests to the Supabase project, the CDN-hosted libraries, and Google Fonts are reachable from the client.

**Not specified in the repository:** any staging environment, deployment approval process, or rollback procedure beyond normal `git revert` / re-push.

## API Endpoints / Main Modules

There is no custom application server or REST API in this repository. The client talks directly to Supabase's auto-generated PostgREST API over the tables below, with access enforced entirely by RLS policies defined in the migrations:

**Tables accessed from the client:** `profiles`, `companies`, `processes`, `subprocesses`, `steps`, `tasks`, `work_instructions`, `company_access`, `process_access`, `groups`, `group_members`, `audit_log`, `mapping_sessions`, `target_items`, `build_completions`, `app_settings`.

**Custom RPC functions called from the client:**
| Function | Called for |
|---|---|
| `can_edit(target_company, target_process)` | Checking whether the current user may edit a given process |
| `create_company_with_processes(p_name, p_process_names)` | Creating a company together with its initial mega-cycles in one call |
| `delete_company(p_company_id)` | Deleting a company and its data |

Additional server-side functions exist only to support RLS policies and are not called directly from the client (e.g. `can_view`, `resolve_grant_level`, `cleanup_target_item_links` — see the migration files for their definitions).

**Main client-side modules**, as organized within `index.html` (all in one file — this is a functional grouping, not a physical module boundary):
- Auth & profile (sign-up, sign-in, pending-approval flow)
- Companies dashboard (Process Collection home)
- Process editor (L1–L5 capture, locking, live tree preview)
- Admin panel (pending requests, users, permissions, groups, audit log, statistics, Process Mapping stage-access toggle)
- Compare / Process Mapping build tool (drag-and-drop, target-item build, flow view)
- Excel export utilities (SheetJS-based)

## Contribution Guidelines

**Not specified in the repository.** There is no `CONTRIBUTING.md`, issue template, or pull request template in this repository. Commit history shows short, descriptive, present-tense commit messages as the only observable convention.

## Known Limitations

Derived from the repository's current structure and content:

- **No automated tests.** There is no test framework, test file, or CI test workflow in the repository.
- **No CI/linting configuration.** No `.github/workflows` directory, linter config, or formatter config is present.
- **Single monolithic file.** The entire application (~3,700 lines of markup, styles, and JavaScript) lives in one `index.html` with no module system, which limits how the codebase can be split up or tree-shaken.
- **Hardcoded backend configuration.** The Supabase URL and anon key are embedded directly in `index.html` rather than injected via environment configuration, so switching backends requires editing and redeploying the file.
- **Manual, ordered database migrations.** The 18 `migration_*.sql` files must be applied by hand, in a specific order inferred from their own comments — there is no migration runner or version-tracking table in the repository to enforce or verify this.
- **Non-foreign-key references in `target_items`.** Several migrations note that `target_items.source_item_a_id` / `source_item_b_id` are plain UUIDs rather than real foreign keys (since the referenced table depends on the row's level), which required a dedicated trigger-based workaround (`migration_target_items_orphan_cleanup.sql`) to keep data consistent on deletion.
- **Unused asset.** `Velogy_Symbol_RGB_OffBlack (2).png` is tracked in the repository but not referenced anywhere in `index.html`; the application's visible logo is a separately embedded base64 image.

## License

**Not specified in the repository.** No `LICENSE` file is present, and no license is declared in `index.html` or elsewhere in the repository.
