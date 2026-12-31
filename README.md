# Starlink monitoring on Aztec-NAS

This local version of danopstech/starlink monitors the dish at `192.168.100.1:9200` and plots internet latency. The **Live traffic** chart shows actual network use. There is no speed test.

## Network behavior

- Every 3 seconds, Prometheus asks the local Node.js reader for a read-only dish status. The reader exposes selected numbers and flags. It discards identifiers, configuration and other metadata. It uses no third-party Node packages.
- Blackbox sends ICMP echo requests to Google (`8.8.8.8`, `8.8.4.4`) and Cloudflare (`1.1.1.1`) every 3 seconds. These operators can observe your public IP and timing. The ping payload carries no dish readings. The seven original Epic Games names no longer resolved during setup.
- Grafana and Prometheus use an internal Docker network. No remote storage, notification channels, analytics reporting, update checks or external dashboard plugins are configured. NAS image pulls still contact Docker Hub. Review and update pinned image digests for security fixes.
- Only the dashboard is published. The reader forwards the NAS port to Grafana. Its own metrics port and the other service ports are not published. Use the dashboard only on a trusted network. Its HTTP connection is unencrypted. Do not forward the port on your router.

## Synology setup

1. Use a new folder at `/volume1/docker/starlink`. Copy `docker-compose.yaml`, `config/` and `collector/`. The Compose file binds specifically to `10.192.74.20:13000`. Review that address before installing elsewhere.
2. For a fresh install, generate a random initial password with `(umask 077 && openssl rand -hex 24 > grafana_admin.txt)` on the Mac. Save a private copy. Put the file beside the Compose file on the NAS and ensure it is readable by Grafana (UID 472). Restrict the project folder to trusted administrators. Never commit the password.
3. In Container Manager, create the project `starlink` using this directory and the existing Compose file. Start the project. The first run pulls the pinned images and creates the project volumes.
4. Open [Grafana](http://10.192.74.20:13000/), sign in as `admin` using the initial password and change it. Grafana stores subsequent password changes in the database. Replacing the file does not reset an existing account.
5. Check **Dish link** and **Live traffic**. Open **Public pings** for individual target results. If the dish is unavailable, check the NAS route to `192.168.100.1:9200`. If all pings fail, check ICMP access and the blackbox container logs.

The project stores history in the Docker volume `history` and Grafana settings in `grafana_data`, both prefixed by the Compose project name. Stop the project to pause collection. Preserve the volumes when updating. Use the included dashboards as the source of truth.

## Verification

Run `node --test collector/dish.test.mjs` for offline parser checks. For a one-time local read, use `node --input-type=module -e "import {readStatus} from './collector/dish.mjs'; console.log(await readStatus())"`. Both use Node.js 24. No dish settings are changed.

Based on Dan Willcocks' Starlink Monitoring System, licensed under GPL-3.0. See LICENSE. This adaptation replaces the obsolete dish API calls and legacy panels, removes the speed test and disables external reporting.

## Dish outage log

The reader calls the local GetHistory method every minute. It keeps only completed outage events with a start time, duration and recognized outage reason. The event log timestamps are Unix nanoseconds. The exporter converts them to milliseconds and ignores packet-loss warnings. The reader never requests location or changes dish settings.

Prometheus stores the event labels for the Home Assistant history page. A new event is exposed for a minute and repeated briefly each hour. Use the series API to read the retained records. An instant query can miss events between those publication windows. The page uses a rolling 14-day window. A fresh installation can recover only the events still on the dish or in the retained Prometheus volume. Preserve that volume for historical data.
