# watch-face

Garmin Connect IQ watch faces for the fēnix 9 Pro 51mm (466×466 AMOLED, device id `fenix9pro51mm`).

Each face is its own folder (manifest, resources, Monkey C source).

| Face | What it shows |
| --- | --- |
| `bearings` | Sunrise/sunset, date, time, weather with place name, floors, heart rate, battery, steps vs goal with 7-day bars, altitude, a seconds dot round the bezel; dimmed time-and-date always-on mode |
| `digital-basic` | Simple test face: date, time with seconds, heart rate, steps, battery ring |

Simulator screenshots (the simulator's sample data, not real readings):

| `bearings` | `digital-basic` |
| --- | --- |
| <img src="screenshots/bearings.png" width="300" alt="bearings face"> | <img src="screenshots/digital-basic.png" width="300" alt="digital-basic face"> |

## Build and run

The Connect IQ SDK (SDK Manager, an SDK, and the device profile) is installed on Windows; these scripts drive it from WSL using Linux Java.

```bash
./build.sh bearings     # -> bin/bearings-fenix9pro51mm.prg
./run.sh bearings       # build, then load into the Windows simulator
./shot.sh bearings      # build, load, and save screenshots/bearings.png
```

`run.sh` starts the simulator if it is not running and stays attached, printing any app output, until Ctrl-C. `tools/sim-shell.sh` is a helper it uses to translate file paths for the simulator.

`shot.sh` captures the simulator window (it need not be in front, but must not be minimised by hand) and trims the picture to the watch. Run it for a face whenever that face's appearance changes, and commit the new picture with the change.

To install on the watch, set the watch's USB mode to MTP, plug it into Windows and copy the `.prg` into `GARMIN/Apps`.

Builds are signed with `~/.config/connectiq/developer_key.der` (override with `CIQ_KEY`).

## Notes on `bearings`

- **Place name.** The watch gives a face the position of the weather reading but not always its name. When the name is missing, a background task asks BigDataCloud's free reverse-geocoding service for the town, through the phone, sending the reading's coordinates rounded to two decimals. It asks once per location and caches the answer; until then the face shows coordinates.
- **Top-centre gap.** The watch draws its own green stopwatch icon at top centre while a stopwatch or timer runs, so sunrise and sunset sit either side of that spot.
- **No compass.** Watch faces are not given a live heading; `Activity.Info.currentHeading` only returns a stale value.
- **Seconds.** The dot is drawn only while the watch is awake; always-on mode updates once a minute.
