#!/bin/bash

# ============================================================
#   DEPLOY MANAGER — Universal Git Push Tool
#   Works with any git server. Set up once, push forever.
# ============================================================

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

PROJECTS_FILE="$HOME/.deploy_projects"

# ── Helpers ──────────────────────────────────────────────────
ok()   { echo -e "  ${GREEN}[OK]${NC}  $1"; }
fail() { echo -e "  ${RED}[!!]${NC}  $1"; }
info() { echo -e "  ${CYAN}[>>]${NC}  $1"; }
warn() { echo -e "  ${YELLOW}[**]${NC}  $1"; }
step() { echo -e "\n${BOLD}${BLUE}  ====  $1${NC}"; }
hr()   { echo -e "  ${DIM}--------------------------------------------------${NC}"; }

pause() {
  echo ""
  read -rp "  Press Enter to continue..."
}

ask() {
  # ask VARNAME "Prompt text"
  local __var=$1 __prompt=$2 __input
  echo ""
  read -rp "  >>  $__prompt: " __input
  printf -v "$__var" '%s' "$__input"
}

confirm() {
  # confirm "Question?"  → 0=yes 1=no
  local answer
  echo ""
  read -rp "  ??  $1 (y/n): " answer
  [[ "$answer" =~ ^[Yy]$ ]]
}

# ── SSH Agent (auto-start + auto-load) ───────────────────────
ensure_ssh_agent() {
  # Start agent if not running
  if ! ssh-add -l &>/dev/null; then
    info "SSH agent not running — starting it..."
    eval "$(ssh-agent -s)" &>/dev/null
  fi

  # Load any unloaded keys
  local loaded
  loaded=$(ssh-add -l 2>/dev/null || true)

  for keyfile in "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_rsa"; do
    if [ -f "$keyfile" ]; then
      if ! echo "$loaded" | grep -q "$keyfile"; then
        ssh-add "$keyfile" &>/dev/null && info "Loaded key: $keyfile"
      fi
    fi
  done
}

# ── List SSH keys on this machine ────────────────────────────
list_ssh_keys() {
  local keys=()
  for f in "$HOME/.ssh/"*.pub; do
    [ -f "$f" ] && keys+=("${f%.pub}")
  done
  echo "${keys[@]}"
}

# ── Projects file helpers ────────────────────────────────────
# Format per line: NAME|FOLDER|REPO_URL|EMAIL|KEYFILE
save_project() {
  local name="$1" folder="$2" repo="$3" email="$4" keyfile="$5"
  # Remove existing entry with same name
  if [ -f "$PROJECTS_FILE" ]; then
    grep -v "^${name}|" "$PROJECTS_FILE" > "${PROJECTS_FILE}.tmp" 2>/dev/null || true
    mv "${PROJECTS_FILE}.tmp" "$PROJECTS_FILE"
  fi
  echo "${name}|${folder}|${repo}|${email}|${keyfile}" >> "$PROJECTS_FILE"
}

load_projects() {
  # Prints all project lines
  [ -f "$PROJECTS_FILE" ] && cat "$PROJECTS_FILE" || true
}

count_projects() {
  [ -f "$PROJECTS_FILE" ] && grep -c '.' "$PROJECTS_FILE" 2>/dev/null || echo 0
}

# ════════════════════════════════════════════════════════════
#   MENU 1 — SSH KEY MANAGEMENT
# ════════════════════════════════════════════════════════════

menu_ssh() {
  while true; do
    clear
    echo ""
    echo -e "${BOLD}${CYAN}  ┌─────────────────────────────────┐${NC}"
    echo -e "${BOLD}${CYAN}  │      SSH KEY MANAGEMENT         │${NC}"
    echo -e "${BOLD}${CYAN}  └─────────────────────────────────┘${NC}"
    echo ""

    # Show current keys
    local keylist
    keylist=$(list_ssh_keys)
    if [ -n "$keylist" ]; then
      info "Keys found on this computer:"
      for k in $keylist; do
        local pub="${k}.pub"
        local comment=""
        [ -f "$pub" ] && comment=$(awk '{print $3}' "$pub" 2>/dev/null)
        echo -e "    ${GREEN}*${NC}  $(basename "$k")  ${DIM}($comment)${NC}"
      done
    else
      warn "No SSH keys found on this computer."
    fi

    hr
    echo ""
    echo -e "  1)  Create a new SSH key"
    echo -e "  2)  Show public key  (to paste into your server)"
    echo -e "  3)  Delete a key from this computer"
    echo -e "  4)  Check SSH connection  (test link to a server)"
    echo -e "  0)  Back to main menu"
    echo ""
    hr
    read -rp "  Choose (0-4): " opt

    case $opt in
      1) ssh_create ;;
      2) ssh_show_key ;;
      3) ssh_delete ;;
      4) ssh_check_link ;;
      0) return ;;
      *) warn "Type a number from the menu above."; sleep 1 ;;
    esac
  done
}

