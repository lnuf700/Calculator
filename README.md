@'
# Containerizing a Java Swing GUI App & Pushing to GitHub

**Complete Reference:** Java Desktop GUI, Linux Display Dependencies, Dockerfile, Entrypoint Orchestration, Troubleshooting, and Git SSH Workflow

---

## 1. Project Architecture & Folder Structure
This project demonstrates how to take a standard desktop Java Swing Graphical User Interface (GUI) application, package it into an isolated Linux Docker container with a virtual display stack so it can be viewed in any web browser (or behind an Nginx reverse proxy), and version-control the entire setup in a GitHub repository.

### Final Project Directory Layout
```text
D:\DevOps\DockerPractice\javaprojects\calculator\
├── Calculator.java      # Java Swing GUI application source code
├── Dockerfile           # Blueprint for building the Ubuntu 24.04 + Java 21 + noVNC image
├── entrypoint.sh        # Startup orchestrator script (must use Linux LF line endings)
├── .gitattributes       # Enforces LF line endings on .sh files across Windows/Linux
└── README.md            # Project documentation
```

---

## 2. Java Swing GUI Application (`Calculator.java`)
Before containerizing any software, a DevOps engineer validates that the application compiles and executes cleanly in a local runtime environment.

### Core Java Libraries & Functions Used

| Library / Class | Purpose & Function |
| :--- | :--- |
| `javax.swing.*` | Provides lightweight, cross-platform GUI components including `JFrame` (main window), `JPanel` (container), `JButton` (clickable buttons), and `JTextField` (display screen). |
| `java.awt.*` | Abstract Window Toolkit: handles layout managers (`BorderLayout`, `GridLayout`), fonts, colors, and communication with the OS windowing system. |
| `java.awt.event.ActionListener` | Event-handling interface that listens for button clicks (`actionPerformed`) and triggers arithmetic operations (`+`, `-`, `*`, `/`, `C`, `=`). |
| `SwingUtilities.invokeLater()` | Ensures the GUI is created and updated safely on Java's Event Dispatch Thread (EDT) to prevent UI freezing or race conditions. |

### Local Validation Commands (Windows PowerShell)
```powershell
# 1. Verify OpenJDK 21 runtime and compiler are installed
java --version
javac --version

# 2. Compile Java source code (.java) into JVM bytecode (.class)
javac Calculator.java

# 3. Launch the native desktop GUI window
java Calculator
```

---

## 3. Linux Display Dependencies (Why They Are Needed)
Standard Docker containers run in headless mode—they have no physical monitor, graphics card, or desktop environment. Running a Java Swing app in a bare container crashes with `java.awt.HeadlessException: No X11 DISPLAY variable was set`. To solve this, we install a virtual display and browser streaming stack:

| Package / Tool | Layer | Purpose & Function Inside the Container |
| :--- | :--- | :--- |
| `ubuntu:24.04` | Base OS | Ubuntu 24.04 LTS base image; includes OpenJDK 21 directly in its official APT package repositories. |
| `openjdk-21-jdk` | Java Runtime | Java Development Kit 21; provides `javac` to compile `Calculator.java` and `java` (JVM) to run the application. |
| `xvfb` | Virtual Screen | X Virtual Framebuffer; creates a virtual monitor (`:0`) in container memory so Java Swing can draw graphics without physical hardware. |
| `fluxbox` | Window Manager | Lightweight X11 window manager; draws window borders, title bars, focus controls, and minimize/close buttons around the calculator. |
| `x11vnc` | VNC Server | Captures the graphical output from virtual display `:0` and exposes it over the VNC remote desktop protocol (port `5900`). |
| `novnc` & `websockify` | Web Bridge | Translates the VNC stream into WebSockets/HTTP on port `8080` so the desktop GUI can be viewed and clicked inside a standard web browser (or proxied via Nginx). |
| `rm -rf /var/lib/apt/lists/*` | Image Cleanup | Deletes downloaded APT package index caches in the same `RUN` layer to keep the final Docker image size small. |

---

## 4. Dockerfile & Entrypoint Orchestration

