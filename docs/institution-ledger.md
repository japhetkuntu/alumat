# Institution Ledger: plan

Status: agreed in discussion, not yet built.

## Scope

- The ledger belongs to the **institution**. Year groups and communities appear only as an optional tag on an activity, for reporting. A tag gives nobody access.
- **SuperAdmin only.** ScopedAdmins have no access. Members never see it.
- Its own feature key in `InstitutionFeatures`, on by default for new institutions. Platform staff can switch it off.
- **One currency per institution ledger.** Foreign-currency entries were dropped from the plan: if they are ever wanted, they are a later migration.

## Rules that must hold

1. **Fees stay hidden.** The ledger never reads `PlatformFeeAmount`, `NetAmountToInstitution`, `PlatformRevenueAmount`, `GatewayFeeAmount` or `GrossChargeAmount`. A fundraiser link on an income entry is a reference only (campaign title). The admin types the amount.
2. **Append-only.** No edit or delete of amounts, dates or categories. A mistake is voided with a mandatory reason and replaced by a new entry that points back at the original.
3. **Repository, not DbSet.** Services use `IAlumniPgRepository<T>`.
4. **By-id endpoints mirror the list rules.** Every getter enforces SuperAdmin, so a ScopedAdmin gets 403 or 404 everywhere.
5. **Money is `numeric(18,4)` / `decimal`**, with decimals validated against the chosen currency.

## Data model

All entities extend `BaseEntity` and implement `ITenantScoped`.

| Entity | Purpose |
|---|---|
| **LedgerSettings** | One row per institution: currency (ISO 4217), financial year start month, proof rule (always for expenses / above an amount / never), setup completed. Currency is locked after the first entry. |
| **LedgerCategory** | Name, direction (income or expense), retired flag. Seeded defaults (dues, sponsorship, donation, venue, catering, welfare, admin); super admins add their own. |
| **LedgerMethod** | Cash, MoMo, bank, other, plus custom ones. |
| **LedgerActivity** | Name, description, open or closed, optional dates, optional year-group or community tag. |
| **LedgerEntry** | Direction, activity, category, method, amount, entry date, counterparty (free text), description, reference number, proof URL, optional campaign link. Status `Active` or `Voided`, with void reason, voided-by and voided-at. `CorrectsEntryId` for a replacement. Recorded-by and recorded-at come from `BaseEntity`. An opening balance is a special entry type. |
| **LedgerBalance** | Rollup per institution, month, activity, category and direction: total and count. Updated in the same transaction as each entry or void. |
| **LedgerPeriodEvent** (phase 2) | One row per closing or reopening: the date the books were closed through, the date before it, who, when, and the reason (required to reopen). The current state is `ClosedThrough` on LedgerSettings, so every write reads it with the settings it already loads. Never edited or deleted. |
| **LedgerBudgetLine** (phase 2) | Activity, category, planned amount, note. One per activity and category. The direction is the category's. Actuals are read from the rollup, never by scanning entries. |

## Performance design

- `InstitutionId` leads every index (the tenant filter applies to every query):
  - `(InstitutionId, EntryDate DESC, Id DESC)` for the default list
  - the same shape with `ActivityId`, `CategoryId` and `Direction`
  - a partial index on `Status = 'Active'` for totals
  - trigram indexes on counterparty, description and reference, following `AddSearchTrigramIndexes`
- **Cursor pagination** on `(EntryDate, Id)`. Fetch one extra row to know if there is more. No `COUNT(*)` per page and no `OFFSET`.
- Slim DTOs with ids. The browser maps names from small cached lookup lists.
- **Rollups** (`LedgerBalance`) feed the overview, activity totals and charts. Upsert is atomic (`ON CONFLICT DO UPDATE SET total = total + delta`), and a void reverses the delta. A nightly worker job recomputes from entries and flags drift.
- The filtered totals bar is one indexed aggregate over the narrowed range.
- Search reuses `TextSearch` (every word must match, any order) across counterparty, description and reference. A numeric query also matches amount. Activity names resolve against the small activities table first.
- Exports run as background report jobs, never inside a request.
- Escape hatch, not built now: yearly range partitioning on entry date for an institution with tens of millions of rows.
- **Check:** seed about 1M realistic entries, read the `EXPLAIN` plans, target p95 under 100 ms for list, search and summary. Extend the existing load-test setup.

