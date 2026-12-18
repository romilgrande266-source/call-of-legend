# Call of Legend online server: headless Godot 4.8 behind a small Node front door.
# Online play uses WebSocket, because Render accepts only HTTPS and WebSocket traffic. UDP is not possible there.
#
# Build from the project root (the folder that contains project.godot):
#   docker build -f render/Dockerfile -t callofl-online .
#
# Render: the blueprint in render.yaml builds this file. The front door listens on Render's PORT and passes
# WebSocket connections to Godot on 127.0.0.1:24580 (GAME_INTERNAL_PORT).
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.8
ARG GODOT_RELEASE=stable

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates unzip wget nodejs \
 && rm -rf /var/lib/apt/lists/*

# Same Godot version as the game clients. Clients and server must match.
RUN wget -q "https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-${GODOT_RELEASE}/Godot_v${GODOT_VERSION}-${GODOT_RELEASE}_linux.x86_64.zip" -O /tmp/godot.zip \
 && unzip -q /tmp/godot.zip -d /tmp/godot \
 && mv "/tmp/godot/Godot_v${GODOT_VERSION}-${GODOT_RELEASE}_linux.x86_64" /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm -rf /tmp/godot /tmp/godot.zip

WORKDIR /app
COPY . /app
RUN godot --headless --path /app --import || true

ENV PORT=10000 \
    GAME_INTERNAL_PORT=24580

EXPOSE 10000

CMD ["node", "/app/render/http_front.js"]
