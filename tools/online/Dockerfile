# Call of Legend leaderboard service for Render. Python 3 only, no extra packages.
# Build context is this folder (tools/online), set in render.yaml.
FROM python:3.12-slim

WORKDIR /app
COPY leaderboard_server.py ./

# Render sets PORT. The stats file lives in the container, so it is lost when the service restarts.
ENV LEADERBOARD_HOST=0.0.0.0 \
    LEADERBOARD_FILE=/app/leaderboard.json

CMD ["sh", "-c", "LEADERBOARD_PORT=${PORT:-10000} exec python -u leaderboard_server.py"]