ssh_create() {
  step "Create New SSH Key"

  local existing
  existing=$(list_ssh_keys)
  if [ -n "$existing" ]; then
    warn "You already have these keys:"
    for k in $existing; do echo -e "    * $(basename "$k")"; done
    echo ""
    echo -e "  Options:"
    echo -e "  1)  Add another key with a new name"
    echo -e "  2)  Replace the default key (id_ed25519)"
    echo -e "  0)  Cancel"
    echo ""
    read -rp "  Choose: " sub
    case $sub in
      1) _ssh_create_named ;;
      2)
        if confirm "Delete existing id_ed25519 and create a fresh one?"; then
          rm -f "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_ed25519.pub"
          _ssh_create_default
        fi
        ;;
      0) return ;;
      *) warn "Invalid."; sleep 1; return ;;
    esac
  else
    _ssh_create_default
  fi
}

_ssh_create_default() {
  ask EMAIL "Your email address (used to label this key)"
  info "Creating key..."
  ssh-keygen -t ed25519 -C "$EMAIL" -f "$HOME/.ssh/id_ed25519" -N ""
  ensure_ssh_agent
  ok "SSH key created: $HOME/.ssh/id_ed25519"
  echo ""
  echo -e "  ${BOLD}Your public key (copy this and paste it into your server):${NC}"
  hr
  cat "$HOME/.ssh/id_ed25519.pub"
  hr
  pause
}

_ssh_create_named() {
  ask KEYNAME "Name for this key (e.g. work_server, gitlab_key)"
  ask EMAIL   "Your email address (label)"
  local keypath="$HOME/.ssh/$KEYNAME"
  info "Creating key..."
  ssh-keygen -t ed25519 -C "$EMAIL" -f "$keypath" -N ""
  ensure_ssh_agent
  ok "Key created: $keypath"
  echo ""
  echo -e "  ${BOLD}Your public key:${NC}"
  hr
  cat "${keypath}.pub"
  hr
  pause
}

ssh_show_key() {
  step "Show SSH Public Key"

  local keys
  keys=$(list_ssh_keys)

  if [ -z "$keys" ]; then
    fail "No SSH keys found. Create one first (option 1)."
    pause
    return
  fi

  # Build array for selection
  local arr=()
  for k in $keys; do arr+=("$k"); done

  if [ "${#arr[@]}" -eq 1 ]; then
    # Only one key — show it directly
    echo ""
    echo -e "  ${BOLD}Public key for: ${arr[0]}${NC}"
    hr
    cat "${arr[0]}.pub"
    hr
    echo ""
    echo -e "  ${DIM}Copy everything above and paste it into:${NC}"
    echo -e "  ${DIM}  - GitHub/GitLab: Settings > SSH Keys > New Key${NC}"
    echo -e "  ${DIM}  - Your server:   append to ~/.ssh/authorized_keys${NC}"
  else
    echo ""
    echo -e "  Which key do you want to see?"
    for i in "${!arr[@]}"; do
      echo -e "  $((i+1)))  $(basename "${arr[$i]}")"
    done
    echo ""
    read -rp "  Choose: " pick
    local idx=$((pick-1))
    if [ -f "${arr[$idx]}.pub" ]; then
      echo ""
      echo -e "  ${BOLD}Public key for: $(basename "${arr[$idx]}")${NC}"
      hr
      cat "${arr[$idx]}.pub"
      hr
      echo ""
      echo -e "  ${DIM}Copy everything above and paste it where needed.${NC}"
    else
      fail "Invalid selection."
    fi
  fi
  pause
}

