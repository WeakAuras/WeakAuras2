# Repository guide for coding agents

This file applies to the complete repository. Read `CONTRIBUTING.md` before you
change code. A more specific `AGENTS.md` can add rules for its own directory.

## Project map

WeakAuras is a World of Warcraft addon written for Lua 5.1. The repository
ships five addon packages:

- `WeakAuras/` is the always-loaded runtime. It owns saved display data,
  triggers, regions, conditions, animations, import, export, and migrations.
- `WeakAurasOptions/` is the load-on-demand configuration UI. It depends on
  `WeakAuras/`. Runtime code must not depend on this package.
- `WeakAurasTemplates/` is the load-on-demand template browser and its
  game-version data.
- `WeakAurasModelPaths/` contains generated model-path data.
- `WeakAurasArchive/` is the load-on-demand saved-variable container for the
  archive.

The `.toc` files define the load order. Treat this order as an API. When you
add, remove, or move a Lua file, update every relevant `.toc` file and put the
file after its dependencies.

## Runtime ownership

- `WeakAuras/Init.lua` creates the public global `WeakAuras` table.
- Most runtime files use `local Private = select(2, ...)` for internal state
  shared across files. Put public addon APIs on `WeakAuras` and internal APIs
  on `Private`. Do not create another global.
- `WeakAuras/Types.lua` and the per-client `WeakAuras/Types_*.lua` files fill
  `Private` with shared option data, such as value lists and their localized
  display names. Each `.toc` loads the flavor file before `Types.lua`. Keep
  the flavor files consistent with each other.
- `WeakAuras/Prototypes.lua`, `WeakAuras/GenericTrigger.lua`, and
  `WeakAuras/BuffTrigger2.lua` own major trigger behavior. Event dispatch and
  trigger updates are hot paths. Avoid repeated scans, temporary tables, and
  closures in these paths unless the behavior needs them.
- `WeakAuras/RegionTypes/RegionPrototype.lua` owns common region behavior.
  Concrete regions live in `WeakAuras/RegionTypes/`, and subregions live in
  `WeakAuras/SubRegionTypes/`.
- Region types register through `Private.RegisterRegionType`. Subregion types
  register through `WeakAuras.RegisterSubRegionType`. Trigger systems register
  through `WeakAuras.RegisterTriggerSystem`. Follow the nearby registration
  pattern instead of adding a second registry.
- A runtime region or subregion change often needs a matching change in
  `WeakAurasOptions/RegionOptions/` or `WeakAurasOptions/SubRegionOptions/`.
  Check both sides before you finish.
- When changing per-aura state, check both rename and deletion in
  `WeakAuras/WeakAuras.lua`. Keep cached UI rows consistent with the state,
  use the existing lifecycle hooks, and respect their `.toc` load order.
- A group or a multi-selection can contain auras of different types, and a
  condition may exist in only some of them. Options code that goes through the
  children must skip those that do not have the setting.

## Persistent and wire data

`WeakAurasSaved` and `WeakAurasArchive` survive addon reloads. Imported and
exported display data also crosses addon versions.

- Treat persisted table shapes, absent fields, `nil`, and `false` as public
  compatibility behavior.
- Add display-data migrations in `WeakAuras/Modernize.lua` when a shape change
  needs old data to continue to work.
- Renaming a setting, or changing its type, such as making a trigger argument
  `multiEntry` or a `toggle` a `multiselect`, needs a new `internalVersion` in
  `WeakAuras/WeakAuras.lua` and a step in `WeakAuras/Modernize.lua`. Convert
  the companion fields too, such as `use_<name>` and `<name>_operator`, and the
  conditions that refer to the setting. Otherwise the old value stays in the
  data and is silently ignored.
- The steps in `WeakAuras/Modernize.lua` never run again for auras that already
  passed them. Correcting an old step only affects data that is still in the
  old format. Do not add a new version to repair auras that users have lived
  with for a long time. Ask first.
