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

## Opsyon 1: Render (walang VPS)

Ang laman ng repo ay ang buong project folder. Kailangan ng GitHub account at ng Render account, pareho libre.

**Hakbang 1: Ilagay ang project sa GitHub.** Gumawa ng bagong **private** na repo sa GitHub, at i-push ang buong project folder dito (ang `project.godot` ay dapat nasa root ng repo). Huwag ilagay ang susi ng leaderboard sa repo.

**Hakbang 2: I-deploy sa Render.** Sa Render dashboard: New > Blueprint, piliin ang repo, tapos Apply. Gagawa ito ng dalawang service:
- `callofl-online`: ang game server.
- `callofl-leaderboard`: ang leaderboard. Kusang gagawin ang `LEADERBOARD_KEY` nito at ibabahagi sa game server.

Sa Apply, hihingin ang **LEADERBOARD_URL**. Ilagay ang `https://callofl-leaderboard.onrender.com`. Kung iba ang address na ibinigay ng Render sa leaderboard service, gamitin ang address na iyon, at palitan ang value sa dashboard ng `callofl-online` pagkatapos.

**Hakbang 3: Ilagay ang mga address sa laro.** Kapag live na ang dalawang service, kunin ang address ng `callofl-online`, halimbawa `callofl-online.onrender.com`. Sa `scripts/online_config.gd`:

```
const LEADERBOARD_URL: String = "https://callofl-leaderboard.onrender.com"
const SERVER_ADDRESS: String = "wss://callofl-online.onrender.com"
```

Pagkatapos nito, i-export ang APK ulit. Kailangan ito para malaman ng phone ang address ng server at leaderboard.

**Hakbang 4: Subukan.** Buksan ang `https://callofl-online.onrender.com` sa browser. Dapat lumabas ang `Call of Legend online server: ok`. Kung ganoon, gumagana ang front door. Ang laro mismo ay kumokonekta sa `wss://`.

**Tandaan sa Render:**
- Natutulog ang free service pagkatapos ng 15 minutes na walang kumokonekta. Ang unang join pagkatapos nito ay maaaring abutin ng mga isang minuto.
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
- Walang reconnect. Kapag naputol ang koneksyon, tapos na ang match para sa player na iyon.
- Walang login. Ang pangalan sa leaderboard ay galing sa profile mo.
- Ang bawat phone ay kailangang nasa parehong build ng server. Kapag nagpalit ka ng code ng server, i-export ulit ang APK ng lahat.

## Kapag may problema

- **"Could not reach the online server":** tama ba ang address? Para sa Render, `wss://` at walang port ang tamang format. Gising ba ang service? Buksan ang browser sa address nito at tingnan kung lumalabas ang `ok`.
- **Hindi napupunta sa leaderboard ang 1V1:** tingnan ang Logs ng `callofl-online` sa Render. Tama ba ang `LEADERBOARD_URL`? Pareho ba ang `LEADERBOARD_KEY` ng dalawang service?
- **Tingnan ang log ng server:** dapat may lumabas na `[online] Server is listening on WebSocket port 24580`.
- **Hindi pa nasusubukan:** ang code na ito ay isinulat at sinuri sa pamamagitan ng pagbasa at ng ilang awtomatikong check, pero hindi pa napapatakbo sa Godot. Buksan muna ang project sa Godot 4.8, patakbuhin, at tingnan ang Output panel kung may pulang error bago mag-export ng APK.
