#!/bin/bash

# ============================================================
#   🚀 DEPLOY MANAGER — Newbie Friendly (Windows Git Bash)
# ============================================================

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

ok()   { echo -e "  ${GREEN}[OK]  $1${NC}"; }
fail() { echo -e "  ${RED}[!!]  $1${NC}"; }
info() { echo -e "  ${CYAN}[>>]  $1${NC}"; }
warn() { echo -e "  ${YELLOW}[**]  $1${NC}"; }
step() { echo -e "\n${BOLD}${BLUE}==  $1${NC}"; }
hr()   { echo -e "${DIM}--------------------------------------------------${NC}"; }

pause() {
  echo ""
  read -rp "  Press Enter to return to menu..."
}

ask() {
  local __var=$1
  local __prompt=$2
  echo ""
  read -rp "  >> $__prompt: " __input
  printf -v "$__var" '%s' "$__input"
}

confirm() {
  local answer
  echo ""
  read -rp "  ?? $1 (y/n): " answer
  [[ "$answer" == "y" || "$answer" == "Y" ]]
}

# ── State Detection ──────────────────────────────────────────
has_ssh_key()    { [ -f "$HOME/.ssh/id_ed25519" ] || [ -f "$HOME/.ssh/id_rsa" ]; }
has_git_repo()   { [ -d ".git" ]; }
has_git_remote() { has_git_repo && git remote get-url origin &>/dev/null 2>&1; }

# ── Status Dashboard ─────────────────────────────────────────
show_status() {
  echo ""
  echo -e "${BOLD}  Current Status${NC}"
  hr

  if has_ssh_key; then
    ok "SSH Key exists on this computer"
  else
    fail "SSH Key missing"
  fi

  if has_git_repo; then
    ok "Git repo initialized in this folder"
    if has_git_remote; then
      local remote
      remote=$(git remote get-url origin 2>/dev/null)
      ok "GitHub connected  ->  $remote"
    else
      warn "Git repo found but NOT connected to GitHub"
    fi
  else
    fail "No git repo in this folder yet"
  fi

  hr
}

# ════════════════════════════════════════════════════════════
#   SSH MENU
# ════════════════════════════════════════════════════════════

menu_ssh() {
  while true; do
    clear
    echo -e "\n${BOLD}${CYAN}  SSH KEY MANAGEMENT${NC}"
    show_status
    echo -e "  ${BOLD}Options:${NC}"
    echo ""
    echo -e "  1)  Show my current SSH public key"
    echo -e "  2)  Create a NEW SSH key  (replaces old one)"
    echo -e "  3)  Delete SSH key from this computer"
    echo -e "  4)  Test connection to GitHub"
    echo -e "  0)  Back to main menu"
    echo ""
    hr
    read -rp "  Choose (0-4): " opt

    case $opt in
      1) ssh_show ;;
      2) ssh_create ;;
      3) ssh_delete ;;
      4) ssh_test ;;
      0) return ;;
      *) warn "Invalid — type a number shown above"; sleep 1 ;;
    esac
  done
}

ssh_show() {
  step "Your SSH Public Key"
  echo ""
  local keyfile=""
  [ -f "$HOME/.ssh/id_ed25519.pub" ] && keyfile="$HOME/.ssh/id_ed25519.pub"
  [ -z "$keyfile" ] && [ -f "$HOME/.ssh/id_rsa.pub" ] && keyfile="$HOME/.ssh/id_rsa.pub"

  if [ -z "$keyfile" ]; then
    fail "No SSH key found. Use option 2 to create one."
  else
    echo -e "  ${GREEN}$(cat "$keyfile")${NC}"
    echo ""
    echo -e "  Add this at:  https://github.com/settings/keys"
    echo -e "  Click 'New SSH key', paste, save."
  fi
  pause
}

ssh_create() {
  step "Create New SSH Key"

  if has_ssh_key; then
    warn "An SSH key already exists."
    warn "Creating a new one will REPLACE the old one."
    if ! confirm "Continue and replace the existing key?"; then
      info "Cancelled — key not changed."
      pause
      return
    fi
    rm -f "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_ed25519.pub"
    rm -f "$HOME/.ssh/id_rsa"    "$HOME/.ssh/id_rsa.pub"
    ok "Old key deleted."
  fi

  ask EMAIL "Enter your email address"
  echo ""
  info "Creating SSH key..."
  ssh-keygen -t ed25519 -C "$EMAIL" -f "$HOME/.ssh/id_ed25519" -N ""
  eval "$(ssh-agent -s)" 2>/dev/null
  ssh-add "$HOME/.ssh/id_ed25519" 2>/dev/null
  ok "SSH key created!"
  echo ""
  echo -e "  ${BOLD}Now copy this key and add it to GitHub:${NC}"
  echo -e "  ${GREEN}$(cat "$HOME/.ssh/id_ed25519.pub")${NC}"
  echo ""
  echo -e "  Go to:  https://github.com/settings/keys"
  pause
}