- Conditions refer to sub elements by index, as in `sub.3.text_color`. Code that
  inserts, removes, or moves an entry of `subRegions` must adjust these
  properties. An index can have more than one digit.
- The archive keeps the table that you store until the end of the session. Pass
  a copy if the data can still change. Nothing reads the import history in
  `WeakAuras/History.lua` yet. It is collected for a planned feature, so do not
  remove it as unused code.
- Review `WeakAuras/Transmission.lua` for changes that affect import, export,
  serialization, or supported data versions.
- Preserve deterministic ordering where serialized output or user-visible
  output depends on it.
- Do not move runtime state into the options package. The options package may
  not be loaded during combat, login, or normal event handling.

## Undo and changes to aura data

The options change aura data through `Private.TimeMachine` in
`WeakAuras/TimeMachine.lua`, which provides undo and redo. Two rules follow:

- Create a record only for something the user did.
- Change aura data only through a record. Do not write to it while an aura is
  added, shown, or animated, or while options are built or read. Use a default
  when you read a missing value, instead of storing it.

`WeakAuras.PreAdd` migrates and validates data. It runs on import, before the
import window compares the auras, and again on every add. There it may bring old
or imported data into shape, but it must not change data that is already in
shape, because undo and redo add the aura too.

Some code does not use `TimeMachine` yet: importing and updating auras in
`WeakAurasOptions/OptionsFrames/Update.lua`, the display options in
`WeakAurasOptions/RegionOptions/` and `WeakAurasOptions/SubRegionOptions/`, the
group options, and most of the conditions. It writes to `data` and calls
`WeakAuras.Add`. Follow the surrounding code there, and do not convert it as a
side effect of another change. Do not add new direct writes to converted code.

When you write or review a setter that uses `TimeMachine`:

- Append one record per change, with `uid`, `actionType`, `path`, and `payload`.
  Prefer the specific actions, such as `insert`, `remove`, and `swap`, over a
  `set` of the whole table. Records for collapsed sections have no `uid`.
- Put everything that one user action changes into one transaction, with
  `AppendMany` or `StartTransaction` and `Commit`. This includes data that
  depends on the change: conditions, progress sources, and text replacements
  that refer to a trigger by number, user values of a changed custom option,
  and each aura of a multi-selection.
- Inside a transaction, `Append` only collects records, and `Commit` applies
  them. Until then `data` has the old state, so compute indices for the state in
  which the record will run. A single `Append` outside a transaction applies at
  once.
- Every path out of a transaction must reach `Commit` or `Reject`.
- Give a table payload its own copy. The record and the aura share the table
  that you pass.
- Do not call `WeakAuras.Add` or `WeakAuras.ClearAndUpdateOptions` after an
  append. The actions add the aura, and each step refreshes the options.
  `WeakAuras.Add` also deletes the undo history, so call it only for changes
  that cannot be undone.
- Name additional work in `effects`: `load` when load conditions change,
  `sortDisplayButtons` when the list can change its order, and
  `updateThumbnail` when the icon in the list can change. Effects also run on
  undo and redo.
- A new action needs an inverter that restores the exact old state, including
  fields that did not exist. Inverters only read; they must not change data.

Check a change by comparing the complete aura data before the change with the
data after an undo, and the data after the change with the data after a redo.

## Supported game versions

The addon supports Cataclysm, Mists, The Burning Crusade, Classic Era, and
Wrath/Titan. Each package has parallel `.toc` files for these clients.
Cataclysm is currently not an active Classic version. Its code is kept for a
possible return: keep it consistent, but do not spend time on testing it.

- Keep common behavior in common files when the WoW APIs have the same
  contract. Put real client differences in the existing flavor files, such as
  the per-client `WeakAuras/Types_*.lua`, template, and model-path files, and
  check all five clients when you change these areas.
- Preserve the adjacency of each `## Interface:` line and its
  `# WOW_INTERFACE_TARGETS:` marker. The
  `.github/workflows/update-wow-interface.yml` workflow owns their values.
