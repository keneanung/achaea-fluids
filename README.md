# Achaea Fluids

An independent Muddler package for fixed-recipe brewing and compounding. It needs neither ledger nor shop. Crafting with player-created designs belongs elsewhere.

The 18 mineral ingredient templates have moved from the historical ledger source inventory into this provider. They are expectations with provenance, not observed consumption. Historical output figures (50/100) lack verified units; select an explicit sip batch size. `wear_tear` doubles configured forecast only. No plant recipe, preparation sequence, success trigger, or actual yield is invented. Both methods require explicit manual ingredient/container preparation. Known commands come from the existing shop implementation: `compound N FLUID in alembic`, `brew N in pot`, optional `wear tear of loki`, capped at 50 batches per operation. Plan larger requests using `plan.runs`, then execute each run after emptying/preparing its container. Neither a successful send nor an exhausted command list establishes production.

## Use

`fluids recipes` lists supported fluid IDs. Begin with JSON:

```
fluids begin {"request_id":"my-health-1","method":"compound","recipe_ref":"health","batches":1,"batch_size":50}
fluids dispatch <operation-id> prepared
fluids actual <operation-id> {"inputs":[{"resource_ref":"ferrum","quantity":1,"unit":"unit"}],"outputs":[{"resource_ref":"health","quantity":50,"unit":"sip"}],"outcome":"completed","evidence":"I checked all actual consumption and output","quantities_confirmed":true}
fluids stop <operation-id>
fluids confirm <operation-id> I reviewed all quantities and elapsed time
```

The example input list is illustrative, **not a complete health recipe**; supply all actual inputs. `partial` and `failed` outcomes are valid, including empty output. The observer never adds expected materials. Stop freezes elapsed time and excludes review delay. `show`, `list`, and `plan <JSON>` are read-only. Single confirmation invokes the optional accounting hook when installed; no separate post is needed. Hook failure is visible and retryable with frozen facts. Without that hook, confirmation is entirely standalone.

For pre-existing fluid, supply explicit `opening_quantity`, `closing_quantity`, `output_ref`, and `unit` instead of direct outputs. The nonnegative difference alone is new production. This assumes no simultaneous withdrawal/transfer/consumption; otherwise provide corrected explicit actual output. Count all produced fluid, including retained surplus. Shop delivery remains a separate transfer.

## API and persistence

Global `AchaeaFluids` exposes `capabilities`, `getRecipe`, `listRecipes`, `plan`, `begin`, `dispatch`, `actual`, `stop`, `confirm`, `get`, `list`, `results_since`, `observe`, `unobserve`, `setConfirmHandler`, `setGuard`, and `shutdown`. `init(path)` selects an isolated journal for tests. Default journal: `<Mudlet home>/production-fluids.json`; versioned atomic write/rename. Stable operation IDs and request keys survive reload. Reusing a request with differing normalized arguments fails. Unsupported journal versions fail visibly rather than resetting.

Requests specify `method`, `recipe_ref`, `request_id`, explicit `batch_size`, and either `batches` or desired `requested_quantity` in sips. `plan.runs` provides capped per-run requests so a shop can interleave production with pouring; the shop owns delivery. Forecasts carry `configured_forecast` basis. Dispatch accepts `{preparation_confirmed=true}` separately from immutable request facts. Dispatch records uncertainty **before** sending; retries never resend commands automatically. Actuals require positive finite rows `{resource_ref, quantity, unit}`, explicit evidence, `quantities_confirmed=true`, and `completed|partial|failed` outcome. Empty input/output lists are valid when explicitly confirmed.

Confirmation durably freezes facts before invoking the accounting hook. Retry after an uncertain accounting result uses the same operation and facts. Explicit confirmation of a previously standalone confirmed operation may invoke a later-installed hook; installation itself never posts. A hook must use operation ID for idempotency. Guards can reject begin/dispatch/confirm; begin/dispatch returned `{owner_run=...}` metadata is durable before actions. Observers receive defensive `(event, operation)` copies; callback errors are reported without converting requested/started/stopped into confirmed results.

No live install or gameplay is performed by building/testing this project. Missing E02 evidence remains a gate for future automatic recognition. Tests use synthetic user facts and sends, not purported game-output captures.

Build: cached `demonnic/muddler:1.1.0` with `/project` mounted. Test: `busted` from repository root.
