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
- **Pribadong room:** gumawa ng room na may sarili mong oras at kill target, tapos i-share ang 4-digit na code. Hindi ito ranked.
- **Chat sa room:** makikita ng mga nasa room mo ang mensahe mo habang nasa lobby. Hanggang 120 letra, isang mensahe kada 0.7 segundo.
- **Kaibigan:** magpadala ng friend request sa online na player gamit ang pangalan nila. Kapag tinanggap, nase-save sa phone mo ang kaibigan. Puwede mo ring i-invite ang kaibigan sa room mo.

## Ano ang nasubukan na

Nasubukan sa Godot 4.8 sa Linux, headless, gamit ang parehong daan na dadaanan ng Render (Node front door, tapos ang Godot server):

- **1V1:** dalawang player ang nahanap ang match, nag-load ang map sa dalawa, tumama ang kill at napunta sa server, at tama ang panalo nang mag-forfeit ang isa.
- **FREE FOR ALL:** tatlong player ang nagsimula pagkatapos ng 15 segundo, at natapos nang tama ang room nang umalis silang lahat.
- **Leaderboard:** tama ang tala ng 1V1 sa leaderboard server, at hindi naitala ang FREE FOR ALL.
- **Cold start:** nang tumanggi muna ang server ng ilang segundo, nagpatuloy ang laro at nakapasok ang player pagkatapos ng ilang pagsubok.
- **Pribadong room:** gumawa, sumali gamit ang code, nag-chat, nag-start, at natapos ang match. Hindi ito napunta sa leaderboard.
- **Friend request:** naipadala at natanggap ang accept.
- **Cold start ng pribadong room:** nakakuha ng room code kahit natutulog pa ang server. Nag-retry ito nang tatlong beses bago nagtagumpay.
- **Leaderboard sa sariling VPS:** tama ang panalo ng ranked 1v1 sa `leaderboard_server.py`, at hindi naitala ang pribadong room.

**Hindi pa nasusubukan:**
- ang Invite button at ang Decline sa friend request sa totoong laro,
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
- `autoload/lan_net.gd`: nag-retry na rin ang pribadong room (gumawa, sumali, at tanggapin ang invite) kapag natutulog ang server. Dati, bumabagsak agad ang "Create room" kapag natutulog ang server at kailangang pindutin ulit. Ang matchmaking lang ang may retry dati.
- `tools/online/private_probe.gd`: bagong test tool para sa pribadong room, chat, friend request, at cold start (tingnan sa dulo).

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

### Leaderboard sa sarili mong VPS

Ang leaderboard ay maliit na Python 3 na serbisyo (`tools/online/leaderboard_server.py`), walang kailangang i-install. Patakbuhin ito sa VPS, sa localhost lang:

```
LEADERBOARD_KEY=palitan-ng-mahabang-susi LEADERBOARD_HOST=127.0.0.1 LEADERBOARD_PORT=8080 LEADERBOARD_FILE=/opt/callofl/leaderboard.json python3 /opt/callofl/tools/online/leaderboard_server.py
```

Sa `EnvironmentFile` ng game server, ilagay ang parehong susi at `LEADERBOARD_URL=http://127.0.0.1:8080`. Huwag buksan ang port 8080 sa labas, dahil ang game server lang ang dapat makapag-post dito.

## Paano laruin

1. PLAY > ONLINE MATCH.
2. Kung wala pang address, i-type ang address ng server (`wss://...` para sa Render).
3. Pumili ng **1V1** o **FREE FOR ALL**. Kapag hinahanap ang match, may nakikitang bilang ng naghihintay.
4. Kapag nahanap na ang match, awtomatikong maglo-load ang map.
5. Kapag natapos, BACK TO LOBBY ang button para bumalik sa queue.
6. Gustong gumawa ng sariling room? Piliin ang MODE, ang oras, at ang kill target sa **Custom room**, tapos pindutin ang CREATE ROOM. Ibigay ang 4-digit na code sa kaibigan mo.
7. Sumali sa room: i-type ang code sa **Join a room**, o pindutin ang JOIN sa invite ng kaibigan.
8. Ang host ang nagpa-start ng match gamit ang START MATCH, kapag dalawa na o higit pa ang nasa room.
9. Kaibigan: i-type ang pangalan sa **Friends** at pindutin ang ADD. Kailangang nakakonekta ka na sa server (pindutin muna ang CREATE ROOM o FIND MATCH). Kapag online ang kaibigan at wala sa match, puwede mo siyang i-INVITE.

**Forfeit:** kung aalis ka sa match bago matapos (PAUSE > menu), talo ka at mananalo ang kalaban. Sa 1V1, ang natira ang panalo. Sa Free for All, natatapos ang match kapag dalawa na lang ang natira.

## Mga limitasyon