- Do not assume a WoW API exists on every client. Use the repository's current
  feature checks and compatibility patterns.
- Always consult <https://warcraft.wiki.gg/wiki/World_of_Warcraft_API> for
  questions about the WoW API. Each function's page documents its signature,
  behavior, and the client flavors and patch versions that support it. Trust
  the wiki over memory when the two disagree.
- Reference <https://warcraft.wiki.gg/wiki/API_change_summaries> for
  historical changes to an API, such as a rename, a removal, or a changed
  signature in a given patch.

## Secure execution and taint

WoW separates secure Blizzard code from tainted addon code. Taint that spreads
into secure code blocks protected actions and raises errors for users. See
<https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting> for the model.

- Do not write to Blizzard frames, globals, or tables that secure code reads.
  Hook a Blizzard function with `hooksecurefunc`, as
  `WeakAuras/Transmission.lua` does for `SetItemRef`.
- During combat lockdown, WoW blocks specific operations on a protected
  frame, such as show, hide, move, resize, anchor, and secure attribute
  changes. See <https://warcraft.wiki.gg/wiki/API_InCombatLockdown> for the
  restricted set. Before such an operation, follow the pattern in
  `WeakAuras/RegionTypes/RegionPrototype.lua`: check `region:IsProtected()`
  and `InCombatLockdown()`, raise an aura warning instead of touching the
  frame, and point users to
  <https://github.com/WeakAuras/WeakAuras2/wiki/Protected-Frames>.
- Defer work that combat blocks until `PLAYER_REGEN_ENABLED`, as
  `Private.LoadOptions` in `WeakAuras/WeakAuras.lua` defers the options UI.
- Custom aura code runs in the sandbox that `WeakAuras/AuraEnvironment.lua`
  builds. When you expose a new function there, check that it cannot spread
  taint into secure code or perform a protected action.

## Code conventions

- Use Lua 5.1 syntax. WoW runs a customized Lua 5.1 that removes standard
  libraries such as `io` and most of `os`, and adds helpers such as
  `strsplit`, `tinsert`, and `wipe`. See
  <https://warcraft.wiki.gg/wiki/Lua_functions> for the full list, and
  `.luacheckrc` for the globals WoW supplies.
- `.luacheckrc` is maintained by hand, not generated. When you use a WoW API
  that it does not list yet, add the global to the matching commented section
  and keep the order of the nearby entries, or Luacheck fails in CI.
- Use two spaces for indentation, LF line endings, a final newline, and no
  trailing whitespace. Follow `.editorconfig` for its listed exceptions.
- Do not add semicolons to new files. In an existing file, follow its local
  form, but prefer no semicolons.
- Localize every user-visible string. The translation scraper requires the
  exact form `L["text"]`, with double quotes and a local table named `L`.
- Mark a new user-visible feature with `WeakAuras.newFeatureString` as
  described in `CONTRIBUTING.md`.
- Keep changes narrow. Do not mix a fix with unrelated formatting, renaming,
  or speculative refactoring.
- Prefer a clear local branch over a new abstraction when the abstraction does
  not remove a real invalid state, repeated decision, or repeated lookup.
- Explain non-obvious ownership, lifecycle, and compatibility decisions. Do
  not add comments that only repeat the code.
- Do not add a comment at every place you change. Never repeat the same
  comment at more than one site. When a change needs a reason, explain it
  once, in the commit message or at the one place a reader would look.

## Generated data and external libraries

Do not hand-edit generated files unless the task explicitly asks for generated
output and you use the owning generator.

- `.github/scripts/update-model-paths.sh` generates the large
  `WeakAurasModelPaths/ModelPaths*.lua` files. Do not open or format these files
  as part of a broad repository rewrite.
- `.github/scripts/update-atlas-files.sh` and
  `.github/scripts/atlas_update.lua` generate atlas data.