ssh_delete() {
  step "Delete SSH Key"

  local keys
  keys=$(list_ssh_keys)

  if [ -z "$keys" ]; then
    info "No SSH keys to delete."
    pause
    return
  fi

  local arr=()
  for k in $keys; do arr+=("$k"); done

  echo ""
  echo -e "  Which key do you want to delete?"
  for i in "${!arr[@]}"; do
    echo -e "  $((i+1)))  $(basename "${arr[$i]}")"
  done
  echo -e "  0)  Cancel"
  echo ""
  read -rp "  Choose: " pick

  [ "$pick" = "0" ] && return

  local idx=$((pick-1))
  if [ -n "${arr[$idx]}" ] && [ -f "${arr[$idx]}" ]; then
    local kname
    kname=$(basename "${arr[$idx]}")
    warn "Will delete: $kname  (private + public key)"
    warn "This removes it from THIS computer only."
    warn "If it's on a remote server, remove it there too."
    if confirm "Delete $kname?"; then
      rm -f "${arr[$idx]}" "${arr[$idx]}.pub"
      ok "Deleted: $kname"
    else
      info "Cancelled."
    fi
  else
    fail "Invalid selection."
  fi
  pause
}

ssh_check_link() {
  step "Check SSH Connection to a Server"
  ensure_ssh_agent

  echo ""
  echo -e "  Examples:"
  echo -e "  ${DIM}  git@github.com${NC}"
  echo -e "  ${DIM}  git@gitlab.com${NC}"
  echo -e "  ${DIM}  ubuntu@12.34.56.78${NC}"
  echo -e "  ${DIM}  git@mygitserver.com${NC}"

  ask SERVER "Server to test (user@host)"

  info "Testing connection to $SERVER ..."
  local result
  result=$(ssh -T -o ConnectTimeout=8 -o StrictHostKeyChecking=no "$SERVER" 2>&1 || true)
  echo ""
  echo -e "  ${DIM}Server replied: $result${NC}"
  echo ""

  if echo "$result" | grep -qi "success\|welcome\|authenticated\|you've successfully"; then
    ok "Connection is working!"
  elif echo "$result" | grep -qi "permission denied"; then
    fail "Connected but access denied."
    echo ""
    echo -e "  Fix: Make sure your public key is added to that server."
    echo -e "  Use option 2 in this menu to copy your public key."
  elif echo "$result" | grep -qi "connection refused\|no route\|timeout\|could not"; then
    fail "Could not reach the server."
    echo ""
    echo -e "  Fix: Check the address is correct and the server is online."
  else
    warn "Unclear response — check the message above."
  fi
  pause
}

# ════════════════════════════════════════════════════════════
#   MENU 2 — NEW PROJECT WIZARD
# ════════════════════════════════════════════════════════════

