# Online Mode: 1V1 at Free for All

Ang server ay ang mismong project na tumatakbo nang walang screen (headless), gamit ang WebSocket. Dalawang paraan ang puwede:

- **Render (inirerekomenda):** libreng web service sa Render, gamit ang GitHub repo. Walang VPS na kailangang bilhin.
- **Sarili mong VPS:** kung may VPS ka na, puwede rin, pero hindi na ito kailangan kung sa Render ka.

## Ano ang bago

- **PLAY > ONLINE MATCH** ang bagong pasukan. Dadalhin ka nito sa Online lobby.
- **1V1:** dalawang player. Unang makakuha ng 5 kills ang panalo. Kung walang umabot, ang may pinakamaraming kills pagkatapos ng 5 minuto ang panalo. Sa 1V1 lang napupunta ang resulta sa leaderboard.
- **FREE FOR ALL:** 3 hanggang 6 na player. Magsisimula kapag 3 na ang naghihintay at lumipas ang 15 segundo, o agad kapag 6 na ang nakasali. Pinakamaraming kills pagkatapos ng 6 na minuto ang panalo. Hindi ito ranked.
- Random ang map sa bawat match: SECTOR 09, KILLHOUSE o SHIPMENT.
- Ang server ang nagbibilang ng kills at nagpapasya ng panalo, kaya pareho ang nakikita ng lahat.
- Ang online server ay gumagamit na ng WebSocket. Ang LAN mode ay nananatiling ENet tulad ng dati.

## Ano ang nasubukan na

Nasubukan sa Godot 4.8 sa Linux, headless, gamit ang parehong daan na dadaanan ng Render (Node front door, tapos ang Godot server):

- **1V1:** dalawang player ang nahanap ang match, nag-load ang map sa dalawa, tumama ang kill at napunta sa server, at tama ang panalo nang mag-forfeit ang isa.
- **FREE FOR ALL:** tatlong player ang nagsimula pagkatapos ng 15 segundo, at natapos nang tama ang room nang umalis silang lahat.
- **Leaderboard:** tama ang tala ng 1V1 sa leaderboard server, at hindi naitala ang FREE FOR ALL.
- **Cold start:** nang tumanggi muna ang server ng ilang segundo, nagpatuloy ang laro at nakapasok ang player pagkatapos ng ilang pagsubok.

**Hindi pa nasusubukan:**
- ang Docker build sa Render (walang Docker daemon sa test environment),
- ang Render mismo, kasama ang HTTPS na pagpost ng resulta sa leaderboard,
- ang laro sa totoong phone at sa APK,
- ang pagtatapos ng match dahil sa oras (5 o 6 na minuto), dahil hindi pa ito napatakbo nang buong oras.

## Mga binago para sa GitHub at Render

- `autoload/lan_net.gd`:
  - Handshake na 15 segundo. Ang default ng Godot ay 3 segundo, kaya babagsak agad ang join kapag natutulog pa ang Render service.
  - Hanggang 4 na beses na susubukan ulit ang koneksyon habang naghahanap pa ng match, may status na nakikita sa lobby.
  - Maliit na keepalive bawat 20 segundo habang nasa lobby. Ayon ito sa rekomendasyon ng Render.
- `render/http_front.js`: hinahanap na ang project folder mula sa lokasyon ng file, hindi na nakatakdang `/app`. Gumagana na rin ito nang lokal.
- `.gitignore`:
  - Hindi na naka-ignore ang `android/plugins/`. Kailangan ito ng photo picker plugin sa GitHub build.
  - Naka-version na ang `.import` files, ayon sa dokumentasyon ng Godot, para pareho ang import settings sa bawat makina.
- `tools/online/online_probe.gd`: test tool para sa server (tingnan sa Hakbang 4).

## Opsyon 1: Render (walang VPS)

Ang laman ng repo ay ang buong project folder. Kailangan ng GitHub account at ng Render account, pareho libre.

**Hakbang 1: Ilagay ang project sa GitHub.** Gumawa ng bagong **private** na repo sa GitHub, at i-push ang buong project folder dito (ang `project.godot` ay dapat nasa root ng repo). Huwag ilagay ang susi ng leaderboard sa repo.

Tandaan: tumatakbo ang workflow na `Build APKs` sa bawat push sa `main`, at naglalathala ito ng GitHub release na may APK. Kung gusto mo munang subukan ang server, mag-push sa hiwalay na branch, at itakda ang branch na iyon sa Render (sa settings ng service, o sa `render.yaml`).

**Hakbang 2: I-deploy sa Render.** Sa Render dashboard: New > Blueprint, piliin ang repo, tapos Apply. Gagawa ito ng dalawang service:
- `callofl-online`: ang game server.
- `callofl-leaderboard`: ang leaderboard. Kusang gagawin ang `LEADERBOARD_KEY` nito at ibabahagi sa game server.

Sa Apply, hihingin ang **LEADERBOARD_URL**. Ilagay ang `https://callofl-leaderboard.onrender.com`. Kung iba ang address na ibinigay ng Render sa leaderboard service, gamitin ang address na iyon, at palitan ang value sa dashboard ng `callofl-online` pagkatapos.

