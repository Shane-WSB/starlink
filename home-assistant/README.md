# Home Assistant Starlink dashboard

Open [Overview](http://10.192.74.20:8123/dashboard-starlink/overview) or [Public pings](http://10.192.74.20:8123/dashboard-starlink/pings). The dashboard uses native Home Assistant cards. The Grafana buttons open the NAS site separately and require Grafana login.

Home Assistant polls the local Grafana data source every 15 seconds for live metrics and every 30 seconds for the outage list. It uses the Viewer service account `home-assistant-starlink`. The access token is stored in Home Assistant's secrets.yaml as `starlink_grafana_header`, with the value formatted as `Bearer <token>`. No credentials are included here. Keep the NAS services on a trusted network. Grafana uses local HTTP.

## Restore on this NAS

- Preserve the existing dishwasher-rest.yaml in the Home Assistant configuration directory. The dishwasher file in monitoring-rest includes it without changing the existing sensors.
- Copy monitoring-rest into the Home Assistant configuration directory. Set the single top-level REST entry in configuration.yaml to `rest: !include_dir_merge_list monitoring-rest`. If the Grafana token was lost, issue a replacement for the Viewer account and update the secret before reloading.
- Validate the configuration in Developer tools, then run `rest.reload`. Verify the Starlink sensors under States.
- Restore dashboard.yaml through the raw configuration editor of the Starlink dashboard. For a new dashboard, use path `dashboard-starlink` and icon `mdi:satellite-variant`. Home Assistant charts start when it records the entities. The Grafana buttons provide access to earlier NAS history.

## Outage history

[Outages](http://10.192.74.20:8123/dashboard-starlink/outages) lists completed events over the past 14 days, newest first. Overview shows the latest four. Timestamps use Home Assistant local time (America/Denver). The duration comes from the dish and includes interruptions shorter than the polling interval. The reader refreshes the log every minute. An ongoing outage is shown when the dish reports it in its status. The completed row normally appears within 90 seconds of recovery.

The dashboard labels startup events. It excludes high packet loss without a reported outage, a missed poll and public ping failures. History before installation depends on what the dish retained. A restart can clear dish history. Keep the Prometheus volume when moving or rebuilding the project. These configuration backups contain no live event data or credentials.
