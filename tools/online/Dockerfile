# Call of Legend online services for Render: the leaderboard and player accounts.
# Build context is this folder (tools/online), set in render.yaml.
FROM python:3.12-slim

WORKDIR /app
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY leaderboard_server.py ./

# Render sets PORT. Accounts go to DATABASE_URL (Neon). Without it, the account and stats files live in the
# container and are lost when the service restarts.
ENV LEADERBOARD_HOST=0.0.0.0 \
    LEADERBOARD_FILE=/app/leaderboard.json \
    ACCOUNT_FILE=/app/accounts.sqlite3

CMD ["sh", "-c", "LEADERBOARD_PORT=${PORT:-10000} exec python -u leaderboard_server.py"]
