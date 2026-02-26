#!/bin/bash
# Ralph Wiggum - Long-running AI agent loop
# Usage: ./ralph.sh [--tool amp|claude|codex] [max_iterations]

set -e

print_usage() {
  echo "Usage: $0 [--tool amp|claude|codex] [amp|claude|codex] [max_iterations]"
}

# Parse arguments
TOOL="codex"  # Default to codex
MAX_ITERATIONS=10

while [[ $# -gt 0 ]]; do
  case $1 in
    --tool)
      TOOL="$2"
      shift 2
      ;;
    --tool=*)
      TOOL="${1#*=}"
      shift
      ;;
    amp|claude|codex)
      TOOL="$1"
      shift
      ;;
    -h|--help)
      print_usage
      exit 0
      ;;
    *)
      # Assume it's max_iterations if it's a number
      if [[ "$1" =~ ^[0-9]+$ ]]; then
        MAX_ITERATIONS="$1"
      else
        echo "Error: Unknown argument '$1'"
        print_usage
        exit 1
      fi
      shift
      ;;
  esac
done

# Validate tool choice
if [[ "$TOOL" != "amp" && "$TOOL" != "claude" && "$TOOL" != "codex" ]]; then
  echo "Error: Invalid tool '$TOOL'. Must be 'amp', 'claude', or 'codex'."
  exit 1
fi
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
PRD_FILE="$SCRIPT_DIR/prd.json"
PROGRESS_FILE="$SCRIPT_DIR/progress.txt"
ARCHIVE_DIR="$SCRIPT_DIR/archive"
LAST_BRANCH_FILE="$SCRIPT_DIR/.last-branch"
CODEX_PROMPT_FILE="$SCRIPT_DIR/CODEX.md"
AMP_PROMPT_FILE="$SCRIPT_DIR/prompt.md"
CLAUDE_PROMPT_FILE="$SCRIPT_DIR/CLAUDE.md"
CODEX_LAST_MESSAGE_FILE="$SCRIPT_DIR/.codex-last-message.txt"

if ! command -v jq >/dev/null 2>&1; then
  echo "Error: jq is required but not installed."
  exit 1
fi

# Archive previous run if branch changed
if [ -f "$PRD_FILE" ] && [ -f "$LAST_BRANCH_FILE" ]; then
  CURRENT_BRANCH=$(jq -r '.branchName // empty' "$PRD_FILE" 2>/dev/null || echo "")
  LAST_BRANCH=$(cat "$LAST_BRANCH_FILE" 2>/dev/null || echo "")
  
  if [ -n "$CURRENT_BRANCH" ] && [ -n "$LAST_BRANCH" ] && [ "$CURRENT_BRANCH" != "$LAST_BRANCH" ]; then
    # Archive the previous run
    DATE=$(date +%Y-%m-%d)
    # Strip "ralph/" prefix from branch name for folder
    FOLDER_NAME=$(echo "$LAST_BRANCH" | sed 's|^ralph/||')
    ARCHIVE_FOLDER="$ARCHIVE_DIR/$DATE-$FOLDER_NAME"
    
    echo "Archiving previous run: $LAST_BRANCH"
    mkdir -p "$ARCHIVE_FOLDER"
    [ -f "$PRD_FILE" ] && cp "$PRD_FILE" "$ARCHIVE_FOLDER/"
    [ -f "$PROGRESS_FILE" ] && cp "$PROGRESS_FILE" "$ARCHIVE_FOLDER/"
    echo "   Archived to: $ARCHIVE_FOLDER"
    
    # Reset progress file for new run
    echo "# Ralph Progress Log" > "$PROGRESS_FILE"
    echo "Started: $(date)" >> "$PROGRESS_FILE"
    echo "---" >> "$PROGRESS_FILE"
  fi
fi