## API (Institution.Api, SuperAdmin + feature check)

- `GET/PUT /ledger/settings`
- `GET/POST /ledger/categories`, `GET/POST /ledger/methods`
- `GET/POST /ledger/activities`, `GET/PUT /ledger/activities/{id}`
- `GET/POST /ledger/entries` (filters below), `GET /ledger/entries/{id}`, `POST /ledger/entries/{id}/void`
- `GET /ledger/summary` (overall, per activity, per category, over time)
- Phase 2, closing the books: `GET /ledger/periods` (closed-through date and history), `POST /ledger/periods/close`, `POST /ledger/periods/reopen`
- Phase 2, budgets: `GET` and `PUT /ledger/activities/{id}/budget` (the PUT replaces the whole plan; a zero or empty amount means no plan for that category)

Every ledger action also goes to the institution audit log.

## Filters and search

Date range (presets: this month, last month, this financial year, last financial year, custom), direction, activity (multi), category (multi), method, amount range, has proof or missing proof, status (active only or include voided), recorded by, fundraiser-linked, free-text search, sort by date or amount. Each way of narrowing is its own button in the bar under the search box (When, Activity, Category, Paid by, Amount, More). A button shows what it is set to (for example "Category Venue and hosting +2"), has a small × to clear just that filter, and opens a panel that changes the list as it is changed: there is no apply step, and the totals bar and count update behind the open panel. Long lists have their own search box, and Enter ticks the first match. Categories are grouped under Income and Expenses, or show only one side when Income or Expenses is chosen above. On a phone each panel is a bottom sheet and the row of buttons scrolls sideways. Filters live in the URL so a view can be bookmarked or shared. Saved views come in phase 3.

## Experience

- **First-run setup** in three steps: currency, financial year, opening balance. No categories are made for you: payment methods are, but what the institution raises and spends on is named by its super admins, in Settings, while recording an entry, or while planning a budget.
- **Add entry** in a side drawer with separate "Add income" and "Add expense" actions. It remembers the last activity, category, method and date. The amount formats live in the chosen currency (`Intl.NumberFormat`, only the ISO code is stored). Receipts can be dropped or pasted in. "Save and add another". Duplicate warnings appear inline.
- **Ledger table** built like a ledger: tabular numerals, right-aligned amounts, + and − signs (never colour alone), infinite scroll over the cursor, and a sticky totals bar that always adds up exactly what is listed. A row opens a detail drawer with the receipt and the void and replacement history. Shortcuts: `/` search, `i` record income, `e` record an expense, `j`/`k` move, `Enter` open. Row height and optional columns can be switched from the Table menu (phase 3).
- Debounced search that cancels stale requests, entries shown instantly, skeletons with no layout shift.
- **Phone width (375px) first:** rows become cards, filters move into a bottom sheet.
- Follow the anti-AI-slop design checklist: no gradient KPI tiles or stock SaaS cards.
- Demo and test data uses believable names, descriptions and receipt images.

## Phases

| Phase | Contents |
|---|---|
| **1** | Entities and migration, settings and currency, categories and methods, activities, entries with void and proof, opening balance, rollups and indexes, cursor list, filters and search, summary, Finance pages (Overview, Activities, Ledger), the 1M-row performance check |
| **2 (built)** | Closing the books through a date, reopening with a reason, the history of both, and budgets per activity with budget versus actual on the activity page |
| **3 (built)** | Export of the filtered ledger as a background report, saved views, and a table density and column switch |
| **Later** | Accounts (cash, MoMo, bank) and reconciliation, and partitioning if the data ever demands it. Foreign-currency entries are dropped. |