- **Hindi ito anti-cheat.** Tinatanggap ng server ang mga tama na ini-report ng mga phone. Okay ito para sa mga kaibigan, pero hindi pa ligtas kung ilalabas nang public.
- Ang timer ng server ay nagsisimula kapag nabuo ang match. Kaya ang oras ng pag-load ng map ay nababawas sa match time ng phone.
- Sa online at room match, ginagamit ang lahat ng spawn spot ng map, at pinipili ang spot na malayo sa mga kalaban. Sa Free for All na may maraming player sa maliit na map, puwede pa ring magkalapit ang spawn.
- Walang reconnect sa gitna ng match. Kapag naputol ang koneksyon habang naglalaro, tapos na ang match para sa player na iyon. Sa lobby, puwede ulit maghanap ng match.
- Walang login. Ang pangalan sa leaderboard ay galing sa profile mo.
- Ang bawat phone ay kailangang nasa parehong build ng server. Kapag nagpalit ka ng code ng server, i-export ulit ang APK ng lahat.
- **Pangalan ang basehan ng friend request at invite.** Hindi unique ang pangalan. Kapag dalawa ang online na player na pareho ang pangalan, hindi maipapadala ang request, at may lalabas na mensahe.
- **Naka-save ang kaibigan sa phone lang**, hindi sa server. Magkakaiba ang listahan sa bawat phone.
- **Hindi nakikita ang chat habang nasa match.** Nasa lobby lang ang chat box.
- **Walang moderation ang chat.** May limit lang sa haba at bilis ng pagpadala.
- **Kailangang nakakonekta ka na sa server** bago makapagpadala ng friend request o invite.

## Kapag may problema

- **"Could not reach the online server":** tama ba ang address? Para sa Render, `wss://` at walang port ang tamang format. Buksan ang browser sa address nito at tingnan kung lumalabas ang `ok`. Kung oo, subukan ulit pagkatapos ng isang minuto.
- **Hindi napupunta sa leaderboard ang 1V1:** tingnan ang Logs ng `callofl-online` sa Render. Tama ba ang `LEADERBOARD_URL`? Pareho ba ang `LEADERBOARD_KEY` ng dalawang service?
- **Tingnan ang log ng server:** dapat may lumabas na `[online] Server is listening on WebSocket port 24580`.
- **Hindi tumutugon ang probe:** patakbuhin muna ang browser check. Kung `ok` ang browser pero hindi pa rin, tingnan ang Logs ng `callofl-online`.
- **Hindi maipadala ang friend request o invite:** pindutin muna ang CREATE ROOM o FIND MATCH para makakonekta sa server. Tiyakin din na tama ang pangalan ng kaibigan.
- **Hindi makasali sa room code:** tiyakin na 4 na digit ang code at tama ang server address. Kung natutulog ang Render, maghintay ng isang minuto. Susubukan ulit ang koneksyon nang hanggang 4 na beses.

## Test ng pribadong room, chat, at kaibigan

Gamitin ito sa computer na may Godot 4.8, sa folder ng project. Tatlong terminal, isa-isang patakbuhin. Para sa Render, idagdag ang `--address=wss://callofl-online.onrender.com`. Sa lokal na server, ang default ay `ws://127.0.0.1:24580`.

```
godot --headless --path . --script res://tools/online/private_probe.gd -- --role=host --name=Hana
godot --headless --path . --script res://tools/online/private_probe.gd -- --role=guest --name=Ben
godot --headless --path . --script res://tools/online/private_probe.gd -- --role=friend --name=Cara
```

Dapat may `RESULT host PASS`, `RESULT guest PASS`, at `RESULT friend PASS`. Ang `--role=cold --name=Dana` ay nagpapakita kung nag-retry ang koneksyon kapag walang server.

## Accounts: register at log in

Bukas ang online lobby kahit hindi naka-log in. Kapag sumali ka sa match (1V1, free for all, o room) habang naka-logout, lalabas ang login screen; mag-register gamit ang pangalan at password, o mag-log in sa dati mong account, at tuloy agad ang match mo. Makikita rin ang **Account** sa taas ng lobby para mag-log in o mag-log out. Naka-save sa server ang profile (pangalan, coins, skins, kill effects, at loadout) tuwing may nagbago at kapag umalis ka sa laro. Kaya hindi ito mawawala kapag na-update o na-reinstall ang game: mag-log in lang ulit gamit ang parehong pangalan at password.

Pag-login, papalitan ng naka-save na profile ang laman ng phone na iyon.

Setup sa Render, isang beses lang:
1. Gumawa ng libreng database sa Neon (https://console.neon.tech, walang card). Kopyahin ang connection string na nagsisimula sa `postgresql://`.
2. Sa Render, buksan ang `callofl-leaderboard` > **Environment**, at ilagay ang `DATABASE_URL` na may connection string. Huwag itong ipadala kahit kanino.
3. Sa parehong page, nandoon ang `ADMIN_KEY` (awtomatikong ginawa ng Render). Ito ang susi ng admin page.
4. Buksan ang `https://callofl-leaderboard.onrender.com/admin?key=ADMIN_KEY` para makita ang mga registered players. Dito rin mag-download ng backup, mag-restore mula sa backup, at mag-delete ng account.

Kapag walang `DATABASE_URL`, nasa file lang ng server ang mga account at mawawala ang mga ito kapag nag-restart ang Render. Mag-download ng backup sa admin page bago mag-update.

Naka-hash ang password sa database at sa backup, kaya hindi makikita ang totoong password. Pero pribado pa rin dapat ang backup file.
