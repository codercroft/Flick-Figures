#!/bin/bash
# Re-makes the Ogg Vorbis music from the original MP3s in audio/music/source/ (needs ffmpeg).
# amb_1 is cut at the end of bar 113 (113 bars x 4 beats at 125 BPM = 216.96 s) so the loop stays on the bar grid;
# track_2 is 104 bars and loops as it is. Quality 5 is about 160 kbps. After running it, open the project once
# (or run `godot --headless --import`) so Godot re-imports the files; the loop settings are in the .ogg.import files.
cd "$(dirname "$0")/../audio/music" || exit 1
ffmpeg -y -i source/flick_figures_amb_1.mp3 -t 216.96 -c:a libvorbis -q:a 5 -ar 44100 flick_figures_amb_1.ogg
ffmpeg -y -i source/track_2.mp3 -c:a libvorbis -q:a 5 -ar 44100 track_2.ogg