menu_new_project() {
  clear
  echo ""
  echo -e "${BOLD}${CYAN}  ┌─────────────────────────────────┐${NC}"
  echo -e "${BOLD}${CYAN}  │      NEW PROJECT WIZARD         │${NC}"
  echo -e "${BOLD}${CYAN}  └─────────────────────────────────┘${NC}"
  echo -e "  ${DIM}Set up once. Push forever.${NC}"
  echo ""

  # ── STEP 1: SSH check ─────────────────────────────────────
  step "Step 1 of 5 — SSH Key Check"
  ensure_ssh_agent

  local keys
  keys=$(list_ssh_keys)
  if [ -z "$keys" ]; then
    fail "No SSH keys found on this computer."
    echo ""
    echo -e "  You need an SSH key before pushing anywhere."
    echo -e "  Go to:  Main Menu > SSH Keys > Create a new SSH key"
    pause
    return
  fi

  local keyarr=()
  for k in $keys; do keyarr+=("$k"); done

  local CHOSEN_KEY=""
  if [ "${#keyarr[@]}" -eq 1 ]; then
    CHOSEN_KEY="${keyarr[0]}"
    ok "Using key: $(basename "$CHOSEN_KEY")"
  else
    echo ""
    echo -e "  Which SSH key should this project use?"
    for i in "${!keyarr[@]}"; do
      echo -e "  $((i+1)))  $(basename "${keyarr[$i]}")"
    done
    echo ""
    read -rp "  Choose: " kpick
    local kidx=$((kpick-1))
    CHOSEN_KEY="${keyarr[$kidx]}"
    if [ -z "$CHOSEN_KEY" ] || [ ! -f "$CHOSEN_KEY" ]; then
      fail "Invalid key selection."
      pause
      return
    fi
    ok "Using key: $(basename "$CHOSEN_KEY")"
  fi

  # ── STEP 2: Folder ────────────────────────────────────────
  step "Step 2 of 5 — Folder to Push"
  echo ""
  echo -e "  ${DIM}This is the folder that contains your project files.${NC}"
  echo -e "  ${DIM}Current folder: $(pwd)${NC}"
  echo ""
  echo -e "  1)  Use current folder  ($(pwd))"
  echo -e "  2)  Enter a different folder path"
  echo ""
  read -rp "  Choose: " fchoice

  local PROJECT_FOLDER=""
  if [ "$fchoice" = "2" ]; then
    ask PROJECT_FOLDER "Full path to your project folder"
    # Expand ~ if present
    PROJECT_FOLDER="${PROJECT_FOLDER/#\~/$HOME}"
    if [ ! -d "$PROJECT_FOLDER" ]; then
      fail "Folder not found: $PROJECT_FOLDER"
      pause
      return
    fi
  else
    PROJECT_FOLDER="$(pwd)"
  fi
  ok "Folder: $PROJECT_FOLDER"

  # ── STEP 3: Repo URL ──────────────────────────────────────
  step "Step 3 of 5 — Git Repository URL"
  echo ""
  echo -e "  ${DIM}This is the SSH address of your git repository.${NC}"
  echo -e "  ${DIM}Examples:${NC}"
  echo -e "  ${DIM}    git@github.com:yourname/myapp.git${NC}"
  echo -e "  ${DIM}    git@gitlab.com:yourname/myapp.git${NC}"
  echo -e "  ${DIM}    git@mygitserver.com:myapp.git${NC}"

  ask REPO_URL "Paste your repo SSH URL"

  if [ -z "$REPO_URL" ]; then
    fail "Repo URL cannot be empty."
    pause
    return
  fi
  ok "Repo: $REPO_URL"

  # ── STEP 4: Email ─────────────────────────────────────────
  step "Step 4 of 5 — Your Email"
  echo ""
  echo -e "  ${DIM}Used to sign your commits. Can be anything — just an identifier.${NC}"

  ask PROJECT_EMAIL "Your email address"

  ask PROJECT_NAME "Give this project a short name (e.g. my-app, backend, website)"

  # ── STEP 5: Preflight check ───────────────────────────────
  step "Step 5 of 5 — Preflight Check"

  # Extract host from repo URL
  # git@github.com:user/repo.git → github.com
  local REPO_HOST
  REPO_HOST=$(echo "$REPO_URL" | sed 's/git@//;s/:.*//')
  local REPO_USER
  REPO_USER=$(echo "$REPO_URL" | sed 's/.*@//' | sed 's/:.*//' | cut -d'@' -f1)

  info "Testing SSH connection to $REPO_HOST ..."
  local ssh_result
  ssh_result=$(ssh -T -o ConnectTimeout=8 -o StrictHostKeyChecking=no \
    -i "$CHOSEN_KEY" "git@$REPO_HOST" 2>&1 || true)

  echo -e "  ${DIM}Server: $ssh_result${NC}"
  echo ""

  if echo "$ssh_result" | grep -qi "permission denied"; then
    warn "SSH key not accepted by $REPO_HOST."
    echo ""
    echo -e "  Your public key:"
    hr
    cat "${CHOSEN_KEY}.pub"
    hr
    echo ""
    echo -e "  Add this key to your server/service, then try again."
    pause
    return
  elif echo "$ssh_result" | grep -qi "no route\|connection refused\|timeout\|could not"; then
    fail "Cannot reach $REPO_HOST — check address and internet."
    pause
    return
  else
    ok "Server reachable."
  fi

  # ── PUSH ──────────────────────────────────────────────────
  echo ""
  hr
  echo ""
  echo -e "  ${BOLD}Ready to push!${NC}"
  echo -e "  ${DIM}  Folder:  $PROJECT_FOLDER${NC}"
  echo -e "  ${DIM}  Repo:    $REPO_URL${NC}"
  echo -e "  ${DIM}  Email:   $PROJECT_EMAIL${NC}"
  echo -e "  ${DIM}  Key:     $(basename "$CHOSEN_KEY")${NC}"
  echo ""

  if ! confirm "Push now?"; then
    info "Cancelled."
    pause
    return
  fi

  cd "$PROJECT_FOLDER" || { fail "Cannot enter folder."; pause; return; }

  # Init if needed
  if [ ! -d ".git" ]; then
    git init
    git config user.name  "$PROJECT_NAME"
    git config user.email "$PROJECT_EMAIL"
  else
    git config user.email "$PROJECT_EMAIL"
  fi

  # .gitignore
  if [ ! -f ".gitignore" ]; then
    printf "venv/\n.env\n__pycache__/\n*.pyc\n.DS_Store\nnode_modules/\n.deploy_projects\n" > .gitignore
    ok "Created .gitignore"
  fi

  # Remote
  if git remote get-url origin &>/dev/null 2>&1; then
    local existing_remote
    existing_remote=$(git remote get-url origin)
    if [ "$existing_remote" != "$REPO_URL" ]; then
      warn "Folder already linked to a different repo: $existing_remote"
      if confirm "Switch to new repo ($REPO_URL)?"; then
        git remote set-url origin "$REPO_URL"
      else
        info "Keeping existing remote."
      fi
    fi
  else
    git remote add origin "$REPO_URL"
  fi

  git add .

  local has_changes
  has_changes=$(git diff --cached --name-only 2>/dev/null)
  if [ -z "$has_changes" ] && git log --oneline -1 &>/dev/null 2>&1; then
    info "No new changes — pushing existing commits."
  else
    if [ -n "$has_changes" ]; then
      git commit -m "Initial commit"
    fi
  fi

  git branch -M main

  # Use specified key for this push
  local GIT_SSH_COMMAND_ORIG="$GIT_SSH_COMMAND"
  export GIT_SSH_COMMAND="ssh -i $CHOSEN_KEY -o StrictHostKeyChecking=no"

  info "Pushing to $REPO_URL ..."
  if git push -u origin main 2>&1; then
    ok "Push successful!"
    save_project "$PROJECT_NAME" "$PROJECT_FOLDER" "$REPO_URL" "$PROJECT_EMAIL" "$CHOSEN_KEY"
    ok "Project saved as '$PROJECT_NAME' — find it under Saved Repos next time."
  else
    fail "Push failed."
    echo ""
    echo -e "  Common reasons:"
    echo -e "  - Repo does not exist yet on the server — create it first"
    echo -e "  - SSH key not authorised on the server"
    echo -e "  - Wrong repo URL"
  fi

  export GIT_SSH_COMMAND="$GIT_SSH_COMMAND_ORIG"
  pause
}

