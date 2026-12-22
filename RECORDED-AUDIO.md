# Recorded engine audio

The six source recordings are of real vehicles, not game audio. Six continuous 48 kHz mono loops per bank were selected, pitch-adjusted, filtered, normalized and smoothly crossfaded by Hafenkurve. RPM values are estimates, not measured dyno labels. The M2 and 300 SL reuse the M4 bank (the latter is not a model-specific 300 SL recording); additional banks support engine swaps. Playback adapts to estimated RPM/load and exhaust settings. Attribution and locked source hashes are retained in tools/recorded_engines.py and the generated recording_receipt.json.

| Bank | Author | Source | License |
|---|---|---|---|
| bmw_m4 | Andreabarata | [Recording](https://freesound.org/people/Andreabarata/sounds/335345/) | CC0 |
| audi_r8 | Jonas Jocys | [Recording](https://freesound.org/people/Jonas_Jocys/sounds/457733/) | CC BY 4.0 |
| nissan_gtr | FiExhaust | [Recording](https://commons.wikimedia.org/wiki/File:Nissan_GT-R_with_Fi_Exhaust_-_engine_and_exhaust_sound_(YouTube_FC-YlgfD7sc).opus) | CC BY 3.0 |
| mazda_rx7 | Taz Ringer | [Recording](https://commons.wikimedia.org/wiki/File:Mazda_RX-7_-_engine_and_exhaust_sound_(YouTube_4z0y1H2REvE).opus) | CC BY 3.0 |
| four | TheLittleCrow | [Recording](https://freesound.org/people/TheLittleCrow/sounds/669618/) | CC0 |
| v8 | marcelweiss | [Recording](https://freesound.org/people/marcelweiss/sounds/505321/) | CC0 |

CC0: https://creativecommons.org/publicdomain/zero/1.0/ ; CC BY 4.0: https://creativecommons.org/licenses/by/4.0/ ; CC BY 3.0: https://creativecommons.org/licenses/by/3.0/ . Commons source pages declare CC BY 3.0; their independent license review was still pending when checked. No endorsement implied.

The reviewed derived PCM files are vendored directly; the Android build uses tools/check_recorded_audio.py to check their hashes and WAV headers. Rebuilding the loops from sources is optional and requires Python, NumPy, SciPy and FFmpeg.

