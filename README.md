# Earshot

Dictation that stays on your computer. Earshot listens, writes down what
you say with a Whisper model that runs here, and puts the words where you
need them. It is a [ztk](https://github.com/beetlebugorg/ztk) app.

This is the first cut: a window with the microphone, the wave, and the
text. A menu bar app with a global hotkey that types into any text box
comes next.

## Dictation

Speech to text with `ztcl::speech` in a ztk window. The model runs on
this computer, and what you say does not leave it.

![The main screen in the light scheme during a dictation](docs/shots/light.png)

Run it from the top folder of the repo:

```sh
ztk run
```

`ztk run` reads the project file, `ztcl.project`, and asks once for the
capabilities that it lists. `audio` and `mic` open the microphone.
`socket` and the network policy let the first run download a model from
Hugging Face; after that the model loads from the cache, and the app
needs no network. `file` and `channels` keep the settings, and `clock`
times the bars and the download.

## The first run

![The models page: a row for each model, one of them downloading](docs/shots/setup.png)

1. **Models.** One page for the choice and the download: a row for each
   model of `ztcl::speech models`, with its size, its license, its
   speed, its accuracy, and its languages. The search field and the
   chips All, Downloaded, and Small filter the list. Download puts the
   model in the cache with `ztcl::speech fetch`, and its row shows the
   bar, the bytes, the speed, and the time left. Cancel keeps the part
   that came in, and the next download goes on from there. A model in
   the cache has Use, the current model has a check, and Continue is on
   when the current model is in the cache. Whisper Base is a good first
   choice. Cohere Transcribe 2 nano gives punctuation and capitals, and
   is the best for live text.
2. **Microphone.** The bars move with the sound of the input, and the
   check turns green when a voice comes in. When the input gives only
   silence, the app says where to allow the microphone in the settings
   of the system.

The row at the top shows the state of each step. The settings are in
`settings.txt` in the folder `ztk-speech` of the data folder of the user.
`-setup` runs the first run again.

## Dictation

The Dictate button, or Cmd-D on macOS and Ctrl+D elsewhere, starts and
stops. Escape stops too. While you speak, the text that can still change
shows in the muted color, and it turns into final text when the model is
sure of it. New words take the accent for a moment. Copy puts the text
on the clipboard, and Clear empties it.

The model menu switches to another model of the cache, or opens the
first run at its model step to download one more. The language is
Detect language by default; the list comes from the model.

## The bars

`wave.tcl` draws a row of bars on a canvas at 60 frames a second. Each
bar is a line with round caps, 3 px wide and on whole pixels, so the
edges stay crisp. A new bar comes in at the right every 40 ms, and the
row slides between two bars, so the motion is smooth. The heights ease
toward the level of the voice. The bars are in the accent of Ember while
the app listens, and go down to dots when it stops. Then the timer
stops, and an idle window draws nothing.

## Files

| File | What it does |
|---|---|
| `main.tcl` | The settings, the model in use, and the switch between the two screens. |
| `setup.tcl` | The first run. |
| `dictate.tcl` | The main screen. |
| `wave.tcl` | The bars. |
| `audio.tcl` | The microphone, or a WAV file in its place (`-wav FILE`). |
| `models.tcl` | The catalog of `ztcl::speech`, as the app shows it. |
| `speech.css` | The look, on the tokens of Ember, with no color of its own. |

## Test

`tests/run-tests.sh` runs the first run and a dictation in
`ztk --headless`, with a WAV file in place of the microphone and
`whisper-tiny` in a cache folder of its own:

```sh
tests/run-tests.sh [ztk] [CACHE] [WAV] [OUT]
```

With no WAV file it makes one with `say` on macOS. Use a ReleaseFast
`ztk`: a Debug build takes about a minute for the text.

## License

Earshot is free software under the GNU Affero General Public License,
version 3 or any later version (`AGPL-3.0-or-later`, [LICENSE](LICENSE)).
