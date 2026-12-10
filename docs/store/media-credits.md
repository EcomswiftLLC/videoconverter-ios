# Sample clip credits

Fluxa bundles three sample clips (Home, "No file at hand?", and the store screenshots). They are Ecom Swift LLC's own
work: `tools/make_samples.py` makes them with FFmpeg's built-in generators, and nothing is downloaded. No footage,
music, photo or artwork from anyone else is in them, so no third-party licence or attribution applies.

| File | Title in the app | Picture | Sound | Container and codecs | Length |
|---|---|---|---|---|---|
| Sources/Resources/Samples/Colour-sweep.mp4 | Colour sweep | FFmpeg `gradients` source, spiral type, Fluxa palette | three-note chord from `aevalsrc` | MP4, H.264 + AAC | 5 s, 960 x 540, 30 fps |
| Sources/Resources/Samples/Fractal-zoom.mkv | Fractal zoom | FFmpeg `mandelbrot` source, slow zoom, softened colour | same chord | MKV, H.264 + AAC | 5 s, 960 x 540, 24 fps |
| Sources/Resources/Samples/Soft-rings.avi | Soft rings | FFmpeg `gradients` source, radial type, Fluxa palette | same chord | AVI, MPEG-4 Part 2 + MP3 | 5 s, 960 x 540, 29.97 fps |

To rebuild them: `python tools/make_samples.py` (needs the ffmpeg command line tool). The exact generator settings and
encoder options are in that script.

History: until December 2026 the app bundled three other clips (Waterfall.mp4, Beach-waves.mkv, Night-smoke.avi) that
were added in the first commit with no record of where they came from or under which licence. Because their origin
could not be established, they were removed and replaced by the generated clips above.

App Store Connect, content rights: the app ships no third-party media content.
