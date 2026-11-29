# Use Ubuntu 24.04 LTS (includes OpenJDK 21 in default repositories)
FROM ubuntu:24.04

# Metadata label
LABEL maintainer="Faisal-DevOps-Student"
LABEL description="Java 21 Swing GUI Calculator accessible via noVNC web browser"

# Prevent interactive timezone/keyboard prompts during package installation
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

# Create working directory
WORKDIR /app

# Copy source code and compile
COPY Calculator.java .
RUN javac Calculator.java

# Copy startup script and make it executable
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Expose noVNC web port (for browser or Nginx reverse proxy)
EXPOSE 8080

# Run the startup script
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
