# Well Watch for Home Assistant

Live well water depth in Home Assistant from an [Eno Scientific](https://www.enoscientific.com) Well Watch acoustic monitor, with false echoes filtered out, low level and drawdown warnings, and an alert when readings stop.

**Status: beta.** So far this has run on one well: a Well Watch 660 with a 310 display (WW310L), wired together and connected to a Windows PC over RS232. Reports from other setups are welcome.

> **This is for monitoring only.** Don't use it as the only protection for a pump, and don't treat the reserve as a safe pumping limit. This project is not affiliated with Eno Scientific.

## How it works

```
Well Watch unit --> Well Watch display --RS232--> Windows PC --webhook--> Home Assistant
                                                  (passes on             (filters, warns,
                                                   each reading)          shows)
```

The PC program does almost nothing, so everything you may want to adjust is in Home Assistant.

A reading is ignored if:

- it is at or below the pump, because a pump can't pull water below itself
- the water dropped faster than your pump could draw it
- the water rose faster than your well could refill

The depth shown is the middle value of the last 15 good readings. It lags a fast change by about 15 seconds. If no reading is believable for 30 minutes, the filter starts again from the next one.

## What you need

- A Well Watch with an RS232 connection to a PC
- A Windows PC that stays on. It uses the PowerShell that comes with Windows, so there is nothing to install.
- A recent version of Home Assistant that the PC can reach on your local network
- Depth in decimal feet. Metric and feet-and-inches are not supported yet.

## Which setups work

| Setup | Status |
|---|---|
| Well Watch 660 with a 310 display | Tested |
| Well Watch 670 with a 310 display | Should work, because the PC only talks to the display. Not tested. |
| Well Watch 670 connected straight to a PC | Not supported yet. It sends readings in a different format. |

If you have a 670, please open an issue with a few lines of what it sends when you press Return in a terminal program such as PuTTY (19200 baud, 8 data bits, no parity, 1 stop bit).

## Install

### 1. Home Assistant

1. Make up a long random webhook ID. In PowerShell: `[guid]::NewGuid().ToString('N')`
2. Add it to `secrets.yaml`, next to `configuration.yaml`:
   ```yaml
   well_watch_webhook_id: paste-your-id-here
   ```
   Treat it like a password: anyone on your network who has it can send false readings.
3. Copy `homeassistant/packages/well_watch.yaml` into a `packages` folder next to `configuration.yaml`.
4. Load that folder from `configuration.yaml`. If there is already a `homeassistant:` line, add only the second line under it:
   ```yaml
   homeassistant:
     packages: !include_dir_named packages
   ```
5. Go to **Developer Tools > YAML > Check configuration**. If it passes, restart Home Assistant.

### 2. The PC

1. Copy the `pc` folder to the PC, for example as `C:\WellWatch`.
2. Copy `config.example.psd1` to `config.psd1` and set your port, Home Assistant address and webhook ID.
3. Close any other program that uses the serial port. Only one can use it at a time.
4. Try it:
   ```
   powershell -ExecutionPolicy Bypass -File C:\WellWatch\well_bridge.ps1
   ```
   You should see `Opened COM2` and then `Sending to Home Assistant`.
5. In Home Assistant, go to **Developer Tools > States** and filter for `well_depth`. `sensor.well_depth_raw` should match the display. Home Assistant accepts messages even when the webhook ID is wrong, so this is the real test.

### 3. The dashboard

Make a new, empty dashboard, open its raw configuration editor, and paste in `homeassistant/dashboard.yaml`. It uses only cards that come with Home Assistant.

### 4. Your well

On the dashboard's **History** tab, under **Your well**:

| Setting | At first | What it's for |
|---|---|---|
| Pump depth | not set | Ignores readings at or below the pump. Needed for water above pump and reserve. |
| Gallons per foot | 1.4688 | 1.4688 is an empty 6 inch well. See below. |
| Pump rate | 10 gal/min | Limits how fast the depth can drop. Use your pump's highest output. |
| Maximum recovery | 5 gal/min | Limits how fast it can rise. Set it well above what your well makes. |
| Low level warning | off | Warns when the water is deeper than this. |
| Drawdown warning | off | Warns when the water drops this far within an hour. |

**Gallons per foot** is `0.0408 x (well diameter² - drop pipe outside diameter²)`, in inches. A 6 inch well with a 1.315 inch pipe holds about 1.40.

### 5. Start with Windows

Once it works, open PowerShell with **Run as administrator** and run:

```
powershell -ExecutionPolicy Bypass -File C:\WellWatch\install_task.ps1
```

This runs the program in the background from startup, under your own account. Add `-Remove` to undo it. Close the window from step 2 first, because only one copy can use the port.

## Alerts

Alerts appear under the bell in Home Assistant. They are also sent to `notify.notify`, which may not be your phone. To choose a device, replace `notify.notify` in the package with yours, such as `notify.mobile_app_my_phone`.

| Alert | When |
|---|---|
| Well level is low | Past your limit for a minute |
| Well is dropping fast | Dropped more than your limit within an hour |
| Well reading frozen | No believable reading for 10 minutes, or exactly the same number for 20 |

A very still, full well could set off the frozen alert. If it does, raise `minutes=20` in the package.

## Net flow

Net flow is worked out from how fast the level moved over the last 3 minutes. Above 0 the well is refilling, and just after the pump stops this is your recovery rate. Below 0 it is being drawn down. It is not the pump's output, because water also flows in while the pump runs.

## Troubleshooting

**No readings.** Run `test_serial.ps1 -Port COM2`. It tries the common speeds and shows what comes back.

**False deep readings when something noisy runs nearby.** On the Well Watch unit, lower **Range Max** to something sensible for your well, then use **Save Settings** or it is lost at power-off. The unit listens all the way to Range Max, and the gain rises the longer it listens. Water deeper than Range Max can't be measured.

**The unit says "Searching".** Check that it is seated firmly on its spout, the microphone tube is clear and in place, and the probe connector is pushed in.

**Readings that freeze.** The display repeats its last reading if it loses touch with the unit at the well, so a stuck number can look healthy. That is what the frozen alert is for. Check power, the wires between the two, and the seal at the well.

**Looking back at a noisy spell.** Every raw reading is saved in the `logs` folder for 14 days.

## What it sends to the display

A plain Return to get the current reading, and `?` once at startup to list the settings in the log. Neither changes any settings on the display.

## License

[MIT](LICENSE)