ssh_delete() {
  step "Delete SSH Key"

  if ! has_ssh_key; then
    info "No SSH key found — nothing to delete."
    pause
    return
  fi

  warn "This removes the SSH key from THIS computer only."
  warn "If this key is on GitHub, you should remove it there too."
  if confirm "Delete the SSH key from this computer?"; then
    rm -f "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_ed25519.pub"
    rm -f "$HOME/.ssh/id_rsa"    "$HOME/.ssh/id_rsa.pub"
    ok "SSH key deleted from this computer."
    info "To remove from GitHub: https://github.com/settings/keys"
  else
    info "Cancelled — nothing deleted."
  fi
  pause
}

ssh_test() {
  step "Test GitHub Connection"
  echo ""
  info "Connecting to GitHub..."
  local result
  result=$(ssh -T git@github.com 2>&1 || true)
  echo "  $result"
  echo ""
  if echo "$result" | grep -qi "successfully authenticated"; then
    ok "GitHub connection is working!"
  else
    fail "Connection failed."
    echo ""
    echo -e "  Fix steps:"
    echo -e "  1. Create an SSH key (option 2 in this menu)"
    echo -e "  2. Add the key to GitHub at:  https://github.com/settings/keys"
    echo -e "  3. Try this test again"
  fi
  pause
}

# ════════════════════════════════════════════════════════════
#   GIT / GITHUB MENU
# ════════════════════════════════════════════════════════════

menu_git() {
  while true; do
    clear
    echo -e "\n${BOLD}${CYAN}  GIT & GITHUB${NC}"
    show_status
    echo -e "  ${BOLD}Options:${NC}"
    echo ""
    echo -e "  1)  First push  (brand new repo — sets everything up)"
    echo -e "  2)  Push update  (send latest changes to GitHub)"
    echo -e "  3)  Connect to a DIFFERENT GitHub repo  (change remote URL)"
    echo -e "  4)  Disconnect from GitHub  (unlink, keep files)"
    echo -e "  5)  Wipe git completely + reconnect fresh"
    echo -e "  6)  Force push  (overwrite GitHub with local — careful!)"
    echo -e "  0)  Back to main menu"
    echo ""
    hr
    read -rp "  Choose (0-6): " opt

    case $opt in
      1) git_first_push ;;
      2) git_push_update ;;
      3) git_change_remote ;;
      4) git_disconnect ;;
      5) git_wipe_fresh ;;
      6) git_force_push ;;
      0) return ;;
      *) warn "Invalid — type a number shown above"; sleep 1 ;;
    esac
  done
}

git_first_push() {
  step "First Push — Full Setup"

  if has_git_remote; then
    local existing
    existing=$(git remote get-url origin 2>/dev/null)
    warn "This folder is already connected to:"
    warn "  $existing"
    echo ""
    echo -e "  What do you want to do?"
    echo -e "  1) Push to the SAME repo (just commit and push)"
    echo -e "  2) Switch to a DIFFERENT repo"
    echo -e "  3) Wipe git and start 100% fresh with a new repo"
    echo -e "  0) Cancel"
    echo ""
    read -rp "  Choose: " sub
    case $sub in
      1)
        info "Pushing to existing repo..."
        git add .
        if git diff --cached --quiet; then
          info "No changes to commit."
        else
          ask MSG "Commit message"
          git commit -m "$MSG"
          git push && ok "Pushed!" || fail "Push failed."
        fi
        pause
        return
        ;;
      2) git_change_remote; return ;;
      3) git_wipe_fresh; return ;;
      0) return ;;
      *) warn "Invalid"; sleep 1; return ;;
    esac
  fi

  ask GIT_NAME  "Your name for git commits  (e.g. Ahmed Ali)"
  ask GIT_EMAIL "Your email for git commits"
  ask REPO      "GitHub SSH URL  (e.g. git@github.com:yourname/yourrepo.git)"

  info "Initializing git..."
  git init
  git config user.name  "$GIT_NAME"
  git config user.email "$GIT_EMAIL"

  if [ ! -f ".gitignore" ]; then
    printf "venv/\n.env\n__pycache__/\n*.pyc\n.DS_Store\nnode_modules/\n" > .gitignore
    ok "Created .gitignore"
  fi

  git add .
  if git diff --cached --quiet; then
    warn "No files to commit. Add some files to this folder first."
    pause
    return
  fi

  git commit -m "Initial commit"
  git branch -M main
  git remote add origin "$REPO"

  info "Pushing to GitHub..."
  if git push -u origin main; then
    ok "Done! Code is now on GitHub!"
  else
    fail "Push failed. Common fixes:"
    echo -e "  - SSH key not added to GitHub  ->  use SSH menu option 1"
    echo -e "  - Wrong URL  ->  must start with git@github.com:"
    echo -e "  - Repo does not exist  ->  create it at github.com/new"
  fi
  pause
}

