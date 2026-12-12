# SDK contract kit

The shared kit that keeps the four SDKs identical ([06 section 6](../../docs/plan/06-SDK-ARCHITECTURE.md#parity-testing)). Every SDK runs every scenario here against its own state machine; the TypeScript reference in `reference/` only proves the scenarios are self-consistent and no SDK may copy it.

| Path                          | Content                                                                                                                                                                   |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `openapi.json`                | Generated decision API document. Rewrite with `pnpm contract:generate`; `pnpm test` fails when it drifts from `packages/contract`.                                        |
| `fixtures/responses/`         | Response bodies and `manifest.json` (`{ file, server_valid, client_result }` per file). Some files are invalid JSON on purpose and are excluded from Prettier and ESLint. |
| `fixtures/version-cases.json` | Version comparison vectors, engine only.                                                                                                                                  |
| `schemas/`                    | JSON Schema 2020-12 for scenarios and the manifest.                                                                                                                       |
| `scenarios/*.json`            | One scenario per file, the file name is the scenario `id`.                                                                                                                |
| `reference/`                  | `state-machine.ts`, `runner.ts` and their tests. Imports nothing from `packages/*` because this directory is mirrored publicly.                                           |

## Runner specification

A runner executes every file of `scenarios/` against the SDK core with injected clock, transport and storage. No network, no device, no real time.

1. **Fresh storage per scenario.** Empty persisted record, no dismissals, initial decision `ok` with source `fallback`.
2. **Virtual clock.** Before each step the clock is set to the step's `at_ms` (epoch milliseconds). It never moves on its own: the 500 ms retry backoff does not advance it, and `at_ms` may go backwards (that is how clock rollback is scripted). The scenario's `request_key` is the initial request key.
3. **Events.**
   - `check`: resolves per 06 section 4. With `force: true` a fresh cache is ignored and a request is made; the failure rules still apply.
   - `foreground`: resolves like `check` without `force`, so it requests only when the cache is expired.
   - `version_changed`: replaces the request key's `version` and `build` (an absent `build` removes it), then acts as `check`. A changed key discards the cache and the dismissals.
   - `dismiss_soft`: records a dismissal at the current time for the `prompt_key` of the current soft update decision and re-emits that decision with `shouldPrompt` recomputed. It never calls the transport, and the source is unchanged. On any other decision it changes nothing.
   - `clock_set`: only moves the clock. It has no `expect` and no `network`.
   - Timers are not simulated. Maintenance polling appears as explicit `check` events.
4. **Transport.** `network` lists the outcomes of the step, one consumed per transport call, in order. `response` serves the bytes of `fixtures/responses/<fixture>` as the body with the given HTTP status; `http` serves that status with an empty body; `timeout` and `network_error` are transport failures. A call without a scripted outcome fails the scenario, and so does an outcome left unconsumed after the step. This is how request and retry counts are asserted.
5. **Request parameters.** Every transport call must carry the scenario's `os_version` as the `os_version` query parameter, and the runner fails the scenario when it is missing or altered. It also checks `platform`, `version` and `build` against the current request key (`build` absent when the key has none) and the app key in the path. `os_version` is not part of the cache key.
6. **Response validity** (06 section 4). A 200 response is valid when it is JSON, `status` is a string and the object required for that status is present: `update` (soft and force) or `maintenance`, with string `title` and `message`, and for updates a `store_url` whose scheme is `https`, `itms-apps` or `market`. Unknown fields are ignored and an unknown `status` resolves to `ok`. `cache.ttl_seconds` and `cache.stale_if_error_seconds` must be non-negative integers, and a body of more than 65,536 bytes is invalid. Every other field is optional and counts as absent when missing or of another type. A maintenance `link` whose `url` has another scheme is dropped and the decision stays `maintenance`. An invalid 200 is a request failure and is not retried. A missing `reprompt_after_seconds` on a soft update counts as 0, and a missing `prompt_key` as the empty string. The `200` schema of `openapi.json` states the same rule, and the reference tests check every fixture against it.
7. **Expectations** use the wire spelling. After each step except `clock_set` the runner compares `status`, `source` and `shouldPrompt`. Each SDK keeps an explicit mapping in its runner:

   | Wire                                                         | Dart, Swift, Kotlin, TypeScript names            |
   | ------------------------------------------------------------ | ------------------------------------------------ |
   | `status`: `ok`, `soft_update`, `force_update`, `maintenance` | `ok`, `softUpdate`, `forceUpdate`, `maintenance` |
   | `source`: `network`, `cache`, `stale_cache`, `fallback`      | `network`, `cache`, `staleCache`, `fallback`     |

   Enum case spelling per language (for example Kotlin upper case) follows the SDK's own conventions, as long as the mapping is explicit.

8. **Texts verbatim.** When a decision has source `network` and a status other than `ok`, its title and message must equal those of the response served in that step (localization passthrough, no SDK-side strings).

## Fixtures

`manifest.json` lists every file. `server_valid` says whether the file parses with the strict server schema (`decisionResponseSchema`), `client_result` the status an SDK must reach for it served with HTTP 200, or `failure`. The three hostile URL files are valid for the server schema, which does not check URL schemes (the publish validator does), and a failure for every client. `force_update_custom_store_host.json` is an `https` URL on a host that is no store: the host warning is server-side (D-37), SDKs apply only the scheme rule and must open it.

## Scenarios

At least one scenario per group of 06 section 6.2: `normal`, `version_boundary`, `schedule_transition`, `maintenance_lifecycle`, `maintenance_force_pending`, `network_failure`, `stale_window`, `cache_expiry`, `version_change`, `clock_rollback`, `malformed_hostile`, `soft_dismissal`, `localization`, `platform_fields`. Existing fixtures and scenarios do not change; additions follow the contract change procedure in [CLAUDE.md](../../CLAUDE.md#changing-architecture-or-contracts).

## Checks

These commands run in the private monorepo only: the lint and TypeScript configuration, the dependency catalog and `packages/contract` live outside `sdks/`. In the public mirror the kit is data for the SDK suites (`fixtures/`, `scenarios/`, `schemas/`, `openapi.json`); the `reference/` tests are not runnable there.

```sh
pnpm contract:generate   # rewrite openapi.json
pnpm --filter @versionfloor/sdk-contract test
pnpm --filter @versionfloor/contract test   # fixtures against the Zod schemas, openapi drift
```