# Track current branch
if [ -f "$PRD_FILE" ]; then
  CURRENT_BRANCH=$(jq -r '.branchName // empty' "$PRD_FILE" 2>/dev/null || echo "")
  if [ -n "$CURRENT_BRANCH" ]; then
    echo "$CURRENT_BRANCH" > "$LAST_BRANCH_FILE"
  fi
fi

# Initialize progress file if it doesn't exist
if [ ! -f "$PROGRESS_FILE" ]; then
  echo "# Ralph Progress Log" > "$PROGRESS_FILE"
  echo "Started: $(date)" >> "$PROGRESS_FILE"
  echo "---" >> "$PROGRESS_FILE"
fi

echo "Starting Ralph - Tool: $TOOL - Max iterations: $MAX_ITERATIONS"

for ((i=1; i<=MAX_ITERATIONS; i++)); do
  echo ""
  echo "==============================================================="
  echo "  Ralph Iteration $i of $MAX_ITERATIONS ($TOOL)"
  echo "==============================================================="

  # Run the selected tool with the ralph prompt
  CMD_STATUS=0
  case "$TOOL" in
    amp)
      if [ ! -f "$AMP_PROMPT_FILE" ]; then
        echo "Error: Missing prompt file: $AMP_PROMPT_FILE"
        exit 1
      fi
      OUTPUT=$(amp --dangerously-allow-all < "$AMP_PROMPT_FILE" 2>&1) || CMD_STATUS=$?
      printf '%s\n' "$OUTPUT"
      ;;
    claude)
      if [ ! -f "$CLAUDE_PROMPT_FILE" ]; then
        echo "Error: Missing prompt file: $CLAUDE_PROMPT_FILE"
        exit 1
      fi
      # Claude Code: use --dangerously-skip-permissions for autonomous operation, --print for output
      OUTPUT=$(claude --dangerously-skip-permissions --print < "$CLAUDE_PROMPT_FILE" 2>&1) || CMD_STATUS=$?
      printf '%s\n' "$OUTPUT"
      ;;
    codex)
      if ! command -v codex >/dev/null 2>&1; then
        echo "Error: codex CLI is required but not installed."
        exit 1
      fi
      if [ ! -f "$CODEX_PROMPT_FILE" ]; then
        echo "Error: Missing prompt file: $CODEX_PROMPT_FILE"
        exit 1
      fi
      rm -f "$CODEX_LAST_MESSAGE_FILE"
      # Match autonomy level used by other tools in this script: no sandbox and no approval prompts.
      OUTPUT=$(codex --dangerously-bypass-approvals-and-sandbox exec --skip-git-repo-check --cd "$REPO_ROOT" -o "$CODEX_LAST_MESSAGE_FILE" - < "$CODEX_PROMPT_FILE" 2>&1) || CMD_STATUS=$?
      printf '%s\n' "$OUTPUT"
      ;;
  esac

  if [[ "$CMD_STATUS" -ne 0 ]]; then
    echo "Error: $TOOL command failed (exit code $CMD_STATUS). Stopping run."
    exit "$CMD_STATUS"
  fi
  
  # Check for completion signal
  if [[ "$TOOL" == "codex" && -f "$CODEX_LAST_MESSAGE_FILE" ]]; then
    LAST_MESSAGE=$(tr -d '\r' < "$CODEX_LAST_MESSAGE_FILE")
  else
    LAST_MESSAGE="$OUTPUT"
  fi

  if printf '%s\n' "$LAST_MESSAGE" | grep -Eq '^[[:space:]]*<promise>COMPLETE</promise>[[:space:]]*$'; then
    echo ""
    echo "Ralph completed all tasks!"
    echo "Completed at iteration $i of $MAX_ITERATIONS"
    exit 0
  fi
  
  echo "Iteration $i complete. Continuing..."
  sleep 2
done

echo ""
echo "Ralph reached max iterations ($MAX_ITERATIONS) without completing all tasks."
echo "Check $PROGRESS_FILE for status."
exit 1