git_push_update() {
  step "Push Your Latest Changes"

  if ! has_git_repo; then
    fail "No git repo here. Run 'First Push' first."
    pause
    return
  fi

  if ! has_git_remote; then
    fail "Not connected to GitHub. Run 'First Push' or 'Connect to Repo'."
    pause
    return
  fi

  local changes
  changes=$(git status --short 2>/dev/null)
  if [ -z "$changes" ]; then
    info "Nothing changed — GitHub is already up to date."
    pause
    return
  fi

  echo ""
  echo -e "  ${BOLD}Files changed:${NC}"
  git status --short | while IFS= read -r line; do
    echo "    $line"
  done

  ask MSG "Describe what you changed  (e.g. 'Fixed login page')"

  git add .

  if git diff --cached --quiet; then
    info "Nothing new to commit."
    pause
    return
  fi

  git commit -m "$MSG"

  info "Pushing to GitHub..."
  if git push; then
    ok "Done! Changes are on GitHub."
  else
    fail "Push failed. Try:"
    echo -e "  - Check internet connection"
    echo -e "  - Run:  git pull origin main  (if someone else pushed)"
    echo -e "  - Check SSH key in SSH menu"
  fi
  pause
}

git_change_remote() {
  step "Connect to a Different GitHub Repo"

  if has_git_remote; then
    local old
    old=$(git remote get-url origin 2>/dev/null)
    warn "Currently connected to: $old"
  fi

  ask REPO "New GitHub SSH URL  (git@github.com:yourname/newrepo.git)"

  if has_git_remote; then
    git remote set-url origin "$REPO"
  else
    git remote add origin "$REPO"
  fi

  ok "Remote updated to: $REPO"
  info "Next push will go to this new repo."
  pause
}

git_disconnect() {
  step "Disconnect from GitHub"

  if ! has_git_remote; then
    info "Not connected to any GitHub repo — nothing to disconnect."
    pause
    return
  fi

  local remote
  remote=$(git remote get-url origin 2>/dev/null)
  warn "Will disconnect from: $remote"
  info "Your files and git history stay safe. Only the link is removed."

  if confirm "Disconnect from GitHub?"; then
    git remote remove origin
    ok "Disconnected. Files are safe."
    info "Use 'First Push' to reconnect."
  else
    info "Cancelled."
  fi
  pause
}

git_wipe_fresh() {
  step "Wipe Git Completely and Start Fresh"
  warn "This DELETES all git history from this folder."
  warn "Your project files stay safe."
  warn "GitHub repo is NOT deleted — only local git data is wiped."

  if ! confirm "Wipe git history from this folder?"; then
    info "Cancelled — nothing changed."
    pause
    return
  fi
  if ! confirm "Really sure? This cannot be undone."; then
    info "Cancelled."
    pause
    return
  fi

  rm -rf .git
  ok "Git history wiped from this folder."
  echo ""

  if confirm "Set up a fresh git repo and push to GitHub now?"; then
    git_first_push
  else
    info "Done. Run 'First Push' when ready."
    pause
  fi
}

git_force_push() {
  step "Force Push"
  warn "Force push OVERWRITES GitHub with your local code."
  warn "Only use this if GitHub has wrong or old code."

  if ! confirm "Force push and overwrite GitHub?"; then
    info "Cancelled."
    pause
    return
  fi

  git add . 2>/dev/null || true
  git commit -m "Force push update" 2>/dev/null || true

  if git push --force; then
    ok "Force push done. GitHub now matches your local code."
  else
    fail "Force push failed. Check your GitHub connection."
  fi
  pause
}

# ════════════════════════════════════════════════════════════
#   SERVER DEPLOY MENU
# ════════════════════════════════════════════════════════════