### A. Startup Script: `entrypoint.sh`
A Docker container normally runs only one foreground process and stops as soon as that process exits. Using an `entrypoint.sh` script lets us initialize four background display services in sequence before launching the Java GUI in the foreground.

```bash
#!/bin/bash
set -e

# 1. Start virtual monitor (:0) at 1024x768 resolution in the background (&)
Xvfb :0 -screen 0 1024x768x16 &
sleep 1

# 2. Start window manager in the background
fluxbox &

# 3. Start VNC server attached to display :0 without password
x11vnc -display :0 -nopw -listen localhost -xkb -forever &

# 4. Start noVNC web bridge on port 8080 forwarding to VNC port 5900
websockify --web=/usr/share/novnc/ 8080 localhost:5900 &

# 5. Launch Java app in foreground as PID 1 (keeps container alive)
exec java Calculator
```

| Command / Syntax | Purpose & Function |
| :--- | :--- |
| `#!/bin/bash` | Shebang line telling Linux to execute the script using the Bash shell. |
| `set -e` | Fail-fast safety flag: exits immediately if any startup command fails instead of continuing in a broken state. |
| `&` (Ampersand) | Runs `Xvfb`, `fluxbox`, `x11vnc`, and `websockify` in the background so the script can proceed to the next line. |
| `sleep 1` | Pauses 1 second to ensure virtual screen `:0` is fully initialized before `fluxbox` and `x11vnc` connect to it. |
| `exec java Calculator` | Replaces the shell process with the JVM in the foreground (PID 1), ensuring clean container lifecycle and `docker stop` handling. |

### B. Complete `Dockerfile`
```dockerfile
# Base Operating System (Ubuntu 24.04 LTS includes OpenJDK 21)
FROM ubuntu:24.04

# Metadata labels
LABEL maintainer="devops-student"
LABEL description="Java 21 Swing GUI Calculator accessible via noVNC web browser"

# Environment variables: disable interactive prompts & set virtual screen
ENV DEBIAN_FRONTEND=noninteractive \
    DISPLAY=:0

# Install OpenJDK 21, virtual X11 display, window manager, and noVNC web stack
RUN apt-get update && apt-get install -y --no-install-recommends \
    openjdk-21-jdk \
    xvfb \
    fluxbox \
    x11vnc \
    novnc \
    websockify \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Create and switch to /app directory inside container
WORKDIR /app

# Copy Java source file and compile into bytecode during image build
COPY Calculator.java .
RUN javac Calculator.java

# Copy startup orchestrator script and grant execute permissions
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Document web VNC port
EXPOSE 8080

# Execute startup script when container launches
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
```

| Dockerfile Instruction | Purpose & Function |
| :--- | :--- |
| `FROM ubuntu:24.04` | Defines the base Linux image layer. |
| `ENV DEBIAN_FRONTEND=noninteractive` | Prevents `apt-get` from pausing for timezone or keyboard prompts during automated builds. |
| `ENV DISPLAY=:0` | Directs Java Swing/AWT to render its window onto virtual X11 display `:0`. |
| `RUN apt-get update && ...` | Updates package lists, installs Java and GUI tools without bloated recommended packages, and cleans caches. |
| `WORKDIR /app` | Sets `/app` as the active working directory for subsequent `COPY`, `RUN`, and `ENTRYPOINT` instructions. |
| `COPY` & `RUN javac` | Copies `Calculator.java` from your host into the image and compiles it once at build time. |
| `RUN chmod +x ...` | Grants Linux execute permissions (`+x`) to `entrypoint.sh` so the container can run it. |
| `EXPOSE 8080` | Documents that the container listens on TCP port `8080` for noVNC HTTP traffic. |
| `ENTRYPOINT [...]` | Configures `entrypoint.sh` as the mandatory startup executable whenever a container starts. |

### C. Docker Build, Run & Verification Commands
```powershell
# 1. Build the Docker image (use --no-cache if rebuilding after network/DNS fixes)
docker build -t java-calculator:v1 .

# 2. Run container in detached background mode (-d) mapping host port 8080
docker run -d -p 8080:8080 --name calculator-app java-calculator:v1

# 3. Verify container status and inspect startup logs
docker ps
docker logs calculator-app

# 4. Access GUI in Browser:
# Open http://localhost:8080/vnc.html and click 'Connect'
```

