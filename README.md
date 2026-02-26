# cli-ralph

Lightweight shell runner for a long-running AI agent loop ("Ralph").

The main entrypoint is `scripts/ralph/ralph.sh`, which repeatedly invokes one of:
- `codex`
- `claude`
- `amp`

It stops when the tool output contains exactly:

```text
<promise>COMPLETE</promise>
```

or when max iterations are reached.

## Requirements

- `bash`
- `jq`
- At least one installed CLI:
  - `codex`
  - `claude`
  - `amp`

## Usage

```bash
scripts/ralph/ralph.sh [--tool amp|claude|codex] [amp|claude|codex] [max_iterations]
```

Examples:

```bash
# Default tool is codex, default max iterations is 10
scripts/ralph/ralph.sh

# Run Claude for 25 iterations
scripts/ralph/ralph.sh --tool claude 25

# Shorthand tool argument
scripts/ralph/ralph.sh amp 5
```

## Expected Files (same directory as `ralph.sh`)

Input files:
- `prd.json` (optional but used for branch tracking/archiving)
- `CODEX.md` (required for `codex`)
- `CLAUDE.md` (required for `claude`)
- `prompt.md` (required for `amp`)

Generated/managed files:
- `progress.txt` (run log)
- `.last-branch` (last `branchName` from `prd.json`)
- `.codex-last-message.txt` (last Codex response used for completion check)
- `archive/<date>-<branch>/...` (previous run snapshots when branch changes)

## Behavior Notes

- Defaults:
  - Tool: `codex`
  - Iterations: `10`
- If `prd.json.branchName` changes between runs, previous `prd.json` and `progress.txt` are archived.
- The script exits immediately on CLI errors.
- Exit code:
  - `0` when completed early via `<promise>COMPLETE</promise>`
  - `1` when max iterations are reached without completion (or invalid args)

## Safety

`ralph.sh` runs agent CLIs with autonomous/dangerous flags (`--dangerously-...`). Review prompt files and run only in environments where this is acceptable.
