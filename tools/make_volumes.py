#!/usr/bin/env python3
"""Make quieter copies of the three horns: sounds/<stem>_<pct>.ogg for 10..90.

1.12 cannot lower a sound's volume, so the alarm volume picks one of these files.
Run from the repo root; needs ffmpeg; uses the built-in vorbis encoder
(the Homebrew build has no libvorbis; it only encodes stereo, so mono is doubled). Overwrites existing copies.
"""
import subprocess
import os
import sys

os.makedirs('sounds', exist_ok=True)

STEMS = ['gruntling_horn_bb', 'Event_wardrum_ogre', 'scourge_horn']

def channels(path):
    out = subprocess.check_output(['ffprobe', '-v', 'error', '-select_streams', 'a:0',
                                   '-show_entries', 'stream=channels', '-of', 'csv=p=0', path])
    return int(out.decode().strip())


for stem in STEMS:
    # A plain -ac 2 would make a mono source 3 dB quieter than its original.
    mono = channels(stem + '.ogg') == 1
    for pct in range(10, 100, 10):
        out = 'sounds/%s_%d.ogg' % (stem, pct)
        cmd = ['ffmpeg', '-y', '-loglevel', 'error', '-i', stem + '.ogg',
               '-filter:a', ('pan=stereo|c0=c0|c1=c0,' if mono else '') + 'volume=%s' % (pct / 100), '-ac', '2', '-c:a', 'vorbis', '-strict', '-2', '-q:a', '5', out]
        if subprocess.call(cmd) != 0:
            sys.exit('ffmpeg failed for ' + out)
        print(out)