## Defaults chosen

- Feature on by default for new institutions.
- A super admin's entry counts immediately. No second-person confirmation. The audit trail is the safeguard.
- A fundraiser link is one fundraiser to one entry. Splitting means several entries with the same link.
- `ManualPayments` (staff recording a member's offline payment) stays separate. Nothing links it to the ledger automatically.

## How closing the books works (phase 2)

- Closing sets one date, `ClosedThrough`. Anything dated on or before it is refused when recording, voiding, correcting, or setting the opening balance. The refusal is checked again inside the write's transaction, so a close that lands a moment earlier still wins.
- A correction counts twice: the entry being voided and its replacement must both be dated after the closed day, so a correction can't move an entry into closed books either.
- Closing needs a day that has already passed, later than the current one. Reopening needs a reason, and can go back to an earlier day or open everything. Two admins acting at once: only the one that still finds the books as it read them wins, the other is asked to reload.
- Closing is never silent: the Finance pages show "Books closed through ..." under the tabs, the date picker in the entry form starts the day after, and a locked entry's drawer explains why it can't be changed.
- Budget amounts follow the currency's decimal places, a closed activity's budget can't be changed, and a put-away category can't start a new line but a line that already exists can stay.

## Export, saved views and the table (phase 3)

- **Export.** The Ledger page's Export button asks for a `ledger` report with the filters currently on the page: search, type, activities, categories, methods, dates, amounts, receipt, voided, who recorded it, fundraiser link. It runs as a background report job like every other report (Excel or CSV) and appears on the Reports page, so nothing is built while a request waits. The report is for SuperAdmins only (`UnscopedOnly` plus the SuperAdmin role) and needs the Ledger feature on.
- **Same rows as the page.** The page and the report share one filter (`LedgerEntryFilters`), so the file holds exactly what the page listed. The file is in date order, like a statement, with money in and money out as separate columns so a spreadsheet can add them up. A voided entry keeps its amount in its own "Voided amount" column and is never in the money columns. The opening balance is a row of its own.
- **Saved views.** A view is a name plus the page's own query string, shared by all super admins of the institution (up to 30, unique names ignoring case). Opening one is the same as opening the page with those filters. Unlike entries, views can be renamed and deleted, since they are only shortcuts. Each change is written to the audit log.
- **Table options.** Row height (comfortable or compact) and whether the Date and the Activity and category columns show. Kept in the browser, not on the server: they change how the table reads, not what the books say. The entry's title and its amount are never hidden.
- **Reports page.** The ledger's filters are set on the Ledger page, so the Reports page only offers the dates and the format for this report, and describes the filters on a finished file in words (for example "3 activities").
- **Not covered by tests that run here:** the request-to-download path needs the Temporal worker, which is not part of the local setup. The report's rows, its filters and its request validation are covered by unit tests.

## Statement layout and running balance

The Ledger page reads like a bank statement: Date, Description, Activity, Category, Money out, Money in and Balance, with the figures right-aligned in tabular numerals. Below the wide layout each entry is a card with the same facts stacked.

- **Balance** is what the institution held just after that entry: the opening balance plus every active entry up to it, in date order. It is worked out for the first row of each page from the opening balance, the monthly running totals for earlier months, and the few entries of that row's own month; the rest of the page is added or taken off row by row. A page therefore costs the same however large the ledger is.
- It is sent only when the list is the whole ledger, at most cut to a stretch of dates, and sorted by date. Any other filter, a search, or an amount sort takes the column away, because a running balance of the whole ledger beside a handful of rows would mislead. A voided entry has no balance.
- The list still loads by cursor, not numbered pages: a numbered page deep in a large ledger has to count past everything before it, which is what keeps this fast. The footer says how many of the matching entries are shown.

## Who can use it

Institution administrators only (SuperAdmin, and the Ledger feature on). Members, and leaders of year groups and communities, have no access and no ledger privilege exists for them. This was considered and ruled out.
