# GEMINI Code Companion: AuroraGov

This document provides a comprehensive overview of the AuroraGov project, designed to assist developers in understanding, running, and contributing to the codebase.

## Project Overview

AuroraGov is a digital governance platform built with Elixir and the Phoenix framework, structured as an umbrella application. It leverages Collective Intelligence to power its features. The project follows a CQRS (Command Query Responsibility Segregation) and Event Sourcing architectural pattern, using the `commanded` library.

The umbrella project consists of two main applications:

*   `aurora_gov`: The core application containing the business logic, domain models, commands, events, and persistence layer. It handles all non-web aspects of the platform.
*   `aurora_gov_web`: The web interface for the AuroraGov platform, built with the Phoenix framework. It provides the user interface and handles web-related concerns.

## Building and Running

### Prerequisites

*   Elixir
*   Docker

### Setup and Execution

1.  **Install Dependencies:**
    ```bash
    mix deps.get
    ```

2.  **Start the PostgreSQL Database:**
    A Docker container is used for the database.
    ```bash
    docker run --env=POSTGRES_PASSWORD=aurora_gov -p 4500:5432 --name=aurora-gov -d postgres:latest
    ```

3.  **Set up the Database and Applications:**
    This command runs the `setup` alias in all child applications, which includes creating the event store, running migrations, and seeding data.
    ```bash
    mix setup
    ```

4.  **Start the Phoenix Server:**
    ```bash
    iex -S mix phx.server
    ```

