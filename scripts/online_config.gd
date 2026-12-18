class_name OnlineConfig
extends RefCounted
## Online settings. Set LEADERBOARD_URL to the address of your leaderboard service, for example
## "https://callofl-leaderboard.onrender.com". Use https: Android blocks plain http by default.
## Leave it empty until the service runs; the leaderboard then shows a "not set up" message.

const LEADERBOARD_URL: String = "https://callofl-leaderboard.onrender.com"

## The online match server (see README_ONLINE.md). On Render, use its address, for example
## "wss://callofl-online.onrender.com". On your own server, use "ws://IP:7790".
## Leave it empty until the server runs. The online lobby lets you type it in as well.
const SERVER_ADDRESS: String = "wss://callofl-online.onrender.com"
## Port the server listens on when you run it yourself. Render ignores this and uses its own port.
const SERVER_PORT: int = 7790
