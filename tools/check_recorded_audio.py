"""Validate the exact offline, reviewed audio loops before Android export."""
import hashlib
import json
from pathlib import Path
import wave

base = Path("assets/audio/engines")
receipt = json.loads((base / "recording_receipt.json").read_text())
assert len(receipt) == 6
count = 0
for bank, metadata in receipt.items():
    assert len(metadata["anchors"]) == 6
    for i, entry in enumerate(metadata["anchors"]):
        path = base / f"rec_{bank}_{i}.wav"
        assert hashlib.sha256(path.read_bytes()).hexdigest() == entry["sha256"], path
        with wave.open(str(path), "rb") as wav:
            assert wav.getframerate() == 48000 and wav.getnchannels() == 1
            assert wav.getsampwidth() == 2 and wav.getnframes() == entry["frames"] > 48000
        count += 1
print("RECORDED ENGINE BANKS OK", count, "verified offline PCM loops")