5.  **Access the Application:**
    Visit [`http://localhost:4000`](http://localhost:4000) in your browser.

## Development Conventions

### Testing

To run the test suite, use the following command:

```bash
mix test
```

### Database Management

The `aurora_gov` application provides several aliases for managing the database and event store:

*   `mix db.setup`: Creates the event store, runs migrations, and seeds the database.
*   `mix db.reset`: Drops and then sets up the database.
*   `mix event_store.setup`: Creates and initializes the event store.
*   `mix projector.setup`: Creates and migrates the read model projections.
*   `mix projector.reset`: Drops and recreates the projections.

### Asset Management

The `aurora_gov_web` application uses `esbuild` for JavaScript and `tailwind` for CSS. The following commands are available:

*   `mix assets.build`: Builds the assets.
*   `mix assets.deploy`: Builds and minifies assets for production.

## Development Workflow (CQRS + Event Sourcing)

AuroraGov follows a strict CQRS and Event Sourcing pattern using the `Commanded` library. Below is the end-to-end flow for implementing new features or modifying existing ones:

### 1. Command Definition
Define the user's intent in `apps/aurora_gov/lib/aurora_gov/command/`. Commands should be simple structs with validation logic (using `handle_validate/1`).

### 2. Command Handler
Implement the business logic and validation in `apps/aurora_gov/lib/aurora_gov/command_handler/`. The handler receives the aggregate state and the command, and must return one or more events (or an error).

### 3. Command Router
Register the command, handler, and target aggregate in `apps/aurora_gov/lib/aurora_gov/router.ex`.

### 4. Aggregate State
Aggregates in `apps/aurora_gov/lib/aurora_gov/aggregate/` manage the "write model" state. They must implement:
*   `execute/2` (if not using a separate handler).
*   `apply/2`: Updates the aggregate state based on events. This state is used for command validation.

### 5. Events
Define domain events in `apps/aurora_gov/lib/aurora_gov/event/`. Events represent something that has happened and are the source of truth.

### 6. Projectors (Read Model)
Projectors in `apps/aurora_gov/lib/aurora_gov/projector/` transform events into queryable data (PostgreSQL tables).
*   Use `Ecto.Multi` for atomic updates.
*   **PubSub Integration**: Every projector should include a step to return a `projector_update` signal. The main `AuroraGov.Projector` will then broadcast this via `Phoenix.PubSub` to the `"projector_update"` topic.

### 7. Real-Time UI Updates
The web layer (`aurora_gov_web`) reacts to projector updates:
1.  **Subscription**: The main LiveView (`AuroraGov.Web.Live.Panel`) subscribes to the `"projector_update"` topic in its `mount/3`.
2.  **Dispatching**: `handle_info({:projector_update, event}, socket)` receives the message and delegates it to `AuroraGov.Web.Panel.EventRouter.ProjectorUpdate.handle_event/2`.
3.  **Component Notification**: The `EventRouter` uses `send_update/3` to notify specific LiveComponents (e.g., `PowerDetail`, `ProposalDetail`) that data has changed.
4.  **UI Refresh**: Components implement the `update/2` callback to handle the update event and trigger a data refresh (usually by restarting an async task).

### 8. Governance Powers, Dynamic Forms & Markdown
Proposable governance actions use `use AuroraGov.Command` to declare `gov_power` metadata and form `fields`:
*   **Power Registration**: Add the command module to `@proposable_power` in `apps/aurora_gov/lib/aurora_gov/context/gov_power_context.ex` (and add its `:category` to `AuroraGov.Web.Live.Panel.Power` if introducing a new category).
*   **Dynamic Forms**: `AuroraGov.Web.DynamicCommandFormComponent` renders user fields automatically, including SmartInputs (e.g., `:agreement_search`, `:project_search`, `:member_search`, `:markdown` via `MarkdownEditor` with Write/Preview tabs).
*   **Markdown Rendering**: Use `AuroraGov.Web.Utils.Markdown` (`to_html/1` with `Earmark` + `HtmlSanitizeEx`, `to_plain_text/1` for clean card excerpts) and the `<.markdown content={...} />` component in `gov_components.ex` (styled via `.aurora-markdown` in `assets/css/app.css`).
*   **Proposal Templates & Global Search**: Add default proposal title/description templates in `apps/aurora_gov_web/lib/aurora_gov_web/utils/proposal_template.ex` and optional global search indexing in `apps/aurora_gov/lib/aurora_gov/context/global_search_context.ex`.

### 9. Activity Timeline, Entity History & Blockchain (`gov_blockchain`)
Every domain event is automatically projected sequentially into `gov_blockchain` by `AuroraGov.Blockchain.Projector` (with canonical SHA-256 chained hashes via `AuroraGov.Blockchain.Hasher` inside `Ecto.Multi`). Rather than creating per-module history/version tables or adding new foreign-key columns to `gov_blockchain`, the table uses a hybrid relational + polymorphic design:
*   **2 Relational Axes**: `ou_id` and `person_id` (nullable, partial B-tree indexes, `belongs_to :ou` / `belongs_to :person`; never store `""`).
*   **Polymorphic Subject**: `entity_type` + `entity_id` (composite B-tree index `[:entity_type, :entity_id, :index]`) for O(log n) entity history queries.
*   **Secondary References**: `refs` (`jsonb`, GIN-indexed) for cross-entity links (e.g., `project_id` on tasks, `ledger_ids` on transactions, and automatic `proposal_id` propagated via Commanded `metadata` when `ProposalContext.consume_proposal!/2` executes a command through `ProposalExecutor`).
*   **No N+1 Hydration**: `AuroraGov.Blockchain.Hydrator` batch-loads `block.entity` and `block.hydrated_refs` with at most 1 `WHERE pk IN (...)` query per entity type present in the page.

To integrate a new module with **Última actividad** (`LastActivity`) and **Entity History** (without touching `gov_blockchain` migrations):
1.  **Event Metadata (`EventMeta`)**: Implement `AuroraGov.Blockchain.EventMeta` in `apps/aurora_gov/lib/aurora_gov/blockchain/event_meta.ex` for your new events, returning `entity_type`, `entity_id`, `ou_id`, `person_id`, `refs`, `is_visible`, and `redacted_fields` (any sensitive fields to strip before hashing/storing). Ensure events emitted by proposals carry `ou_id` when available.
2.  **Polymorphic Hydration (`Hydrator`)**: Register your read-model schema in `@entity_registry` (and `@single_ref_registry` / `@list_ref_registry` if referenced in `refs`) inside `apps/aurora_gov/lib/aurora_gov/blockchain/hydrator.ex`.
3.  **Querying History & Timeline (`BlockchainContext`)**:
    *   Entity history tab: `BlockchainContext.list_entity_history("my_entity", entity_id)`
    *   Cross-entity ref lookup (GIN): `BlockchainContext.list_by_ref("my_ref_key", value)` or `BlockchainContext.list_proposal_effects(proposal_id)`
    *   Timeline feed: `BlockchainContext.list_timeline(ou_id, params, scope: :all | :ou, person_id: person_id)` (powers the `"Todo" | "Esta unidad" | "Mis eventos"` filter in `LastActivity`).
4.  **Activity Formatting (`ActivityPresenter`)**: Add Spanish `build_description/1`, `event_label/1`, `event_style/1`, and `build_link/2` clauses in `apps/aurora_gov_web/lib/aurora_gov_web/utils/activity_presenter.ex`. `LastActivity` and entity history views will automatically render the formatted entry, icon, navigation link, and *"Vía propuesta"* traceability chip.

### Summary Checklist for New Actions / Modules
- [ ] Create Command struct (`use AuroraGov.Command` for proposable powers).
- [ ] Create Command Handler.
- [ ] Define Event struct (`@derive Jason.Encoder`).
- [ ] Register Command & Handler in `AuroraGov.Router`.
- [ ] Register proposable power in `GovPowerContext` (and category in `Panel.Power` if new).
- [ ] Update Aggregate (`apply/2`).
- [ ] Update/Create Migration, Read Model Schema, Context, and Projector.
- [ ] Add `projector_update` clause in Projector Multi and register event in `AuroraGov.Projector` (main).
- [ ] Implement `AuroraGov.Blockchain.EventMeta` for the new events.
- [ ] Register the Read Model Schema in `AuroraGov.Blockchain.Hydrator` (`@entity_registry` / `@single_ref_registry`).
- [ ] Add formatting, icon, label, and link in `AuroraGov.Web.Utils.ActivityPresenter`.
- [ ] Add proposal template in `AuroraGov.Web.Utils.ProposalTemplate` (and global search in `GlobalSearch` if applicable).
- [ ] Add handler in `Panel.EventRouter.ProjectorUpdate`.
- [ ] Update/Create LiveComponents (`Panel.*`, `Side.*`) to react to events via `update/2` and connect routes in `AuroraGov.Web.Router`, `PanelLive`, and `panel.html.heex`.