- `.github/scripts/discordupdate.py` generates `WeakAuras/DiscordList.lua`.
- `generate_changelog.sh` generates changelog output, including
  `WeakAurasOptions/Changelog.lua`.
- `babelfish.lua` extracts localization phrases. `update_translations.sh`
  performs network writes and needs external credentials. Do not run it for
  normal code validation.
- `.pkgmeta` defines libraries that the BigWigs packager fetches into
  `WeakAuras/Libs/` and `WeakAurasOptions/Libs/`. Do not vendor or edit a
  fetched library unless the task is dependency work.
- Release and update scripts can change many files or external services. Run
  them only when the task requires that effect.

## Reasoning before changes

Source-based reasoning is required for behavior changes. A passing harness
or CI job does not replace it. Before editing, explain the affected behavior
and, for fixes, the actual failure path. Include file references and the rule
the change must preserve. Keep facts, assumptions, and unknowns distinct.

- Trace the real entry point, callers, and state owner. Check relevant `.toc`
  order, sandbox restrictions, WoW API contracts, and supported clients.
  A direct call to an internal function does not prove runtime reachability.
- Trace the affected lifecycle: creation, updates, rename, unload, deletion,
  and cached views as applicable. For reentrancy or deferred work, identify
  the actual callback, yield, or event boundary and its ordering. Do not
  invent an interleaving merely because a harness can construct it.
- Treat a guard, fallback, or swallowed error as a behavior change. Determine
  whether missing state is valid or indicates a broken caller contract.
  Repair the cause; do not silently accept invalid state to make a test pass.
- Tie each added branch or helper to a demonstrated defect or an explicit
  requirement. Before finishing, ask what assumption would make the fix
  unnecessary or wrong, then check that assumption against the source.
  Search for contradictory evidence, not only examples that support the fix.

## Validation

WoW supplies runtime behavior that a local Lua harness does not reproduce.
Use source inspection and the documented client contracts as the primary
local evidence. Verify behavior in the affected WoW clients when available.
When it is not available, state the specific in-game behavior that remains
unverified; do not replace that gap with a stronger test claim.

Use a focused harness only when it can answer a specific question about
isolated logic. Identify its stubs and assumptions, and verify those
assumptions against real callers before using its results. Synthetic states
can test robustness, but they do not establish a supported failure path.
Do not build a mock WoW runtime or add tests that restate the implementation.

For every change:

1. Run `git diff --check`.
2. Parse each changed Lua file with `luac -p path/to/file.lua` when a compatible
   Lua compiler is available. Local `luac` can use a newer Lua version, so CI
   remains the authority for Lua 5.1 compatibility.
3. Run `luacheck . --no-color -q` when Luacheck is available. This matches the
   lint intent in `.github/workflows/pull_request.yml`.
4. Review the final diff against the source-based explanation. Report the
   relevant evidence, checks actually run, and remaining uncertainty. Scale
   this explanation to the change; test counts alone are not validation.

Also check the relevant boundaries:

- For a region or subregion change, validate runtime behavior and its options
  controls.
- For a new or moved file, inspect every relevant `.toc` load order.
- For flavor-sensitive behavior, validate all affected clients.
- For saved or transmitted data, validate old data, new data, import, export,
  and migration behavior as applicable.
- For hot-path work, compare allocations and work per event or frame.
- For a change to the aura sandbox in `WeakAuras/AuraEnvironment.lua`, or to
  code that compiles or evaluates custom aura code, run the sandbox tests in
  `tests/` with `lua5.1 tests/run.lua` or `luajit tests/run.lua`. They need a
  Lua 5.1 interpreter because the sandbox is built on `setfenv`. They are
  regression tests for known escape routes, not a security proof, so still
  reason about the change against the WoW API. When you close a new escape,
  add a case for it. See `tests/README.md`.

Pull-request CI runs Luacheck, the sandbox tests, and a dry-run package
build. It catches lint errors, known sandbox escapes, and packaging errors,
but it does not load the addon in WoW, so it cannot prove `.toc` load order.
Validate load order by inspecting the `.toc` files and by loading the addon
in the affected clients. Do not say a check passed unless you ran it or
GitHub reports it as passed.