menu_server() {
  while true; do
    local SAVED_SERVER="" SAVED_PATH=""
    [ -f ".deploy_config" ] && source .deploy_config

    clear
    echo -e "\n${BOLD}${CYAN}  SERVER DEPLOY${NC}"
    hr
    if [ -n "$SAVED_SERVER" ]; then
      ok "Saved server: $SAVED_SERVER"
      ok "Saved path:   $SAVED_PATH"
    else
      warn "No server saved yet"
    fi
    hr
    echo ""
    echo -e "  1)  Add SSH key to server  (do this once first)"
    echo -e "  2)  Deploy  (pull latest code + restart app)"
    echo -e "  3)  Change saved server details"
    echo -e "  0)  Back to main menu"
    echo ""
    hr
    read -rp "  Choose (0-3): " opt

    case $opt in
      1) server_add_key ;;
      2) server_deploy ;;
      3) server_save_details ;;
      0) return ;;
      *) warn "Invalid"; sleep 1 ;;
    esac
  done
}

server_save_details() {
  step "Save Server Details"
  ask SAVED_SERVER "Server address  (e.g. ubuntu@12.34.56.78)"
  ask SAVED_PATH   "Project path on server  (e.g. /home/ubuntu/myapp)"
  printf 'SAVED_SERVER="%s"\nSAVED_PATH="%s"\n' "$SAVED_SERVER" "$SAVED_PATH" > .deploy_config
  ok "Server details saved!"
  pause
}

server_add_key() {
  local SAVED_SERVER="" SAVED_PATH=""
  [ -f ".deploy_config" ] && source .deploy_config

  step "Add SSH Key to Server"
  info "This lets you connect to your server without a password."

  if [ -z "$SAVED_SERVER" ]; then
    ask SAVED_SERVER "Server address  (e.g. ubuntu@12.34.56.78)"
    ask SAVED_PATH   "Project path on server  (e.g. /home/ubuntu/myapp)"
    printf 'SAVED_SERVER="%s"\nSAVED_PATH="%s"\n' "$SAVED_SERVER" "$SAVED_PATH" > .deploy_config
  fi

  info "You'll be asked for your server password once. After this, never again."
  echo ""
  if ssh-copy-id "$SAVED_SERVER"; then
    ok "SSH key added to server. Password-free from now on!"
  else
    fail "Failed. Make sure the server address is correct."
  fi
  pause
}

server_deploy() {
  local SAVED_SERVER="" SAVED_PATH=""
  [ -f ".deploy_config" ] && source .deploy_config

  step "Deploy to Server"

  if [ -z "$SAVED_SERVER" ] || [ -z "$SAVED_PATH" ]; then
    warn "No server saved. Let's set it up first."
    server_save_details
    source .deploy_config
  fi

  info "Connecting to $SAVED_SERVER ..."
  info "Pulling latest code and restarting app..."
  echo ""

  if ssh "$SAVED_SERVER" "
    set -e
    cd \"$SAVED_PATH\" || { echo 'Folder not found: $SAVED_PATH'; exit 1; }
    echo '-> Pulling latest code...'
    git pull origin main
    echo '-> Restarting app...'
    pkill -f gunicorn || true
    sleep 1
    nohup gunicorn main:app --bind 0.0.0.0:8000 --workers 2 > app.log 2>&1 &
    echo '-> App restarted!'
  "; then
    ok "Deployment complete! Server is running latest code."
  else
    fail "Deployment failed. Try:"
    echo -e "  - Add SSH key to server first  (option 1 in this menu)"
    echo -e "  - Check the folder path is correct"
    echo -e "  - Make sure gunicorn is installed:  pip install gunicorn"
  fi
  pause
}

# ════════════════════════════════════════════════════════════
#   MAIN MENU
# ════════════════════════════════════════════════════════════

while true; do
  clear
  echo ""
  echo -e "${BOLD}${CYAN}  +==========================================+${NC}"
  echo -e "${BOLD}${CYAN}  |       DEPLOY MANAGER  (Git + Server)    |${NC}"
  echo -e "${BOLD}${CYAN}  +==========================================+${NC}"

  show_status

  echo -e "  ${BOLD}Main Menu:${NC}"
  echo ""
  echo -e "  ${GREEN}1)${NC}  SSH Keys      -- create, delete, view, test"
  echo -e "  ${GREEN}2)${NC}  Git & GitHub  -- first push, update, switch repo, wipe"
  echo -e "  ${GREEN}3)${NC}  Server Deploy -- deploy your app to a live server"
  echo -e "  ${DIM}0)  Exit${NC}"
  echo ""
  hr
  read -rp "  Choose (0-3): " MAIN_OPT

  case $MAIN_OPT in
    1) menu_ssh ;;
    2) menu_git ;;
    3) menu_server ;;
    0) echo -e "\n  Bye! Happy coding!\n"; exit 0 ;;
    *) warn "Type 1, 2, 3, or 0"; sleep 1 ;;
  esac
done
