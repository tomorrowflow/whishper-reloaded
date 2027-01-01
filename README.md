> [!CAUTION]
> ## This repository has reached its end of life
>
> **Quiet Guest has moved to [tomorrowflow/quiet-guest](https://github.com/tomorrowflow/quiet-guest).** New versions, fixes and downloads only appear there. Nothing more will be changed here.
>
> - **Already installed?** Run `~/quiet-guest/quiet-guest` once. It updates from the new repository from then on, and keeps your recordings and settings.
> - **New here?** Follow the [installation](https://github.com/tomorrowflow/quiet-guest#installation) in the new repository.
> - **Looking for Whishper Reloaded?** This was only a fork. The project itself is at [DevDema/whishper-reloaded](https://github.com/DevDema/whishper-reloaded).

<p align="center"><img src="frontend/static/favicon.svg" alt="" width="96"></p>
<h1 align="center">Quiet Guest</h1>
<p align="center">Records your meetings, writes down who said what, and keeps it all on your own computer.</p>

![The meetings of the day: two are transcribed, one is being recorded, two will be recorded](docs/screenshots/meetings.png)

Quiet Guest joins online meetings as a guest that everybody can see, or records in the room with the microphone of your Mac. It transcribes with Whisper or NVIDIA Parakeet, tells the speakers apart, and summarizes the conversation with a language model of your choice. Audio and video files work, too.

It is based on [Whishper Reloaded](https://github.com/DevDema/whishper-reloaded) by DevDema and [Whishper](https://github.com/pluja/whishper) by Pluja, see [Credits](#credits). File, container and image names still say `whishper`.

- [What it does](#what-it-does)
- [Installation](#installation)
- [Setting up the features](#setting-up-the-features)
- [Mac app](#mac-app)
- [Questions](#questions)
- [Contributing](#contributing)
- [Credits](#credits)

## What it does

**Meetings**

- Joins Teams, Zoom, Google Meet and Webex meetings from a link, or every Outlook meeting with a category you choose.
- Announces the recording, spoken and in the chat, if you want that.
- Records in the room with the [Mac app](#mac-app).

**Transcripts**

- Tells the speakers apart, and recognizes [people it knows](#known-voices) by their voice.
- Corrects names and terms with your own [dictionary](#dictionary).
- Searches all recordings, by title and by what was said.
- Links every sentence to the recording, so you can listen to it.

![A transcript with speakers and times, beside its summary and tasks](docs/screenshots/transcript.png)

**Summaries and tasks**

- Lists decisions, open questions and tasks, each with the passage it comes from.
- Collects the tasks of all meetings on one page.

![Open tasks from several meetings, with the person, the date and a link to the passage](docs/screenshots/tasks.png)

**Files and subtitles**

- Transcribes uploaded audio and video files, and addresses that yt-dlp can read.
- Edits subtitles beside the video: split, insert and move segments, with warnings for lines that are too fast to read.
- Exports TXT, SRT, VTT and JSON, and imports edited JSON.
- Translates with [LibreTranslate](https://libretranslate.com).

The web pages are available in English, French, Italian, Portuguese and Spanish, the Mac app in English. Recordings can be in [many languages](#questions).

![All recordings with their summaries, dates and lengths](docs/screenshots/recordings.png)

## Installation

**1. The server.** It runs on Linux, best with an NVIDIA graphics card, or on a Mac. You need [Docker](https://docs.docker.com/get-started/get-docker/). This asks a few questions and then installs everything:

```bash
curl -fsSL https://raw.githubusercontent.com/tomorrowflow/quiet-guest/main/install/install.sh | bash
```

Quiet Guest is then at `http://localhost:3000`. [More about the installation](install/README.md): what you need, updating, and removing it.

**2. The Mac app**, if you like: [download Quiet Guest for the Mac](https://github.com/tomorrowflow/quiet-guest/releases/latest/download/Quiet-Guest.dmg), open the file and drag the app to Applications. It needs macOS 14 or newer. It connects to a server on the same Mac or on another computer, and can start the installation above. [More about the app](macos/README.md)

- **There are no user accounts.** Everybody who can open the page sees all recordings and can change the settings, so do not make it reachable from the internet.
- **On a Mac**, Docker cannot use the graphics chip, so the server transcribes on the processor.
- **`docker-compose.yml` and `docker-compose.gpu.yml` start Whishper Reloaded, not Quiet Guest.** They use the published images of that project.

<details>
<summary>Setting it up by hand</summary>

`docker-compose.local.yml` builds everything for an NVIDIA graphics card, with the web pages on port 3001 and the backend on port 8081. Copy `example.backend.env` to `.backend.env` and `example.frontend.env` to `.frontend.env` first, and set `PUBLIC_API_HOST=http://<server>:8081`, `PUBLIC_TRANSLATION_API_HOST=http://<server>:5001` and `PUBLIC_WHISHPER_PROFILE=gpu` there.

The parts can run on different computers: `ASR_ENDPOINT`, `TRANSLATION_ENDPOINT` and `DB_ENDPOINT` in `.backend.env` say where the others are.

</details>

### The parts

| Folder | What it is |
|---|---|
| `frontend` | The web pages (SvelteKit) |
| `backend` | Recordings, meetings, calendar and summaries (Go) |
| `transcription-api` | Speech recognition and speaker detection (Python) |
| `macos` | The menu bar app (Swift) |
| `install` | The installer for the server |

MongoDB stores the data, and LibreTranslate translates.

## Setting up the features

The [installer](install/README.md) sets up online meetings and summaries. What it does not ask about, such as Outlook, goes into `~/quiet-guest/.env` instead of the files named below; then run `~/quiet-guest/quiet-guest start`.

### Recording online meetings

Quiet Guest can join Teams, Zoom, Google Meet and Webex meetings as a guest that everybody can see. When the meeting is over, the recording is transcribed with speaker detection, and the "Name the speakers" dialog proposes names based on who the meeting platform saw speaking.

This uses [Attendee](https://github.com/attendee-labs/attendee), which runs next to Quiet Guest:

```bash
./attendee-setup.sh # builds and starts Attendee, creates its API key
docker compose -f docker-compose.local.yml -f docker-compose.attendee.yml up -d
```

To use an existing Attendee server instead, set `ATTENDEE_URL` and `ATTENDEE_API_KEY` in `.backend.env`.

- The bot joins as a guest. Meetings that do not admit guests need a [signed-in bot](https://docs.attendee.dev/guides/signedinbots), and Zoom needs credentials. Both are set up in Attendee's own interface at `http://localhost:8002`.
- The guest shows the Quiet Guest logo with the word "Recording". Under "Settings" you can choose your own picture instead.
- The bot can announce the recording, spoken and in the chat, in German or English. The recording starts after the announcement. Choose the language under "Settings".
- The bot is visible to everyone. Make sure that all participants agree to being recorded.
- Each running bot is a Chrome browser. Attendee suggests up to 4 CPU cores per bot.

#### Meetings from Outlook

Quiet Guest can read your Outlook calendar and send the guest to every meeting with a category you choose, for example "Red category". It looks a week ahead, checks once a minute, and follows meetings that are moved or cancelled. It never changes the calendar.

1. Register an app in the [Entra admin center](https://entra.microsoft.com). Add the delegated Microsoft Graph permission `Calendars.Read`, and turn on "Allow public client flows" under Authentication. No client secret is needed, and several people can use the same app, each with their own Quiet Guest.
2. Set `OUTLOOK_CLIENT_ID`, `OUTLOOK_TENANT_ID` and `CALENDAR_KEY` in `.backend.env`, see `example.backend.env`.
3. Restart the backend, open "Settings", connect Outlook and enter the category.

- In a recurring meeting, the category applies to every date. Use "Skip this one" in Quiet Guest to leave out a single one. It stays skipped when it is moved, until you choose "Record after all".
- A marked meeting without a Teams, Zoom, Google Meet or Webex link is shown as a warning, because the bot cannot join it.
- The computer has to be awake. If it wakes up during a meeting, the bot joins late.
- If two people with their own Quiet Guest mark the same meeting, two bots join.
- Quiet Guest has no user accounts: everyone who can open it sees the titles of the scheduled meetings and can change these settings.

### Known voices

With "Recognize voices" turned on under "Settings", people are recognized by their voice in new recordings, whether made in a meeting, in the room or uploaded. The "Name the speakers" dialog then suggests their names, and points out a name that does not fit the voice.

![Three speakers whose names are suggested, each marked as recognized by voice](docs/screenshots/speakers.png)

- A voice is learned when you save its name and the person speaks for at least 20 seconds in the recording. Correcting the name later also corrects what was learned.
- Nothing is named without you: every suggestion has to be saved.
- Recordings made before it was turned on have no voices to learn from.
- This needs speaker detection with pyannote.audio 4.
- Voice fingerprints are biometric data. It is off by default, everything stays on your server, and people should agree to it. A recording keeps the fingerprints of everybody in it, so that they can be named later. Deleting a voice in "Settings" also removes it from the recordings, and turning the feature off offers to delete all of them. Everybody who can open the app can see and delete the known voices.

### Summaries and action items

Quiet Guest can summarize a conversation and list its decisions, open questions and action items, using a language model served by [Ollama](https://ollama.com). Add this to `.backend.env`:

```env
OLLAMA_ENDPOINT=<ollama-host:11434>
SUMMARY_MODEL=qwen3.8:27b # any model that runs on your hardware
```

The order matters: transcribe with speaker detection, name the speakers in the reading view, then create the summary. Tasks can only be assigned to the right people once everybody has a name. Every point links to the passage it comes from. The **Tasks** page lists the action items of all recordings.

### Dictionary

Speech recognition often misspells names and terms it does not know. List them on the **Dictionary** page with their known misspellings, and every new transcription is corrected before it is saved. The reading view underlines each corrected term and shows what was transcribed instead.

- Only the listed misspellings are replaced, regardless of case, and whether their words are joined by a space, a hyphen or not at all. A word that also has its own meaning should not be listed.
- A term written with other capitals or an extra hyphen is corrected, too ("Cloud-IT" becomes "CloudIT"), unless it is all lower case.
- Changing the dictionary does not change existing transcriptions.

**Corrections in the reading view** also extend the dictionary. Choose **Corrections** beside the text:

- Select words in the text and choose **Correct** to change them, in one place or in the whole transcript. "Remember for future transcripts" adds the misspelling to the dictionary.
- Words that may be misheard names or terms are proposed: those that are capitalized and not common in the language of the transcription or in English. With a language model set up for summaries, opening the corrections also asks it for the correct spellings and moves ordinary words out of the way. This works for German, English, Spanish, French, Italian and Portuguese.
- Each word can be listened to, and the last correction can be undone.

The dictionary can be exported and imported as a CSV file with the columns `Term`, `Sounds like` and `Context`. Importing adds to the dictionary and never deletes from it.

```csv
Term,Sounds like,Context
Nordwind AG,Nord Wint|Nordwint,Customer
```

## Mac app

The [menu bar app](macos/README.md) shows what is being recorded and what comes next, and records in the room with the microphone. It announces such a recording, too, and stays visible on the screen meanwhile. It also tells you when somebody has to let the guest in, or when a transcript is ready.

![The menu, the window for recording in the room, and the menu during a recording](docs/screenshots/menu-bar.png)

Docker cannot use the graphics chip of a Mac. The [`mac-test`](mac-test/README.md) folder tests how well transcription, speaker detection and summaries run directly on Apple silicon.

## Questions

**Does anything leave my computer?**
Recordings, transcripts and voices stay on your server. The models are downloaded once. Joining an online meeting and reading the Outlook calendar need the internet, and an Ollama model with `:cloud` in its name sends the transcript to an external service.

**Which languages are recognized?**
Whisper knows about 100 languages. Among the Parakeet models, `parakeet-tdt-0.6b-v3` knows 25 European languages, `parakeet-primeline` is for German and `parakeet-tdt-0.6b-v2` for English.

**Which files can I transcribe?**
Every audio and video format that FFmpeg can read.

**May I record a meeting?**
That depends on where you are. In many countries, everybody has to agree first. Quiet Guest joins visibly and can announce the recording, but asking is up to you.

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for the setup and the guidelines.

## Credits

- [Whishper](https://github.com/pluja/whishper) by [Pluja](https://github.com/pluja), the original project
- [Whishper Reloaded](https://github.com/DevDema/whishper-reloaded) by [DevDema](https://github.com/DevDema), on which Quiet Guest is based
- [Attendee](https://github.com/attendee-labs/attendee), which joins the online meetings
- [Faster Whisper](https://github.com/SYSTRAN/faster-whisper), [NVIDIA Parakeet](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) and [pyannote.audio](https://github.com/pyannote/pyannote-audio) for speech and speakers
- [meeting-transcriber](https://github.com/pasrom/meeting-transcriber), whose rules for matching voices we follow
- [LibreTranslate](https://github.com/LibreTranslate/LibreTranslate) and [Ollama](https://ollama.com) for translations and summaries

Quiet Guest is open source under the [AGPL](LICENSE).