### Changes to triggers

`ConstructFunction` in `WeakAuras/GenericTrigger.lua` turns an entry of
`WeakAuras/Prototypes.lua` and the settings of an aura into the source of a Lua
function. Luacheck sees only strings in the prototype, so CI does not find
mistakes in that function. After a change to a prototype, to
`ConstructFunction`, or to the helpers that build tests, check the generated
code, not only the prototype.

An argument is used in the generated function by its name. With `store`, the
function runs `state.<name> = <name>`. Its value must come from `init`, from
`init = "arg"`, or from a local of the same name in the code that the `init` of
the prototype returns. Otherwise Lua reads a global that does not exist. That
raises no error: a filter never matches, or a stored value stays empty.

1. Get the source before and after the change, and compare the two. Every
   string passes through `Private.LoadFunction`, except the scan function of
   aura triggers, which `WeakAuras/BuffTrigger2.lua` passes to `loadstring`.
   Wrap `Private.LoadFunction` in a harness that loads the real addon files, or
   print the result of `ConstructFunction` in the client and remove the print
   afterwards. Do not assemble the code by hand.
2. Generate each variant that the change can affect: each changed setting off,
   on, and with each operator, settings that `enable` or `init` depend on, and
   single and group units. Repeat this for every client that has the trigger.
   The end of `WeakAuras/Prototypes.lua` removes some triggers per client.
3. Check that each variant compiles. Then save each one to a file and run
   `luacheck --no-config --std none --codes <file>`:
   - Each global that is read (`W113`) must exist on that client. Look for
     names that look like a local or like an argument of the trigger.
   - A global that is written (`W111`) is a missing `local`.
   - A local that no variant uses is often harmless, but next to an undefined
     name it usually shows a renamed or misspelled variable.
4. Run the trigger with values that match and with values that do not. For each
   new or changed argument with `store`, check that the state has the value,
   that the text replacement `%<name>` shows it, and that its condition
   matches.

`WeakAuras/WeakAuras.lua` has a separate `ConstructFunction` for the load
conditions, and `WeakAuras/BossMods.lua` contains more prototypes. The same
checks apply to both.

## Git and review

- Start a focused topic branch from current `main`.
- Use conventional commit messages.
- Keep each commit reviewable. Keep the pull request title and description
  clear about the reason, behavior change, risks, and validation, and update
  them when new commits change what the pull request does.
- Open every pull request with the repository template. `gh pr create` does
  not apply `.github/pull_request_template.md` on its own, so read that file
  and pass its filled-in content as the body. Keep and fill in its sections
  (Description, Type of change, How Has This Been Tested, Checklist), and
  delete only the type-of-change options that do not apply.
- Read all current review comments before you revise a pull request. When a
  comment is addressed, reply to its thread with what changed and the commit
  hash, then resolve the thread.
- Keep a reviewer's statement separate from your interpretation. Investigate
  vague feedback before changing code. If materially different fixes remain
  possible, explain the evidence and ask for clarification instead of
  presenting a guessed rationale as established fact.
- Sign agent-authored content. Append a footer that names the agent and the
  model when you post a comment, create an issue, or open a pull request.
  Example:

  ```markdown
  ---
  Written by an agent (Claude Code, claude-opus-4-7).
  ```

- Preserve unrelated work in a dirty worktree.

## Keep this guide current

This guide is a living document. When a review correction teaches you a
durable, repository-wide rule or fact that this guide does not state, or shows
that a statement here is wrong, update `AGENTS.md` in the same pull request as
a separate commit.

- Record the rule, not the incident. Verify the statement against the
  repository first, write it in the guide's style, and put it in the section
  where an agent would look for it.
- Do not record feedback that only applies to one change.
- Correct or delete a wrong statement instead of adding a second one next to
  it. A wrong rule is worse than a missing one.