---

## 5. Real-World Troubleshooting Lessons Learned

| Issue Encountered | Root Cause | Resolution Applied |
| :--- | :--- | :--- |
| `registry-1.docker.io: no such host` | Docker Desktop's internal DNS resolver failed to resolve Docker Hub on Windows. | Added `"dns": ["8.8.8.8", "8.8.4.4"]` in Docker Desktop Settings > Docker Engine and restarted Docker. |
| `entrypoint.sh: no such file or directory` | Windows saves files with CRLF (`\r\n`) line endings, which corrupts Linux `#!/bin/bash` shebang lines. | Switched VS Code line endings to LF and created `.gitattributes` containing `'*.sh text eol=lf'`. |
| Container exited immediately | A background/foreground startup error caused `entrypoint.sh` to exit early. | Checked logs via `'docker logs <name>'` and ensured `'exec java Calculator'` ran in the foreground. |
| `failed to load library 'libcurl-4.dll'` | Windows Application Control policy blocked Git's OpenSSL HTTPS helper library. | Configured Git to use Windows' built-in OpenSSH client (`C:/Windows/System32/OpenSSH/ssh.exe`) and pushed via SSH. |

---

## 6. Version Control & GitHub Push Workflow (PowerShell)

### Step 1: Configure Git Identity & Line-Ending Protection
```powershell
# 1. Set global Git author name and email
git config --global user.name "Your Name"
git config --global user.email "your-email@example.com"

# 2. Navigate into the project directory
Use code with caution.
cd D:\DevOps\DockerPractice\javaprojects\calculator

3. Enforce LF line endings on shell scripts so Docker builds never break on Linux

"*.sh text eol=lf" | Out-File -Encoding ascii .gitattributes

4. Initialize Git repository, stage files, and create initial commit

git init
git add .
git commit -m "Initial commit: Java GUI Calculator with Docker"
git branch -M main
```

Step 2: Configure SSH Authentication (Bypassing HTTPS Policy Blocks)

```powershell

1. Point Git to Windows' trusted native OpenSSH executable

git config --global core.sshCommand "C:/Windows/System32/OpenSSH/ssh.exe"

2. Generate an Ed25519 SSH key pair (press Enter 3 times to accept defaults)

ssh-keygen -t ed25519 -C "github-ssh"

3. Copy the public SSH key to the Windows clipboard

Get-Content "$env:USERPROFILE.ssh\id_ed25519.pub" | Set-Clipboard

4. In GitHub: Go to Settings > SSH and GPG keys > New SSH key, paste key, and save.

```

Step 3: Create Remote Repository & Push Code

On GitHub (https://github.com), create a new repository named Calculator with Add README toggled OFF (keeping it empty avoids merge conflicts with your existing local commit), then push via SSH:
```powershell

1. Link local repository to GitHub via SSH URL

git remote add origin git@github.com:Inuf700/Calculator.git

(Or use 'git remote set-url origin git@github.com:Inuf700/Calculator.git' if origin already exists)


2. Push local 'main' branch to GitHub and set upstream tracking

git push -u origin main
```

Step 4: Ongoing Git Commands for Future Updates & Cloning


Git Command	Purpose & Function
git status	Shows modified, staged, or untracked files in your working directory.
git add .	Stages all new and modified files for the next commit snapshot.
git commit -m "message"	Records a permanent version snapshot in your local Git history.
git push	Uploads committed local changes to your remote GitHub repository.
git clone git@github.com:Inuf700/Calculator.git	Downloads a complete copy of the repository onto any new computer or CI/CD server.
'@	Out-File -Encoding utf8 README.md


### Step 3: Stage, commit, and push to GitHub
Run these three commands to upload `README.md` to your repository:
```powershell
git add README.md
git commit -m "Add complete DevOps project documentation to README.md"
git push
(Note: If you haven't pushed this local repo to GitHub yet, use git push -u origin main instead of git push.)
If you run into any errors during the git push, paste the terminal output here and I will help you resolve it!
