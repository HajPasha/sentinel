# Contributing a module

[Contributing](../CONTRIBUTING.md) · [Manifest](../src/modules.json) · [Compiler](../scripts/modules.py) · [Fixture](../tests/modules.py)

## How registration works

Reviewed 2026-12-13. Sentinel uses an explicit API 1 manifest during the build. The compiler emits a fixed Bash dispatch table and bundles only registered source files and shared helpers. The installed script never searches the machine for plugins. Use `bash sentinel.sh --modules` for the inventory and `bash sentinel.sh --module pulse` for a local report.

The manifest describes navigation. It supplies **no isolation**. Treat every included Bash file as trusted executable code. Maintainers must read the source, review its privileges and require a passing test run. Keep unreviewed extensions out of the build. Runtime downloads of privileged modules are outside this design.

## First contribution

In a disposable checkout, create `src/modules/sample.sh` with a read-only function.

~~~bash
sample_report() { echo "read only"; }
~~~

Add this object to the `entries` array in `src/modules.json`.

~~~json
{"id":"sample","file":"sample","entry":"sample_report","mode":"report"}
~~~

Run `bash scripts/build.sh`, then `bash dist/sentinel.sh --module sample`. Expect one line containing `read only`. Run `bash tests/check.sh`. The [test fixture](../tests/modules.py) performs this exercise without modifying the real registry. Remove the example or use a clean checkout after the exercise.

Use unique lowercase identifiers with digits or underscores after the first character. Each entry points at an existing plain file in `src/modules/` and a Bash function. The report mode is for inspection. Use interactive mode for reviewed dialogs, including changes. New entries can use `--module ID` without editing CLI dispatch. Adding a numbered main-menu slot also requires a translated label, reviewed number mapping and navigation tests.

## Contract for administrative work

1. Detect platform capabilities and return a clear unsupported result before offering changes.
2. Validate every typed argument. Compute a plan from local state. Render the plan separately from the machine decision, with affected files, network access, required privileges and recovery limits.
3. Require explicit confirmation. Recheck the plan inside the lock. Add a reviewed worker to the fixed list in [changes.sh](../src/core/changes.sh) only when needed. Never derive an executable function or command from profile values.
4. Save the original state, perform the narrowest operation, verify effective state, expose status and exercise cancellation, drift, repeat runs and failures. Describe cleanup for irreversible effects.
5. For a stateful example, follow the [swap implementation](../src/modules/swap.sh), [operating record](swap.md) and [maintenance regression tests](../tests/maintenance.py). The manifest cannot guarantee rollback. Remote access needs its own timed, fresh-login trial.

Registration and file checks are Sentinel policy. The build uses the Python [JSON parser](https://docs.python.org/3/library/json.html) and [path resolution](https://docs.python.org/3/library/pathlib.html#pathlib.Path.resolve). Review compiler changes together with their generated script.

The second half of the [sample fixture](../tests/modules.py) registers an interactive entry against a temporary preference file. It checks discovery, unsupported environments, rejected input, cancellation, a simulated verification failure with rollback, a verified change and a repeat run. The fixture exercises the module contract as an ordinary user. Privileged implementations still need the separate transaction and disposable machine tests above.