# ════════════════════════════════════════════════════════════
#   MENU 3 — SAVED REPOS (quick push)
# ════════════════════════════════════════════════════════════

menu_saved_repos() {
  while true; do
    clear
    echo ""
    echo -e "${BOLD}${CYAN}  ┌─────────────────────────────────┐${NC}"
    echo -e "${BOLD}${CYAN}  │         SAVED REPOS             │${NC}"
    echo -e "${BOLD}${CYAN}  └─────────────────────────────────┘${NC}"
    echo ""

    local count
    count=$(count_projects)

    if [ "$count" -eq 0 ]; then
      warn "No saved projects yet."
      echo ""
      echo -e "  Push a project for the first time using:"
      echo -e "  Main Menu > New Project"
      echo ""
      pause
      return
    fi

    echo -e "  ${BOLD}Your projects:${NC}"
    echo ""

    # Read projects into array
    local names=() folders=() repos=() emails=() keys=()
    local i=0
    while IFS='|' read -r name folder repo email keyfile; do
      names+=("$name")
      folders+=("$folder")
      repos+=("$repo")
      emails+=("$email")
      keys+=("$keyfile")
      echo -e "  $((i+1)))  ${BOLD}$name${NC}"
      echo -e "      ${DIM}$folder${NC}"
      echo -e "      ${DIM}$repo${NC}"
      i=$((i+1))
    done < "$PROJECTS_FILE"

    echo ""
    echo -e "  d)  Delete a saved project"
    echo -e "  0)  Back to main menu"
    echo ""
    hr
    read -rp "  Pick a project number to push, or 0/d: " pick

    case $pick in
      0) return ;;
      d|D) _delete_saved_project "${names[@]}"; continue ;;
      *)
        local idx=$((pick-1))
        if [ "$idx" -lt 0 ] || [ "$idx" -ge "${#names[@]}" ]; then
          warn "Invalid selection."; sleep 1; continue
        fi
        _quick_push \
          "${names[$idx]}" \
          "${folders[$idx]}" \
          "${repos[$idx]}" \
          "${emails[$idx]}" \
          "${keys[$idx]}"
        ;;
    esac
  done
}

