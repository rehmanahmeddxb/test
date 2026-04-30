import os
import subprocess
import tkinter as tk
from tkinter import ttk, filedialog, messagebox, simpledialog
from tkinter.scrolledtext import ScrolledText

APP_TITLE = "DEPLOY MANAGER — Universal Git Push Tool"
PROJECTS_FILE = os.path.expanduser("~/.deploy_projects")
SSH_DIR = os.path.expanduser("~/.ssh")


class DeployManagerGUI:
    def __init__(self, root):
        self.root = root
        self.root.title(APP_TITLE)
        self.root.geometry("1100x700")
        self.root.configure(bg="#111111")

        self.style = ttk.Style()
        self.style.theme_use("clam")

        self.configure_styles()
        self.build_ui()
        self.refresh_status()

    # ======================================================
    # UI
    # ======================================================

    def configure_styles(self):
        self.style.configure("Main.TFrame", background="#111111")
        self.style.configure("Card.TFrame", background="#1b1b1b")
        self.style.configure("Title.TLabel", background="#111111", foreground="#00d9ff", font=("Consolas", 22, "bold"))
        self.style.configure("Sub.TLabel", background="#111111", foreground="#aaaaaa", font=("Consolas", 10))
        self.style.configure("CardTitle.TLabel", background="#1b1b1b", foreground="#00d9ff", font=("Consolas", 14, "bold"))
        self.style.configure("Info.TLabel", background="#1b1b1b", foreground="#ffffff", font=("Consolas", 10))
        self.style.configure("Action.TButton", font=("Consolas", 10, "bold"), padding=10)

    def build_ui(self):
        main = ttk.Frame(self.root, style="Main.TFrame", padding=20)
        main.pack(fill="both", expand=True)

        title = ttk.Label(main, text="DEPLOY MANAGER", style="Title.TLabel")
        title.pack(anchor="center")

        subtitle = ttk.Label(main, text="Universal Git Push — Any Server", style="Sub.TLabel")
        subtitle.pack(anchor="center", pady=(0, 20))

        top_frame = ttk.Frame(main, style="Main.TFrame")
        top_frame.pack(fill="x")

        self.status_label = ttk.Label(top_frame, text="", style="Info.TLabel")
        self.status_label.pack(anchor="w")

        content = ttk.Frame(main, style="Main.TFrame")
        content.pack(fill="both", expand=True, pady=20)

        left = ttk.Frame(content, style="Card.TFrame", padding=20)
        left.pack(side="left", fill="y", padx=(0, 10))

        right = ttk.Frame(content, style="Card.TFrame", padding=20)
        right.pack(side="right", fill="both", expand=True)

        ttk.Label(left, text="CONTROL PANEL", style="CardTitle.TLabel").pack(anchor="w", pady=(0, 20))

        ttk.Button(left, text="SSH Keys", style="Action.TButton", command=self.manage_ssh).pack(fill="x", pady=5)
        ttk.Button(left, text="New Project", style="Action.TButton", command=self.new_project).pack(fill="x", pady=5)
        ttk.Button(left, text="Saved Repos", style="Action.TButton", command=self.saved_repos).pack(fill="x", pady=5)
        ttk.Button(left, text="Refresh Status", style="Action.TButton", command=self.refresh_status).pack(fill="x", pady=5)
        ttk.Button(left, text="Exit", style="Action.TButton", command=self.root.destroy).pack(fill="x", pady=5)

        ttk.Label(right, text="SYSTEM LOG", style="CardTitle.TLabel").pack(anchor="w")

        self.logbox = ScrolledText(right, bg="#0f0f0f", fg="#00ff90", insertbackground="white", font=("Consolas", 10))
        self.logbox.pack(fill="both", expand=True, pady=(15, 0))

        self.log("Deploy Manager GUI started")

    # ======================================================
    # HELPERS
    # ======================================================

    def log(self, text):
        self.logbox.insert("end", f"[INFO] {text}\n")
        self.logbox.see("end")

    def run_cmd(self, cmd, cwd=None, env=None):
        try:
            if cwd and not os.path.isdir(cwd):
                msg = f'[WinError 267] The directory name is invalid: "{cwd}"'
                self.log(msg)
                return 1, msg

            result = subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True, env=env)
            output = result.stdout + result.stderr
            self.log(output.strip())
            return result.returncode, output
        except Exception as e:
            self.log(str(e))
            return 1, str(e)

    def build_push_env(self, keyfile):
        env = os.environ.copy()
        env["GIT_SSH_COMMAND"] = f'ssh -i "{keyfile}" -o StrictHostKeyChecking=no'
        return env

    def sanitize_commit_message(self, text):
        # Keep shell command safe and valid for git commit -m "..."
        return text.replace('"', "'").strip()

    def list_ssh_keys(self):
        keys = []
        if os.path.isdir(SSH_DIR):
            for f in os.listdir(SSH_DIR):
                if f.endswith(".pub"):
                    keys.append(f[:-4])
        return keys

    def refresh_status(self):
        key_count = len(self.list_ssh_keys())
        project_count = 0

        if os.path.isfile(PROJECTS_FILE):
            with open(PROJECTS_FILE, "r", encoding="utf-8") as f:
                project_count = len([x for x in f.readlines() if x.strip()])

        self.status_label.config(text=f"SSH Keys: {key_count}   |   Saved Projects: {project_count}")
        self.log("Status refreshed")

    # ======================================================
    # SSH MANAGEMENT
    # ======================================================

    def manage_ssh(self):
        win = tk.Toplevel(self.root)
        win.title("SSH Key Management")
        win.geometry("700x500")
        win.configure(bg="#1b1b1b")

        frame = tk.Frame(win, bg="#1b1b1b")
        frame.pack(fill="both", expand=True, padx=20, pady=20)

        title = tk.Label(frame, text="SSH KEY MANAGEMENT", bg="#1b1b1b", fg="#00d9ff", font=("Consolas", 18, "bold"))
        title.pack(anchor="w")

        listbox = tk.Listbox(frame, bg="#0f0f0f", fg="#00ff90", font=("Consolas", 11))
        listbox.pack(fill="both", expand=True, pady=20)

        def load_keys():
            listbox.delete(0, "end")
            for key in self.list_ssh_keys():
                listbox.insert("end", key)

        load_keys()

        btn_frame = tk.Frame(frame, bg="#1b1b1b")
        btn_frame.pack(fill="x")

        def create_key():
            email = simpledialog.askstring("Email", "Enter email for SSH key")
            keyname = simpledialog.askstring("Key Name", "Enter key name", initialvalue="id_ed25519")

            if not email or not keyname:
                return

            keypath = os.path.join(SSH_DIR, keyname)

            cmd = f'ssh-keygen -t ed25519 -C "{email}" -f "{keypath}" -N ""'
            code, out = self.run_cmd(cmd)

            if code == 0:
                self.log(f"SSH key created: {keypath}")
                load_keys()
                self.refresh_status()
                messagebox.showinfo("Success", f"SSH key created:\n{keypath}")
            else:
                messagebox.showerror("Error", out)

        def show_key():
            selected = listbox.curselection()
            if not selected:
                return

            keyname = listbox.get(selected[0])
            pub = os.path.join(SSH_DIR, keyname + ".pub")

            if os.path.isfile(pub):
                with open(pub, "r", encoding="utf-8") as f:
                    data = f.read()

                top = tk.Toplevel(win)
                top.title("Public Key")
                top.geometry("700x300")

                txt = ScrolledText(top)
                txt.pack(fill="both", expand=True)
                txt.insert("1.0", data)

        def delete_key():
            selected = listbox.curselection()
            if not selected:
                return

            keyname = listbox.get(selected[0])
            keypath = os.path.join(SSH_DIR, keyname)

            if messagebox.askyesno("Delete", f"Delete SSH key {keyname}?"):
                try:
                    os.remove(keypath)
                    os.remove(keypath + ".pub")
                    self.log(f"Deleted key: {keyname}")
                    load_keys()
                    self.refresh_status()
                except Exception as e:
                    messagebox.showerror("Error", str(e))

        def test_connection():
            server = simpledialog.askstring("Server", "Enter server (git@github.com)")
            if not server:
                return

            cmd = f'ssh -T -o StrictHostKeyChecking=no {server}'
            code, out = self.run_cmd(cmd)

            messagebox.showinfo("SSH Test Result", out)

        tk.Button(btn_frame, text="Create Key", command=create_key, bg="#00d9ff", fg="black").pack(side="left", padx=5)
        tk.Button(btn_frame, text="Show Public Key", command=show_key, bg="#00ff90", fg="black").pack(side="left", padx=5)
        tk.Button(btn_frame, text="Delete Key", command=delete_key, bg="#ff5555", fg="white").pack(side="left", padx=5)
        tk.Button(btn_frame, text="Test Connection", command=test_connection, bg="#ffaa00", fg="black").pack(side="left", padx=5)

    # ======================================================
    # NEW PROJECT
    # ======================================================

    def new_project(self):
        folder = filedialog.askdirectory(title="Select Project Folder", mustexist=True)
        if not folder:
            return

        folder = os.path.abspath(folder)
        if not os.path.isdir(folder):
            messagebox.showerror("Invalid Folder", f"Selected path is not a folder:\n{folder}")
            return

        repo = simpledialog.askstring("Repository", "Enter SSH Repository URL")
        if not repo:
            return

        email = simpledialog.askstring("Email", "Enter Git Email")
        if not email:
            return

        project_name = simpledialog.askstring("Project Name", "Enter project name")
        if not project_name:
            return

        keys = self.list_ssh_keys()

        if not keys:
            messagebox.showerror("No SSH Keys", "Create an SSH key first")
            return

        key = keys[0]
        keyfile = os.path.join(SSH_DIR, key)

        self.log(f"Using SSH key: {key}")

        if not os.path.isdir(os.path.join(folder, ".git")):
            self.run_cmd("git init", cwd=folder)

        self.run_cmd(f'git config user.email "{email}"', cwd=folder)
        self.run_cmd(f'git config user.name "{project_name}"', cwd=folder)

        gitignore = os.path.join(folder, ".gitignore")
        if not os.path.isfile(gitignore):
            with open(gitignore, "w", encoding="utf-8") as f:
                f.write("venv/\n.env\n__pycache__/\nnode_modules/\n")

        code, _ = self.run_cmd("git remote get-url origin", cwd=folder)

        if code != 0:
            self.run_cmd(f'git remote add origin "{repo}"', cwd=folder)

        self.run_cmd("git add .", cwd=folder)
        self.run_cmd('git commit -m "Initial commit"', cwd=folder)
        self.run_cmd("git branch -M main", cwd=folder)

        push_env = self.build_push_env(keyfile)
        code, out = self.run_cmd("git push -u origin main", cwd=folder, env=push_env)

        if code == 0:
            self.save_project(project_name, folder, repo, email, keyfile)
            messagebox.showinfo("Success", "Project pushed successfully")
            self.refresh_status()
        else:
            messagebox.showerror("Push Failed", out)

    # ======================================================
    # SAVE PROJECT
    # ======================================================

    def save_project(self, name, folder, repo, email, keyfile):
        existing = []

        if os.path.isfile(PROJECTS_FILE):
            with open(PROJECTS_FILE, "r", encoding="utf-8") as f:
                existing = f.readlines()

        filtered = [x for x in existing if not x.startswith(name + "|")]
        filtered.append(f"{name}|{folder}|{repo}|{email}|{keyfile}\n")

        with open(PROJECTS_FILE, "w", encoding="utf-8") as f:
            f.writelines(filtered)

        self.log(f"Saved project: {name}")

    # ======================================================
    # SAVED REPOS
    # ======================================================

    def saved_repos(self):
        win = tk.Toplevel(self.root)
        win.title("Saved Repositories")
        win.geometry("900x500")

        tree = ttk.Treeview(win, columns=("name", "folder", "repo"), show="headings")
        tree.heading("name", text="Project")
        tree.heading("folder", text="Folder")
        tree.heading("repo", text="Repository")

        tree.pack(fill="both", expand=True)

        projects = []

        if os.path.isfile(PROJECTS_FILE):
            with open(PROJECTS_FILE, "r", encoding="utf-8") as f:
                for line in f:
                    if line.strip():
                        projects.append(line.strip().split("|"))

        for p in projects:
            tree.insert("", "end", values=(p[0], p[1], p[2]))

        def push_selected():
            selected = tree.selection()
            if not selected:
                return

            values = tree.item(selected[0])["values"]
            pname = values[0]

            project = None
            for p in projects:
                if p[0] == pname:
                    project = p
                    break

            if not project:
                return

            commit_msg = simpledialog.askstring("Commit Message", "What changed?")
            if not commit_msg:
                return

            folder = project[1]
            repo = project[2]
            email = project[3]
            keyfile = project[4]

            if not os.path.isdir(folder):
                messagebox.showerror("Push Failed", f'Saved folder not found:\n{folder}')
                self.log(f'Cannot push "{pname}" because folder is missing: {folder}')
                return

            if not os.path.isfile(keyfile):
                messagebox.showerror("Push Failed", f'SSH key file not found:\n{keyfile}')
                self.log(f'Cannot push "{pname}" because SSH key is missing: {keyfile}')
                return

            self.run_cmd("git add .", cwd=folder)
            commit_msg = self.sanitize_commit_message(commit_msg)
            commit_code, commit_out = self.run_cmd(f'git commit -m "{commit_msg}"', cwd=folder)
            if commit_code != 0 and "nothing to commit" not in commit_out.lower():
                messagebox.showerror("Commit Failed", commit_out)
                return

            push_env = self.build_push_env(keyfile)
            code, out = self.run_cmd("git push", cwd=folder, env=push_env)

            if code == 0:
                messagebox.showinfo("Success", f"{pname} pushed successfully")
            else:
                messagebox.showerror("Push Failed", out)

        def edit_project_path():
            selected = tree.selection()
            if not selected:
                return

            values = tree.item(selected[0])["values"]
            pname = values[0]

            project = None
            for p in projects:
                if p[0] == pname:
                    project = p
                    break

            if not project:
                return

            new_folder = filedialog.askdirectory(
                title=f"Select folder for {pname}",
                mustexist=True,
                initialdir=project[1] if os.path.isdir(project[1]) else os.path.expanduser("~"),
            )
            if not new_folder:
                return

            new_folder = os.path.abspath(new_folder)
            project[1] = new_folder

            self.save_project(project[0], project[1], project[2], project[3], project[4])
            tree.item(selected[0], values=(project[0], project[1], project[2]))
            self.log(f'Updated folder for "{pname}" to: {new_folder}')
            messagebox.showinfo("Updated", f'Project folder updated for "{pname}"')

        def delete_project():
            selected = tree.selection()
            if not selected:
                return

            values = tree.item(selected[0])["values"]
            pname = values[0]

            if not messagebox.askyesno("Delete", f"Remove {pname} from saved list?"):
                return

            new_lines = []

            with open(PROJECTS_FILE, "r", encoding="utf-8") as f:
                for line in f:
                    if not line.startswith(pname + "|"):
                        new_lines.append(line)

            with open(PROJECTS_FILE, "w", encoding="utf-8") as f:
                f.writelines(new_lines)

            tree.delete(selected[0])
            self.log(f"Removed saved project: {pname}")
            self.refresh_status()

        bottom = tk.Frame(win)
        bottom.pack(fill="x", pady=10)

        tk.Button(bottom, text="Push Selected", command=push_selected, bg="#00ff90", fg="black").pack(side="left", padx=10)
        tk.Button(bottom, text="Edit Project Path", command=edit_project_path, bg="#00d9ff", fg="black").pack(side="left", padx=10)
        tk.Button(bottom, text="Delete Saved Project", command=delete_project, bg="#ff5555", fg="white").pack(side="left", padx=10)


if __name__ == "__main__":
    root = tk.Tk()
    app = DeployManagerGUI(root)
    root.mainloop()
