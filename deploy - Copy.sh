#!/bin/bash

set -e

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

pause() {
  read -p "Press Enter to continue..."
}

# ---------------- SSH ---------------- #

check_ssh() {
  echo -e "${YELLOW}Checking SSH keys...${NC}"
  ls -al ~/.ssh || echo "No SSH directory found"
  pause
}

create_ssh() {
  read -p "Enter your email: " email

  ssh-keygen -t ed25519 -C "$email"

  eval "$(ssh-agent -s)"
  ssh-add ~/.ssh/id_ed25519

  echo -e "${GREEN}Public key:${NC}"
  cat ~/.ssh/id_ed25519.pub

  echo "👉 Add this key to GitHub"
  pause
}

test_github_ssh() {
  echo "Testing GitHub SSH connection..."
  ssh -T git@github.com || true
  pause
}

# ---------------- GIT ---------------- #

reset_git() {
  if [ -d ".git" ]; then
    read -p "Delete existing git repo? (y/n): " confirm
    if [[ $confirm == "y" ]]; then
      rm -rf .git
      echo -e "${GREEN}Git repo removed${NC}"
    fi
  else
    echo "No git repo found"
  fi
  pause
}

# -------- INITIAL PUSH -------- #

initial_push() {
  read -p "Enter your name: " name
  read -p "Enter your email: " email
  read -p "Enter GitHub SSH repo (git@github.com:user/repo.git): " repo

  if [ -d ".git" ]; then
    read -p "Existing repo found. Remove it? (y/n): " confirm
    [[ $confirm == "y" ]] && rm -rf .git
  fi

  echo "Initializing repo..."
  git init
  git config user.name "$name"
  git config user.email "$email"

  if [ ! -f ".gitignore" ]; then
    echo -e "venv/\n.env\n__pycache__/\n*.pyc" > .gitignore
  fi

  git add .
  git commit -m "Initial commit"
  git branch -M main

  git remote add origin "$repo"

  echo "Pushing initial code..."
  if git push -u origin main; then
    echo -e "${GREEN}Initial push successful${NC}"
  else
    echo -e "${RED}Initial push failed${NC}"
  fi

  pause
}

# -------- UPDATE PUSH -------- #

update_push() {
  if [ ! -d ".git" ]; then
    echo -e "${RED}Not a git repository. Run Initial Push first.${NC}"
    pause
    return
  fi

  read -p "Commit message: " msg

  git add .

  if git diff --cached --quiet; then
    echo "No changes to commit"
    pause
    return
  fi

  git commit -m "$msg"

  echo "Pushing updates..."
  if git push; then
    echo -e "${GREEN}Update push successful${NC}"
  else
    echo -e "${RED}Push failed${NC}"
  fi

  pause
}

# ---------------- SERVER ---------------- #

add_key_to_server() {
  read -p "Enter server user@host: " server

  ssh-copy-id "$server"

  echo -e "${GREEN}Key added to server${NC}"
  pause
}

deploy_to_server() {
  read -p "Server user@host: " server
  read -p "Project path on server: " path

  ssh "$server" << EOF
cd $path || exit

echo "Pulling latest code..."
git pull origin main

echo "Restarting app..."
pkill -f gunicorn || true

nohup gunicorn main:app --bind 0.0.0.0:8000 > app.log 2>&1 &
EOF

  echo -e "${GREEN}Deployment complete${NC}"
  pause
}

# ---------------- MENU ---------------- #

while true; do
  clear
  echo "=========== Deploy Manager ==========="
  echo "1. Check SSH Keys"
  echo "2. Create SSH Key"
  echo "3. Test GitHub SSH"
  echo "4. Reset Git"
  echo "5. Initial Push (First Time)"
  echo "6. Update Push (Normal)"
  echo "7. Add SSH Key to Server"
  echo "8. Deploy to Server"
  echo "0. Exit"
  echo "======================================"

  read -p "Choose option: " opt

  case $opt in
    1) check_ssh ;;
    2) create_ssh ;;
    3) test_github_ssh ;;
    4) reset_git ;;
    5) initial_push ;;
    6) update_push ;;
    7) add_key_to_server ;;
    8) deploy_to_server ;;
    0) echo "Bye 👋"; exit 0 ;;
    *) echo "Invalid option"; sleep 1 ;;
  esac
done