_quick_push() {
  local name="$1" folder="$2" repo="$3" email="$4" keyfile="$5"

  clear
  echo ""
  echo -e "${BOLD}${CYAN}  Pushing: $name${NC}"
  hr
  echo -e "  ${DIM}Folder:  $folder${NC}"
  echo -e "  ${DIM}Repo:    $repo${NC}"
  echo -e "  ${DIM}Key:     $(basename "$keyfile")${NC}"
  echo ""

  # Verify folder exists
  if [ ! -d "$folder" ]; then
    fail "Folder not found: $folder"
    warn "The folder may have been moved or deleted."
    pause
    return
  fi

  # Verify key exists
  if [ ! -f "$keyfile" ]; then
    fail "SSH key not found: $keyfile"
    warn "The key may have been deleted. Re-create it in SSH Keys menu."
    pause
    return
  fi

  ensure_ssh_agent

  cd "$folder" || { fail "Cannot enter folder."; pause; return; }

  # Check for changes
  local changes
  changes=$(git status --short 2>/dev/null)
  if [ -z "$changes" ]; then
    info "No changes found — nothing to push."
    pause
    return
  fi

  echo -e "  ${BOLD}Changed files:${NC}"
  git status --short | while IFS= read -r line; do
    echo -e "    ${DIM}$line${NC}"
  done
  echo ""

  ask COMMIT_MSG "What did you change?  (e.g. Fixed login bug)"

  if [ -z "$COMMIT_MSG" ]; then
    fail "Commit message cannot be empty."
    pause
    return
  fi

  git add .

  if git diff --cached --quiet; then
    info "Nothing to commit."
    pause
    return
  fi

  git config user.email "$email"
  git commit -m "$COMMIT_MSG"

  export GIT_SSH_COMMAND="ssh -i $keyfile -o StrictHostKeyChecking=no"

  info "Pushing to $repo ..."
  if git push 2>&1; then
    ok "Done!  '$name' is up to date on the server."
  else
    fail "Push failed."
    echo ""
    echo -e "  Try:"
    echo -e "  - Check internet connection"
    echo -e "  - Make sure your SSH key is still on the server"
    echo -e "  - If someone else pushed, run:  git pull origin main"
  fi

  export GIT_SSH_COMMAND=""
  pause
}

_delete_saved_project() {
  local names=("$@")
  echo ""
  echo -e "  Which project do you want to remove from the saved list?"
  for i in "${!names[@]}"; do
    echo -e "  $((i+1)))  ${names[$i]}"
  done
  echo -e "  0)  Cancel"
  echo ""
  read -rp "  Choose: " pick
  [ "$pick" = "0" ] && return

  local idx=$((pick-1))
  if [ "$idx" -ge 0 ] && [ "$idx" -lt "${#names[@]}" ]; then
    local dname="${names[$idx]}"
    if confirm "Remove '$dname' from saved list? (files are NOT deleted)"; then
      grep -v "^${dname}|" "$PROJECTS_FILE" > "${PROJECTS_FILE}.tmp" 2>/dev/null || true
      mv "${PROJECTS_FILE}.tmp" "$PROJECTS_FILE"
      ok "Removed '$dname' from saved list."
    fi
  else
    warn "Invalid selection."
  fi
  sleep 1
}

# ════════════════════════════════════════════════════════════
#   MAIN MENU
# ════════════════════════════════════════════════════════════

while true; do
  clear
  echo ""
  echo -e "${BOLD}${CYAN}  ╔══════════════════════════════════════╗${NC}"
  echo -e "${BOLD}${CYAN}  ║         DEPLOY MANAGER               ║${NC}"
  echo -e "${BOLD}${CYAN}  ║   Universal Git Push — Any Server    ║${NC}"
  echo -e "${BOLD}${CYAN}  ╚══════════════════════════════════════╝${NC}"
  echo ""

  # Quick status line
  local_keys=$(list_ssh_keys)
  proj_count=$(count_projects)

  if [ -n "$local_keys" ]; then
    ok "SSH keys ready"
  else
    warn "No SSH key found"
  fi

  if [ "$proj_count" -gt 0 ]; then
    ok "$proj_count saved project(s)"
  else
    info "No saved projects yet"
  fi

  hr
  echo ""
  echo -e "  ${GREEN}1)${NC}  SSH Keys      — create, show, delete, test"
  echo -e "  ${GREEN}2)${NC}  New Project   — first-time setup wizard"
  echo -e "  ${GREEN}3)${NC}  Saved Repos   — quick push to a saved project"
  echo -e "  ${DIM}0)  Exit${NC}"
  echo ""
  hr
  read -rp "  Choose (0-3): " MAIN_OPT

  case $MAIN_OPT in
    1) menu_ssh ;;
    2) menu_new_project ;;
    3) menu_saved_repos ;;
    0) echo -e "\n  Bye!\n"; exit 0 ;;
    *) warn "Type 1, 2, 3, or 0."; sleep 1 ;;
  esac
done
