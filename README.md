# Achaea Fluids

An independent Muddler package for fixed-recipe brewing and compounding. It needs neither ledger nor shop. Crafting with player-created designs belongs elsewhere.

The provider owns 18 fixed mineral recipes and their method-specific plant counterparts. Mineral definitions retain historical ledger migration provenance; plant definitions cite the Achaea Remedies/Toxicology wiki, retrieved 2026-10-25. Recipes are copied into each operation. Historical output figures do not set runtime yield: select an explicit sip batch size, doubled only for Toxicology when `wear_tear` is enabled. Remedies ignores the modifier (including the Remedies product named `venom`) and sends no wear command; plans expose `modifier_note` explaining this. Plant restoration also consumes 40 gold per completed batch. Provider resource references require explicit accounting mappings.

Known execution commands are `compound N FLUID in alembic`, `brew N FLUID in pot`, and optional Toxicology-only `wear tear of loki`, capped at 50 batches per operation. Ingredients are taken from rift/inventory by production commands; no separate manual preparation acknowledgement is required. The published Toxicology page describes older preparation actions differing from the existing shop executor; this conflict remains recorded for game verification rather than silently changing execution. Plan larger requests using `plan.runs`, interleaving container delivery. Sending commands never establishes success.

## Use

`fluids recipes` lists supported fluid IDs. Begin with JSON:

```
fluids begin {"request_id":"my-health-1","method":"compound","recipe_ref":"health","batches":1,"batch_size":50}
fluids dispatch <operation-id>
fluids confirm <operation-id>
```

Confirm once after successful full production. The provider expands its frozen recipe by confirmed batch count, calculates configured fluid yield, records completion timestamps, and invokes optional accounting automatically. No routine material/output entry or separate ledger post is required. Facts explicitly carry `user_confirmed_recipe` basis, not observed game output. `show`, `list`, and `plan <JSON>` are read-only. Start/stop and elapsed timestamps are observation/lifecycle metadata only. Fluids carry no time cost; optional accounting charges ingredients and applicable fees, with no fluid hourly rate.

Exceptions use `actual` with complete corrected input/output rows and evidence. A partial successful batch count can instead use `confirm(id,note,{completed_batches=N,remaining_batches_unattempted=true})`; this asserts no extra consumption from remaining batches. Failed or uncertain attempts require reconciliation rather than assuming free losses. Unknown game output remains an unbound capture task; there is no invented parser. Hook failure is visible and retryable with frozen facts. Without a hook, confirmation remains standalone.

For pre-existing fluid, supply explicit `opening_quantity`, `closing_quantity`, `output_ref`, and `unit` instead of direct outputs. The nonnegative difference alone is new production. This assumes no simultaneous withdrawal/transfer/consumption; otherwise provide corrected explicit actual output. Count all produced fluid, including retained surplus. Shop delivery remains a separate transfer.

## API and persistence

Global `AchaeaFluids` exposes `capabilities`, `getRecipe`, `listRecipes`, `plan`, `begin`, `dispatch`, `actual`, `complete`, `stop`, `confirm`, `get`, `list`, `results_since`, `observe`, `unobserve`, `setConfirmHandler`, `setGuard`, and `shutdown`. `init(path)` selects an isolated journal for tests. Default journal: `<Mudlet home>/production-fluids.json`; versioned atomic write/rename. Stable operation IDs and request keys survive reload. Reusing a request with differing normalized arguments fails. Unsupported journal versions fail visibly rather than resetting.

Requests specify `method`, `recipe_ref`, `request_id`, explicit `batch_size`, and either `batches` or desired `requested_quantity` in sips. `plan.runs` provides capped per-run requests so a shop can interleave production with pouring; the shop owns delivery. Forecasts carry `configured_forecast` basis. Optional legacy preparation metadata is accepted but does not gate dispatch. Dispatch records uncertainty **before** sending; retries never resend commands automatically. Exception actuals require positive finite rows `{resource_ref, quantity, unit}`, explicit evidence, `quantities_confirmed=true`, and `completed|partial|failed` outcome. Empty input/output lists are valid when explicitly confirmed.

Confirmation durably freezes facts before invoking the accounting hook. Retry after an uncertain accounting result uses the same operation and facts. Explicit confirmation of a previously standalone confirmed operation may invoke a later-installed hook; installation itself never posts. A hook must use operation ID for idempotency. Guards can reject begin/dispatch/confirm; begin/dispatch returned `{owner_run=...}` metadata is durable before actions. Observers receive defensive `(event, operation)` copies; callback errors are reported without converting requested/started/stopped into confirmed results.

No live install or gameplay is performed by building/testing this project. Missing E02 evidence remains a gate for future automatic recognition. Tests use synthetic confirmation inputs and sends, not purported game-output captures.

Build: cached `demonnic/muddler:1.1.0` with `/project` mounted. Test: `busted` from repository root.

`complete(id,{completed_batches=N,completed_at=timestamp,evidence=note})` supplies structured completion without posting; it validates the timestamp and freezes the physical stop. It currently records confirmation-based recipe quantities, never automatic game observation. Future verified observation bindings must retain that distinction.

Pre-correction pending Remedies operations that requested Tear are blocked from dispatch and recipe-derived confirmation. Reconcile their observed actual quantities explicitly or replace an undispatched request; already frozen confirming/confirmed facts remain unchanged for receipt recovery.