**Hakbang 3: Ilagay ang mga address sa laro.** Kapag live na ang dalawang service, kunin ang address ng `callofl-online`, halimbawa `callofl-online.onrender.com`. Sa `scripts/online_config.gd`:

```
const LEADERBOARD_URL: String = "https://callofl-leaderboard.onrender.com"
const SERVER_ADDRESS: String = "wss://callofl-online.onrender.com"
```

Pagkatapos nito, i-commit at i-push, tapos i-export ulit ang APK. Kailangan ito para malaman ng phone ang address ng server at leaderboard.

**Hakbang 4: Subukan.** Buksan ang `https://callofl-online.onrender.com` sa browser. Dapat lumabas ang `Call of Legend online server: ok`. Kung ganoon, gumagana ang front door.

Para sa buong pagsubok, gamitin ang test tool sa computer na may Godot 4.8. Dalawang terminal, sa folder ng project:

```
godot --headless --path . --script res://tools/online/online_probe.gd -- --name=Alpha --role=killer --address=wss://callofl-online.onrender.com --mode=0
godot --headless --path . --script res://tools/online/online_probe.gd -- --name=Bravo --role=stayer --address=wss://callofl-online.onrender.com --mode=0
```

Dapat makita sa dalawang terminal ang `MATCHED`, `map loaded`, at sa dulo ang `done` o `match ended by server`. Magdadagdag ito ng tala sa leaderboard, kaya gumamit ng test na pangalan.

**Tandaan sa Render:**
- Natutulog ang free service pagkatapos ng 15 minutes na walang kumokonekta. Ang unang join pagkatapos nito ay maaaring abutin ng mga isang minuto. Susubukan ulit ng laro nang hanggang 4 na beses habang naghahanap pa ng match.
- Nawawala ang leaderboard data kapag nag-restart o natulog ang service, dahil nasa loob lang ng container ang file. Kung gusto mong tumagal, kailangan ng database.

## Opsyon 2: Sarili mong VPS

Kung may VPS ka, puwede mo itong patakbuhin nang direkta. Kailangan ng Godot 4.8 para sa Linux.

```
/opt/godot/godot --headless --path /opt/callofl --import
/opt/godot/godot --headless --path /opt/callofl -- --dedicated --port=7790
```

Buksan ang **TCP** port 7790 sa firewall at security group (hindi UDP): `sudo ufw allow 7790/tcp`. Sa laro, i-type ang `ws://IP_NG_VPS:7790` sa Online lobby, o ilagay sa `SERVER_ADDRESS`.

Para sa permanenteng takbo, gumawa ng systemd service na may `ExecStart` na kapareho ng ikalawang linya. Ilagay ang `LEADERBOARD_URL` at `LEADERBOARD_KEY` sa `EnvironmentFile`.

## Paano laruin

1. PLAY > ONLINE MATCH.
2. Kung wala pang address, i-type ang address ng server (`wss://...` para sa Render).
3. Pumili ng **1V1** o **FREE FOR ALL**. Kapag hinahanap ang match, may nakikitang bilang ng naghihintay.
4. Kapag nahanap na ang match, awtomatikong maglo-load ang map.
5. Kapag natapos, BACK TO LOBBY ang button para bumalik sa queue.

**Forfeit:** kung aalis ka sa match bago matapos (PAUSE > menu), talo ka at mananalo ang kalaban. Sa 1V1, ang natira ang panalo. Sa Free for All, natatapos ang match kapag dalawa na lang ang natira.

## Mga limitasyon

- **Hindi ito anti-cheat.** Tinatanggap ng server ang mga tama na ini-report ng mga phone. Okay ito para sa mga kaibigan, pero hindi pa ligtas kung ilalabas nang public.
- Ang timer ng server ay nagsisimula kapag nabuo ang match. Kaya ang oras ng pag-load ng map ay nababawas sa match time ng phone.
- Tatlo lang ang spawn point ng bawat map. Sa Free for All na may 4 hanggang 6 na player, magkakapatong ang spawn.
- Walang reconnect sa gitna ng match. Kapag naputol ang koneksyon habang naglalaro, tapos na ang match para sa player na iyon. Sa lobby, puwede ulit maghanap ng match.
- Walang login. Ang pangalan sa leaderboard ay galing sa profile mo.
- Ang bawat phone ay kailangang nasa parehong build ng server. Kapag nagpalit ka ng code ng server, i-export ulit ang APK ng lahat.

## Kapag may problema

- **"Could not reach the online server":** tama ba ang address? Para sa Render, `wss://` at walang port ang tamang format. Buksan ang browser sa address nito at tingnan kung lumalabas ang `ok`. Kung oo, subukan ulit pagkatapos ng isang minuto.
- **Hindi napupunta sa leaderboard ang 1V1:** tingnan ang Logs ng `callofl-online` sa Render. Tama ba ang `LEADERBOARD_URL`? Pareho ba ang `LEADERBOARD_KEY` ng dalawang service?
- **Tingnan ang log ng server:** dapat may lumabas na `[online] Server is listening on WebSocket port 24580`.
- **Hindi tumutugon ang probe:** patakbuhin muna ang browser check. Kung `ok` ang browser pero hindi pa rin, tingnan ang Logs ng `callofl-online`.
